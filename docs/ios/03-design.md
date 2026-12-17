# 03. Design

## Principles

1. **Glanceable.** The answer to "what do I still need to eat?" is visible in one second.
2. **One obvious action** per screen.
3. **Gaining is good.** Progress fills up; nothing turns red for eating.
4. **Calm honesty.** Real numbers, neutral words.
5. **Native first.** System components before custom ones.
6. **Fast over clever.** The most common action (log a saved meal) starts on Today and is one
   tap from a widget, the watch and Siri. On Today the first press confirms the amounts, then
   a stepper changes how many servings are logged. Speed is the main reason people keep logging.

## Liquid Glass

- Glass belongs only to the controls and navigation floating above content: tab bar, toolbars,
  sheets, search, floating actions. Get it from system components.
- Cards, rows, charts and backgrounds are content: solid system backgrounds or standard
  materials, never glass.
- No glass on glass. Group neighbouring custom glass in one `GlassEffectContainer`.
- At most one tinted prominent button per view (`.buttonStyle(.glassProminent)`).
- Text on glass uses `.primary`.
- Gate any iOS 27 API with `if #available(iOS 27.0, *)`.
- If a Liquid Glass skill with a linter is available in the session, use and run it.

## Colour

| Token | Light | Dark | Use |
|---|---|---|---|
| `accentFuel` | `#C2410C` | `#FF8A3D` | Primary action, fuel progress, selected tab |
| `macroProtein` | `#1D4ED8` | `#7AA2FF` | Protein |
| `macroCarbs` | `#047857` | `#4ADE9C` | Carbs |
| `macroFat` | `#7E22CE` | `#C99BFF` | Fat |

Computed contrast: each light value is at least 5.1 : 1 on white, each dark value at least
6.8 : 1 on `#1C1C1E`. `accentFuel` is 4.6 : 1 on `#F2F2F7`. On the dark accent fill use black
text; on the light accent fill use white. Everything else uses semantic system colours. Colour
is never the only signal. Supply higher-contrast variants for Increase Contrast.

Range status replaces the prototype's emoji: in range (checkmark), close (half circle),
outside (arrow up or down), each with a text label. No red.

## Type and shape

SF Pro throughout; SF Rounded, semibold, monospaced digits for the large numbers. Text styles
only, so Dynamic Type works. Concentric corners for nested shapes. 8-point spacing grid.

## Structure

Four tabs: **Today**, **Progress**, **Coach**, **Food**. A persistent "Log" action sits in the
tab bar's bottom accessory. Settings opens from the avatar button on Today.

### Onboarding (under 2 minutes)

1. Welcome: the promise, "not medical advice" link, "Import from the CLI" as a secondary action.
2. Age (year of birth). Under 18: logging only, explained kindly (06).
3. Body: height, weight, sex option (male, female, prefer not to say), units.
4. Daily life: activity described in plain situations; training experience.
5. Optional screening question (06), with "Skip".
6. Targets: calories, protein, fat, carbs, band, each with a one-line reason and editable. Links to "How the numbers work" (08).
7. Your food: dietary restrictions (eating pattern, allergies, other). Optional, never required. Restrictions are hard rules.
8. What you like: favourite ingredients and favourite meals, offered only from what the restrictions allow. Skipped when meals already exist (CLI import).
9. Meals: add meals picked for you from the answers (the default when anything was answered), starter meals (hidden when the diet conflicts with them), build my own, or later. Shows what the choice adds up to.
10. Done: "Log your first meal." No permission prompts in this flow.

Welcome also links to "How the numbers work" (08).

### Today

```
 Sunday                                    (avatar: settings)
 ┌───────────────────────────────────────┐
 │   1736                                │
 │   kcal of fuel to go                  │
 │   █████████░░░░░░░░░░  1464 / 3200    │
 │   Protein 75 g · 80 g to go           │
 │   Carbs 144 / 431     Fat 64 / 95     │
 └───────────────────────────────────────┘
 Your plan: after lunch, milk + banana   [Done]
 Meals   [Breakfast − 1 +] [Lunch] [Snack] [Dinner] [Evening]
 This week  ● ● ● ○ ● ○ ○   3 of 5
 Logged today ...
 [Mark day complete]   [Tag day]
```

