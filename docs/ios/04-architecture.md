# 04. Architecture

## Platform

- iOS 26.0 and watchOS 26.0 minimum, built with the Xcode 27 SDKs. iPhone only.
- Swift 6 language mode with strict concurrency.
- SwiftUI, SwiftData, Swift Charts, WidgetKit, ActivityKit, App Intents, HealthKit,
  WatchConnectivity, VisionKit, UserNotifications.
- **No third-party runtime dependencies.** XcodeGen is a build tool only. Format with
  `swift format`, which ships with the toolchain; commit its configuration.

## Layout

```
ios/
  CLAUDE.md
  DECISIONS.md
  project.yml                  XcodeGen; the .xcodeproj is generated and git-ignored
  .swift-format
  Config/
    Base.xcconfig              committed
    Local.xcconfig             git-ignored: DEVELOPMENT_TEAM, BUNDLE_PREFIX, OFF_CONTACT
    Local.example.xcconfig     committed template with empty values
  Packages/
    GainCore/                  pure logic. Foundation only. All of 02-coach.md
    GainData/                  SwiftData models, repositories, LogService, import/export, backup, seed
    GainUI/                    tokens and shared views
  App/                         iPhone app
  Widgets/                     widgets, control, Live Activity
  Watch/                       watch app
  WatchWidgets/                complications
  Tests/                       app and UI tests
  Fixtures/                    synthetic histories, OFF responses, a synthetic CLI database
```

In Phase 1, add `ios/Config/Local.xcconfig`, `*.xcodeproj`, `DerivedData/` and `.build/` to the
root `.gitignore` before the first commit; none of the existing rules cover the local config.
Check that the existing Python rules (such as `lib/` or `build/`) do not hide any source folder.
Also add `.DS_Store`.

Dependencies point one way: app targets use GainUI, GainData, GainCore; GainData uses GainCore;
GainCore uses nothing of ours.

Use plain SwiftUI with `@Observable` models and repository protocols. Add no architecture
framework. `@Query` is fine for simple lists; totals, trends and coach inputs come from
repositories that aggregate by day. All writes to the food log go through one `LogService`
used by the app, widgets, intents, notification actions and watch commands.

## Data model

Make it CloudKit-compatible from the first commit: no `@Attribute(.unique)`, every property
optional or defaulted, every relationship optional with an inverse, no `.deny` delete rules.
Enforce uniqueness in code, with a de-duplication pass. Store enums as `String` raw values, not
as `Codable` enums, so predicates and migrations stay simple. Denormalise `dayKey` onto every
dated record so queries never traverse relationships.

| Model | Key fields |
|---|---|
| `Profile` | birth year, sex option, height, activity, experience, units, rhythm goal, check-in weekday, day-start hour, cycle mode, exclusions, numbers-light, safety flags, coaching paused |
| `TargetSet` | effective day, calories/protein/fat with min and max, band mode and bounds, source (onboarding, manual, coach, import), reason, verdict and inputs snapshot |
| `Food` | uuid, name, kcal, P, C, F, basis (`per100g` or `perUnit`), unit name, grams per unit, barcode, origin, isLiquid, isTopper, max portion, never suggest, price, price quantity, archived |
| `Meal`, `MealComponent` | uuid, name, order; food and quantity |
| `BatchRecipe` | ingredients, cooked grams or servings, resulting food |
| `LogEntry` | uuid, dayKey, loggedAt, time zone id, optional food, **snapshot** name, unit, quantity, kcal, P, C, F; meal group; is estimate; source surface |
| `DayStatus` | dayKey, unknown / complete / partial |
| `DayTag` | dayKey, kind (sick, travelling, unusualTraining, routineChange) |
| `WeighIn` | dayKey, measuredAt, kg, source (manual, health, import, watch) |
| `BodyMeasurement` | dayKey, waist cm (opt-in) |
| `Lift`, `LiftSet` | name; dayKey, kg, reps, uuid |
| `CheckIn` | dayKey, verdict, pending reason, appetite, input snapshot, options offered, chosen |
| `Plan`, `PlanOccasion` | strategy type, items, cue, weekdays, state (active, finished, madePermanent); dayKey, outcome |
| `BackupState` | folder bookmark data, last backup date, last error |

