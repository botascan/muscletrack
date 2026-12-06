#!/usr/bin/env python3
"""Build the synthetic command-line databases used by the iOS CLI import tests (F22).

    python3 -I ios/Fixtures/make_cli_fixtures.py

Writes two files into ios/Packages/GainData/Tests/GainDataTests/Resources/:

- cli-v1.db: exactly the SCHEMA of muscletrack/db.py, PRAGMA user_version = 1.
- cli-v0.db: the same content with the pre-migration log_entries table (no food_name or
  unit_name columns), PRAGMA user_version = 0.

Everything here is synthetic. The schema and seed data are read from muscletrack/db.py and
muscletrack/seed.py with `ast`, without importing or running them, so the fixture follows the
CLI exactly and this script needs only the standard library. Re-running replaces both files.
"""

from __future__ import annotations

import ast
import sqlite3
import sys
from datetime import date, timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
DB_PY = REPO / "muscletrack" / "db.py"
SEED_PY = REPO / "muscletrack" / "seed.py"
OUT = HERE.parent / "Packages" / "GainData" / "Tests" / "GainDataTests" / "Resources"

# Fixed dates so the tests are deterministic: 40 days, 2026-10-01 to 2026-11-09.
START = date(2026, 10, 1)
DAYS = 40

# Non-default targets, so a test can tell imported targets from the prototype defaults.
SETTINGS = {
    "calories": 3000.0,
    "calories_min": 2900.0,
    "calories_max": 3300.0,
    "protein": 150.0,
    "protein_min": 140.0,
    "protein_max": 165.0,
    "fat": 90.0,
    "fat_min": 75.0,
    "fat_max": 105.0,
}

# (name, kcal, protein, carbs, fat, basis, unit_name)
CUSTOM_FOOD = ("Protein shake (homemade)", 320.0, 40.0, 25.0, 7.0, "unit", "shake")
# Logged once, then deleted, so its entry keeps food_id NULL (ON DELETE SET NULL).
DELETED_FOOD = ("Granola bar (discontinued)", 190.0, 4.0, 27.0, 7.5, "unit", "bar")
DELETED_FOOD_DAY = 10  # 2026-10-11

EMPTY_DAYS = {6, 13, 19, 27, 34}
SPARSE_DAYS = {3, 22}  # breakfast only

# The table as it was before _migrate added food_name and unit_name (user_version 0).
LOG_ENTRIES_V0 = """
CREATE TABLE log_entries (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    date      TEXT NOT NULL,            -- YYYY-MM-DD
    food_id   INTEGER REFERENCES foods(id) ON DELETE SET NULL,
    quantity  REAL NOT NULL,
    kcal      REAL NOT NULL,
    protein   REAL NOT NULL,
    carbs     REAL NOT NULL,
    fat       REAL NOT NULL
);
"""


def read_constants(path: Path, names: set[str]) -> dict[str, object]:
    """Literal values of module-level assignments, read without executing the module."""
    tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    found: dict[str, object] = {}
    for node in tree.body:
        if isinstance(node, ast.Assign):
            targets, value = node.targets, node.value
        elif isinstance(node, ast.AnnAssign) and node.value is not None:
            targets, value = [node.target], node.value
        else:
            continue
        for target in targets:
            if isinstance(target, ast.Name) and target.id in names:
                found[target.id] = ast.literal_eval(value)
    missing = names - found.keys()
    if missing:
        sys.exit(f"{path.name}: could not find {', '.join(sorted(missing))}")
    return found


def scale_factor(basis: str, quantity: float) -> float:
    """The CLI's models.scale_factor: grams for 100g foods, a count for unit foods."""
    return quantity / 100.0 if basis == "100g" else quantity


def day_plan(index: int) -> list[tuple[str, object]]:
    """What is logged on day `index`: ("meal", key) or ("food", (name, quantity))."""
    if index in EMPTY_DAYS:
        return []
    if index in SPARSE_DAYS:
        return [("meal", "breakfast")]
    plan: list[tuple[str, object]] = [("meal", "breakfast"), ("meal", "lunch")]
    if index % 2 == 0:
        plan.append(("meal", "snack"))
    plan.append(("meal", "dinner"))
    if index % 3 == 0:
        plan.append(("meal", "evening_snack"))
    if index % 4 == 1:
        plan.append(("food", (CUSTOM_FOOD[0], 1.5 if index % 8 == 1 else 1.0)))
    if index % 5 == 2:
        plan.append(("food", ("Banana", 137.0)))
    if index == DELETED_FOOD_DAY:
        plan.append(("food", (DELETED_FOOD[0], 1.0)))
    return plan


