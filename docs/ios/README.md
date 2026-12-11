# MuscleTrack for iPhone: build documents

These documents turn the `muscletrack` Python CLI into a native iPhone and Apple Watch app.
They are written for Claude Opus in Claude Code with ultracode (multi-agent workflows).

**The idea in one line:** nutrition apps mostly help people eat less. MuscleTrack helps people
who struggle to gain eat enough, and when progress is slow it offers a small, real-food fix the
person chooses for themselves, one that is easy to get down and can become part of their
routine.

## Documents

| File | What it settles |
|---|---|
| [KICKOFF_PROMPT.md](KICKOFF_PROMPT.md) | The prompt to paste into Claude Code |
| [01-product.md](01-product.md) | Audience, differentiators, features, acceptance criteria, non-goals |
| [02-coach.md](02-coach.md) | The adaptive coach: math, decision rules, follow-through design, test fixtures |
| [03-design.md](03-design.md) | Visual system, screens, copy voice, accessibility |
| [04-architecture.md](04-architecture.md) | Stack, modules, data model, integrations, free-account limits |
| [05-build-plan.md](05-build-plan.md) | Phases, agent orchestration, verification gates, owner checkpoints |
| [06-safety-privacy.md](06-safety-privacy.md) | Health safety, eating-disorder guardrails, privacy |
| [07-research.md](07-research.md) | The evidence behind the design, with its strength |
| [08-method.md](08-method.md) | The in-app "How the numbers work" screen: math, sources, labelling rules |
| [../../ios/CLAUDE.md](../../ios/CLAUDE.md) | Standing rules for agents working in `ios/` |

If two documents disagree, the order of authority is: 06, 02, 01, 04, 03, 05.

## Decisions already made by the owner

| Topic | Decision |
|---|---|
| Audience | People who find it hard to gain weight and muscle |
| Headline feature | Adaptive gain coach |
| Training | Light strength signal, plus reading Apple Health data |
| Money | Free and open source |
| Gain band | Default stays 0.25 to 0.50 kg a week; percent of body weight is only an option in settings |
| Slow progress | Respond with what psychology suggests best supports follow-through |
| Check-in design | Show wins, offer 1 of 3 small food changes, user picks one and when; app learns what they follow |
| Food entry | Own foods and batch meals, plus barcode scan |
| Data | On the iPhone, with iCloud sync later (see below) |
| Version 1 surfaces | Widgets, Siri and Shortcuts, Apple Watch app, Live Activity |
| Consistency | Weekly rhythm. No daily streaks, no red failure states |
| Look | Native Liquid Glass with one bold accent |
| Apple account | Free account for now |

## Revision 2 (6 December 2026): what changed and why

A review from two angles, iOS engineering and strength-nutrition coaching. None of the owner's
decisions above changed.

**Coach (02)**

| Change | Why |
|---|---|
| The coach answers "are you eating your target?" from week 1, and "is the target right?" once the trend is settled | Most hard gainers are under target from day one; making them wait three weeks for help wastes the most motivated period |
| Settle events (start, target change, routine change) and a 7-day settle period before the window; 21 days between changes | The old 21-day window could mix data from before and after a change, and water from a carb or creatine increase looks like fast gain |
| Day tags: sick, travelling, unusual training, routine change | Illness and travel distort intake and weight; without tags the coach misreads them |
| Optional cycle mode (28-day window) | A cycle can move weight about 0.5 kg, as much as a full week's target gain |
| Appetite question; smaller options when eating felt hard | Fullness is the real limit for this audience |
| Volume-aware and protein-aware options | 250 kcal of peanut butter is 42 g; 250 kcal of quark is 370 g. Protein above range adds fullness without adding muscle |
| "Make it permanent" folds a followed plan into the meal | Small changes only compound if they become routine |
| Learning counts the last 56 days only | Preferences change |
| Over-target never answered with "eat less of X" | Safety, and it is usually a good problem here |
| Active energy never used for targets; 7,700 kcal/kg labelled a convention | Wrist estimates are inaccurate; energy per kg varies |
| Weigh-in rules unified (earliest Health sample, explicit replace for manual), smoothed display trend | The old docs disagreed (newest wins vs earliest wins) |
| Fixtures S1 to S12 (was S1 to S8) | Cover the new paths |

**Product and design (01, 03)**

Quick add for restaurant meals (F24); meal multipliers and one-off edits (F03); automatic
backup to a folder you choose (F25); day tags (F26); opt-in waist measurement (F27); CLI import
moved into the first usable app so the coach can be tried on real history; onboarding,
Settings and weigh-in screens specified; Live Activity redesigned as an afternoon "Fuel window"
because the system ends activities after about 8 hours.

**Engineering (04, 05, ios/CLAUDE.md)**

Widget intents write from another process, so the app now merges SwiftData history; writes are
idempotent by UUID; enums stored as strings and `dayKey` denormalised; the 64-notification limit
and event-driven meal cues handled; a day-start hour for late eaters; CLI importer handles both
prototype schema versions; a debug menu loads synthetic histories so the coach can be reviewed
without waiting weeks; new simulation personas (NEAT adapter, creatine starter, cycle, sick
week); `swift format`; phase branches; an owner checkpoint to install on the phone at the end
of Phase 2.

**Missing file:** `KICKOFF_PROMPT.md` was linked but did not exist. It is now written.

## What the free Apple account changes

Checked against Apple's capability tables for
[iOS](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) and
[watchOS](https://developer.apple.com/help/account/reference/supported-capabilities-watchos).

| Works | Does not work |
|---|---|
| App Groups (widgets share data with the app) | iCloud and CloudKit sync |
| HealthKit | Push notifications |
| Background modes | The Siri capability (SiriKit) |
| Keychain sharing, data protection | Time Sensitive notifications |

Also: Apple's page says free accounts cannot distribute apps, so there is no TestFlight or App
Store. Secondary sources report that free provisioning profiles expire after 7 days, so expect
to reinstall weekly. Reinstalling over the app keeps its data; deleting the app does not, which
is why automatic backup (F25) is part of the first usable app.

So iCloud is built **behind a switch that is off**, with a data model that is already
CloudKit-compatible, and Siri support uses App Intents and App Shortcuts. Whether Siri phrases
work under free signing was **not confirmed** and must be tested on a real device.

## Before you start (you, not Claude)

Checked on 6 December 2026: **Xcode 27.2 is installed and selected**. Still missing: simulator
runtimes and XcodeGen.

1. In Xcode, open Settings, then Components, and install the **iOS 27** and **watchOS 27**
   simulators.
2. In Xcode, under Settings, then Accounts, sign in with your Apple Account.
3. Install XcodeGen, which generates the Xcode project from a text file:

```bash
brew install xcodegen
```

4. Check that everything is in place (this should list iOS and watchOS runtimes):

```bash
xcrun simctl list runtimes
```

5. Optional, for barcode lookup: choose a contact address you are happy to send to
   Open Food Facts. Their API requires one. A project-only address is a good choice.
6. Optional: keep your CLI database at `~/.muscletrack/data.db`. At the end of Phase 2 you can
   import it on the phone so the coach starts with your real history.

## How to run the build

1. Open Claude Code in this repository and choose Claude Opus.
2. Turn on ultracode from the effort menu.
3. Paste the prompt from [KICKOFF_PROMPT.md](KICKOFF_PROMPT.md).

The prompt pauses twice: after Phase 2, so you can install the app on your phone and import
your data, and after Phase 3, when the coach works, so you can review it before the widgets,
watch and barcode work starts.
