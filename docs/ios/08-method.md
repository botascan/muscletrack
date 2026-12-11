# 08. Method: the math the app states openly

Every number MuscleTrack shows comes from a method that any user can read in the app, under
**Settings > How the numbers work** and from the Welcome and Targets steps of onboarding.
This document is the specification of that screen. The screen is built from code
(`ios/App/Features/Method/`), and a test (`MethodContentTests`) checks that its worked examples
equal what `GainCore` computes, so the page cannot drift from the app.

## Rules for the Method screen

1. **Stated, not hidden.** Each topic gives plain words, the equation, a worked example, the
   limits and the sources.
2. **Thresholds come from `CoachConfig`.** The page reads `CoachConfig.default`; no figure is
   typed twice. Changing a threshold changes the page.
3. **Worked examples are computed live** by the same `GainCore` functions the app uses.
4. **Active or not.** A method that does not act on the user's numbers yet is labelled
   "Not active yet" and kept in its own section. Today that is everything about the Coach tab
   (weekly verdicts, step size, expenditure estimate, Epley strength estimate).
5. **Numbers-light mode (06).** An example that shows calories is hidden behind "Show the
   example" when numbers-light is on. Onboarding passes its own answer, so a person who has just
   said yes to the screening question is not shown calories by this screen either.
6. **Honest labels.** Each topic says what it rests on: a published method, a published equation
   with conventions, plain arithmetic, this app's own design, or published ideas with this
   app's thresholds.
7. **Accessibility.** Equations are monospaced `Text(verbatim:)` with a spoken equivalent as the
   accessibility label.
8. **Not medical advice.** The Limits topic says so, in the same words as 06.

## Topics

| Topic | Status | What it states | Basis |
|---|---|---|---|
| Your starting targets | In use | Mifflin-St Jeor BMR, activity factors (1.2, 1.375, 1.55, 1.725), surplus 15 % (10 % advanced), protein and fat per kg, carbs from the Atwater factors 4, 4, 9, the gain band | Published equation and conventions |
| The trend line | In use | EMA with α = 0.1, gap-aware step 1 − (1 − α)^g, half-life, lag | Published method (Brown, Holt), α is a practical choice |
| Your rate of change | In use | OLS slope × 7, standard error, early-estimate rule (14 days, 2 weigh-ins, 5-day span) | Published method (Legendre, Gauss) |
| Odd weigh-ins | In use | Median of neighbours, 2.5 kg threshold, a question never a deletion | Robust statistics; thresholds are this app's |
| Foods, meals and batch recipes | In use | Per-100 g and per-unit scaling, batch totals, the "close" status | Plain arithmetic |
| The preset meals | In use | Where the preset library comes from, trait-derived diet matching, the ranking score, slot shares | This app's design |
| What these numbers can't do | In use | Estimates, scale measures total weight, water noise, not medical advice | n/a |
| Coming with the coach | **Not active yet** | Band comparison, step S = clamp(round50(abs(mid − r) × 1,100), 100, 250), observed expenditure with 7,700 kcal/kg, blend weight, Epley 1RM | Published ideas, this app's thresholds |

## Sources

Defined in `MethodSources.swift` and shown per topic and in one list. A test requires every
source to be cited by at least one topic and every cited id to resolve.

Citations were compiled from the developers' knowledge when the screen was written and checked
on 2026-12-10 (below). The activity factors are labelled on screen as a convention with no study
behind them.

### Citation check

"Record" means authors, year, title and venue were matched in an index or catalogue. "Content"
means how far the claim the screen rests on it was confirmed.

