# Decisions

Judgment calls made while building, with date, choice and reason. Newest at the bottom of each
section. Conflicts between documents name both sides and the rule that settled them (06, 02,
01, 04, 03, 05).

## Environment and process

**2026-12-06. Phase 0 found the iOS simulator runtime missing.** Xcode 27.2, XcodeGen 2.49.0,
Swift 6.4.2 and the watchOS 27.2 runtime were present. The owner was told to run
`xcodebuild -downloadPlatform iOS` and asked to continue with everything that does not need
the simulator while it downloads.

**2026-12-06. Work that does not need the runtime goes first.** A probe showed that
`xcodebuild build-for-testing -destination 'generic/platform=iOS Simulator'` compiles the
whole project without the runtime, and `swift test` runs `GainCore` and `GainData` (including
SwiftData with an in-memory store, and SQLite3) on the Mac. So packages are tested on the host
and the app is compile-checked. Running the app, UI tests, the accessibility audit and
screenshots wait for the runtime.

**2026-12-06. Packages declare macOS 26 as a platform.** `GainCore` and `GainData` add
`.macOS(.v26)` only so `swift test` runs on the development Mac. `GainUI` stays iOS and
watchOS only. No app target is built for macOS.

**2026-12-06. A written module contract (`ios/CONTRACT.md`).** 05 asks for "shared protocols
and types first". Shared types (`Macros`, `DayKey`, clocks, vocabulary enums, the SwiftData
schema, the store) were written as code by the lead; service APIs are fixed as signatures in
`CONTRACT.md` so parallel agents can build against them.

**2026-12-06. `KICKOFF_PROMPT.md` is missing.** `docs/ios/README.md` links it and says it was
written, but it is not in `docs/ios/`. The owner pasted the prompt directly, so nothing is
blocked. Proposed fix: add the file, or remove the link.

## Project and signing

**2026-12-06. Local settings are opt-in per line.** `Base.xcconfig` sets defaults
(`BUNDLE_PREFIX = local.muscletrack.dev`, empty team) and then `#include? "Local.xcconfig"`.
The template keeps every line commented, because an uncommented empty `BUNDLE_PREFIX =` would
override the default with nothing and produce an invalid bundle identifier.

**2026-12-06. Bundle and group identifiers.** App `$(BUNDLE_PREFIX).MuscleTrack`, widgets
`.Widgets`, watch `.watchkitapp`, watch widgets `.watchkitapp.Widgets`; App Group
`group.$(BUNDLE_PREFIX).muscletrack`. All four are defined now so they never churn (04).
The group identifier reaches code through the `AppGroupIdentifier` Info.plist key.

**2026-12-06. Store location falls back to Application Support.** If the App Group container
is unavailable (for example a build without the entitlement), `GainStore.storeURL` uses
Application Support instead of failing, so the app still runs. With the free team the group
should resolve; this is on the owner's device checklist.

**2026-12-06. iCloud switch.** `ICLOUD_SYNC` build setting (default `NO`) adds the `ICLOUD_SYNC`
compilation condition and switches to a separate `MuscleTrack-iCloud.entitlements` only when
`YES`. The default entitlements file has App Groups only.

**2026-12-06. Simulator builds need no team.** Verified: with an empty `DEVELOPMENT_TEAM`,
automatic signing uses "Sign to Run Locally" for simulator builds and the App Groups
entitlement does not block the build.

**2026-12-06. App target defaults to main-actor isolation.** `SWIFT_DEFAULT_ACTOR_ISOLATION =
MainActor` and approachable concurrency for the app and its unit tests (UI code is
main-actor anyway). Packages keep the default (nonisolated) and mark services `@MainActor`
explicitly; `GainCore` is all `Sendable` values.

## Data

**2026-12-06. `DayKey` arithmetic is calendar-free.** Day addition, differences and weekdays
use a proleptic Gregorian day number, so they cannot drift with time zones or daylight saving.
Only "which day contains this moment" uses the profile's calendar and day-start hour, which
is clamped to 0...4 (03 Settings: "midnight to 04:00").

**2026-12-06. Schema includes later-phase models now.** `Lift`, `LiftSet`, `CheckIn`, `Plan`,
`PlanOccasion`, `BodyMeasurement` are in schema version 1 so phases 3 and 4 need no migration
before anyone has real data. JSON blobs (`inputsJSON`, `optionsJSON`, `itemsJSON`) are `Data`.

