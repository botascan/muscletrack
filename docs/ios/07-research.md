# 07. Research behind the design

Gathered in December 2026 by web search. **Confidence** says how well each point was checked.
"Search summary" means the full paper was not read, and the link-to-figure match should be
confirmed before anyone quotes it publicly.

**The main gap:** no study was found that tests how to respond to *slow weight gain*. The
slow-progress design is an inference from neighbouring research. Treat it as a hypothesis to
test with real users.

## Nutrition and physiology

| Finding | Design use | Confidence | Source |
|---|---|---|---|
| Off-season guidance for novice and intermediate lifters: surplus of 10 to 20 %, gain of about 0.25 to 0.5 % of body weight a week, protein 1.6 to 2.2 g/kg, fat 0.5 to 1.5 g/kg; advanced lifters should be more conservative | Starting targets; percent band option | Abstract and table read | [Iraki et al. 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6680710/) |
| Protein beyond about 1.6 g/kg/day (breakpoint 1.62) gave no further gains in fat-free mass during resistance training, across 49 studies | Protein is a range to reach, not to maximise; options avoid adding protein once it is in range | Search summary of the abstract | [Morton et al. 2018](https://pubmed.ncbi.nlm.nih.gov/28698222/) |
| In lean adults overfed 1,000 kcal/day for 8 weeks, fat gain differed about tenfold, largely explained by how much non-exercise activity rose | Why fixed formulas fail hard gainers; why the coach adapts from the scale; NEAT-adapter simulation persona | Search summary of the abstract | [Levine et al. 1999](https://pubmed.ncbi.nlm.nih.gov/9880251/) |
| The energy per kilogram of weight change is not a constant; the 3,500 kcal/lb (about 7,700 kcal/kg) rule overstates it for people with less body fat | 7,700 is labelled a convention; step sizes are capped rather than derived from it | Search summary | [Hall 2008](https://pubmed.ncbi.nlm.nih.gov/17848938/) |
| Elite athletes on a planned surplus gained more weight than an ad libitum group, but the extra was fat; lean mass gains did not differ over the intervention | Upper band edge; small steps; `aboveFast` | Search summary | [Garthe et al. 2013](https://pubmed.ncbi.nlm.nih.gov/23679146/) |
| Faster gain mainly adds fat more quickly | Upper limit on the band; small steps | Search summary | [2023 study](https://pmc.ncbi.nlm.nih.gov/articles/PMC10620361/) |
| Body weight was about 0.5 kg higher during menstruation, mostly extracellular water; results across studies are inconsistent | Optional cycle mode with a 28-day window | Search summary | [2023 study](https://pubmed.ncbi.nlm.nih.gov/37395124/) |
| Wrist-worn devices measured heart rate well but no device estimated energy expenditure within 20 % | Never use active energy to set targets | Search summary | [Shcherbina et al. 2017](https://pubmed.ncbi.nlm.nih.gov/28538708/) |
| Starting more carbohydrate or creatine adds water weight in the first days | Settle events and the 7-day settle period | Physiology background, not re-checked this session | None cited; verify before quoting |
| Liquid calories may fill people up less, but the evidence is mixed and not from underweight groups | Liquid add-ons are one option type; volume-aware ranking instead of a liquid preference | Weak | [crossover study](https://pubmed.ncbi.nlm.nih.gov/22258267/), [review](https://pubmed.ncbi.nlm.nih.gov/14649371/), [smoothie study](https://pubmed.ncbi.nlm.nih.gov/29601488/) |
| Expenditure can be estimated from intake and the weight trend, often using 7,700 kcal/kg | 02 §3.6 | Convention from non-academic sources | [method description](https://rfivesix.github.io/train-libre/adaptive-nutrition/) |

## Behaviour

| Finding | Design use | Confidence | Source |
|---|---|---|---|
| If-then planning has a small to medium effect on healthy eating (about d = 0.33); specific plans do better | If-then step | Search summary | [meta-analysis](https://repositorio.comillas.edu/jspui/bitstream/11531/18590/1/acr_vol44_1021707.pdf), [related review](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9160833/) |
| Autonomy-supporting interventions show modest effects; single techniques do little alone | Offer a real choice, combined with other supports. Expect modest gains | Search summary | [techniques review](https://pubmed.ncbi.nlm.nih.gov/30295176/), [2025 caveat](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12685826/) |
| Looking back at progress can reaffirm commitment; looking ahead highlights distance, and which motivates depends on how committed someone is | Wins first for newer users | Search summary | [interview with Fishbach](https://www.scientificamerican.com/article/new-years-resolutions-are-notoriously-slippery-but-science-can-help-you-keep-them/) |
| A visibly broken streak lowers continuation; self-blame makes it worse and repair softens it | Weekly rhythm, no streak counter, backfill | Search summary | [University of Delaware](https://udel.edu/udaily/2024/march/power-of-streaks-motivation-jackie-silverman), [INSEAD](https://knowledge.insead.edu/marketing/consumer-streaks-are-motivating-key-keeping-them-alive) |
| Process goals beat outcome goals in **sport** performance | Plans target actions, not kilograms | Search summary; may not transfer to eating | [meta-analysis](https://tandfonline.com/doi/full/10.1080/1750984X.2022.2116723) |
| Tracking apps are associated with disordered eating in some users, including men | 06 in full | Search summary; correlational | [male MyFitnessPal users](https://pubmed.ncbi.nlm.nih.gov/30772765/) |

"Make it permanent" (02 §7.3) rests on the general idea that repeated behaviour in a stable
context becomes habitual. No source was checked for it this session; treat it as a design
hypothesis.

## Questions for user testing

1. Do people pick an option, or skip?
2. Does follow-through differ by strategy type, and by "light to eat" versus "filling"?
3. Do wins-first screens feel honest or patronising?
4. Is 5 of 7 the right default?
5. Does the gap closer help, or nag?
6. Does week-one intake help feel useful, or premature?
7. Do people use "make it permanent", and do permanent changes stick?
8. Does the appetite question change which options people choose?

## Preset library and method citations

| Item | Status |
|---|---|
| Preset foods (106) | Compared with USDA FoodData Central on 2026-12-10; 105 have a mapped entry (quark has none). 17 non-seed values were corrected, and ground turkey was then corrected in the app and CLI seed on the owner's decision. Four of the 16 seed foods still differ and were left as they are. Details in [08](08-method.md#food-values-check) |
| Preset meals (80) and batch recipes (20) | Original generic compositions written for this app. **Not scraped or copied from any cooking website.** The compositions themselves have no external source to check. Internally tested for plausible portions and menus that survive every restriction |
| Diet traits (vegan, gluten-free and so on) | Derived from foods, not typed per meal. Allergy matching covers ingredients only, not packaged-food cross-contamination |
| Citations on the in-app Method screen (08) | Checked on 2026-12-10, to the depth stated per source in [08](08-method.md#citation-check). No author, year, title or venue was wrong. Books were checked in catalogues and secondary sources, not read |