| Source | Record checked in | Content |
|---|---|---|
| Mifflin 1990 | PubMed 2305711 | Abstract: both equations, healthy adults aged 19 to 78 |
| Merrill and Watt 1955, rev. 1973 | Open Library; library records found by search | Not read. The citation was corrected: the 4, 4 and 9 factors are Atwater's, and the handbook sets out their basis |
| Iraki 2019 | PubMed 31247944 | Abstract: surplus, gain rate, protein, fat |
| Morton 2018 | PubMed 28698222 | Abstract: breakpoint 1.62 g/kg/day. The 2020 correction (PMC7513243) only adds a competing-interest declaration |
| Brown 1959 | Open Library | Not read |
| Holt 2004 | Crossref | Not read. The reprint of the 1957 memorandum (ONR 52) rests on search results and Wikipedia |
| Muth 1960 | Crossref, OpenAlex | Abstract: when the exponential average is the best forecast |
| Hyndman and Athanasopoulos, 3rd ed. | otexts.com/fpp3; 2021 from library records | Chapter not re-read |
| Walker, The Hacker's Diet | fourmilab.ch | Read: trend moves 10 % of the gap each day. The preface is signed January 1991; no first-publication year was found |
| Legendre 1805, Gauss 1809 | Open Library | Not read |
| Draper and Smith, 3rd ed. 1998 | Open Library, Crossref | Not read; the standard error formula is textbook material |
| Hampel 1974 | Crossref | Not read |
| Tukey 1977 | Open Library, Crossref (published reviews) | Not read |
| USDA FoodData Central | fdc.nal.usda.gov | Used for the food check below |
| Wishnofsky 1958 | PubMed 13594881 (no abstract) | 3,500 kcal per pound confirmed from secondary summaries only |
| Hall 2008 | PubMed 17848938 | Abstract. It is about weight **loss**; the screen applies only the point that the energy per kilogram is not constant |
| Epley 1985 | Wikipedia's reference (p. 86) | Original is a gym booklet, not seen |
| LeSuer 1997 | PubMed had no hit; Crossref, OpenAlex | Abstract: an accuracy study of seven equations. Several differed significantly from measured lifts and all underestimated the deadlift, so it is no endorsement of any one |

## Preset library (what the Method screen says about it)

The preset foods, meals and batch recipes are **original, generic compositions** with typical
reference nutrition values, written for this app. They were **not** copied or scraped from
recipe websites: recipe text and photos are copyrighted, and a scraped set would carry the
nutrition errors of its source with no way to check them. Values are rounded typical figures,
not measurements of any product. They are internally tested (Atwater consistency within 15 %,
plausible portions, every restriction leaves a usable menu in every part of the day) and the
foods were compared with USDA FoodData Central (below). The user can edit any food.

Diet matching is derived, never hand-typed: each food carries traits (meat, poultry, pork,
fish, shellfish, egg, dairy, honey, gluten, peanut, treenut, soy, sesame) and a meal or batch
inherits the union of its foods' traits. A restriction excludes traits, and a meal passes only
if none of its traits are excluded. Oats count as gluten and honey as non-vegan, on purpose.
Allergy matching follows ingredients only; packaged food can contain more, and the screen says
to keep reading labels.

## Food values check

On 2026-12-10 all 106 preset foods were compared with USDA FoodData Central: SR Legacy entries,
except oat drink and polenta, which use FNDDS survey entries. "Agrees" means energy within 5 %
(or 5 kcal) and each macro within 10 % (or 1 g) of the entry, scaled to the unit for per-unit
foods. The choice of entry for each food is a judgment, listed below by FDC id.

**Corrected** to the entry: chicken thigh, turkey breast, bacon, lamb leg, tempeh, hummus, oat
drink, cheddar, parmesan, ricotta, polenta, granola, canned chopped tomatoes, bell pepper, jam;
ham and rice noodles were also moved closer. Granola had carried the figures of a granola bar.
Cooked ground turkey, a seed food, was corrected from 176, 22, 0, 9 to 203, 27.4, 0, 10.4 in
`seed.py` and `Seeder.swift`. Databases already seeded keep the old figures until edited.

**Seed foods that differ** (unchanged, because they must match `Seeder.swift`):

| Food | Ours: kcal, protein, carbs, fat | USDA entry | Note |
|---|---|---|---|
| Bread slice, 35 g | 80, 3, 14, 1 | 93, 3.1, 17.3, 1.2 (white, 174924) | Whole-wheat is 88, 4.3, 15, 1.2 |
| Peanut butter, per 100 g | 588, 25, 20, 50 | 598, 22.2, 22.3, 51.4 (172470) | Protein 13 % high |
| Oats, dry, per 100 g | 375, 13, 60, 7 | 379, 13.2, 67.7, 6.5 (173904) | USDA carbs include 10 g fibre; European labels do not |
| Frozen mixed vegetables, per 100 g | 65, 2.6, 11, 0.5 | 65, 2.9, 13.1, 0.2 (170472) | Carbs, probably fibre again |