**2026-12-06. "Weeks on rhythm only ever goes up" is stored.** `Profile.rhythmWeeksHighWater`
keeps the highest count shown, so deleting old entries cannot lower it (02 §9).

## GainCore (phase 1 and 2 logic)

**2026-12-06. Rounding.** `Rounding.halfUp` rounds halves toward +infinity with a 1e-9 step
tolerance, so binary noise cannot flip a result (2750 × 1.10 = 3025.0000000000005 → 3050).
Protein, fat and their ranges round half-up to whole grams independently; `fatMin` ≥ 0.

**2026-12-06. Percent band hint.** `suggestPercentBand` is true only for advanced lifters who
are on the kg band (02 §2: mention it, never switch it).

**2026-12-06. Early estimate window.** `windowStart`/`windowEnd` are today−13...today (for the
"rate over the last N days" label); `spanDays` is last minus first weigh-in; future weigh-ins
are ignored.

**2026-12-06. Outlier query needs 3 neighbours, not 2.** 02 §3.1 says "the median of its
neighbours" without a count. Neighbours are the nearest 3 weigh-ins on each side within 14
days. With a minimum of 2, one bad reading drags the median and its good neighbours get
queried too (70, 70, 80 queried all three days). With 3, only the bad reading is queried.
Fewer queries is the safe side: nothing is ever dropped silently either way. A tie at exactly
2.5 kg is not queried.

**2026-12-06. Presumed-complete tolerance.** A 1e-9 kcal tolerance lets summed entries such
as 1919.9999999999998 count as 60 % of 3200. "Not marked partial" is part of the rule itself.

**2026-12-06. Rhythm.** A week ends on the check-in weekday. "Future" overrides everything,
and "neutral" (sick or travelling) overrides "counted". Neutral days lower the effective goal
to min(goal, 7 − neutral days) (superseded on 2026-12-08, C7 below: each neutral day lowers the
goal by one); a week that is all neutral is not "on rhythm". `weeksOnRhythm`
counts a week only after its check-in day has passed. The goal is clamped to 3...7.

**2026-12-06. Backfill limit not enforced in GainCore.** 02 §9 says "Backfilling the last 7
days counts". A day summary has no logged-at time, so every stored complete day counts. The
UI offers backfill only for the last 7 days, which gives the same result for normal use.

**2026-12-06. Age is conservative.** With only a birth year, `minimumAge = year − birthYear −
1`, so a person who turned 18 this year is treated as 17 until 1 January. Copy must say "we
can't confirm you're 18 yet", never "you are under 18". Unknown birth year → not adult.

**2026-12-06. Safety state additions.** Besides the contract's four gates, `SafetyState` has
`coachPromptsAllowed` (adult and not paused: 06 "Pause coaching silences all coach prompts")
and `weightRateVerdictsVisible` (adults only: 06).

**2026-12-06. Non-throwing math returns neutral values.** `RecipeMath` returns `.zero` for a
zero, negative or non-finite divisor; `Fuel.progress` is 0 when the target is 0 (prototype
`progress_bar`); `Units.feetInches` gives (0, 0) for non-positive heights. Input validation
happens in GainData before these are reached.

**2026-12-06. Units are exact.** 1 lb = 0.45359237 kg and 1 in = 2.54 cm, as defined.

**2026-12-06. Open questions for phase 3** (recorded so they are settled deliberately):
- In percent-band mode, the step S in 02 §4 uses `mid − r`; the band must first be converted
  to kg/week with `Band.kgPerWeek` at the current trend weight.
- 06 "trend below −0.5 kg/week over 3 weeks": use the OLS rate over the last 21 days (the
  same method as the coach), not the smoothed display line.
- 02 §2 "fat range may be widened up to 1.5 g/kg": read as the maximum of the fat range, not
  the target.

## App shell and GainUI

**2026-12-06. Store failure shows a calm error screen, never an in-memory fallback.** An
in-memory fallback would look like data loss. `AppModel` exists only when the store opened;
otherwise `StoreErrorView` offers "Try again". The unit-test host always uses an in-memory
store so tests never touch the simulator's real data.

