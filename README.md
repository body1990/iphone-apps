# Three iPhone apps for one home

These apps belong to one home and talk only to small computers (Raspberry Pi) in it. The code is open so that GitHub can build it on a Mac. There is no address, no key, no name and no real value in here, and without those computers the apps show nothing. No support, no releases, no license.

- **MyHealth** (`Health/`): a website for one's own health numbers as an app; brings Apple Health to the Pi by itself, and rings when a medicine is due (`Health/Pills.swift`: the Pi says what and when, the iPhone sets the reminders itself, so they also come without a connection).
- **HealthWidgets** (`HealthWidgets/`, inside MyHealth): twelve widgets, two of them a full page (iOS 27), drawn by `Vital/`. There is no key in them: every iPhone makes its own (P-256, `Vital/VFeed.swift`), signs each question with it, and the Pi answers once somebody has allowed it in the app.
- **BTCTerminal** (`Terminal/`): a website with crypto prices and tools as an app.
- New in 2.0 (`Terminal/Start.swift`, `Night.swift`, `NightPage.swift`, `Widgets/Two.swift`, `Board/Now.swift`): a start screen of its own over the pages, an alarm that rings when the site says so (AlarmKit, started by a Shortcuts automation), a running trade as a Live Activity, the full page widget "Cockpit".
- **Widgets** (`Widgets/`, inside BTCTerminal): seven widgets, drawn by `Board/`. The page "Widgets" in the app draws the same views. They ask the site only for `/api/widget`. `Widgets/Choices.swift` is what "Edit Widget" offers.
- **MyHome** (`House/`, `HouseKit/`, `HouseWidgets/`): light, TV, dishwasher, dryer and the Pis. Fully native, no pages inside. Widgets with buttons (`HouseKit/Big.swift` draws the big ones and the water tank), three controls for the Control Centre (iOS 18). Everything goes through a small server on the Pi (`GET /api/home`), which knows the devices, their names and the apps on the TV. `HouseKit/Board.swift` draws the widgets, `Acts.swift` says what a tap does.
- `Shared/`: the shell of the first two. The pages of the website lie in the app (`www/`, scheme `mh://`), the bar, the lock, files and links are native. `fetch('/api/…')` of the pages goes through the app to the Pi. When the website is updated, the app takes the new pages by itself: a new `.ipa` is only needed after a change in here, or when the site has a new font (folders are not renewed).

`ci/` is the pretend home of the tests: small pages that only try what the real ones need from the app, invented numbers, a test key, addresses that belong to nobody. The real address, key and pages are put into the finished file at home, by a script that is not in here.

## Build
A push to `main` lets a GitHub Mac build and test all three apps, which takes about 45 minutes. `[home]` in the message builds and tests only My Home (always on `xcode-27`, because the full page widgets need the iOS 27 SDK; a build of all three stays on `macos-latest`, without those widgets), `[btc]` only BTC Terminal (without its widgets on the home screen), `[health]` only MyHealth (also on `xcode-27`; with `[pictures]` only the pictures of its widgets), `[quick]` skips the tests, `[widgets]` runs only those of the widgets (10 minutes), `[pictures]` only draws every widget in every size (`shots/board-*`), `[skip ci]` skips the whole build. The result comes on the branch `build`: `log.txt`, `tail.txt`, `shots/`, `arrived.json`, the `.ipa` files (unsigned).
The iPhone's own questions ("Save Password?", Health) lie over the app: a test has to answer them.

Raise `MARKETING_VERSION` in `project.yml` first when something changed. The bundle ids must stay, or the iPhone treats it as a new app and asks for everything again.

A widget extension costs no app of the three that a free Apple account allows, and no App ID: it is signed with the profile of the app, so its bundle id has to start with that of the app. App and widgets share no keychain and no app group (their names would hang on the Apple account); whatever both need goes through the site. `home.json` therefore lies twice in the file.

## Links
`myhealth://open/<page>` opens a page that a widget leads to. `btcterminal://mkt?k=<market>` opens a coin, `btcterminal://scan` and others a page (`WLink`). Any website can call them, so only known places are let in.

## Not provable on the simulator
How often iOS renews the widgets. Background sync, Face ID, blood pressure and exercise minutes from Apple Health.
