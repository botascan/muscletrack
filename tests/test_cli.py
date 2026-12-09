"""Integration tests for Click CLI commands."""

import pytest
from click.testing import CliRunner

from muscletrack.cli import cli


@pytest.fixture
def runner(tmp_path, monkeypatch):
    db_path = tmp_path / "cli_test.db"
    monkeypatch.setenv("MUSCLETRACK_DB", str(db_path))
    return CliRunner()


def test_cli_log_food_meal_copy_and_entry_lifecycle(runner):
    res = runner.invoke(cli, ["log", "oats", "80", "--date", "2026-06-19"])
    assert res.exit_code == 0, res.output
    assert "Logged 80g Oats (dry) for 2026-06-19." in res.output

    res = runner.invoke(cli, ["log", "meal", "snack", "--date", "2026-06-19"])
    assert res.exit_code == 0, res.output
    assert "Logged meal 'snack'" in res.output

    res = runner.invoke(cli, ["copy", "2026-06-19", "--date", "2026-06-20"])
    assert res.exit_code == 0, res.output
    assert "Copied 3 entry/entries from 2026-06-19 to 2026-06-20." in res.output

    res = runner.invoke(cli, ["entry", "edit", "1", "100"])
    assert res.exit_code == 0, res.output
    assert "Updated entry 1 to 100." in res.output

    res = runner.invoke(cli, ["entry", "remove", "1"])
    assert res.exit_code == 0, res.output
    assert "Removed entry 1." in res.output

    res = runner.invoke(cli, ["entry", "remove", "9999"])
    assert res.exit_code != 0
    assert "no log entry" in res.output


def test_cli_food_crud_and_validation(runner):
    res = runner.invoke(
        cli,
        [
            "food",
            "add",
            "--name",
            "Protein Bar",
            "--kcal",
            "210",
            "--protein",
            "20",
            "--carbs",
            "22",
            "--fat",
            "7",
            "--basis",
            "unit",
            "--unit-name",
            "bar",
        ],
    )
    assert res.exit_code == 0, res.output
    assert "Added food 'Protein Bar'" in res.output

    # Duplicate name should fail cleanly without raw traceback
    res_dup = runner.invoke(
        cli,
        [
            "food",
            "add",
            "--name",
            "Protein Bar",
            "--kcal",
            "210",
            "--protein",
            "20",
            "--carbs",
            "22",
            "--fat",
            "7",
            "--basis",
            "unit",
            "--unit-name",
            "bar",
        ],
    )
    assert res_dup.exit_code != 0
    assert "already exists" in res_dup.output

    # Log the custom food, then delete it — deletion should succeed cleanly
    res_log = runner.invoke(cli, ["log", "Protein Bar", "1", "--date", "2026-06-20"])
    assert res_log.exit_code == 0, res_log.output

    res_del = runner.invoke(cli, ["food", "delete", "17", "--yes"])
    assert res_del.exit_code == 0, res_del.output
    assert "Deleted food 17." in res_del.output

    res_today = runner.invoke(cli, ["today", "--date", "2026-06-20"])
    assert res_today.exit_code == 0, res_today.output
    assert "Protein Bar" in res_today.output


def test_cli_weight_and_target_commands(runner):
    res = runner.invoke(cli, ["weight", "log", "76.4", "--date", "2026-06-20"])
    assert res.exit_code == 0, res.output

    res = runner.invoke(cli, ["weight", "list"])
    assert res.exit_code == 0, res.output
    assert "2026-06-20: 76.4 kg" in res.output

    res = runner.invoke(cli, ["weight", "remove", "2026-06-20"])
    assert res.exit_code == 0, res.output
    assert "Removed weight entry for 2026-06-20." in res.output

    res = runner.invoke(cli, ["target", "set", "calories", "3300"])
    assert res.exit_code == 0, res.output
    assert "Set calories = 3300." in res.output

    res_bad = runner.invoke(cli, ["target", "set", "calories", "-10"])
    assert res_bad.exit_code != 0

    res_show = runner.invoke(cli, ["target", "show"])
    assert res_show.exit_code == 0, res_show.output
    assert "Calories: 3300" in res_show.output