**2026-12-06. The Coach tab is always present.** Hiding a `TabView(selection:)` tab for
under-18s risks a crash; `CoachScreen` handles minors itself (06: no coach for under 18).

**2026-12-06. No "flame" symbol anywhere.** It evokes "burn it off" (02 §10). Tabs use
sun.max, chart.line.uptrend.xyaxis, bubble.left.and.text.bubble.right and fork.knife.

**2026-12-06. Text on accent fills uses `GainColor.onAccentFuel`.** A system prominent button
tinted with the dark accent puts white text on #FF8A3D (2.35:1). Labels on accent fills must
use the token: white on light, black on dark (8.95:1). High-contrast variants: accentFuel
#8F2F09 / #FFAA70, protein #1E40AF / #A3BFFF, carbs #035A41 / #86F0C0, fat #6B21A8 /
#D6B4FF, all at least 7:1 on the system backgrounds checked.

**2026-12-06. Undo toast is the only glass in GainUI.** It floats above content (03: glass
only for floating controls). One toast at a time; the frontmost host draws it; VoiceOver is
announced once; it stays 5 s, 10 s with VoiceOver running.

**2026-12-06. Rhythm and range copy.** "3 of 5 days this week"; past the goal "6 days this
week, goal 5". Range status labels: "In range", "Almost in range", "Below range", "Above
range", in secondary colour with a symbol, never colour alone, never red.

**2026-12-06. kcal is always kcal.** Energy formatting uses `.asProvided` so locales never
convert to kJ. Numbers round half away from zero and never show "-0".

**2026-12-06. App icon is a placeholder sprout** rendered by `Scripts/make-app-icon.swift`
(light, dark, tinted). The layered Icon Composer icon in 03 is left for phase 8.

**2026-12-06. Simulator device.** 05 names iPhone 17 Pro; the installed iOS 27.2 runtime
offers iPhone 18 Pro, which is used for all simulator runs.

## GainData

**2026-12-06. Weigh-in precedence: manual and watch, then CLI import, then Health.** 02 §3.1
fixes "earliest Health sample" and "manual replaces manual"; it does not rank import against
Health. CLI weigh-ins were typed by hand, so they rank above Health. A Health record uses the
sample ID as its UUID and in `healthSampleID`, so re-reading never duplicates, and a Health
re-read never overwrites a manual, watch or imported weigh-in. An identical repeated manual
entry is a no-op (a double tap must not say "Replaces 70.2 kg").

**2026-12-06. Editing a logged quantity scales the stored snapshot.** It never re-reads the
food, so editing a food later never rewrites history (F05). The prototype recomputed from the
food; the snapshot rule in 04 wins.

**2026-12-06. Writes that change nothing do nothing.** An existing entry or batch ID, an
identical weigh-in, an unchanged status or tag: no save, no notification. Idempotency by UUID
covers double taps and retries (04).

**2026-12-06. Meal order within a batch.** Entries from one action get `loggedAt` 1 ms apart,
so sorting by time keeps the meal's component order without a schema field.

**2026-12-06. Logging a whole meal does not change a food's "recent" status.** Recents (F04)
reflect foods logged on their own.

**2026-12-06. Bit-identical day totals.** Day sums add entries in a fixed order, so totals do
not depend on fetch order. The determinism test caught last-bit differences without this.

**2026-12-06. Food names are unique among active foods only**, case-insensitively; an archived
food's name can be reused. A food used by a meal or recipe (including a recipe's own result
food) is archived instead of deleted. Meal names need not be unique.

**2026-12-06. A recipe that switches between per-100 g and per-serving gets a new food.** The
old one is archived if used, otherwise deleted, so a meal's "150 g" never silently becomes
"150 servings". Per-serving recipe foods carry no grams-per-unit (raw weight is not cooked
weight).

**2026-12-06. Targets accept what the CLI had.** `TargetRepository.apply` rejects negative or
non-finite numbers but not min > max, so imported targets stay exactly as they were (02 §2).

**2026-12-06. Seed details.** `maxPortion`: oats 100 g, milk 500 g, banana 240 g, peanut butter
32 g, rice 250 g, beef and turkey 200 g, quark 250 g, egg 3, potatoes 300 g, tuna 150 g, bread
3 slices, cheese 40 g, honey 30 g, vegetables 200 g, oil 2 tbsp. Toppers: peanut butter,
honey, cheese, oil. Liquid: milk. "dairy": milk, quark, cheese. No prices. The 16 foods are
seeded on every launch when the library is empty; the 5 starter meals only when onboarding
chooses them (or `-skip-onboarding`).

