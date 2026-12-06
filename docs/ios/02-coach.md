# 02. The adaptive gain coach

This is the product. Implement it as pure, deterministic Swift in the `GainCore` package, with
an injected clock and calendar and no I/O. Every rule here needs a test.

All thresholds are product choices unless 07-research.md says otherwise. Keep them in one
`CoachConfig` value so they can be tuned. Defaults are given in **bold** or in the tables.

## 0. What the coach answers

Every week the coach answers two separate questions:

- **A. Is the person eating their target?** Needs only intake data. Can be answered from week 1.
- **B. Is the target right?** Needs a settled weight trend **and** intake data. Takes about
  3 weeks.

The verdict is B's answer when B can be answered, otherwise A's, with the reason B is still
pending. This matters for hard gainers: most of them are not eating their target yet, and
that is visible on day one. The coach must help from the first week instead of saying "come
back in three weeks".

## 1. Parity with the prototype

Port `muscletrack/models.py` first. Reference values computed from the current Python code:

| Case | Expected |
|---|---|
| Carbs target at 3200 kcal, 155 g protein, 95 g fat | 431.25 g |
| Seed `breakfast` (kcal, P, C, F) | 819.10, 32.20, 102.34, 31.95 |
| Seed `lunch` | 644.50, 43.05, 42.00, 32.45 |
| Seed `snack` | 231.34, 30.06, 27.22, 0.75 |
| Seed `dinner` | 512.70, 48.95, 51.00, 12.45 |
| Seed `evening_snack` | 338.00, 18.50, 29.00, 16.00 |
| All five | 2545.64, 172.76, 251.56, 93.60 |
| Slope of (0, 70.0), (7, 70.35), (13, 70.65) | 0.3500 kg/week |
| Slope of (0,70), (2,70.1), (4,69.9), (7,70.2), (9,70.2), (13,70.4) | 0.2154 kg/week |
| Status for 3100 to 3400: 3100, 3400 / 3070, 3430 / 3069, 3431 | in range / close / outside |

## 2. Starting targets (new users)

- BMR, Mifflin-St Jeor: `10*kg + 6.25*cm - 5*age + s`, with `s = +5` (male), `-161` (female),
  `-78` (prefer not to say).
- Maintenance estimate: BMR × 1.2, 1.375, 1.55 or 1.725 by activity level. Describe levels by
  daily life ("desk job, lift 3 times a week"), not by adjectives; people misjudge "active".
- Calories: maintenance × 1.15 (novice or intermediate) or × 1.10 (advanced), rounded to 50.
  Range: target − 100 to target + 200.
- Protein: **1.8 g/kg**. Range 1.6 to 2.2 g/kg. Protein is a range to reach, **not a number to
  maximise**: it is the most filling macronutrient, and extra protein makes eating enough
  harder for this audience. The coach never proposes raising protein above the range.
- Fat: 1.0 g/kg. Range target − 15 g to target + 15 g. Fat is the easiest way to add energy
  without volume, so the range may be widened in settings up to 1.5 g/kg.
