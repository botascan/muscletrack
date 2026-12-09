# MuscleTrack: Pause 1 report (phases 0 to 2)

Date: 2026-12-08. Branch `ios/phase-1`. **Nothing is committed yet**, as you asked: all of
`ios/` is untracked, `.gitignore` is modified, and nothing has been pushed. Phase 2 (Logging)
meets its exit criteria in the simulator. The owner device steps at the end are what remain
before "continue".

## 1. What was built

Phase 0 checked the environment: Xcode 27.2, the iOS and watchOS 27.2 runtimes, and XcodeGen
2.49. Phase 1 built the foundation:
- the project from `ios/project.yml`;
- `GainCore` (pure math, parity with the prototype);
- `GainData` (SwiftData schema v1, `LogService`, repositories, seed, import, export, backup);
- `GainUI` (tokens, components);
- the four-tab shell.

Phase 2 built the logging features below. Each feature row gives the 01 acceptance criteria and
the main evidence. UI tests are in `ios/Tests/UITests`, app unit tests in `ios/Tests/AppTests`,
and package tests under each package.

| ID | 01 acceptance | Evidence |
|---|---|---|
| F01 Onboarding | Under 2 minutes; computes targets (02 §2) with one-line explanations, all editable; starter meals, own meals or CLI import; no early permission prompts; 06 screening and age gate | `OnboardingUITests` (adult path, under-18 path saves no targets, screening "yes" turns numbers-light on); `OnboardingModelTests`; welcome screen in all three appearances |
| F02 Today | Fuel to go, protein, carbs, fat, meal buttons, entries, rhythm | `TodayUITests` (14 tests), `TodaySnapshotTests`, `TodayLogicTests`; today-* screenshots. The "active plan" part comes with the coach (phase 3) |
| F03 One-tap meals | One tap with Undo; long-press ½×, 1.5×, 2×, "edit this time" | `testLogAMealAndUndo`, `testMealMultiplierFromTheLongPressMenu`, `testEditThisTimeChangesOneLogOnly`, `testDoubleTapOnAMealLogsItOnce` |
| F04 Food logging | Search, recents, favourites; grams or units; repeat food in ≤ 3 taps | `testLogAFoodFromSearchThenRepeatItInThreeTaps`, `testFavouriteFoodsAreListed` |
| F05 Edit, delete, copy, backfill | Snapshots survive food edits; copy any past day or meal group | `testEditAnEntrysQuantity`, `testDeleteAnEntryAndUndo`, `testCopyADay`, `testCopyAnEarlierDay`, `testBackfillYesterday`; `LogServiceTests` (snapshot) |
| F06 Foods and meals editor | Create, edit, delete; deleting never rewrites history | `FoodUITests` (add, edit meal, basis locked when in use), `FoodRepositoryTests`, `MealRepositoryTests`, `deletedFoodEntryKeepsItsSnapshot` |
| F07 Batch-cook recipe | Ingredients and cooked weight or servings give a per-100 g or per-serving food | `testCreateABatchRecipe`, `RecipeDraftTests`, GainCore `RecipeMath` tests |
| F08 Weigh-ins | One per day; a second replaces the first and says so; guidance; trend over raw points | `testWeighInThenWeighInAgainShowsReplaces`, `testAWeightFarFromTheRecentOnesIsQueriedNotDropped`, `LogServiceWeighInTests`, GainCore trend tests |
| F11 Progress (basic) | Weight trend, weekly averages, daily history, target-change history with reasons | `ProgressUITests` (chart and rate, empty state, AX screenshots), `ProgressReportTests`, `testManualTargetChangeAppearsInHistory` |
| F12 Export | JSON and CSV through the share sheet | `testExportOffersJSONAndCSV`, `testShareSheetNamesTheFile`, `roundTripThroughRestoreIsLossless`, `ExportCSVTests` |
| F22 CLI import | `data.db` from Files; running it twice creates no duplicates | `importingTwiceShowsNothingNew` (app, real operations), `versionZeroThenVersionOneDoesNotDuplicateEntries` and 19 more in `CLIImportApplyTests`, using the synthetic `cli-v0.db` and `cli-v1.db` fixtures |
| F24 Quick add | Calories and optional macros, marked as an estimate, two taps from the Log sheet | `testQuickAddInTwoTaps` |
| F25 Automatic backup | Weekly JSON to a chosen folder, keeps 8, status in Settings, no iCloud entitlement | `BackupServiceTests` (`rotationKeepsTheNewestEightAndLeavesOtherFilesAlone`, `futureDatedFilesDoNotPushOutRealBackups`, stale bookmarks) |
| F26 Day tags | Sick, travelling, unusual training, routine change; set from Today | `testTagADay`; check-in entry comes in phase 3 |
| Debug menu | Synthetic personas, clock control, erase; debug builds only | `testDeveloperMenuLoadsAPersona`, `DebugMenuTests`, `LaunchOptionsTests` |