**Limits.** Quark has no USDA entry and is unchecked. Semi-skimmed milk (1.5 % fat) was compared
with 2 % milk, the nearest entry. Polenta, oat drink, canned tomatoes, bread and wraps vary a lot
between recipes and brands. Fibre-rich foods carry USDA's total carbohydrate. Only energy,
protein, carbs and fat were compared, not unit weights beyond the entry scaling or diet traits.

**Mapped entries** (FDC id):

Oats (dry) 173904; Milk (full fat) 172217; Banana 173944; Peanut butter 172470;
Rice (cooked) 168878; Ground beef (10% fat, cooked) 174031; Ground turkey (cooked) 171506;
Egg 173424; Potatoes (boiled) 170438; Canned tuna (in water, drained) 171986;
Bread slice 174924; Cheese (Gouda) 171241; Honey 169640; Frozen mixed vegetables 170472;
Rapeseed oil 172336; Chicken breast (cooked) 171477; Chicken thigh (cooked, skinless) 172388;
Turkey breast (cooked) 171496; Beef steak (lean, cooked) 168635; Pork loin (cooked) 168233;
Ham (lean, sliced) 173863; Bacon (cooked) 168322; Lamb leg (cooked, lean) 174314;
Salmon (cooked) 175168; Smoked salmon 173687; White fish, cod (cooked) 171956;
Sardines (canned, drained) 175139; Shrimp (cooked) 175180; Tofu (firm) 172475; Tempeh 174272;
Edamame (cooked) 168411; Lentils (cooked) 172421; Chickpeas (cooked) 173757;
Black beans (cooked) 173735; Kidney beans (cooked) 173740; Hummus 174289;
Greek yogurt (plain, low fat) 170903; Cottage cheese (low fat) 173417;
Milk (semi-skimmed) 171267; Soy milk (unsweetened) 175215; Oat drink 2705412;
Cheddar cheese 173414; Mozzarella (part-skim) 170847; Feta cheese 173420; Parmesan 170848;
Ricotta 170851; Brown rice (cooked) 169704; Pasta (cooked) 169737; Rice noodles (cooked) 168914;
Quinoa (cooked) 168917; Couscous (cooked) 169700; Bulgur (cooked) 170287;
Polenta (cooked) 2708374; Sweet potato (baked) 168483; Tortilla wrap (flour) 175037;
Corn tortilla 175036; Pita bread 174915; Bagel 174899; Rice cake 170250; Granola 171646;
Apple 171688; Blueberries 171711; Strawberries 167762; Orange 169097; Mango 169910;
Pineapple 169124; Kiwi 168153; Pear 169118; Grapes 174683; Dates (dried) 171726; Raisins 168165;
Avocado 171705; Broccoli (cooked) 169967; Spinach 168462; Carrot 170393; Tomato 170457;
Canned chopped tomatoes 170051; Cucumber 168409; Bell pepper 170108; Onion 170000;
Mushrooms 169251; Zucchini 169291; Cauliflower (cooked) 170397; Green beans (cooked) 169141;
Mixed salad leaves 169249; Sweetcorn 169999; Peas (frozen, cooked) 170017; Almond butter 168588;
Almonds 170567; Walnuts 170187; Cashews 170162; Hazelnuts 170581; Pistachios 170184;
Sunflower seeds 170562; Peanuts 172430; Chia seeds 170554; Pumpkin seeds 170556;
Olive oil 171413; Butter 173410; Tahini 170189; Dark chocolate (70%) 170273; Jam 169641;
Maple syrup 169661; Coconut milk (canned) 170173; Soy sauce 174277.

## Changing this screen

Any change to a formula, threshold or example in `GainCore` that the Method screen describes
needs the page and its test updated in the same change. Anything new that acts on a user's
numbers must appear here, with sources, before it ships.