- Carbs: derived, as in the prototype. Soft range ±15 %.
- Gain band: **0.25 to 0.50 kg/week** (the prototype's band). Settings also offer
  "percent of body weight" at 0.25 to 0.50 % per week, which is gentler for lighter people.
- If the person reports being advanced, onboarding mentions in one line that the percent band
  may suit them better. It does not switch it for them.

Imported CLI users keep their targets and band exactly.

## 3. Inputs and data sufficiency

### 3.1 Weigh-ins

- One weigh-in per day. Guidance shown at entry: "Weigh after waking and the bathroom, before
  eating or drinking." A second manual entry the same day replaces the first, and the sheet
  says what it replaces. From Apple Health, the **earliest** sample of the day is used.
- **Display trend:** exponentially smoothed weight, `trend += 0.1 × (weight − trend)` per day,
  gap-aware (apply `1 − 0.9^gapDays` for gaps). This is what the chart's line shows.
- **Rate:** ordinary least-squares slope × 7 over the evaluation window, the prototype's method.
  Labelled "rate over the last N days".
- A weigh-in more than 2.5 kg from the median of its neighbours is queried with the user, never
  silently dropped.

### 3.2 Settle events and the evaluation window

Weight responds to a change in eating with a lag, and the first days after more carbohydrate
or salt, a new supplement, or a target increase add water and gut content, not tissue. Mixing
data from before and after a change gives a slope that describes neither.

**Settle events:** the day coaching starts, any target change, and a user tag "routine change"
(§3.4). **Evaluation window:** the last **21** days, but starting no earlier than **7** days
after the latest settle event.

| Weight state | Rule | Behaviour |
|---|---|---|
| None | fewer than 2 weigh-ins, or span under 5 days, in the last 14 days | No rate shown |
| Early | the prototype rule (2+ weigh-ins, 5+ day span, last 14 days) | Rate labelled "early estimate". Never drives a target change |
| Ready | **6+** weigh-ins in the evaluation window spanning **14+** days | Question B may be answered |

**Cycle mode** (optional setting, offered neutrally to anyone, never inferred): "My weight
swings with a monthly cycle." Window 28 days, Ready needs 8+ weigh-ins spanning 21+ days. The
app does not read or store cycle data.

Also compute the standard error of the slope. If it exceeds **0.15** kg/week **and** a band
edge lies within one standard error of the rate, the verdict is `noisy`: hold and keep weighing.

### 3.3 Intake

A day is *usable* if the user confirmed it complete, or it is *presumed* complete (3+ entries
and at least 60 % of target) and not marked partial. Excluding low days biases the mean upward,
so the check-in lists unconfirmed low days and asks, in one tap each, whether that was
everything.

- `I` = mean intake over usable days in the evaluation window. Question B needs **10+** usable
  days there.
- `I7` = mean intake over usable days in the last 7 days. Question A needs **4+** of them.

### 3.4 Day tags

The user can tag a day, from Today or the check-in: **sick**, **travelling**, **unusual
training** (deload, injury, competition), **routine change** (for example a new supplement or a
big change in diet). Tags are private context, never judged.

- Sick and travelling days are left out of intake means and do not count against rhythm.
- If sick or travelling days cover more than **30 %** of the evaluation window, the verdict is
  `disrupted`: hold, and say so kindly.
- Routine change is a settle event.

### 3.5 Appetite

The check-in asks one optional question: **"How did eating feel this week?"** Easy / Fine /
Hard. Stored on the check-in. It changes option size and ranking (§6); it never changes targets.

### 3.6 Expenditure estimate

```
observed  = I - rateKgPerWeek * energyPerKg / 7
w         = clamp((usableDays - 10) / 11, 0, 1) * (noisy ? 0.5 : 1)
estimate  = w * observed + (1 - w) * formulaMaintenance
```

`energyPerKg` defaults to **7700** kcal/kg, a convention, not a measurement. The real energy
cost of a kilogram gained varies with body fat and with how much of the gain is lean tissue
(07). It is used for the displayed estimate and the upper limit in §4, not for step sizes.
If `observed` differs from the formula by more than 35 %, do not use it; ask the user to check
logging. Show the estimate as "about N kcal", never with false precision.

Never use Apple Watch or Health **active energy** to raise or lower targets. Wrist-worn energy
estimates have large errors (07). Expenditure comes from intake and the scale only.

## 4. Weekly verdicts

Evaluate in this order. `r` is the rate over the evaluation window.

**Step 1. Gate**

| Verdict | Condition | Action |
|---|---|---|
| `disrupted` | sick or travelling days > 30 % of the window | Hold. No options unless the user asks |

**Step 2. Question B, when weight is Ready and the window has 10+ usable days**

| Verdict | Condition | Action |
|---|---|---|
| `noisy` | see §3.2 | Hold. Explain scale noise. Offer weigh-in consistency tips |
| `inBand` | r inside band | Celebrate the process. No target change. Optional protein or lift focus |
| `belowIntakeGap` | r below band and I < caloriesMin | **Do not raise the target.** Offer food options sized `optionSize(target - I)` |
| `belowStalled` | r below band, I ≥ caloriesMin | Propose target + S |
| `aboveIntakeOver` | r above band and I > caloriesMax | No target change. Process options only (see below) |
| `aboveFast` | r above band, I ≤ caloriesMax | Propose target − S |

**Step 3. Question A, when B cannot be answered.** First set `pending`, the reason B waits:

```
pending = weight not Ready and a settle event shortened the window -> settling
          weight not Ready                                          -> needWeighIns
          otherwise (fewer than 10 usable days in the window)       -> needIntake
```

Then take the first row that applies:

| Verdict | Condition | Action |
|---|---|---|
| `earlyIntakeGap` | usable7 ≥ 4 and I7 < caloriesMin | Offer food options sized `optionSize(target - I7)`. No target change. Carries `pending` |
| `needIntake` | usable7 < 4, or `pending` is `needIntake` | Offer a logging plan: the smallest useful logging habit |
| `settling` | `pending` is `settling` | "Your last change needs time to show on the scale. Next look: <date>." Optional protein or lift focus |
| `needWeighIns` | `pending` is `needWeighIns` | Offer a weigh-in plan (cue and days) |

```
mid        = (bandMin + bandMax) / 2
S          = clamp(roundHalfUp(abs(mid - r) * 1100, toNearest: 50), 100, 250)
optionSize = min(gap, appetite == .hard ? 250 : 350)
```

The 1,100 factor is roughly 7,700 / 7 and overstates the energy needed per kilogram for a lean,
training person. The 250 kcal cap and the 21-day cadence are what keep steps conservative.

**`aboveIntakeOver` never suggests removing a food or eating less** (06). It states intake and
target neutrally and offers process options such as "Log meals as planned this week" or
"Portion snacks ahead". For this audience, eating over target is usually a good problem.

Rules for target changes:

- Only with explicit approval. "Not now" is always available and costs nothing.
- At least **21** days since the last change. This follows from §3.2 (7 settle days + 14-day
  span), and is also enforced as `minDaysBetweenChanges` so a config error cannot bypass it.
- Calories, its minimum and maximum move together by S. Protein and fat stay; carbs re-derive.
- Never below the BMR estimate, never above the expenditure estimate + 800.
- Every change is stored with its date, verdict, inputs and numbers, and shown in Progress.
- Target changes are off entirely when 06 says so (eating-disorder screen, under 18, paused).

### Test fixtures

Defaults unless stated: targets 3200 (3100 to 3400), band 0.25 to 0.50, coaching started 60
days ago, no tags, appetite Fine, clean data.

| # | Situation | Expected |
|---|---|---|
| S1 | I 2600, r +0.08, 16 usable days | `belowIntakeGap`, no target change, option size 350 |
| S2 | I 3220, r +0.08, last change 28 days ago | `belowStalled`, S 250, new target 3450 (3350 to 3650) |
| S3 | as S2, last change 14 days ago, I7 3220 | `settling`, next look in 7 days |
| S4 | I 3500, r +0.75 | `aboveIntakeOver`, no target change, only process options |
| S5 | 3 weigh-ins in window, usable7 5, I7 2700 | `earlyIntakeGap`, pending `needWeighIns`, option size 350 |
| S6 | usable7 2, 6 usable days in window | `needIntake` |
| S7 | I 3210, r +0.35 | `inBand` |
| S8 | I 3250, r +0.60, last change 35 days ago | `aboveFast`, S 250, new target 2950 |
| S9 | as S7, sick on 8 of 21 days | `disrupted` |
| S10 | cycle mode, 7 weigh-ins spanning 20 days, I7 3200 | `needWeighIns` |
| S11 | as S1, appetite Hard | `belowIntakeGap`, option size 250 |
| S12 | coaching started 10 days ago, I7 2500, usable7 6 | `earlyIntakeGap`, pending `settling`, option size 350 |

## 5. The check-in screen sequence

One screen per step, skippable, about 60 seconds in total.

1. **Confirm days.** Only if needed. Tags can be added here.
2. **Wins.** Two or three true statements from data: days logged, protein days in range,
   weigh-ins, plan occasions followed, lift improvements, total gain since starting.
   Never invent one. If there is little, say what the person did do.
3. **How did eating feel?** Easy / Fine / Hard. One tap, skippable.
4. **Where you are.** An honest, neutral line: "Trend: +0.08 kg a week. Your band is 0.25 to
   0.50." Never hide a shortfall. In numbers-light mode, use words and the gauge.
5. **Why.** One sentence: eating gap, higher needs, noise, too little data, or settling.
6. **Active plan.** If there is one: keep, change, finish, or **make it permanent** (§7.3).
7. **Pick one of three**, plus "Not this week". Skipped if the active plan is kept.
8. **When.** Build the if-then sentence and choose days.
9. **Done.** "See how it goes. Next check-in Sunday."

Framing by commitment: in the first 6 weeks, or when rhythm is low, lead with what has been
accumulated. For long-standing, consistent users, lead with the remaining distance.

The check-in day is a setting (default Sunday). A check-in can be opened early from Coach; it
uses the same rules.

## 6. Generating the three options

Strategy types:

| Type | Example near 250 kcal from the seed foods |
|---|---|
| `liquid` | 300 g milk and 1 banana (about 297 kcal) |
| `topper` | 16 g peanut butter and 250 g milk with breakfast (about 254) |
| `portion` | 100 g more rice and 1 tbsp oil at lunch (about 254) |
| `extraSnack` | 250 g quark and 21 g honey (about 231) |
| `process` | "Prep tomorrow's lunch after dinner", "Eat by the clock, not by hunger" (no calories) |

Rules:

- Built only from foods in the user's library. Total within 80 to 120 % of the option size.
- Practical amounts: grams in steps of 5, whole units, a per-food maximum portion.
- Each food carries `isLiquid`, `isTopper`, `maxPortion` and optional `gramsPerUnit`. Respect
  the user's exclusions (for example dairy or "never suggest").
- **Volume-aware.** Within a type, prefer the candidate with the fewest grams per kcal (a unit
  food without `gramsPerUnit` counts as 50 g). Hard gainers are usually limited by fullness, not
  by willingness.
- **Protein-aware.** If mean protein is already at or above its minimum, prefer candidates
  with protein under 20 % of their kcal. If it is below, prefer 25 % or more.
- Three options of **different** types. If fewer calorie types are possible, fill with a
  `process` option. If the library cannot reach the size, offer a smaller option and say so.
- For `needIntake`, `needWeighIns`, `noisy` and `settling`, offer process options only.

**Ranking (learning what this person follows):**

```
score(type) = (followed + 1) / (planned + 2) + (neverTried ? 0.15 : 0) + appetiteBonus(type)
appetiteBonus = appetite == .hard && type in [liquid, topper] ? 0.10 : 0
```

`followed` and `planned` count occasions from the last **56** days only, so preferences can
change. Take the best candidate of each of the top three types. Ties break in this order:
topper, liquid, extraSnack, portion, process. Recompute from stored occasions; do not store
scores. Show "You tend to follow this kind" only after 6 or more planned occasions at 70 % or
better.

## 7. If-then plans and follow-through

### 7.1 The plan

- Sentence form: "If **I finish lunch**, then **I drink 300 g milk with a banana**."
- Cues: after a named meal is logged, at a time, on waking, or on training days at a time.
- The user picks at least 3 days. Default 4.
- One active food plan at a time.

### 7.2 Reminders and occasions

- At the cue: a local notification with "Done" (logs the food) and "Not today".
- A meal cue fires **45 minutes** (configurable) after that meal is logged. If the meal is not
  logged by the plan's latest time, a fallback fires then, so a forgotten log does not silently
  skip the plan.
- An occasion is followed if "Done" was tapped or matching food (80 %+ of each quantity) was
  logged that day.
- After 2 planned occasions in a row not followed, ask once: **make it smaller, move it, or
  swap it**. Never send a more insistent reminder.
- At most 2 coach notifications a day. None between 22:00 and 08:00 unless the user chose that
  time as a cue.

### 7.3 Making a plan permanent

Small changes only compound if they become routine. When a plan was followed on **70 %+** of at
least **6** occasions, the check-in offers **"Make it part of lunch"**: with confirmation, the
add-on's foods are added to that saved meal, the plan ends, and the history keeps a record. For
time-cued plans, offer to save it as a new meal ("Afternoon shake"). This frees the person to
take on the next small change.

## 8. Strength signal

- User picks 3 to 5 key lifts and logs the top set (weight and reps).
- Estimated one-rep max, Epley: `w * (1 + reps / 30)`, for 1 to 12 reps only.
- Needs, per lift, 3+ sessions across 3+ weeks within the last 6 weeks.
- Compare the best of the last 2 weeks with the best of the earlier weeks. Median across lifts:
  up at +2 % or more, down at −2 % or less, otherwise flat.
- Weeks tagged **unusual training** are left out of the comparison.
- Novices gain strength quickly from skill alone, so in the first 8 weeks of lift logging a
  rising signal is phrased more cautiously ("Strength is rising, as it should early on").

| Weight \ Strength | Up | Flat | Down |
|---|---|---|---|
| In band | "Gain is likely doing useful work." | "Give it time; check sleep and progression." | "Check recovery and training load." |
| Below band | "Strength is rising anyway. Fuel would help it continue." | "Eating enough is the first lever." | "Low fuel may be holding you back." |
| Above band | "Strong block. A slightly slower gain may be leaner." | "A slower gain may suit you better." | "Check recovery, and consider a slower gain." |

**Optional waist measurement** (opt-in, off by default, hidden in numbers-light mode and after a
positive eating-disorder screen; 06). Monthly, with a how-to. If weight is in or above band and
waist rose by more than **2 cm per kg gained** over the last 8 weeks, add one line: "Waist is
rising faster than usual for this gain. A slightly slower gain may be leaner." It never changes
targets on its own.

The app never claims to measure muscle or fat. Workouts from Apple Health add context only
("3 strength workouts this week"); they do not change the estimate.

## 9. Weekly rhythm

- A day counts when its log is complete. It does not need to hit the target.
- Goal: 5 of 7 days, adjustable from 3 to 7. The other days are rest days by design.
- Sick and travelling days are neutral: they neither count nor count against.
- Show filled and neutral dots. No streak counter, no flame, no red, no "you broke it".
- Cumulative "weeks on rhythm" only ever goes up.
- Backfilling the last 7 days counts.

## 10. Copy rules

- Never: failed, missed, bad, cheat, behind schedule, you broke, earn, burn it off.
- Describe the situation, not the person: "The scale held steady", not "You didn't eat enough".
- Offer, do not order: "Want to try one of these?"
- One exclamation mark per screen at most.
- Every proposal shows its reason and its numbers on demand ("Why this?").