**2026-12-06. De-duplication runs on every launch.** It also merges foods that share a UUID
(keeping the most referenced and moving references to it) and duplicate day tags.

**2026-12-06. Repositories signal other processes but not the in-process sink.** The contract
gives repositories no sink. They post the cross-process signal after each save, which also
reaches this process, and `AppModel` bumps `storeRevision` on that signal. So every write,
LogService or repository, refreshes the app's derived views.

**2026-12-06. Stored English defaults are display keys, not copy.** `LogService` stores
"Quick add" as the name of an unnamed quick add, and the importer stores "Unknown food" and
an English target reason. The UI shows localised text when it sees these values; GainData has
no String Catalog.

**2026-12-06. A failed save rolls back the whole main context.** Feature code must not leave
half-finished edits in the shared context; editors use local state and save in one step.

**2026-12-06. Cross-process merge is a phase 5 task.** Before widgets exist there is no second
writer. `AppModel.storeMayHaveChanged()` asks views to recompute on activation and on the
signal; the SwiftData history merge and its multi-process UI test come with the widget
extension (05 phase 5 exit criteria).

**2026-12-06. CLI import.** The file is copied with `NSFileCoordinator` to a private temporary
folder and opened `mode=ro` (not `immutable`, which can ignore rows still in the `-wal`); the
user's file is never opened for writing. Schema versions 0 and 1 are read; anything newer is
refused. Foods match by name (case-insensitive, active before archived) or by `cli-food:` key,
and are reused, never changed. Meals match by name. Weigh-ins only fill empty days. Imported
targets take effect from the first imported day, and set `coachingStartDayKey` then if it was
empty. Dates are parsed as leniently as the CLI's `strptime`; unreadable rows are skipped and
counted. The app backs up before applying an import (04); the importer itself does not.

**2026-12-06. Synthetic CLI fixtures are generated from the prototype's source text.**
`ios/Fixtures/make_cli_fixtures.py` reads `SCHEMA`, `SEED_FOODS` and `SEED_MEALS` from
`muscletrack/` with `ast` (never executing or modifying them) and writes `cli-v0.db` and
`cli-v1.db` deterministically. The prototype's own `_migrate` turns the v0 fixture into the v1
rows, checked on scratch copies.

**2026-12-06. Export format.** Version 1 JSON: keys are model property names (with the `Raw`
suffix), to-one relationships as `<name>ID`, arrays in a fixed order, UTC dates with
milliseconds, `BackupState` (folder bookmarks) excluded. A completeness test fails if a model
gains a property the export does not carry. CSV: CRLF, "." decimals, 3 decimals.