- A **day** is a local calendar date stored as `yyyy-MM-dd`, as in the prototype, computed at
  log time with the profile's day-start hour. Travelling across time zones must not move past
  entries.
- Store metric. Keep full precision; round only for display.
- Seed: the 16 foods and 5 meals in `muscletrack/seed.py`, with `isLiquid`, `isTopper`, a
  sensible `maxPortion` and `gramsPerUnit` (egg 50, bread slice 35, tbsp oil 14) added. Prices
  there are an Austrian reference in EUR; do not ship them as universal. Leave prices empty and
  let the user add them.
- The store lives in the App Group container. Use `VersionedSchema` and a migration plan from
  version 1.

## Several processes, one store

Interactive widgets and Control Center run their App Intents in the **widget extension's
process**, so the app and the extension both write to the same store. (Intents adopting
`LiveActivityIntent` run in the app's process.)

- Every process opens the same App Group store through one `GainData.makeContainer()`.
- The app reads SwiftData history (`fetchHistory`) on becoming active and after a Darwin
  notification posted by the extension, and refreshes. Never assume the in-memory context is
  current.
- `LogService` writes are small, single-transaction and idempotent by entry UUID, so a retry
  or a double tap cannot double-log.
- After every write, reload widget timelines, update a running Live Activity, push a fresh
  watch snapshot (from the app) and reschedule plan notifications.
- Test it: a UI test logs from a widget-intent harness while the app is open and checks Today.

## Notifications

- Local notifications only. Categories: plan cue (Done, Not today), gap closer (Log it, Not
  today), check-in reminder, backup reminder.
- iOS keeps at most 64 pending requests. Schedule only the next 7 days, and refill on launch,
  after writes and at day change.
- Meal-cued plans are event-driven: `LogService` schedules the cue 45 minutes after the meal is
  logged, from whichever process logged it, and cancels the fallback. Verify on a device that a
  widget-process write schedules correctly; if not, the time-based fallback must cover it and
  this is recorded in `DECISIONS.md`.
- Notification actions log through `LogService` without opening the app.

## iCloud switch

A build flag `ICLOUD_SYNC`, off by default, selects `cloudKitDatabase: .none` or a private
database, and adds the entitlement only when on. Test that the schema loads in both
configurations as far as free signing allows; syncing itself stays **unverified** until a paid
account exists.

## Backup (free-account safety net)

A free-signed app is easy to lose (expired profile, accidental delete). The backup service:

- Asks once for a folder through the document picker, stores a security-scoped bookmark, and
  writes `MuscleTrack-yyyy-MM-dd.json` weekly and before any import, restore or target change.
- Keeps the last 8 files. Reports a stale bookmark and asks again; never fails silently.
- Uses the same versioned JSON as export, so a backup restores through F23.
- Needs no iCloud entitlement: the user may pick an iCloud Drive folder in Files.

## Free-account rules

- Add no entitlement for iCloud, push, Siri or Time Sensitive notifications.
- Four bundle identifiers (app, widgets, watch, watch widgets), derived from `BUNDLE_PREFIX`
  and kept stable. Free accounts are reported to limit how many App IDs can be registered per
  week and how many apps can be installed at once; never churn identifiers.
- Live Activities are updated by the app and intents, not by push.
- Everything must run fully in the simulator with no team configured.

## Integrations

### HealthKit

- Read: body mass, workouts. Write (opt in): body mass, dietary energy, protein, carbs, fat.
  Do not request active energy.
- Ignore samples written by this app when reading. Tag written samples with the entry UUID and
  delete them when the entry is deleted.
- For several body-mass samples in a day, use the earliest. A manual entry in the app wins.
- Read denial is indistinguishable from no data; never claim access was refused.
- Ask for permission when the feature is first used, and work fully without it.

### App Intents

`LogMealIntent` (with optional multiplier), `LogFoodIntent`, `QuickAddIntent`,
`LogWeightIntent`, `FuelLeftIntent`, `CompleteDayIntent`, `StartFuelWindowIntent`, with
`AppEntity` types for foods and meals and App Shortcuts phrases that include the app name.
Logging intents return a spoken confirmation and support undo in the app. Test Siri phrases on
a real device and record the result.

### Widgets and Live Activity

Interactive buttons run App Intents. Reload timelines after every write and at day change.
The "Fuel window" Live Activity is started by the user, an intent or the gap closer. The system
ends activities after about 8 hours, so it is designed as an afternoon-and-evening window, not
an all-day one; handle the end and offer a restart.

### Watch

The phone is the source of truth. The watch keeps a snapshot (meals, lifts, today's totals,
active plan) received through `updateApplicationContext`. It sends commands with UUIDs through
`transferUserInfo`, which queues while unreachable; the phone applies each UUID once. The watch
shows its own pending commands in its totals until they are confirmed. App Groups do not span
the two devices.

### Barcode and Open Food Facts

Facts below were read from the
[API documentation](https://openfoodfacts.github.io/documentation/docs/Product-Opener/api/).
Re-check before implementing.

- Scan with `DataScannerViewController`; offer manual digit entry where unsupported.
- `GET https://world.openfoodfacts.org/api/v3.6/product/{barcode}.json` (v2 is deprecated).
- Product reads are limited to 15 per minute per IP. Debounce, cache and back off.
- Send `User-Agent: MuscleTrack/<version> (<OFF_CONTACT>)`. If `OFF_CONTACT` is empty, disable
  lookup and say why. Never hard-code anyone's email.
- Data is ODbL (contents DbCL). Show attribution. Do not download product images (CC BY-SA).
- Values can be missing or wrong: show an editable confirmation before saving. Flag values
  where kcal disagrees with 4P + 4C + 9F by more than 15 %.
- Develop against recorded fixtures, not the live service.

### Import and export

- JSON export is complete and versioned; CSV covers log entries and weigh-ins.
- CLI import reads the SQLite file with the system `SQLite3` library, read-only, from a
  security-scoped URL. Tables: `foods`, `meals`, `meal_components`, `log_entries`,
  `weight_entries`, `settings`. Keep each log entry's stored macros. Map `basis` `100g`/`unit`.
  Read the schema from `muscletrack/db.py` and build a **synthetic** fixture database from it;
  never use the owner's real file in tests. Handle both schema versions: `PRAGMA user_version`
  0 has no `food_name`/`unit_name` on `log_entries` (take them from `foods`, as `_migrate`
  does), version 1 has them. Never write to the file, so the CLI keeps working.
- CLI log entries carry only a date. Import them with `loggedAt` at noon local time and no
  meal group; CLI weigh-ins become source `import`.
- Import shows a preview (counts, date range, targets) before writing, and backs up first.

## Debug tools (debug builds only)

A hidden developer menu that loads synthetic histories (each 02 fixture, plus the simulation
personas below), moves the clock, and opens any check-in state. This is how the coach is
reviewed without waiting three weeks. Never compiled into release builds.

## Testing

| Layer | Tool | Must cover |
|---|---|---|
| GainCore | Swift Testing | All of 02: parity table, fixtures S1 to S12, boundaries of every threshold, determinism |
| GainData | Swift Testing, in-memory store | Snapshots, one weigh-in per day, day-start hour, import twice, export round trip, backup rotation, idempotent writes |
| UI | XCUITest | Onboarding, log meal and undo, meal multiplier, quick add, add food, weigh in, tag a day, full check-in, make a plan permanent, accessibility audit |
| Simulation | Swift Testing | 12 to 16 weeks of synthetic users (below). No oscillating targets, never two changes within 21 days, never a change on Early data |

Simulation personas: under-eater who slowly improves; stalled at target; fast gainer;
sparse logger; noisy scale; **NEAT adapter** (expenditure rises by a third of every surplus
increase); **creatine starter** (+1.2 kg over 7 days, then normal); **cycle** (±0.5 kg on a
28-day cycle, with and without cycle mode); **sick week** (low intake and −1 kg for 6 days).

Aim for at least 90 % line coverage in GainCore.

## Performance

Cold launch to a usable Today screen under 1 s on a recent iPhone; logging feedback under
100 ms; widget intent completes under 1 s; smooth scrolling with two years of data. Aggregate
by day instead of loading all history.