Phase exit criteria (05):
- **Phase 1:** clean build with no warnings of ours; parity table passes (`ParityTests`); `swift format` clean; four-tab app runs (`testFourTabsExist`). All met.
- **Phase 2:** UI tests for onboarding, logging, undo, multiplier, quick add, editing, weigh-in and tags; synthetic CLI database imported twice with no duplicates; export round trip; backup rotation; accessibility audit passes. All met. The audit passes under the rule in section 6, which is yours to confirm.

## 2. Test results

| Suite | Result | Command |
|---|---|---|
| GainCore | 171 of 171 passed | `swift test --package-path ios/Packages/GainCore` |
| GainData | 185 of 185 passed, three runs in a row | `swift test --package-path ios/Packages/GainData` |
| App unit tests | 210 tests in 18 suites passed | `ios/Scripts/sim-test.sh <derived-data>` (whole scheme) |
| UI tests | 44 of 44 passed, 0 failures, 27 min | same run |
| After the last code change | 210 unit tests, plus Progress and Onboarding UI 6 of 6 | `sim-test.sh <dd> -only-testing:MuscleTrackTests -only-testing:MuscleTrackUITests/ProgressUITests -only-testing:MuscleTrackUITests/OnboardingUITests` |
| Build | "Warnings from our code: 0. Errors: 0." | `ios/Scripts/build-check.sh <dd>` |
| Lint | clean | `swift format lint --recursive --strict` over App, Packages (Sources, Tests, manifests), Tests, Scripts |

Simulator: iPhone 18 Pro, iOS 27.2. 05 names the iPhone 17 Pro, but that is not installed.

Timing-sensitive tests:
- `WeightUITests.testWeighInThenWeighInAgainShowsReplaces` failed once in an earlier full run and passed in every run since.
- `TodayUITests.testTagADay` failed once in a combined run (the switch tap did not register) and passed alone and in the full run.
- `CrossProcessSignalTests` failed twice under machine load. That suite is now serialised and re-posts while it waits; it then passed three runs in a row.

No test is skipped or disabled.

## 3. GainCore coverage

| Measure | Result |
|---|---|
| Lines | 99.05 % (726 of 733) |
| Regions | 97.91 % |
| Functions | 97.88 % |

Command: `swift test --enable-code-coverage`, then `xcrun llvm-cov report <GainCoreTests binary> -instr-profile <default.profdata> -ignore-filename-regex='Tests|\.build'`. GainCore has not changed since that measurement.

## 4. Screenshots

All are in `ios/Reports/pause-1/screenshots/`, taken by `ios/Scripts/screenshots.sh` with the
synthetic "steady gainer" persona on 6 December 2026.

