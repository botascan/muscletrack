# 01. Product

## Problem

Someone trying to gain muscle who struggles to eat enough faces four things most apps handle
badly:

1. Logging 3,000+ calories a day is tedious, so they stop.
2. Fullness, not willpower, is the limit. More food of the kind they already eat is hard to get
   down.
3. The scale moves slowly and noisily, so they cannot tell whether it is working.
4. A slow week feels like failure, and the usual answer is a bigger number they already were
   not reaching.

## Audience

Primary: adults who find it hard to gain, train with weights (often novice or intermediate),
eat repetitive batch-cooked meals and care about cost. Not for: weight loss, anyone under 18,
or medical nutrition therapy.

## Promise

"Eat enough to grow, one small change at a time."

## What makes it stand out

1. **A coach that helps from week one.** It first asks whether the person is eating their
   target, which is visible on day one. If not, it helps them reach it instead of raising it.
   It only changes the target once a settled weight trend says the target itself is wrong.
2. **The fix is made of their own food, and easy to get down.** "Add 16 g peanut butter and
   250 g milk to breakfast", not "+250 kcal". Options favour energy-dense, low-volume additions
   and get smaller when the person says eating felt hard.
3. **Small changes become routine.** A plan followed for a couple of weeks can be folded into
   the meal permanently, and the next small change starts from there.
4. **It learns what each person follows through on** and offers more of that.
5. **It understands why the scale moves.** Settling time after changes, sick and travel days,
   new supplements and (optionally) monthly cycles are accounted for, so a water swing is not
   mistaken for progress or a stall.
6. **A strength signal** that hints whether new weight is likely doing useful work.
7. **Built for gaining.** Eating more is never painted red. The headline number is
   "fuel to go", not "calories remaining before you fail".
8. **Private and open source.** No account, no ads, no analytics. Backups go to a folder the
   person chooses.

A real example from the prototype's seed data: logging all five preset meals gives about
**2,546 kcal and 173 g protein** against a 3,200 kcal target. Protein is covered; about 654 kcal
is not. The app should make that visible on day one, and the coach's first week should offer
low-protein, low-volume ways to close it (protein is already above target, so a 250 g quark
snack is the wrong suggestion).

## Features

Priority: **M** = phases 1 to 3 (first usable app), **V1** = phases 4 to 8.

