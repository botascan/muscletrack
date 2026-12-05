"""Tests for Rich report rendering."""

import io

import pytest
from rich.console import Console

from muscletrack import reports
from muscletrack.db import Database


@pytest.fixture
def db():
    database = Database(path=":memory:")
    yield database
    database.close()


@pytest.fixture
def capture_console(monkeypatch):
    buf = io.StringIO()
    test_console = Console(file=buf, force_terminal=False, width=100)
    monkeypatch.setattr(reports, "console", test_console)
    return buf


def test_render_today_shows_totals_and_entries(db, capture_console):
    oats = db.get_food_by_name("Oats (dry)")
    db.log_food(oats.id, 80, "2026-06-20")
    reports.render_today(db, "2026-06-20")
    out = capture_console.getvalue()
    assert "Today — 2026-06-20" in out
    assert "Oats (dry) 80g" in out
    assert "300 kcal" in out


def test_render_week_averages_over_logged_days_only(db, capture_console):
    oats = db.get_food_by_name("Oats (dry)")
    # Log 2 days of 800g oats -> 3000 kcal each day -> avg/day should be 3000, not 857
    db.log_food(oats.id, 800, "2026-06-19")
    db.log_food(oats.id, 800, "2026-06-20")
    reports.render_week(db, "2026-06-20")
    out = capture_console.getvalue()
    assert "2/7 logged days" in out
    assert "3000" in out


def test_render_week_empty(db, capture_console):
    reports.render_week(db, "2026-06-20")
    assert "No food entries logged" in capture_console.getvalue()


def test_render_weight_trend_requires_minimum_span(db, capture_console):
    db.add_weight(76.0, "2026-06-19")
    db.add_weight(76.5, "2026-06-20")  # only 1 day span
    reports.render_weight_trend(db, "2026-06-20")
    out = capture_console.getvalue()
    assert "need ≥5 days span" in out


def test_render_weight_trend_normal(db, capture_console):
    db.add_weight(76.0, "2026-06-07")
    db.add_weight(76.6, "2026-06-20")
    reports.render_weight_trend(db, "2026-06-20")
    out = capture_console.getvalue()
    assert "Trailing 2-week rate:" in out
    assert "On track" in out


def test_render_history_and_grocery(db, capture_console):
    reports.render_history(db, "2026-06-20", days=3)
    reports.render_grocery(db, days=7)
    out = capture_console.getvalue()
    assert "Daily totals — last 3 days" in out
    assert "Grocery list — 7 days" in out
    assert "TOTAL" in out