A meal with nothing logged is a plus button. The first press asks what to log and fills in
yesterday's serving of that meal, or the saved meal when yesterday has none. After it is saved
the plus becomes a minus, the count and a plus. Minus at 1 clears that meal and the plus
returns. Plus adds another serving of what was just logged. Long-press on the plus still offers
½×, 1.5×, 2× and "edit this time".

When the target is reached: "Fuelled for today", a short haptic, one small animation. Going
past the maximum is stated neutrally. In numbers-light mode the card shows the gauge and
"About two meals to go" instead of figures.

### Log sheet

Order: saved meals, recent foods, search, quick add, barcode, new food. Quantity entry opens
with the last used amount selected. Every log shows an Undo toast. Long-press on a meal offers
½×, 1.5×, 2× and "edit this time".

### Weigh-in sheet

Number pad with the last weight prefilled, the guidance line (02 §3.1), and the date. If a
weigh-in already exists today: "Replaces 70.2 kg from 07:10."

### Progress

Swift Charts: raw weigh-ins as faint points, the smoothed trend line on top, the target band as
a soft shaded cone from the window start. Settle events and tags appear as small markers.
Below: weekly averages, daily fuel history, lift trends, target-change timeline with reasons.
Each chart has an audio graph and a text summary.

### Coach

Current state at the top (verdict, active plan with its follow-through so far, next check-in),
then "Why this?" with the numbers, then past check-ins. The check-in is a full-screen flow
(02 §5). Option cards show foods, amounts, kcal and a small "light to eat" or "filling" hint.

### Food

Foods, meals, batch recipes, grocery list, import and export.

### Settings

Profile and units · Targets and band (with history) · Weekly rhythm goal and check-in day ·
Day starts at (midnight to 04:00, for late eaters) · Cycle mode · Exclusions ("never suggest") ·
Notifications and quiet hours · Apple Health · Numbers-light mode · Hide numbers on Lock
Screen · Pause coaching · Backup folder and last backup · Export, import, restore · Delete all
data · About, safety and "not medical advice" · Open-source licences and Open Food Facts
attribution.

### Empty and first-week states

Day 1 shows what the starter meals add up to against the target and the first thing to do.
Before the trend is Ready, show progress toward it ("3 more weigh-ins until your target can be
checked") while the coach already helps with intake.

## Widgets, Live Activity, Watch

| Surface | Content |
|---|---|
| Small widget | Fuel to go, protein ring |
| Medium widget | Same, plus 2 meal buttons that log in place (the next two unlogged meals) |
| Lock Screen | Circular gauge; rectangular "1736 kcal · 80 g P to go"; inline |
| Control | "Log next meal" |
| Live Activity "Fuel window" | Compact: fuel to go. Expanded: progress, next meal button, plan "Done" |
| Watch | Page 1 gauge, page 2 meals, page 3 quick add, page 4 lifts (Digital Crown for weight and reps) |
| Complication | Circular and corner gauges |

A "Hide numbers on Lock Screen" setting replaces figures with the gauge only. Support tinted
and clear widget rendering modes.

## Voice

| Moment | Say | Not |
|---|---|---|
| Slow week | "The scale held steady. Here are three small ways to feed it." | "You're behind your goal." |
| Week one, under target | "Your meals add up to about 2,550. Here are three easy ways toward 3,200." | "You're 650 short." |
| Eating felt hard | "Here are smaller, lighter options this week." | "Push through." |
| Gap in the evening | "A milk and banana would close most of today's gap." | "You haven't eaten enough!" |
| Settling | "Your last change needs a week to show on the scale." | "Not enough data." |
| Return after absence | "Good to see you. Start with one meal." | "You broke your streak." |

## Accessibility

Dynamic Type up to the accessibility sizes without truncation; VoiceOver labels that read
values with units; 44-point targets; Reduce Motion replaces the celebration animation; works in
light, dark, Increase Contrast and Reduce Transparency. Audit with
`XCUIApplication().performAccessibilityAudit()`.

## Icon

A simple upward-growing form in `accentFuel`, built in Icon Composer with layered appearances.
No flexed arms, no body silhouettes.
