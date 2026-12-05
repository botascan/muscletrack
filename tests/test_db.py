"""Tests for SQLite persistence, validation, and schema migrations."""

import sqlite3

import pytest

from muscletrack.db import Database, FoodNotFound


@pytest.fixture
def db():
    database = Database(path=":memory:")
    yield database
    database.close()


def test_add_food_duplicate_raises_value_error(db):
    with pytest.raises(ValueError, match="already exists"):
        db.add_food("Oats (dry)", 375, 13, 60, 7)


def test_add_food_empty_name_raises(db):
    with pytest.raises(ValueError, match="empty"):
        db.add_food("   ", 100, 10, 10, 5)


def test_update_food_validates_negative_and_duplicate(db):
    oats = db.get_food_by_name("Oats (dry)")
    with pytest.raises(ValueError, match="negative"):
        db.update_food(oats.id, kcal=-10)
    with pytest.raises(ValueError, match="already exists"):
        db.update_food(oats.id, name="Banana")

    updated = db.update_food(oats.id, basis="unit", unit_name="scoop", kcal=150)
    assert updated.basis == "unit"
    assert updated.unit_name == "scoop"
    assert updated.kcal == pytest.approx(150.0)


def test_delete_logged_food_preserves_history_and_allows_entry_edit(db):
    food = db.add_food("Temp Whey", 400, 80, 5, 6, basis="100g", unit_name="g")
    entry_id = db.log_food(food.id, 50, "2026-06-20")

    db.delete_food(food.id)

    with pytest.raises(FoodNotFound):
        db.get_food_by_id(food.id)

    entries = db.get_log_entries("2026-06-20")
    assert len(entries) == 1
    assert entries[0]["food_name"] == "Temp Whey"
    assert entries[0]["kcal"] == pytest.approx(200.0)

    db.update_log_entry(entry_id, 100)
    totals = db.totals_for_date("2026-06-20")
    assert totals.kcal == pytest.approx(400.0)
    assert totals.protein == pytest.approx(80.0)


def test_delete_missing_food_raises(db):
    with pytest.raises(FoodNotFound):
        db.delete_food(99999)


def test_remove_missing_log_entry_raises(db):
    with pytest.raises(ValueError, match="no log entry"):
        db.remove_log_entry(99999)


def test_copy_day_copies_entries_and_rejects_same_date(db):
    oats = db.get_food_by_name("Oats (dry)")
    db.log_food(oats.id, 80, "2026-06-19")
    assert db.copy_day("2026-06-19", "2026-06-20") == 1
    assert db.totals_for_date("2026-06-20").kcal == pytest.approx(300.0)

    with pytest.raises(ValueError, match="differ"):
        db.copy_day("2026-06-19", "2026-06-19")


def test_weight_list_and_delete(db):
    db.add_weight(75.0, "2026-06-18")
    db.add_weight(75.3, "2026-06-19")
    assert db.list_weights() == [("2026-06-19", 75.3), ("2026-06-18", 75.0)]

    db.delete_weight("2026-06-18")
    assert db.list_weights() == [("2026-06-19", 75.3)]
    with pytest.raises(ValueError, match="no weight entry"):
        db.delete_weight("2026-06-18")


def test_set_target_validation(db):
    with pytest.raises(ValueError, match="key must be"):
        db.set_target("bogus", 100)
    with pytest.raises(ValueError, match="negative"):
        db.set_target("calories", -50)


def test_migration_from_v0_schema(tmp_path):
    db_file = tmp_path / "v0.db"
    conn = sqlite3.connect(db_file)
    conn.executescript(
        """
        CREATE TABLE foods (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            kcal REAL NOT NULL,
            protein REAL NOT NULL,
            carbs REAL NOT NULL,
            fat REAL NOT NULL,
            basis TEXT NOT NULL DEFAULT '100g',
            unit_name TEXT NOT NULL DEFAULT 'g'
        );
        CREATE TABLE meals (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            key TEXT NOT NULL UNIQUE,
            name TEXT NOT NULL
        );
        CREATE TABLE meal_components (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            meal_id INTEGER NOT NULL REFERENCES meals(id) ON DELETE CASCADE,
            food_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
            quantity REAL NOT NULL
        );
        CREATE TABLE log_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL,
            food_id INTEGER NOT NULL REFERENCES foods(id),
            quantity REAL NOT NULL,
            kcal REAL NOT NULL,
            protein REAL NOT NULL,
            carbs REAL NOT NULL,
            fat REAL NOT NULL
        );
        CREATE TABLE weight_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL UNIQUE,
            weight_kg REAL NOT NULL
        );
        CREATE TABLE settings (
            key TEXT PRIMARY KEY,
            value REAL NOT NULL
        );
        INSERT INTO foods (name, kcal, protein, carbs, fat, basis, unit_name)
        VALUES ('Legacy Oats', 375, 13, 60, 7, '100g', 'g');
        INSERT INTO log_entries (date, food_id, quantity, kcal, protein, carbs, fat)
        VALUES ('2026-06-01', 1, 100, 375, 13, 60, 7);
        """
    )
    conn.commit()
    conn.close()

    migrated = Database(path=db_file)
    try:
        version = migrated.conn.execute("PRAGMA user_version").fetchone()[0]
        assert version == 1
        migrated.delete_food(1)
        entries = migrated.get_log_entries("2026-06-01")
        assert len(entries) == 1
        assert entries[0]["food_name"] == "Legacy Oats"
        assert entries[0]["unit_name"] == "g"
    finally:
        migrated.close()