| Screen | Light | Dark | Largest accessibility size |
|---|---|---|---|
| Onboarding | [light](screenshots/onboarding-light.png) | [dark](screenshots/onboarding-dark.png) | [AX5](screenshots/onboarding-ax5.png) |
| Today | [light](screenshots/today-light.png) | [dark](screenshots/today-dark.png) | [AX5](screenshots/today-ax5.png) |
| Progress | [light](screenshots/progress-light.png) | [dark](screenshots/progress-dark.png) | [AX5](screenshots/progress-ax5.png) |
| Coach (placeholder) | [light](screenshots/coach-light.png) | [dark](screenshots/coach-dark.png) | [AX5](screenshots/coach-ax5.png) |
| Food | [light](screenshots/food-light.png) | [dark](screenshots/food-dark.png) | [AX5](screenshots/food-ax5.png) |
| Log sheet | [light](screenshots/log-light.png) | [dark](screenshots/log-dark.png) | [AX5](screenshots/log-ax5.png) |
| Settings | [light](screenshots/settings-light.png) | [dark](screenshots/settings-dark.png) | [AX5](screenshots/settings-ax5.png) |

The simulator's region uses a decimal comma, so the screenshots show "3.200" and "68,0 kg". UI
tests pin en_US.

## 5. Review findings and their resolutions

Five lenses reviewed the work: correctness against 02, data safety, concurrency, safety and
privacy, and design and accessibility. A finding counts only after a second agent confirmed it.
IDs: C correctness, D data, K concurrency, S safety and privacy, A design and accessibility.

| ID | Severity | Finding | Resolution |
|---|---|---|---|
| C1 / D3 / K1 | high | Day keys used the person's calendar: Hebrew, Persian, Islamic, Indian and Chinese calendars trapped on some days, and Japanese and Buddhist stored wrong years | Day keys are always Gregorian in the person's time zone; tested under 7 calendars and every day of 2026 |
| C3 / D5 | high | CLI re-import key included kcal, so an entry edited in the CLI was imported again | Key is row id plus day; old keys still recognised |
| C6 / C9 / D6 | high | Importer reused a same-name food with another basis; changing a used food's basis rewrote meaning | Basis-aware matching; `basisInUse` error; picker disabled in the editor |
| D1 / K2 | high | Non-finite imported values trapped or poisoned export | Invalid rows skipped and counted; export writes "Infinity"/"NaN"; number text never traps |
| D7 / K4 | high | A failing import pass left half-imported objects in the context | Rolled back |
| S1 | high | Scripts hard-coded a session lock path and simulator UDID; build output not ignored | `Scripts/sim-env.sh`: lock in `$TMPDIR`, simulator found by lookup or `MUSCLETRACK_SIM_ID`; `.gitignore` covers xcodeproj, build folders, Local.xcconfig, backups, certificates |
| D2 | high | App Group or Application Support fallback could open an empty store later | Location remembered; error screen instead of an empty store; migration into the group |
| C2 | high | Import before onboarding lost the coaching start day | Import creates the profile with the imported start |
| D4 | medium | Rotation could delete files the app did not write or future-dated ones | Only `MuscleTrack-yyyy-MM-dd.json` up to today rotate. Same-day replacement kept (04 names one file per day) |
| C4 | medium | Double tap logged a meal twice | 1 s batch reuse; one entry UUID per food screen; UI-tested |
| C5 | medium | Onboarding saved an old weigh-in as today's | Pre-fill only within 3 days; older value shown as a hint |
| C7 | medium | Neutral days still counted against the weekly goal | Each neutral day lowers the goal by one (**you to confirm**) |
| K3 | medium | Heavy main-actor work: backup on activation, "Importing…" never shown, export rebuilt on every change, double refresh | Backup deferred 1 s; importing row renders first; exports built on share; own signal echo ignored. Moving backup off the main actor is phase 8 |
| S3 | medium | Calorie minimum could go to 0 | Floored at the BMR floor or a lower stored minimum |
| S4 | medium | No upper bound on manual targets | Calories capped at maintenance + 800; band strictly below fast gain |
| S5 | medium | Low-BMI doctor prompt only in onboarding | Also in Settings starting targets and after a height edit |
| S6 | medium | "Your answers stay on this iPhone" was false | Now says they are also in exports or backups you make (three places) |
| S7 | medium | String Catalog stale | Synced: 605 app strings, 15 GainUI strings |
| C8 | medium | No favourites in the Log sheet | Favourites section; UI-tested |
| S2 | low | CLI import showed targets to minors or unknown age | Shown only to known adults |
| S9 / D9 / D10 | low | Test launch arguments in Release; `-persona` could erase the real store; seed failure blocked the app | Debug only; in-memory only; rolled back and logged |
| S10 / S12 | low | Raw English reasons; verbatim units and categories | Localised |
| S13 / D11 | low | Erase left export files; partial erase said nothing was removed | Files removed; partial message. Known gap in section 7 |
| C10 / C11 / K5 / D8 | low | Fat max to 600 g; copy only 28 days; rotation failure reported as no backup; CSV formula injection | 1.5 g/kg cap; "Earlier day…" calendar; outcome "written" with a note; leading apostrophe |
| S8 | low | 06 unplanned-loss and fast-gain prompts never trigger | Deferred to phase 3: they need the coach's trend and are in its exit criteria |
| S11 | low | kcal fields visible in numbers-light forms | Rejected by the second reviewer: decided on 2026-12-07 |