def weight_for(index: int) -> float:
    wobble = ((index * 7) % 5 - 2) * 0.1
    return round(72.0 + 0.04 * index + wobble, 1)


def build(path: Path, schema: str, schema_version: int, seed_foods, seed_meals) -> dict[str, int]:
    for suffix in ("", "-wal", "-shm", "-journal"):
        Path(str(path) + suffix).unlink(missing_ok=True)

    conn = sqlite3.connect(str(path))
    conn.execute("PRAGMA foreign_keys = ON")
    if schema_version == 0:
        # CREATE TABLE IF NOT EXISTS in SCHEMA then leaves this older table alone.
        conn.executescript(LOG_ENTRIES_V0)
    conn.executescript(schema)

    with conn:
        foods = list(seed_foods) + [CUSTOM_FOOD, DELETED_FOOD]
        conn.executemany(
            "INSERT INTO foods (name, kcal, protein, carbs, fat, basis, unit_name)"
            " VALUES (?, ?, ?, ?, ?, ?, ?)",
            foods,
        )
        by_name = {
            row[1]: row
            for row in conn.execute(
                "SELECT id, name, kcal, protein, carbs, fat, basis, unit_name FROM foods"
            )
        }
        for key, components in seed_meals.items():
            meal_id = conn.execute(
                "INSERT INTO meals (key, name) VALUES (?, ?)",
                (key, key.replace("_", " ").title()),
            ).lastrowid
            for food_name, quantity in components:
                conn.execute(
                    "INSERT INTO meal_components (meal_id, food_id, quantity) VALUES (?, ?, ?)",
                    (meal_id, by_name[food_name][0], quantity),
                )

        def log(food_name: str, quantity: float, day: str) -> None:
            food_id, name, kcal, protein, carbs, fat, basis, unit = by_name[food_name]
            f = scale_factor(basis, quantity)
            values = (quantity, kcal * f, protein * f, carbs * f, fat * f)
            if schema_version == 0:
                conn.execute(
                    "INSERT INTO log_entries (date, food_id, quantity, kcal, protein, carbs, fat)"
                    " VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (day, food_id, *values),
                )
            else:
                conn.execute(
                    "INSERT INTO log_entries"
                    " (date, food_id, food_name, unit_name, quantity, kcal, protein, carbs, fat)"
                    " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (day, food_id, name, unit, *values),
                )

        for index in range(DAYS):
            day = (START + timedelta(days=index)).isoformat()
            for kind, item in day_plan(index):
                if kind == "meal":
                    for food_name, quantity in seed_meals[item]:
                        log(food_name, quantity, day)
                else:
                    food_name, quantity = item
                    log(food_name, quantity, day)

        for index in range(0, DAYS, 2):
            day = (START + timedelta(days=index)).isoformat()
            conn.execute(
                "INSERT INTO weight_entries (date, weight_kg) VALUES (?, ?)",
                (day, weight_for(index)),
            )

        conn.executemany(
            "INSERT INTO settings (key, value) VALUES (?, ?)", list(SETTINGS.items())
        )

        # As `muscletrack food delete` does: the entry keeps its row with food_id NULL.
        conn.execute("DELETE FROM foods WHERE name = ?", (DELETED_FOOD[0],))

    conn.execute(f"PRAGMA user_version = {schema_version}")
    conn.commit()
    counts = {
        table: conn.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        for table in ("foods", "meals", "meal_components", "log_entries", "weight_entries", "settings")
    }
    counts["orphaned_entries"] = conn.execute(
        "SELECT COUNT(*) FROM log_entries WHERE food_id IS NULL"
    ).fetchone()[0]
    counts["log_days"] = conn.execute("SELECT COUNT(DISTINCT date) FROM log_entries").fetchone()[0]
    conn.close()
    return counts


def main() -> None:
    db = read_constants(DB_PY, {"SCHEMA", "SCHEMA_VERSION"})
    if db["SCHEMA_VERSION"] != 1:
        sys.exit(
            f"db.py SCHEMA_VERSION is {db['SCHEMA_VERSION']}, this script builds version 1."
            " Update the fixtures and the importer together."
        )
    seed = read_constants(SEED_PY, {"SEED_FOODS", "SEED_MEALS"})
    OUT.mkdir(parents=True, exist_ok=True)
    for name, version in (("cli-v1.db", 1), ("cli-v0.db", 0)):
        counts = build(OUT / name, db["SCHEMA"], version, seed["SEED_FOODS"], seed["SEED_MEALS"])
        summary = ", ".join(f"{k} {v}" for k, v in counts.items())
        print(f"{name} (user_version {version}): {summary}")
    gitkeep = OUT / ".gitkeep"
    if gitkeep.exists():
        gitkeep.unlink()


if __name__ == "__main__":
    main()