**2026-12-06. Backup.** Due after 7 local calendar days, or if the last backup is dated in the
future. "No folder chosen" is a state, not an error. A stale bookmark that cannot be
refreshed writes nothing and asks for the folder again. Rotation keeps the newest 8 files
named exactly `MuscleTrack-yyyy-MM-dd.json` and never touches anything else. File access is
coordinated for iCloud Drive. Error text holds only error domain and code, never paths.
Bookmarks use `.minimalBookmark` on iOS (Apple's document-picker pattern): to be checked on a
device (owner checklist).

## Phase 2 screens

**2026-12-07. Secondary text colour.** The system secondary label measures about 3.4 : 1 on
white and 3.3 : 1 on the grouped background, under the 4.5 : 1 that 03 asks for. Text uses
`GainColor.secondaryText` (#636366 / #AEAEB2; Increase Contrast #545458 / #C7C7CC; 4.77 : 1
or better on every system background). Shapes keep the system grey (3 : 1 is enough for
graphics). Settings and Onboarding headers, footers and values use `Color.primary`.

**2026-12-07. Transaction closure.** The UI-testing `.transaction` closure is `@Sendable` and
captures a plain `Bool`. SwiftUI calls it off the main thread, and a main-actor closure
trapped there (crash reports 2026-12-06 22:24 and 2026-12-07 08:08).

**2026-12-07. UI tests pin the locale** (`-AppleLanguages (en) -AppleLocale en_US`): the shared
simulator's region changed during the session and turned "2,600" into "2.600".

**2026-12-07. Today.** Title is Today / Yesterday / weekday; the long date heads the fuel card
(`navigationSubtitle` failed contrast). Backfill uses toolbar chevrons over today−7 to today;
a stale viewed day falls back to today. Days before the first target show totals only. Under
18: rhythm only, no targets anywhere. Numbers-light meal count: one meal is the average saved
meal, at least target ÷ 6 (else target ÷ 4); under 0.5 reads as a snack, under 1.5 as one
meal, otherwise a spelled-out count. Numbers-light hides kcal on Today and Progress but the
quick-add, estimate and food-editor forms keep kcal fields. "Welcome back" after more than 3
days without a log and nothing today. Weeks on rhythm are recomputed over the full history on
each change; the high-water mark is stored on the profile. Copy a day offers the last 28 days
with entries. Entry groups follow first log time. Edits get an Undo toast. Unit quantities are
not pluralised ("2 egg"). Long-press options are also VoiceOver actions. Completion rows
toggle. A logged meal chip shows a checkmark, an accent border and the value "Logged". The
tag sheet saves each tag at once.

**2026-12-07. Log sheet.** Stays open after a log, returns to its list and closes the search.
At accessibility sizes number fields put the label above the field. Unit labels beside fields
are hidden from VoiceOver because the field label names the unit.

**2026-12-07. Food, recipes, weigh-ins.** Empty macros count as 0; kcal is required. The
Atwater note shows only when all four values are filled and differ from 4P + 4C + 9F by more
than 15 %. Foods made by a batch recipe are read-only in the food editor. Removing a food asks
to confirm (no Undo): `FoodRepository.remove` hard-deletes foods nothing uses. A past-day
weigh-in is timed at local noon. The outlier question is asked on each save until the person
taps Save; a weigh-in is never dropped.

**2026-12-07. Progress.** Weekly averages use weeks aligned to the check-in day, over logged
days only. The weight chart shows 8 weeks and feeds 56 earlier days into the trend.
Target-change markers leave out the first target. Counts read "Weigh-ins in the last 8 weeks:
40." because iOS does not inflect "weigh-in".

**2026-12-07. Import and export.** The CLI import asks before going on when no backup was
made, onboarding included; `onFinished` runs only after something was written. The export
temporary folder is cleared when the screen opens.

**2026-12-07. Onboarding.** Continue is never disabled: with an answer missing it stays on the
step and says what is needed (also announced to VoiceOver); disabled labels failed contrast
and gave no reason. Actions sit below the content with solid bordered buttons, not glass.
Under 18 skips only the targets step. The low-BMI doctor prompt is for adults. BMR uses the
conservative age. The onboarding weight becomes today's weigh-in if there is none. Calorie
floor: BMR rounded up to 50 kcal, or 1,200 if BMR is unknown; existing lower targets are kept.
An unanswered screening question is stored as skipped; changing a "yes" later leaves
numbers-light on. Existing targets count as imported and keep their coaching start day.

**2026-12-07. Settings and debug menu.** "Back up now" appears once a folder is chosen. Save is
a plain bar button with primary text (white on translucent orange failed contrast). A manual
target change goes ahead even if the backup before it has no folder or fails. Ranges move with
their target. Target-change reasons are stored as English keys and shown localised. Erasing
deletes record by record (a batch delete never reached `@Query`), then sweeps the rest. The
debug menu's erase seeds the food library again; loading a persona and erasing both confirm
first. Debug launch arguments `-tab` and `-sheet` open a tab or shell sheet for screenshots.

**2026-12-07. Accessibility audit rule** (owner to confirm at Pause 1). All UI tests audit
through `Tests/UITests/AccessibilityAudit.swift`. Every category except Dynamic Type runs, and
any issue on an element of ours fails. Dynamic Type is checked with screenshots at the largest
accessibility size instead: the audit flagged about 70 texts as "partially unsupported", all
lower down lazy lists and forms, and the screenshots show those same texts scaling and wrapping
(the top rows, built the same way, are never flagged). Issues on system chrome (navigation
bars, toolbars, tab bars, alerts, keyboard) and issues the audit cannot attach to an element
are printed as notes, not failed, because app code cannot change them; the phase report lists
them. A real cap still shows up: the earlier `dynamicTypeSize` cap on the Log accessory was
caught by the audit's Dynamic Type check before this rule.

**2026-12-07. Onboarding ends in the Log sheet.** 03 step 8 says "Log your first meal.": the
last button reads that, and the tabs open the Log sheet once after onboarding (a flag on
`AppModel`, cleared by the tab view). A CLI import posts the cross-process store signal after
it saves. Not done in Phase 2 (no screen needs them yet): a meal rename and reorder API
(meals are renamed by editing the name and saving through `setComponents`) and deleting a
batch recipe.

## Phase 2 review fixes

Findings from the five review lenses, each confirmed by a second agent (IDs: S safety and
privacy, D data safety, C correctness, K concurrency).

**2026-12-08. Day keys are always Gregorian (C1/D3/K1).** `DayKey` turns moments into days and
back with a Gregorian calendar in the person's time zone (`DayKey.gregorian(_:)`), whatever
calendar they use. The person's calendar is still used for display. Before, Hebrew, Persian,
Islamic, Indian or Chinese calendars trapped on some days and stored wrong years (Japanese,
Buddhist) on all others.

**2026-12-08. CLI re-import (C3/D5, C2, C9/D6, D1/K2, D7/K4).**
- A log entry's key is the CLI row id plus its day. The kcal is no longer part of it, so an
  entry edited in the CLI after an import is not imported a second time; the edit is not
  applied either, because imported entries are never overwritten. Keys in the earlier
  `:<kcal>` format are still recognised.
- A new `ImportRecord` model is a ledger of every log entry and weigh-in an import created.
  A record deleted in the app stays deleted on the next import. The ledger is device state
  like `BackupState` and is not exported.
- A food from the file is the same as an app food only with the same name and the same basis.
  Otherwise a separate food is created, so per-100 g quantities are never applied to a
  per-unit food.
- Rows with a non-finite or out-of-range number (weights outside 20 to 400 kg, negative
  macros, quantities that are zero or less) or an empty food name are skipped and counted in
  `skippedRows`. Targets that are not finite, not positive, or have a minimum above the
  maximum are not imported. The CLI may put a target outside its own range, so that is kept.
- Imported before onboarding has made a profile, the import creates the profile (not yet
  onboarded) with the coaching start at the first imported day; onboarding keeps it.
- A failed import pass is rolled back, so nothing half-imported is saved by a later write.
- JSON export and backups write non-finite numbers as "Infinity", "-Infinity" or "NaN"
  instead of failing.

**2026-12-08. Store location (D2).** The app remembers where its store lives. If the App
Group held it before and is unavailable now (a differently signed build), opening fails with
`GainStore.LocationError.appGroupUnavailable` and the calm error screen, instead of opening an
empty store. A store left in Application Support by an earlier fallback moves into the group
when the group becomes available, never over an existing group store.

**2026-12-08. Backups (K5, D4).** When older files cannot be removed after a backup is written,
the outcome is "written" and the rotation problem becomes the status note, so the import never
says that no backup was made. Files dated after the new one (from a wrong clock) are left
alone and no longer take one of the eight places. Kept as is: one file per day, as 04 names
them; a second backup the same day replaces the first.

**2026-12-08. Weekly rhythm with neutral days (C7)** (owner to confirm). 02 §9 says sick and
travelling days "neither count nor count against". Each neutral day now lowers the week's goal
by one: goal 5 with one sick day needs 4 counted days. Before, up to two neutral days lowered
nothing. A week that is neutral throughout is not reached, and the cumulative count stays as
it was.

**2026-12-08. Smaller fixes.** `-ui-testing` and `-skip-onboarding` are read only in debug
builds (S9). `-persona` loads only into the in-memory test store (D9). A seeding or
de-duplication failure at launch is rolled back and logged instead of blocking the app (D10).
CSV text fields starting with `=`, `+`, `-`, `@`, a tab or a carriage return get a leading
apostrophe (D8).

**2026-12-08. Review findings not fixed in phase 2.**
- S8: 06's unplanned-loss and fast-gain prompts need the trend over weeks; the trend prompts
  are added with the coach in phase 3 and are part of its exit criteria. Progress already
  shows the rate.
- S11 (rejected by the second reviewer): kcal fields stay in the quick-add, estimate and food
  editor forms in numbers-light mode, as decided on 2026-12-07 (Today).
- K3 (a): the weekly backup still runs on the main actor, one second after activation instead
  of inside it. Moving the export and the coordinated write off the main actor needs the
  export and backup services to use their own context; that is phase 8 (performance).
- D4: a second backup on the same day replaces that day's file (04 names one file per day).

**2026-12-08. Feature-screen review fixes, workstream A (C4, C8, C11, C6, K3, K5, S2, S12).**
- A meal tapped again within 1 s with the same multiplier, overrides and day reuses the first
  tap's batch UUID, so `LogService` logs it once (C4). The window is timed with system uptime,
  not the app clock, which UI tests fix. Food and quick-add screens keep one entry UUID each.
- The Log sheet lists favourites between saved meals and recent foods, when there are any and
  not while searching (C8). Copy a day gains "Earlier day…", a calendar limited to today and
  earlier (C11).
- The basis picker of a food that a meal or recipe uses is disabled, with a footer saying why
  (C6).
- "Importing…" renders before the backup and the import run (K3 b). Export files are built
  only when the share sheet asks for them, so the export time is the time of sharing (K3 c). A
  backup written with a rotation note still lets the import go ahead (K5).
- The CLI import shows imported targets only to a person known to be an adult; with no
  profile or an unknown age the rows are hidden (S2). The targets are still stored, as the
  file had them, and stay hidden by the same rule everywhere else (06).
- Unit symbols come from Foundation's measurement formatting and categories are localised
  (S12).

**2026-12-08. Onboarding always ends in the Log sheet.** The flow stamps
`onboardingCompletedAt` itself before telling the shell it finished, so the shell's flag is
now set on every finish, not only when the shell stamps the profile. Three onboarding UI tests
had caught that the sheet no longer opened.

**2026-12-08. Feature-screen review fixes, workstream B (K2, C5, C10, S3, S4, S5, S6, S10,
S13, D11).**
- Number text is empty for values that are not finite or at least 1e15, instead of trapping
  (K2).
- Onboarding pre-fills the weight only from a weigh-in at most 3 days old (today is day 0);
  an older one is a hint ("Last weigh-in: 72.4 kg on 3 Oct."). A pre-fill that was not typed
  or changed is used for the targets proposal but never recorded as today's weigh-in, unless it
  came from today (C5). The 3 days are a UI constant, `OnboardingModel.prefillMaxAgeDays`.
- The fat maximum may be widened up to max(fat, floor(1.5 g × kg)), in whole grams (C10).
- The calorie minimum's floor is the BMR floor, or the stored minimum if that is lower (S3).
- Calories and the calorie maximum stop at the formula maintenance estimate + 800, rounded
  down to 50, when the profile allows the estimate. Stored higher values are kept but cannot
  be raised (S4). The band maximum stays strictly below the fast-gain threshold (0.95 kg a
  week; in percent mode converted with the latest weight, 1.0 % without one).
- The low-BMI doctor prompt also runs, for adults and once per profile, when targets are first
  set in Settings (an alert on Save, as onboarding asks before first use) and after a height
  edit (an inline note, so typing is not interrupted) (S5).
- "Your answers stay on this iPhone, and in exports or backups you make." (S6). Progress shows
  target-change reasons localised (S10).
- Erasing removes shared export files and says "Some data was removed. Try again to remove the
  rest." when a later step fails after the first save; a failed re-seed is not an error (S13,
  D11). Known gap: after a partial erase the profile is gone, so the shell may show onboarding
  before that alert appears; the path is unit-tested only.