**Design and accessibility lens: not finished.** The reviewer was stopped when the usage limit
was reached, so this lens has no confirmed findings yet. Covered so far:
- the automated audit in every UI test;
- the AX5, light and dark screenshots, checked by eye;
- the a11y fixes earlier in phase 2.

The reviewer, its confirmer, and fixes for anything confirmed are still to run before phase 2
is fully closed.

Also found and fixed while verifying:
- Onboarding no longer opened the Log sheet, because the flow stamps the profile before the shell sees it. The shell now always opens it.
- AX5 chart date labels truncated to "1…". At accessibility sizes the chart now shows two numeric dates.

## 6. Accessibility audit: your call

Every UI test runs `performAccessibilityAudit` on each screen it visits. An issue on our own
element fails the test, and none is left. Two kinds are printed as notes instead of failing:
- issues on system chrome;
- issues the audit cannot attach to any element.

DECISIONS "Accessibility audit rule" gives the reasoning. The final full run printed 107 notes:

| Kind of note | Count |
|---|---|
| Contrast on navigation-bar buttons (Cancel, Save, Log) and on content scrolled under the tab bar | 19 |
| No element attached (contrast, clipped text, "potentially inaccessible text", small hit area) | 88 |

The screenshots at AX5 show text scaling and wrapping on every main screen. Please confirm that
rule, or ask for the notes to fail the tests.

## 7. What could not be verified in the simulator

- Install with your free team, the App Group container on a real device, and data surviving reinstall.
- Backups into an iCloud Drive folder, and whether security-scoped bookmarks stay valid after a reboot and after the 7-day profile expiry.
- Importing your real `~/.muscletrack/data.db`. Only the synthetic fixtures were imported here.
- The share sheet's AirDrop and Save to Files with exports built on demand. Only the sheet opening was tested.
- VoiceOver by ear. The audit and labels are checked, but no one listened.
- The "Some data was removed" message after a partial erase. It is unit-tested only, and the shell may switch to onboarding before the alert shows.

## 8. Judgment calls to look at (full list in `ios/DECISIONS.md`)

1. **Weekly rhythm with sick or travel days (C7):** each neutral day lowers that week's goal by one. A fully neutral week is not reached.
2. **Accessibility audit rule** (section 6).
3. **Weigh-in precedence:** manual and watch, then CLI import, then Health.
4. **CLI import:**
   - Imported entries are never overwritten. An entry edited in the CLI after an import keeps its first version.
   - Deleted entries stay deleted, through a ledger that is device state and is not exported.
   - Targets are stored but shown only to known adults.
