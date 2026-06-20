"""SQLite persistence layer.

Single-file database at ~/.muscletrack/data.db (override with MUSCLETRACK_DB
env var or the path argument, handy for tests).

Callers: cli.py, reports.py.
"""

from __future__ import annotations

import os
import sqlite3
from pathlib import Path

from .models import DEFAULT_TARGETS, Food, Macros, compute_macros
from .seed import GROCERY_PRICES, SEED_FOODS, SEED_MEALS

DEFAULT_DB_PATH = Path.home() / ".muscletrack" / "data.db"

SCHEMA = """
CREATE TABLE IF NOT EXISTS foods (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    name      TEXT NOT NULL UNIQUE,
    kcal      REAL NOT NULL,
    protein   REAL NOT NULL,
    carbs     REAL NOT NULL,
    fat       REAL NOT NULL,
    basis     TEXT NOT NULL DEFAULT '100g',
    unit_name TEXT NOT NULL DEFAULT 'g'
);

CREATE TABLE IF NOT EXISTS meals (
    id   INTEGER PRIMARY KEY AUTOINCREMENT,
    key  TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS meal_components (
    id       INTEGER PRIMARY KEY AUTOINCREMENT,
    meal_id  INTEGER NOT NULL REFERENCES meals(id) ON DELETE CASCADE,
    food_id  INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
    quantity REAL NOT NULL
);

CREATE TABLE IF NOT EXISTS log_entries (
    id       INTEGER PRIMARY KEY AUTOINCREMENT,
    date     TEXT NOT NULL,            -- YYYY-MM-DD
    food_id  INTEGER NOT NULL REFERENCES foods(id),
    quantity REAL NOT NULL,
    kcal     REAL NOT NULL,
    protein  REAL NOT NULL,
    carbs    REAL NOT NULL,
    fat      REAL NOT NULL
);

CREATE TABLE IF NOT EXISTS weight_entries (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    date      TEXT NOT NULL UNIQUE,    -- YYYY-MM-DD, one weigh-in per day
    weight_kg REAL NOT NULL
);

CREATE TABLE IF NOT EXISTS settings (
    key   TEXT PRIMARY KEY,
    value REAL NOT NULL
);
"""


def _row_to_food(row: sqlite3.Row) -> Food:
    return Food(
        id=row["id"],
        name=row["name"],
        kcal=row["kcal"],
        protein=row["protein"],
        carbs=row["carbs"],
        fat=row["fat"],
        basis=row["basis"],
        unit_name=row["unit_name"],
    )


class FoodNotFound(Exception):
    pass


class MealNotFound(Exception):
    pass