**2026-12-10. Open math screen, preset library and food questionnaire.**
- *Method screen* (`App/Features/Method/`, spec in `docs/ios/08-method.md`): every method is
  stated in the app with equation, a live-computed worked example, limits and sources. Figures
  come from `CoachConfig`; a test compares the examples with `GainCore`. Coach rules that do not
  act yet (verdict step size, expenditure blend, Epley) are shown under "Not active yet" rather
  than described as if they were running. Calorie examples hide behind a reveal in numbers-light
  mode.
- *No scraping.* The preset library was authored, not taken from cooking websites: recipes and
  photos are copyrighted and scraped nutrition cannot be checked. Values are typical rounded
  figures, compared with FoodData Central the same day (next entry).
- *Diet traits are derived from foods.* A meal's diet follows its ingredients, so a filter
  cannot miss a tagged food. Oats count as gluten and honey as non-vegan, to stay on the safe
  side. Restrictions are hard rules; favourites only rank.
- *Questionnaire steps* "diet" and "tastes" sit after targets and before meals. Both are
  optional. Tastes is skipped when meals already exist (CLI import). With any answer given, the
  default meals option is "picked for you"; the starter meals are hidden when the diet conflicts
  with them. A choice the person made is never overridden.
- Restrictions are stored in `profile.exclusions` (as trait names) and the seed foods get their
  diet categories, so Settings "Never suggest" and the future coach respect them.
