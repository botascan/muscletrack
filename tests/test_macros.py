"""Unit tests for macro and weight-trend calculation logic."""

import pytest

from muscletrack.db import Database
from muscletrack.models import (
    DEFAULT_TARGETS,
    Food,
    Macros,
    carbs_target,
    compute_macros,
    gain_rate_message,
    progress_bar,
    scale_factor,
    status_symbol,
    weekly_gain_rate,
)


def make_food(**kw):
    base = {"id": 1, "name": "x", "kcal": 100, "protein": 10, "carbs": 20, "fat": 5,
            "basis": "100g", "unit_name": "g"}
    base.update(kw)
    return Food(**base)


# --- scale_factor / compute_macros ----------------------------------------
def test_scale_factor_per_100g():
    assert scale_factor("100g", 150) == 1.5
    assert scale_factor("100g", 100) == 1.0


def test_scale_factor_per_unit():
    assert scale_factor("unit", 2) == 2


def test_scale_factor_negative_raises():
    with pytest.raises(ValueError):
        scale_factor("100g", -1)


def test_compute_macros_per_100g():
    food = make_food(kcal=375, protein=13, carbs=60, fat=7)  # oats
    m = compute_macros(food, 80)  # 80g
    assert m.kcal == pytest.approx(300.0)
    assert m.protein == pytest.approx(10.4)
    assert m.carbs == pytest.approx(48.0)
    assert m.fat == pytest.approx(5.6)


def test_compute_macros_per_unit():
    egg = make_food(kcal=78, protein=6.5, carbs=0.5, fat=5.5, basis="unit",
                    unit_name="egg")
    m = compute_macros(egg, 2)
    assert m.kcal == pytest.approx(156.0)
    assert m.protein == pytest.approx(13.0)


def test_macros_addition():
    a = Macros(100, 10, 20, 5)
    b = Macros(50, 5, 10, 2)
    s = a + b
    assert (s.kcal, s.protein, s.carbs, s.fat) == (150, 15, 30, 7)


# --- carbs target ----------------------------------------------------------
def test_carbs_target_default():
    # 3200 - 155*4 - 95*9 = 3200 - 620 - 855 = 1725 kcal / 4 = 431.25 g
    ct = carbs_target(DEFAULT_TARGETS)
    assert ct == pytest.approx(431.25)


def test_carbs_target_never_negative():
    t = {"calories": 500, "protein": 200, "fat": 200}
    assert carbs_target(t) == 0.0


# --- status symbol ---------------------------------------------------------
def test_status_within_range():
    assert status_symbol(155, 150, 160) == "✅"


def test_status_close_warns():
    assert status_symbol(149, 150, 160) == "⚠️"  # within 10% of span (1 <= 1)


def test_status_far_fails():
    assert status_symbol(100, 150, 160) == "❌"


# --- progress bar ----------------------------------------------------------
def test_progress_bar_half():
    assert progress_bar(50, 100, width=10) == "[█████░░░░░]"


def test_progress_bar_caps_at_full():
    assert progress_bar(200, 100, width=10) == "[██████████]"


def test_progress_bar_zero_target():
    assert progress_bar(10, 0, width=4) == "[░░░░]"


# --- weight trend ----------------------------------------------------------
def test_weekly_gain_rate_linear():
    # +0.5 kg over 14 days -> 0.25 kg/week
    points = [(0, 76.0), (14, 76.5)]
    assert weekly_gain_rate(points) == pytest.approx(0.25)


def test_weekly_gain_rate_steeper():
    points = [(0, 76.0), (7, 76.7)]  # 0.7 kg/week
    assert weekly_gain_rate(points) == pytest.approx(0.7)


def test_weekly_gain_rate_single_point():
    assert weekly_gain_rate([(0, 76.0)]) == 0.0


def test_gain_rate_messages():
    assert "low" in gain_rate_message(0.1).lower()
    assert "high" in gain_rate_message(0.8).lower()
    assert "track" in gain_rate_message(0.35).lower()


# --- db integration (in-memory) -------------------------------------------
@pytest.fixture
def db():
    database = Database(path=":memory:")
    yield database
    database.close()


def test_seed_populates_foods(db):
    assert len(db.list_foods()) == 16


def test_log_food_updates_totals(db):
    oats = db.get_food_by_name("Oats (dry)")
    db.log_food(oats.id, 80, "2026-06-20")
    totals = db.totals_for_date("2026-06-20")
    assert totals.kcal == pytest.approx(300.0)


def test_log_meal_breakfast(db):
    db.log_meal("breakfast", "2026-06-20")
    totals = db.totals_for_date("2026-06-20")
    # 80g oats + 500g milk + 118g banana + 16g peanut butter
    expected = 375 * 0.8 + 64 * 5.0 + 89 * 1.18 + 588 * 0.16
    assert totals.kcal == pytest.approx(expected)


def test_log_negative_quantity_raises(db):
    oats = db.get_food_by_name("Oats (dry)")
    with pytest.raises(ValueError):
        db.log_food(oats.id, -5, "2026-06-20")


def test_weight_upsert(db):
    db.add_weight(76.0, "2026-06-20")
    db.add_weight(76.2, "2026-06-20")  # same day overwrites
    rows = db.get_weights_since("2026-06-01")
    assert rows == [("2026-06-20", 76.2)]


def test_resolve_food_partial(db):
    f = db.resolve_food("oats")
    assert f.name == "Oats (dry)"


def test_grocery_ingredients_scale(db):
    one_day = {n: q for n, q, _ in db.grocery_ingredients(1)}
    seven_day = {n: q for n, q, _ in db.grocery_ingredients(7)}
    for name, qty in one_day.items():
        assert seven_day[name] == pytest.approx(qty * 7)
