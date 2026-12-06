# 05. Build plan

## How each phase runs (ultracode)

1. **Map.** Read the relevant documents and current code. Write the phase's task list and which
   agent owns which paths.
2. **Contract.** One agent writes shared protocols and types first.
3. **Implement.** Parallel agents with disjoint file ownership. Only one agent edits
   `project.yml` and shared packages' manifests.
4. **Integrate.** Generate the project, build, fix.
5. **Review.** Independent agents try to break the work through separate lenses: correctness
   against 02, data safety (loss, duplicates, multi-process writes), concurrency, design and
   accessibility, safety and privacy. A finding counts only after a second agent reproduces or
   confirms it.
6. **Verify.** Run tests, drive the app in the simulator, take screenshots in light, dark and
   the largest accessibility text size.
7. **Report and commit** on a phase branch (`ios/phase-N`). Never push without the owner.

Tests for GainCore are written before the implementation. Run one simulator build at a time.

Standard commands (adjust device names to what is installed):

```bash
xcodegen generate --spec ios/project.yml
```

```bash
swift test --package-path ios/Packages/GainCore
```

```bash
xcodebuild test -project ios/MuscleTrack.xcodeproj -scheme MuscleTrack -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

```bash
swift format lint --recursive --strict ios/
```

## Phases

| Phase | Builds | Parallel workstreams | Exit criteria |
|---|---|---|---|
| **0. Environment** | Nothing | None | Xcode 27 selected, iOS and watchOS simulator runtimes present, XcodeGen installed. Otherwise stop and tell the owner exactly what is missing |
| **1. Foundation** | Project, packages, data model, seed, math | GainCore parity and targets; GainData models, `LogService` and repositories; GainUI tokens and app shell | Clean build with no warnings of ours; parity table passes; `swift format` clean; empty four-tab app runs |
| **2. Logging** | F01 to F08, F11 (basic), F12, F22, F24, F25, F26; debug menu | Onboarding; Today and Log (incl. quick add, multipliers); Food library and recipes; Weight, tags and Progress; import, export and backup | UI tests for onboarding, logging, undo, multiplier, quick add, editing, weigh-in, tags; synthetic CLI database imported twice with no duplicates; export round trip; backup rotation; accessibility audit passes. **Pause for owner install** |
| **3. Coach** | F09, F10, F11 | Windows, settle events and verdicts; options, volume and learning; check-in flow; plans, notifications and "make permanent" | Fixtures S1 to S12 and every simulation persona pass; each verdict reachable from the debug menu and screenshotted; full check-in driven in the simulator; copy checked against 02 §10 and 06. **Stop for owner review** |
| **4. Strength and Health** | F13, F14, F27 | Lifts and signal; HealthKit; waist | Signal matrix tested; no duplicate samples; app works with Health denied; waist hidden under 06 conditions |
| **5. Surfaces** | F15, F16, F17, F20 | Widgets and Control; Intents; Live Activity; gap closer | Logging from a widget and an intent updates the open app (multi-process test); no double logging; notification schedule stays under 64 |
| **6. Watch** | F18 | Watch UI; connectivity; complications | Commands queued offline apply exactly once; paired simulators verified |
| **7. Food extras** | F19, F21, F23 | Barcode; grocery; restore | Fixture lookups; restore from export and from a backup |
| **8. Ship quality** | Polish | Accessibility; performance; safety review; open-source docs; CI | Every 06 item checked; README with build steps for strangers; CI builds and tests on a macOS runner; owner's device checklist written |

## Owner checkpoints

| When | What the owner does | Why |
|---|---|---|
| End of Phase 2 | Install on the iPhone with the free team; import the CLI database; log a real day; reinstall and confirm data survives | Catches signing, App Group and import problems before the coach is built on them |
| End of Phase 3 | Review every verdict from the debug menu; use the coach on imported history | The coach is the product |
| After Phase 3, in parallel with 4 to 8 | Use the app daily for at least 3 weeks | Only real use shows whether options get picked and plans followed (07 questions) |

## Owner device checklist (cannot be proven in the simulator)

Install with the free team; data survives reinstall; backup to an iCloud Drive folder; camera
barcode scan; real HealthKit data; Siri phrases; Live Activity on Dynamic Island; meal-cue
notification after a widget log; watch install and offline queue; notification timing; what
happens after the 7-day profile expiry and reinstall.

## Definition of done for any task

Behaviour matches the document; tests written and passing; no new warnings; `swift format`
clean; strings in the catalog; works with Dynamic Type and VoiceOver; no new entitlement or
dependency; evidence attached; anything unverified named.