| ID | Feature | Pri | Acceptance criteria |
|---|---|---|---|
| F01 | Onboarding | M | Under 2 minutes. Computes targets (02 §2), explains each in one line, all editable. Asks about dietary restrictions and favourite ingredients and meals, then offers a matching subset of the preset meals, the starter meals, own meals, or import from the CLI. Asks no permission before it is needed. Includes the 06 screening and age gate |
| F02 | Today | M | Fuel to go, protein, carbs, fat, meal buttons, logged entries, active plan, weekly rhythm. Readable at a glance |
| F03 | One-tap meals | M | On Today, the first press asks what to log (yesterday's serving of that meal, or the saved meal) and the button becomes a minus / count / plus stepper. Minus at 1 clears it. The Log sheet, widgets, watch and Siri still log every component in one tap, with Undo. Long-press on Today's plus offers ½×, 1.5×, 2× and "edit this time" (change one component without changing the saved meal) |
| F04 | Food logging | M | Search, recents and favourites, grams or units. A repeat food takes at most 3 taps |
| F05 | Edit, delete, copy day, backfill | M | Past entries keep their macros when a food is edited later (prototype behaviour). Copy any past day or meal group to today |
| F06 | Foods and meals editor | M | Create, edit, delete. Deleting a food never rewrites history. The Food tab's preset library adds ready-made meals (browsed by part of the day) and batch recipes at any time; presets that break a "never suggest" restriction are not offered, and adding one the person already has changes nothing |
| F07 | Batch-cook recipe | M | Enter ingredients and the cooked total weight (or serving count); get a per-100 g or per-serving food |
| F08 | Weigh-ins | M | One per day; a second manual entry replaces the first and says so. Guidance on when to weigh. Smoothed trend line over raw points (02 §3.1) |
| F09 | Weekly check-in and coach | M | Everything in 02 §3 to §7, including the appetite question and the early intake-gap help |
| F10 | Plans and reminders | M | If-then plan, local notification at the cue with a fallback, one-tap "done" that logs the food, "make it permanent" |
| F11 | Progress | M | Weight trend, weekly averages, daily history, target-change history with reasons |
| F12 | Export | M | JSON and CSV through the share sheet |
| F22 | Import from the CLI | M | Import `~/.muscletrack/data.db` chosen in Files. Running it twice creates no duplicates. Moved to M so the owner can test the coach on real history straight away |
| F24 | Quick add | M | Log calories and optional macros without a food ("Restaurant, about 900 kcal, 40 g protein"), marked as an estimate. Two taps from the Log sheet |
| F25 | Automatic backup | M | Weekly JSON backup to a folder the user picks once in Files (for example in iCloud Drive). Keeps the last 8. Status shown in Settings. Works without the iCloud entitlement |
| F26 | Day tags | M | Sick, travelling, unusual training, routine change (02 §3.4). Settable from Today and the check-in |
| F13 | Strength signal | V1 | 3 to 5 key lifts, top set entry in under 10 s, 02 §8 |
| F14 | Apple Health | V1 | Reads body mass and workouts; optionally writes weight and nutrition. No duplicates. Never reads active energy for targets |
| F15 | Widgets and Control | V1 | Home and Lock Screen widgets, interactive meal logging, a Control Center control |
| F16 | App Intents | V1 | Log meal, food, quick add and weight; ask what is left; mark day complete |
| F17 | Live Activity | V1 | "Fuel window": user-started or offered by the gap closer, shows fuel to go and the next meal, lasts within the system's 8-hour limit |
| F18 | Apple Watch | V1 | Glance, one-tap meals, quick add, lift sets, complication. Works while the phone is unreachable |
| F19 | Barcode scan | V1 | Open Food Facts lookup, user confirms values before saving, cached for offline reuse |
| F20 | Gap closer | V1 | If well behind pace by late afternoon, offer one concrete low-volume add-on. At most once a day, can be turned off |
| F21 | Grocery list | V1 | Ingredients for N days of chosen meals; cost from the user's own prices, any currency |
| F23 | Full restore | V1 | Import the app's own JSON export or an automatic backup |
| F27 | Waist measurement | V1 | Opt-in, monthly, with how-to. Context line only (02 §8). Hidden under 06 conditions |

## Non-goals for version 1

Weight-loss or cutting modes, workout programming or timers, photo or voice AI logging, social
features, accounts or servers, ads, analytics, paywall, iPad-specific layouts, Android,
micronutrient tracking, supplement recommendations, reading cycle data.

## Later (worth considering after version 1)

- **Typed natural-language logging** ("2 eggs and toast") parsed on device with Apple's
  Foundation Models framework, matched only against the user's own library and always
  confirmed. Private and free, but needs an Apple Intelligence-capable iPhone.
- **Protein spread hint** (protein across 3 to 5 meals), if testers ask for it.
- **iCloud sync**, once a paid account exists (the data model is ready).

## Success measures

There is no analytics, so these are judged by the owner and testers:

- A normal day of repeat meals is logged in under 30 seconds in total.
- In week one, a tester who is under target gets a concrete food option, not "come back later".
- After 3 weeks, a tester can say why their target is what it is.
- A tester who has a slow week picks a plan and follows it at least 3 times the next week.
- After 8 weeks, at least one plan has been made permanent in a saved meal.

## Naming and language

Working name **MuscleTrack**. English only at launch, with every user-facing string in a String
Catalog. Metric and imperial display; storage is metric. Currency follows the device locale.