class Database:
    def __init__(self, path: str | os.PathLike | None = None):
        if path is None:
            path = os.environ.get("MUSCLETRACK_DB", str(DEFAULT_DB_PATH))
        self.path = Path(path)
        if str(self.path) != ":memory:":
            self.path.parent.mkdir(parents=True, exist_ok=True)
        self.conn = sqlite3.connect(str(self.path))
        self.conn.row_factory = sqlite3.Row
        self.conn.execute("PRAGMA foreign_keys = ON")
        self._init_schema()
        self._seed_if_empty()

    # -- lifecycle ---------------------------------------------------------
    def _init_schema(self) -> None:
        self.conn.executescript(SCHEMA)
        self.conn.commit()

    def _seed_if_empty(self) -> None:
        cur = self.conn.execute("SELECT COUNT(*) AS n FROM foods")
        if cur.fetchone()["n"] > 0:
            return
        with self.conn:
            self.conn.executemany(
                "INSERT INTO foods (name, kcal, protein, carbs, fat, basis, unit_name)"
                " VALUES (?, ?, ?, ?, ?, ?, ?)",
                SEED_FOODS,
            )
            for key, components in SEED_MEALS.items():
                meal_id = self.conn.execute(
                    "INSERT INTO meals (key, name) VALUES (?, ?)",
                    (key, key.replace("_", " ").title()),
                ).lastrowid
                for food_name, qty in components:
                    food = self.get_food_by_name(food_name)
                    self.conn.execute(
                        "INSERT INTO meal_components (meal_id, food_id, quantity)"
                        " VALUES (?, ?, ?)",
                        (meal_id, food.id, qty),
                    )
            self.conn.executemany(
                "INSERT INTO settings (key, value) VALUES (?, ?)",
                list(DEFAULT_TARGETS.items()),
            )

    def close(self) -> None:
        self.conn.close()

    # -- foods -------------------------------------------------------------
    def add_food(
        self,
        name: str,
        kcal: float,
        protein: float,
        carbs: float,
        fat: float,
        basis: str = "100g",
        unit_name: str = "g",
    ) -> Food:
        if basis not in ("100g", "unit"):
            raise ValueError("basis must be '100g' or 'unit'")
        for v in (kcal, protein, carbs, fat):
            if v < 0:
                raise ValueError("macro values must not be negative")
        with self.conn:
            cur = self.conn.execute(
                "INSERT INTO foods (name, kcal, protein, carbs, fat, basis, unit_name)"
                " VALUES (?, ?, ?, ?, ?, ?, ?)",
                (name, kcal, protein, carbs, fat, basis, unit_name),
            )
        return self.get_food_by_id(cur.lastrowid)

    def update_food(self, food_id: int, **fields) -> Food:
        allowed = {"name", "kcal", "protein", "carbs", "fat", "basis", "unit_name"}
        sets = {k: v for k, v in fields.items() if k in allowed and v is not None}
        if not sets:
            return self.get_food_by_id(food_id)
        assignments = ", ".join(f"{k} = ?" for k in sets)
        with self.conn:
            self.conn.execute(
                f"UPDATE foods SET {assignments} WHERE id = ?",
                (*sets.values(), food_id),
            )
        return self.get_food_by_id(food_id)

    def delete_food(self, food_id: int) -> None:
        with self.conn:
            self.conn.execute("DELETE FROM foods WHERE id = ?", (food_id,))

    def get_food_by_id(self, food_id: int) -> Food:
        row = self.conn.execute(
            "SELECT * FROM foods WHERE id = ?", (food_id,)
        ).fetchone()
        if row is None:
            raise FoodNotFound(f"no food with id {food_id}")
        return _row_to_food(row)

    def get_food_by_name(self, name: str) -> Food:
        row = self.conn.execute(
            "SELECT * FROM foods WHERE name = ? COLLATE NOCASE", (name,)
        ).fetchone()
        if row is None:
            raise FoodNotFound(f"no food named {name!r}")
        return _row_to_food(row)

    def search_foods(self, query: str) -> list[Food]:
        rows = self.conn.execute(
            "SELECT * FROM foods WHERE name LIKE ? COLLATE NOCASE ORDER BY name",
            (f"%{query}%",),
        ).fetchall()
        return [_row_to_food(r) for r in rows]

    def list_foods(self) -> list[Food]:
        rows = self.conn.execute("SELECT * FROM foods ORDER BY name").fetchall()
        return [_row_to_food(r) for r in rows]

    def resolve_food(self, token: str) -> Food:
        """Resolve a CLI token to a food: exact name, then unique partial match."""
        try:
            return self.get_food_by_name(token)
        except FoodNotFound:
            pass
        matches = self.search_foods(token)
        if len(matches) == 1:
            return matches[0]
        if not matches:
            raise FoodNotFound(f"no food matching {token!r}")
        names = ", ".join(m.name for m in matches)
        raise FoodNotFound(f"{token!r} is ambiguous; matches: {names}")

    # -- meals -------------------------------------------------------------
    def list_meals(self) -> list[tuple[str, str]]:
        rows = self.conn.execute("SELECT key, name FROM meals ORDER BY id").fetchall()
        return [(r["key"], r["name"]) for r in rows]

    def get_meal_components(self, key: str) -> list[tuple[Food, float]]:
        meal = self.conn.execute(
            "SELECT id FROM meals WHERE key = ?", (key,)
        ).fetchone()
        if meal is None:
            raise MealNotFound(f"no meal named {key!r}")
        rows = self.conn.execute(
            "SELECT food_id, quantity FROM meal_components WHERE meal_id = ?",
            (meal["id"],),
        ).fetchall()
        return [(self.get_food_by_id(r["food_id"]), r["quantity"]) for r in rows]

    # -- log entries -------------------------------------------------------
    def log_food(self, food_id: int, quantity: float, date: str) -> int:
        if quantity <= 0:
            raise ValueError("quantity must be positive")
        food = self.get_food_by_id(food_id)
        m = compute_macros(food, quantity)
        with self.conn:
            cur = self.conn.execute(
                "INSERT INTO log_entries"
                " (date, food_id, quantity, kcal, protein, carbs, fat)"
                " VALUES (?, ?, ?, ?, ?, ?, ?)",
                (date, food_id, quantity, m.kcal, m.protein, m.carbs, m.fat),
            )
        return cur.lastrowid

    def log_meal(self, key: str, date: str) -> list[int]:
        ids = []
        for food, qty in self.get_meal_components(key):
            ids.append(self.log_food(food.id, qty, date))
        return ids

    def update_log_entry(self, entry_id: int, quantity: float) -> None:
        if quantity <= 0:
            raise ValueError("quantity must be positive")
        row = self.conn.execute(
            "SELECT food_id FROM log_entries WHERE id = ?", (entry_id,)
        ).fetchone()
        if row is None:
            raise ValueError(f"no log entry with id {entry_id}")
        food = self.get_food_by_id(row["food_id"])
        m = compute_macros(food, quantity)
        with self.conn:
            self.conn.execute(
                "UPDATE log_entries SET quantity = ?, kcal = ?, protein = ?,"
                " carbs = ?, fat = ? WHERE id = ?",
                (quantity, m.kcal, m.protein, m.carbs, m.fat, entry_id),
            )

    def remove_log_entry(self, entry_id: int) -> None:
        with self.conn:
            self.conn.execute("DELETE FROM log_entries WHERE id = ?", (entry_id,))

    def get_log_entries(self, date: str) -> list[sqlite3.Row]:
        return self.conn.execute(
            "SELECT le.*, f.name AS food_name, f.unit_name AS unit_name"
            " FROM log_entries le JOIN foods f ON f.id = le.food_id"
            " WHERE date = ? ORDER BY le.id",
            (date,),
        ).fetchall()

    def totals_for_date(self, date: str) -> Macros:
        row = self.conn.execute(
            "SELECT COALESCE(SUM(kcal),0) k, COALESCE(SUM(protein),0) p,"
            " COALESCE(SUM(carbs),0) c, COALESCE(SUM(fat),0) ft"
            " FROM log_entries WHERE date = ?",
            (date,),
        ).fetchone()
        return Macros(row["k"], row["p"], row["c"], row["ft"])

    def daily_totals(self, start_date: str, end_date: str) -> dict[str, Macros]:
        rows = self.conn.execute(
            "SELECT date, SUM(kcal) k, SUM(protein) p, SUM(carbs) c, SUM(fat) ft"
            " FROM log_entries WHERE date BETWEEN ? AND ? GROUP BY date",
            (start_date, end_date),
        ).fetchall()
        return {r["date"]: Macros(r["k"], r["p"], r["c"], r["ft"]) for r in rows}

    # -- weight ------------------------------------------------------------
    def add_weight(self, weight_kg: float, date: str) -> None:
        if weight_kg <= 0:
            raise ValueError("weight must be positive")
        with self.conn:
            self.conn.execute(
                "INSERT INTO weight_entries (date, weight_kg) VALUES (?, ?)"
                " ON CONFLICT(date) DO UPDATE SET weight_kg = excluded.weight_kg",
                (date, weight_kg),
            )

    def get_weights_since(self, since_date: str) -> list[tuple[str, float]]:
        rows = self.conn.execute(
            "SELECT date, weight_kg FROM weight_entries WHERE date >= ? ORDER BY date",
            (since_date,),
        ).fetchall()
        return [(r["date"], r["weight_kg"]) for r in rows]

    # -- settings / targets ------------------------------------------------
    def get_targets(self) -> dict[str, float]:
        rows = self.conn.execute("SELECT key, value FROM settings").fetchall()
        targets = dict(DEFAULT_TARGETS)
        targets.update({r["key"]: r["value"] for r in rows})
        return targets

    def set_target(self, key: str, value: float) -> None:
        with self.conn:
            self.conn.execute(
                "INSERT INTO settings (key, value) VALUES (?, ?)"
                " ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                (key, value),
            )

    # -- grocery -----------------------------------------------------------
    def grocery_ingredients(self, days: int) -> list[tuple[str, float, str]]:
        """Total quantity of each food across all meals for `days` days.

        Returns (food_name, total_quantity, unit_name).
        """
        totals: dict[str, list] = {}
        for key, _name in self.list_meals():
            for food, qty in self.get_meal_components(key):
                entry = totals.setdefault(food.name, [0.0, food.unit_name])
                entry[0] += qty * days
        return sorted((n, v[0], v[1]) for n, v in totals.items())

    @staticmethod
    def grocery_cost_estimate(days: int) -> tuple[list[tuple[str, str, float]], float]:
        """Scale the weekly reference table to `days` days."""
        factor = days / 7.0
        items = [(name, qty, cost * factor) for name, qty, cost in GROCERY_PRICES]
        total = sum(c for _, _, c in items)
        return items, total
