import Foundation
import HealthKit

/// Reads one kind of data for one period out of Apple Health, in the units the Pi expects, as rows that are ready to send.
struct Reader: Sendable {
    let store: HKHealthStore

    struct Rows: Sendable { var text = "[]", count = 0 }

    private static let perMinute = HKUnit.count().unitDivided(by: .minute())
    private struct Kind { let id: HKQuantityTypeIdentifier, unit: HKUnit, times: Double, name: String }
    private static let kinds: [String: Kind] = [
        "rhr": .init(id: .restingHeartRate, unit: perMinute, times: 1, name: "Resting heart rate"),
        "hrv": .init(id: .heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), times: 1, name: "Heart rate variability"),
        "hr": .init(id: .heartRate, unit: perMinute, times: 1, name: "Heart rate"),
        "whr": .init(id: .walkingHeartRateAverage, unit: perMinute, times: 1, name: "Walking heart rate"),
        "hrr": .init(id: .heartRateRecoveryOneMinute, unit: perMinute, times: 1, name: "Cardio recovery"),
        "vo2": .init(id: .vo2Max, unit: HKUnit(from: "ml/kg*min"), times: 1, name: "VO2 max"),
        "weight": .init(id: .bodyMass, unit: .gramUnit(with: .kilo), times: 1, name: "Weight"),
        "fat": .init(id: .bodyFatPercentage, unit: .percent(), times: 100, name: "Body fat"),
        "lean": .init(id: .leanBodyMass, unit: .gramUnit(with: .kilo), times: 1, name: "Lean mass"),
        "resp": .init(id: .respiratoryRate, unit: perMinute, times: 1, name: "Breathing rate"),
        "spo2": .init(id: .oxygenSaturation, unit: .percent(), times: 100, name: "Blood oxygen"),
        "steps": .init(id: .stepCount, unit: .count(), times: 1, name: "Steps"),
        "flights": .init(id: .flightsClimbed, unit: .count(), times: 1, name: "Flights climbed"),
        "wtemp": .init(id: .appleSleepingWristTemperature, unit: .degreeCelsius(), times: 1, name: "Wrist temperature"),
        "btemp": .init(id: .bodyTemperature, unit: .degreeCelsius(), times: 1, name: "Body temperature"),
        "speed": .init(id: .walkingSpeed, unit: .meter().unitDivided(by: .second()), times: 1, name: "Walking speed"),
        "steps.day": .init(id: .stepCount, unit: .count(), times: 1, name: "Steps"),
        "dist.day": .init(id: .distanceWalkingRunning, unit: .meterUnit(with: .kilo), times: 1, name: "Distance"),
        "exercise.day": .init(id: .appleExerciseTime, unit: .minute(), times: 1, name: "Exercise"),
        "active.day": .init(id: .activeEnergyBurned, unit: .kilocalorie(), times: 1, name: "Active calories"),
        "daylight.day": .init(id: .timeInDaylight, unit: .minute(), times: 1, name: "Daylight")]
    private static let systolic = HKQuantityType(.bloodPressureSystolic), diastolic = HKQuantityType(.bloodPressureDiastolic), sleep = HKCategoryType(.sleepAnalysis)
    private static let ways: [HKQuantityTypeIdentifier] = [.distanceWalkingRunning, .distanceCycling, .distanceSwimming]

    static var types: Set<HKObjectType> { Set(kinds.values.map { HKQuantityType($0.id) as HKObjectType }).union([systolic, diastolic, sleep, HKObjectType.workoutType()]).union(ways.map { HKQuantityType($0) as HKObjectType }) }
    static func name(_ k: String) -> String { k == "sleep" ? "Sleep" : k == "bp" ? "Blood pressure" : k == "workout" ? "Workouts" : kinds[k]?.name ?? k }

    func read(_ k: String, from: Int, to: Int) async throws -> Rows {
        let a = Date(timeIntervalSince1970: Double(from)), b = Date(timeIntervalSince1970: Double(to) + 1), span = HKQuery.predicateForSamples(withStart: a, end: b, options: .strictStartDate)
        var w = Writer()
        if k == "sleep" {
            for s in try await HKSampleQueryDescriptor(predicates: [.categorySample(type: Self.sleep, predicate: span)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store) { w.add(s, s.startDate, s.endDate, Double(s.value)) }
        } else if k == "workout" {          // the list of the Fitness app
            for x in try await HKSampleQueryDescriptor(predicates: [.workout(span)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store) {
                let km = HKUnit.meterUnit(with: .kilo), beats = x.statistics(for: HKQuantityType(.heartRate))
                let ways: [Double] = Self.ways.compactMap { x.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: km) }
                let way: Double? = ways.max() ?? x.totalDistance?.doubleValue(for: km)
                let kcal: Double? = (x.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() ?? x.totalEnergyBurned)?.doubleValue(for: .kilocalorie())
                let mean: Double? = beats?.averageQuantity()?.doubleValue(for: Self.perMinute), peak: Double? = beats?.maximumQuantity()?.doubleValue(for: Self.perMinute)
                let indoor: Double? = (x.metadata?[HKMetadataKeyIndoorWorkout] as? Bool).map { $0 ? 1.0 : 0.0 }
                let climb: Double? = (x.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter())
                w.add(x, x.startDate, x.endDate, Double(x.workoutActivityType.rawValue), more: [kcal, way, mean, peak, indoor, climb])
            }
        } else if k == "bp" {
            let up = try await samples(Self.systolic, span), low = try await samples(Self.diastolic, span), mm = HKUnit.millimeterOfMercury()
            let lower = Dictionary(low.map { ($0.startDate, $0) }, uniquingKeysWith: { x, _ in x })
            for s in up { if let d = lower[s.startDate] { w.add(s, s.startDate, s.endDate, s.quantity.doubleValue(for: mm), d.quantity.doubleValue(for: mm)) } }
        } else if let q = Self.kinds[k], k.hasSuffix(".day") {
            // the total that the Health app itself shows: what iPhone and Watch both counted is counted once
            let first = Calendar.current.startOfDay(for: a), type = HKQuantityType(q.id)
            let days = try await HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: first, end: b, options: .strictStartDate)), options: .cumulativeSum, anchorDate: first,
                                                                       intervalComponents: DateComponents(day: 1)).result(for: store)
            for s in days.statistics() where s.startDate <= b { if let v = s.sumQuantity()?.doubleValue(for: q.unit) { w.add(nil, s.startDate, s.startDate, v * q.times) } }
        } else if let q = Self.kinds[k] {
            for s in try await samples(HKQuantityType(q.id), span) {
                if s.count > 1, k == "hr" {         // a workout that Health has folded into one: every beat of it counts
                    for try await x in HKQuantitySeriesSampleQueryDescriptor(predicate: .quantitySample(type: s.quantityType, predicate: HKQuery.predicateForObject(with: s.uuid)), options: .orderByQuantitySampleStartDate).results(for: store) {
                        w.add(s, x.dateInterval.start, x.dateInterval.end, x.quantity.doubleValue(for: q.unit) * q.times)
                    }
                } else { w.add(s, s.startDate, s.endDate, s.quantity.doubleValue(for: q.unit) * q.times) }
            }
        }
        return w.rows
    }

    private func samples(_ t: HKQuantityType, _ p: NSPredicate) async throws -> [HKQuantitySample] {
        try await HKSampleQueryDescriptor(predicates: [.quantitySample(type: t, predicate: p)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
    }

    /// [start, end, minutes to the local clock, value, source, second value]. A workout has six more numbers at the end: kcal, km, average and highest pulse, indoors, metres uphill
    private struct Writer {
        private var text = "[", count = 0, names: [HKSource: String] = [:]
        private let here = TimeZone.current

        mutating func add(_ s: HKSample?, _ a: Date, _ b: Date, _ v: Double, _ v2: Double? = nil, more: [Double?] = []) {
            guard v.isFinite else { return }
            let zone = (s?.metadata?[HKMetadataKeyTimeZone] as? String).flatMap(TimeZone.init(identifier:)) ?? here
            let from = s.map { name($0.sourceRevision) } ?? "".quoted
            if count > 0 { text += "," }
            text += "[\(Int(a.timeIntervalSince1970)),\(Int(b.timeIntervalSince1970)),\(zone.secondsFromGMT(for: a) / 60),\((v * 10000).rounded() / 10000),\(from)"
            if let v2 { text += ",\(v2)" }
            for m in more { text += m.map { $0.isFinite ? ",\(($0 * 1000).rounded() / 1000)" : ",null" } ?? ",null" }
            text += "]"; count += 1
        }
        private mutating func name(_ r: HKSourceRevision) -> String {
            if let n = names[r.source] { return n }
            let watch = r.productType?.hasPrefix("Watch") == true && !r.source.name.localizedCaseInsensitiveContains("watch")
            let n = (r.source.name + (watch ? " (Watch)" : "")).quoted
            names[r.source] = n
            return n
        }
        var rows: Rows { Rows(text: text + "]", count: count) }
    }
}
