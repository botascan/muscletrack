# Muscle Gain Tracker (`muscletrack`)
[![tests](https://github.com/botascan/muscletrack/actions/workflows/tests.yml/badge.svg)](https://github.com/botascan/muscletrack/actions/workflows/tests.yml)

A fast, fully-offline command-line app to track daily food intake against a
muscle-gain nutrition target, log batch-cooked meals in seconds, and watch your
weekly weight trend to confirm you're gaining at a healthy rate.

- **Storage:** single SQLite file at `~/.muscletrack/data.db` (auto-created, auto-seeded).
- **Dependencies:** `click` (CLI) + `rich` (tables/bars). Standard-library `sqlite3` for data.
- **Python:** 3.10+. Cross-platform (macOS/Linux/Windows).

---

## Install

```bash
cd muscletrack
python -m venv .venv && source .venv/bin/activate   # optional
pip install -r requirements.txt
pip install -e .          # installs the `muscletrack` command
```

Or run without installing:

```bash
pip install click rich
python -m muscletrack <command>
```

Run the tests:

```bash
pip install pytest
pytest -q
```

The database lives at `~/.muscletrack/data.db`. Override the location with the
`MUSCLETRACK_DB` environment variable (used by the test suite, which points it at
an in-memory database).

---

## Default targets

Defaults assume a lean bulk. Defaults are editable with `target set` and persist in the database.

| Macro | Target | Range |
|---|---|---|
| Calories | 3200 kcal | 3100–3400 |
| Protein | 155 g | 150–160 |
| Fat | 95 g | 80–110 |
| Carbs | derived | calories left after protein (4 kcal/g) + fat (9 kcal/g) |

**Weekly weight-gain band:** 0.25–0.50 kg/week (flagged over a trailing 2-week window).

---

## Usage

### Logging food

```bash
muscletrack log <food_name> <quantity>     # grams for per-100g foods, count for per-unit
muscletrack log oats 80                     # partial names resolve if unambiguous
muscletrack log egg 2                        # eggs are per-unit
muscletrack log "ground beef" 150 --date 2026-06-19   # log for a past date
muscletrack copy 2026-06-19                 # copy all entries from a past date to today
```

Quick-add meals (logs every component at once):

```bash
muscletrack log meal breakfast
muscletrack log meal lunch
muscletrack log meal snack
muscletrack log meal dinner
muscletrack log meal evening_snack
```

Pre-built meals:

1. **breakfast** — 80 g oats + 500 ml milk + 1 banana + 1 tbsp peanut butter
2. **lunch** — 150 g rice + 150 g ground beef + 1 tbsp rapeseed oil
3. **snack** — 250 g quark + 1 tbsp honey
4. **dinner** — 250 g potatoes + 2 eggs + 1 can tuna (~120 g)
5. **evening_snack** — 2 slices bread + 50 g cheese

### Editing / removing a logged entry

Entry ids are shown in `today`'s output.

```bash
muscletrack entry edit <id> <new_quantity>
muscletrack entry remove <id>
```

### Daily summary

```bash
muscletrack today                 # totals vs target, progress bars, ✅/⚠️/❌ flags
muscletrack today --date 2026-06-19
```

### Weight tracking

```bash
muscletrack weight log 76.4                  # logs for today (one weigh-in per day)
muscletrack weight log 76.0 --date 2026-06-06
muscletrack weight list                      # recent weigh-ins
muscletrack weight remove 2026-06-06         # remove a weigh-in by date
muscletrack weight trend                     # 4-week table + trailing 2-week rate + verdict
```

Verdicts: `< 0.25 kg/wk` → increase calories; `> 0.50 kg/wk` → reduce surplus;
in-band → **On track ✅**.

### Reports

```bash
muscletrack report week               # avg/day for the last 7 days vs targets
muscletrack report history            # last 14 days table (default)
muscletrack report history --days 30
```

### Food database

```bash
muscletrack food list
muscletrack food search quark
muscletrack food add                  # interactive prompts (name, macros, basis, unit)
muscletrack food edit <id> --kcal 380 --protein 14
muscletrack food delete <id>
```

`basis` is `100g` (quantity in grams) or `unit` (quantity is a count, e.g. eggs,
bread slices, tbsp of oil).

### Targets

```bash
muscletrack target show
muscletrack target set calories 3300
muscletrack target set protein_min 155
```

### Grocery list

```bash
muscletrack grocery list              # 7 days of all 5 meals
muscletrack grocery list --days 14
```

Prints total quantity of each raw ingredient plus an estimated cost scaled from
an Austrian discount-supermarket weekly reference.

### Interactive mode

Run with no arguments for a menu (handy when you don't remember the commands):

```bash
muscletrack
```

---

## Project layout

```
muscletrack/
  __init__.py     version
  models.py       pure macro / weight-trend math (unit-tested)
  seed.py         pre-seeded foods, quick-add meals, grocery prices
  db.py           SQLite persistence layer
  reports.py      rich rendering of summaries/reports
  cli.py          click commands + interactive menu
  __main__.py     `python -m muscletrack`
tests/
  test_macros.py  macro + weight-trend + db tests
```

## Notes

- All quantities must be positive; dates must be `YYYY-MM-DD` — both are validated.
- Carbs target is derived per day from the calorie target minus protein and fat.
- Macros are stored per log entry, so editing a food later doesn't rewrite history.