- *Preset library on the Food tab* (Food > Preset library): meals by part of the day, plus
  batch recipes, added one tap at a time through `PresetInstaller`. `profile.exclusions` is read
  as trait names; other categories do not filter presets. A preset counts as already added when
  something by its name exists, which is the installer's own rule, so a removed meal can be
  added again.

**2026-12-10. Sources and food values checked.** Method and per-item depth in
`docs/ios/08-method.md`.
- *USDA wins over remembered values* for non-seed preset foods; the 16 seed foods stay as
  `Seeder.swift` has them, to keep parity with the CLI. The owner then chose to correct ground
  turkey in both seeds (176/22/0/9 to 203/27.4/0/10.4); existing databases are not rewritten.
  Four seed foods still differ and are listed in 08.
- *Carbs include fibre* (USDA convention) in the preset library.
- *Screen wording* about the preset values no longer says they were not copied from any one
  entry, since corrected rows follow their USDA entry.

**2026-12-11. Contrast audit failures.** Measured from the audit's own screenshots.
- One real violation: the captions under three switches in the food editor used the system
  secondary colour (4.0 : 1 on white). They now use `GainColor.secondaryText`.
- The audit also failed black text on white (21 : 1) and text under the "Log food" bottom
  accessory. `AccessibilityAudit` now measures a flagged text's pixels and notes it instead at
  4.5 : 1 or better, and treats the accessory as system chrome while it is on top. Why the
  audit misreports is unknown. This loosens the rule, so the notes stay printed in the log.

