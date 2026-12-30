#if DEBUG
import Foundation
import HealthKit

/// Invented values for the test on a pretend iPhone. This file is not in the real app.
enum Seed {
    static func fill(_ store: HKHealthStore) async throws {
        guard !UserDefaults.standard.bool(forKey: "seeded") else { return }
        let q: [HKQuantityTypeIdentifier] = [.stepCount, .heartRate, .heartRateVariabilitySDNN, .restingHeartRate, .vo2Max, .bodyMass, .oxygenSaturation, .bloodPressureSystolic, .bloodPressureDiastolic, .distanceWalkingRunning]
        try await store.requestAuthorization(toShare: Set(q.map { HKQuantityType($0) as HKSampleType } + [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()]), read: Reader.types)
        let today = Calendar.current.startOfDay(for: .now), bpm = HKUnit.count().unitDivided(by: .minute())
        var all: [HKSample] = []
        func add(_ t: HKQuantityTypeIdentifier, _ v: Double, _ u: HKUnit, _ a: Date, _ s: TimeInterval = 0) { all.append(HKQuantitySample(type: HKQuantityType(t), quantity: HKQuantity(unit: u, doubleValue: v), start: a, end: a + s)) }
        for d in 1...100 {
            let day = Calendar.current.date(byAdding: .day, value: -d, to: today)!
            for h in 9..<19 { add(.stepCount, 800, .count(), day + Double(h) * 3600, 600); add(.distanceWalkingRunning, 600, .meter(), day + Double(h) * 3600, 600) }
            for i in 0..<96 { add(.heartRate, 58 + Double(i % 9), bpm, day + Double(i) * 900) }
            for i in 0..<6 { add(.heartRateVariabilitySDNN, 55 + Double(i), .secondUnit(with: .milli), day + Double(i) * 3600) }
            add(.restingHeartRate, 61, bpm, day + 3600); add(.oxygenSaturation, 0.97, .percent(), day + 7200)
            if d % 3 == 0 { all.append(HKWorkout(activityType: .walking, start: day + 64000, end: day + 65800, duration: 1800, totalEnergyBurned: HKQuantity(unit: .kilocalorie(), doubleValue: 210), totalDistance: HKQuantity(unit: .meter(), doubleValue: 3100), metadata: [HKMetadataKeyIndoorWorkout: false])) }
            if d % 5 == 0 { add(.vo2Max, 38.5, HKUnit(from: "ml/kg*min"), day + 64000); add(.bodyMass, 82, .gramUnit(with: .kilo), day + 25000); add(.bloodPressureSystolic, 118, .millimeterOfMercury(), day + 30000); add(.bloodPressureDiastolic, 76, .millimeterOfMercury(), day + 30000) }
            var t = day - 3600
            for (m, s) in [(15, HKCategoryValueSleepAnalysis.awake), (100, .asleepCore), (60, .asleepDeep), (80, .asleepREM), (140, .asleepCore), (60, .asleepREM)] { all.append(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: s.rawValue, start: t, end: t + Double(m) * 60)); t += Double(m) * 60 }
        }
        for n in 1... {         // Health needs a moment after "Allow"
            do { try await store.save(all.filter { store.authorizationStatus(for: $0.sampleType) == .sharingAuthorized }); break } catch {
                let no = q.filter { store.authorizationStatus(for: HKQuantityType($0)) != .sharingAuthorized }.map(\.rawValue)
                if n == 15 { throw NSError(domain: "Seed", code: 1, userInfo: [NSLocalizedDescriptionKey: "Seed: \(error.localizedDescription) \(no)"]) }
                try await Task.sleep(for: .seconds(1))
            }
        }
        UserDefaults.standard.set(true, forKey: "seeded")
    }
}
#endif