5. **Calorie ceiling** at formula maintenance + 800. Stored higher values are kept but cannot be raised.
6. **Onboarding weight pre-fill** only from a weigh-in at most 3 days old.
7. **Kept from 04:** one backup file per day, so a second backup the same day replaces it.
8. **Store location:** if the App Group held the store and is missing later, the app shows an error instead of an empty store.
9. **Numbers-light:** forms (quick add, food editor) keep their kcal fields.

## 9. Problems in the documents, with proposed fixes

| Where | Problem | Proposed fix |
|---|---|---|
| docs/ios/README.md | Says `KICKOFF_PROMPT.md` "is now written", but it is not in `docs/ios/` | Add the file or remove the line |
| 05 Standard commands | Names iPhone 17 Pro. `swift format lint --recursive --strict ios/` also walks generated `.build` folders | "an installed iPhone simulator". Lint the source folders, as `ios/Scripts` does |
| 02 §9 | "Neither count nor count against" does not say how a neutral day changes the goal | State the C7 rule (goal minus one per neutral day) or another one |
| 02 §9 | "Backfilling the last 7 days counts", but a day has no logged-at time | Say the UI offers backfill for 7 days and every complete day counts |
| 02 §3.1 | "Median of its neighbours" has no count; import is not ranked against Health | 3 neighbours each side within 14 days; manual > import > Health |
| 02 §2 | "Fat range may be widened up to 1.5 g/kg": the target or the maximum? | "The fat maximum may be widened to 1.5 g/kg" |
| 03 | Asks 4.5:1 for text, which the system secondary label does not reach (3.3 to 3.4:1) | Name `GainColor.secondaryText` as the token for secondary text |
| 06 | "Trend below −0.5 kg/week over 3 weeks" does not name the method | The OLS rate over the last 21 days, as the coach uses |
| 01 F02 / F26 | "Active plan" and "settable from the check-in" depend on phase 3 | Mark them as phase 3 parts in 01 or 05 |

## 10. Git state

- `ios/phase-1` was rebased onto the reworded history, as you chose. It now ends at b6a8789 "project outline for an ios app".
- `main` and `origin/main` are still at 9909d12, the old history. `backup/pre-rewrite` also points there.
- Replacing `origin/main` needs a force push, which is yours to do or approve.
- Nothing is committed on `ios/phase-1`. When you say so, I will commit the phase in one commit: everything under `ios/` plus `.gitignore`. Nothing will be pushed.
- `ios/Reports/` holds this report and the synthetic screenshots. Say if you want them left out of the commit.

## 11. Your steps on the iPhone

1. Copy `ios/Config/Local.example.xcconfig` to `ios/Config/Local.xcconfig`. Set `DEVELOPMENT_TEAM` to your team ID and `BUNDLE_PREFIX` to a reverse-DNS prefix of your own (for example `com.yourname`). The file is git-ignored.
2. Generate and open the project: `xcodegen generate --spec ios/project.yml`, then open `ios/MuscleTrack.xcodeproj`. Pick your iPhone and run. With the free team, trust the developer profile on the phone under Settings > General > VPN & Device Management.
3. Put `~/.muscletrack/data.db` where Files can see it (AirDrop it to the phone, or copy it into iCloud Drive). In the app, use "Import from the CLI" on the welcome screen or in Food > Export and import.
4. Log a real day: meals, a quick add, a weigh-in, a tag.
5. Optional: choose a backup folder in Settings and tap "Back up now".
6. Reinstall: run the app again from Xcode over the installed one, without deleting it first. Every entry should still be there. This is what happens after the free profile expires every 7 days. If anything is missing, or an error screen appears, note what it said. Deleting the app removes its data on iOS; that is what the weekly backup is for.
7. Tell me what you saw, then say "continue" for phase 3 (Coach).