**2026-12-11. Flaky UI tests.** The failures came from driving the app on a slow simulator (8 GB
Mac, swapping). No fault in the app's own code was found.
- *Switches and swipes:* a touch log showed the app's main thread stalling for 0.47 s, so the
  start and end of a 0.3 s press reached the switch 15 ms apart and UIKit ignored it. A swipe
  bunched up the same way counted as a tap and opened the entry editor. `TodayUI.turnOn` now
  presses for 0.8 s, and `swipeToDelete` drags slowly and closes the editor if it opens. Both
  try at most three times; the switch still needed a second press in 2 of 8 repeat runs.
- *Cause of the stall:* iOS loading its own code on first use, slowed by disk reads while the Mac
  is short on memory. A temporary watchdog caught a dropped press during a 2.1 s stall with 78 ms
  of CPU: the sampled stacks (its first 0.7 s or so) were in system library loading and the first
  switch animation, and none in our views or data code. Over 113 stalls in another run, those with
  200 or more page-ins idled 623 ms on average, those under 20 only 28 ms. Nothing to fix in the
  app. Not checked on a real iPhone.
- *Undo toast:* it closes after 5 s, and the simulator needed 10 s to look for it. The debug
  launch argument `-toast-seconds` keeps it up for 20 s in the tests that use it. The app's 5 s
  is unchanged.
- *Typing:* `TodayUI.focus` waits for keyboard focus before a test types.
- *Audit:* "Audit failed to complete in time" is retried, at most three attempts. No other audit
  error is retried, and an issue still fails at once.
- Every retry is printed in the log, so one that shows up on every run can be investigated.

**2026-12-16. Today meal buttons count servings.** A second press on a meal logged it again,
and the Undo toast only removes the newest batch, so two servings could not be cleared.
Today's meal buttons now ask what to log on the first press (yesterday's latest serving of
that meal, or the saved meal when yesterday has none) and then show a minus / count / plus
stepper. Minus removes one serving, including the last. Plus repeats the latest serving and
is not treated as a double tap. The Log sheet, widgets, watch and Siri stay one tap. Long-press
portions stay on the unlogged plus button.
