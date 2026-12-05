"""Command-line interface (click) plus an interactive menu fallback.

Entry point: main() — wired up by pyproject.toml console_scripts.
"""

from __future__ import annotations

from datetime import datetime

import click

from . import __version__, reports
from .db import Database, FoodNotFound, MealNotFound


def today_str() -> str:
    return datetime.now().date().isoformat()


def validate_date(ctx, param, value):
    if value is None:
        return today_str()
    try:
        datetime.strptime(value, "%Y-%m-%d")
    except ValueError:
        raise click.BadParameter("date must be YYYY-MM-DD")
    return value


def _parse_date_arg(value: str) -> str:
    try:
        datetime.strptime(value, "%Y-%m-%d")
    except ValueError:
        raise click.BadParameter("date must be YYYY-MM-DD")
    return value


date_option = click.option("--date", "date", callback=validate_date, default=None,
                           help="Target date (YYYY-MM-DD). Defaults to today.")


def get_db(ctx) -> Database:
    return ctx.obj["db"]


def _meal_keys(db: Database) -> list[str]:
    return [k for k, _ in db.list_meals()]


# ---------------------------------------------------------------------------
# Root group
# ---------------------------------------------------------------------------
@click.group(invoke_without_command=True)
@click.version_option(__version__, prog_name="muscletrack")
@click.pass_context
def cli(ctx):
    """Muscle Gain Tracker — log food & weight, hit your bulk targets."""
    ctx.ensure_object(dict)
    db = Database()
    ctx.obj["db"] = db
    ctx.call_on_close(db.close)
    if ctx.invoked_subcommand is None:
        interactive_menu(db)


# ---------------------------------------------------------------------------
# log
# ---------------------------------------------------------------------------
@cli.command()
@click.argument("target")
@click.argument("value", required=False)
@date_option
@click.pass_context
def log(ctx, target, value, date):
    """Log a food (`log <food> <grams|units>`) or a quick meal (`log meal <name>`)."""
    db = get_db(ctx)
    if target.lower() == "meal":
        keys = _meal_keys(db)
        if value is None:
            raise click.BadParameter("specify a meal: " + ", ".join(keys))
        try:
            db.log_meal(value.lower(), date)
        except MealNotFound:
            raise click.ClickException(
                f"unknown meal {value!r}; choose from {', '.join(keys)}")
        click.echo(f"Logged meal '{value}' for {date}.")
        reports.render_today(db, date)
        return

    if value is None:
        raise click.BadParameter("quantity required: `log <food> <quantity>`")
    try:
        quantity = float(value)
    except ValueError:
        raise click.BadParameter("quantity must be a number")
    if quantity <= 0:
        raise click.BadParameter("quantity must be positive")
    try:
        food = db.resolve_food(target)
    except FoodNotFound as e:
        raise click.ClickException(str(e))
    db.log_food(food.id, quantity, date)
    unit = "g" if food.basis == "100g" else f" {food.unit_name}"
    click.echo(f"Logged {quantity:g}{unit} {food.name} for {date}.")
    reports.render_today(db, date)


@cli.command()
@click.argument("from_date")
@date_option
@click.pass_context
def copy(ctx, from_date, date):
    """Copy all logged food entries from FROM_DATE to --date (default: today)."""
    _parse_date_arg(from_date)
    db = get_db(ctx)
    try:
        count = db.copy_day(from_date, date)
    except ValueError as e:
        raise click.ClickException(str(e))
    if count == 0:
        click.echo(f"No entries found on {from_date}.")
        return
    click.echo(f"Copied {count} entry/entries from {from_date} to {date}.")
    reports.render_today(db, date)


# ---------------------------------------------------------------------------
# today
# ---------------------------------------------------------------------------
@cli.command()
@date_option
@click.pass_context
def today(ctx, date):
    """Show today's totals vs target."""
    reports.render_today(get_db(ctx), date)


# ---------------------------------------------------------------------------
# entry (edit/remove a logged item)
# ---------------------------------------------------------------------------
@cli.group()
def entry():
    """Edit or remove a logged entry (see ids in `today`)."""


@entry.command("remove")
@click.argument("entry_id", type=int)
@click.pass_context
def entry_remove(ctx, entry_id):
    try:
        get_db(ctx).remove_log_entry(entry_id)
    except ValueError as e:
        raise click.ClickException(str(e))
    click.echo(f"Removed entry {entry_id}.")


@entry.command("edit")
@click.argument("entry_id", type=int)
@click.argument("quantity", type=float)
@click.pass_context
def entry_edit(ctx, entry_id, quantity):
    try:
        get_db(ctx).update_log_entry(entry_id, quantity)
    except ValueError as e:
        raise click.ClickException(str(e))
    click.echo(f"Updated entry {entry_id} to {quantity:g}.")


# ---------------------------------------------------------------------------
# weight
# ---------------------------------------------------------------------------
@cli.group()
def weight():
    """Body-weight logging and trend."""


@weight.command("log")
@click.argument("kg", type=float)
@date_option
@click.pass_context
def weight_log(ctx, kg, date):
    if kg <= 0:
        raise click.BadParameter("weight must be positive")
    get_db(ctx).add_weight(kg, date)
    click.echo(f"Logged weight {kg:g} kg for {date}.")


@weight.command("list")
@click.option("--limit", type=int, default=30, help="Max entries to show (default 30).")
@click.pass_context
def weight_list(ctx, limit):
    if limit <= 0:
        raise click.BadParameter("limit must be positive")
    rows = get_db(ctx).list_weights(limit=limit)
    if not rows:
        click.echo("No weight entries logged.")
        return
    for d, w in rows:
        click.echo(f"  {d}: {w:.1f} kg")


@weight.command("remove")
@click.argument("date")
@click.pass_context
def weight_remove(ctx, date):
    _parse_date_arg(date)
    try:
        get_db(ctx).delete_weight(date)
    except ValueError as e:
        raise click.ClickException(str(e))
    click.echo(f"Removed weight entry for {date}.")


@weight.command("trend")
@click.pass_context
def weight_trend(ctx):
    reports.render_weight_trend(get_db(ctx), today_str())


# ---------------------------------------------------------------------------
# report
# ---------------------------------------------------------------------------
@cli.group()
def report():
    """Weekly average and history reports."""


@report.command("week")
@click.pass_context
def report_week(ctx):
    reports.render_week(get_db(ctx), today_str())


@report.command("history")
@click.option("--days", type=int, default=14, help="Number of days (default 14).")
@click.pass_context
def report_history(ctx, days):
    if days <= 0:
        raise click.BadParameter("days must be positive")
    reports.render_history(get_db(ctx), today_str(), days)


# ---------------------------------------------------------------------------
# food
# ---------------------------------------------------------------------------
@cli.group()
def food():
    """Manage the food database."""


@food.command("list")
@click.pass_context
def food_list(ctx):
    from rich.table import Table
    db = get_db(ctx)
    table = Table(title="Foods")
    for col in ("id", "Name", "Basis", "kcal", "P", "C", "F"):
        table.add_column(col)
    for f in db.list_foods():
        per = "100g" if f.basis == "100g" else f"1 {f.unit_name}"
        table.add_row(str(f.id), f.name, per, f"{f.kcal:g}", f"{f.protein:g}",
                      f"{f.carbs:g}", f"{f.fat:g}")
    reports.console.print(table)


@food.command("search")
@click.argument("query")
@click.pass_context
def food_search(ctx, query):
    db = get_db(ctx)
    matches = db.search_foods(query)
    if not matches:
        click.echo(f"No foods matching {query!r}.")
        return
    for f in matches:
        per = "100g" if f.basis == "100g" else f"1 {f.unit_name}"
        click.echo(f"  [{f.id}] {f.name} ({f.kcal:g} kcal /{per})")


@food.command("add")
@click.option("--name", prompt=True)
@click.option("--kcal", type=float, prompt="kcal")
@click.option("--protein", type=float, prompt="protein (g)")
@click.option("--carbs", type=float, prompt="carbs (g)")
@click.option("--fat", type=float, prompt="fat (g)")
@click.option("--basis", type=click.Choice(["100g", "unit"]), default="100g",
              prompt="basis (100g/unit)")
@click.option("--unit-name", default="g", prompt="unit name (g/egg/slice/tbsp)")
@click.pass_context
def food_add(ctx, name, kcal, protein, carbs, fat, basis, unit_name):
    try:
        f = get_db(ctx).add_food(name, kcal, protein, carbs, fat, basis, unit_name)
    except ValueError as e:
        raise click.ClickException(str(e))
    click.echo(f"Added food '{f.name}' (id {f.id}).")


@food.command("edit")
@click.argument("food_id", type=int)
@click.option("--name")
@click.option("--kcal", type=float)
@click.option("--protein", type=float)
@click.option("--carbs", type=float)
@click.option("--fat", type=float)
@click.option("--basis", type=click.Choice(["100g", "unit"]))
@click.option("--unit-name")
@click.pass_context
def food_edit(ctx, food_id, name, kcal, protein, carbs, fat, basis, unit_name):
    try:
        f = get_db(ctx).update_food(
            food_id,
            name=name,
            kcal=kcal,
            protein=protein,
            carbs=carbs,
            fat=fat,
            basis=basis,
            unit_name=unit_name,
        )
    except (FoodNotFound, ValueError) as e:
        raise click.ClickException(str(e))
    click.echo(f"Updated food '{f.name}' (id {f.id}).")


@food.command("delete")
@click.argument("food_id", type=int)
@click.confirmation_option(prompt="Delete this food?")
@click.pass_context
def food_delete(ctx, food_id):
    try:
        get_db(ctx).delete_food(food_id)
    except FoodNotFound as e:
        raise click.ClickException(str(e))
    click.echo(f"Deleted food {food_id}.")


# ---------------------------------------------------------------------------
# grocery
# ---------------------------------------------------------------------------
@cli.group()
def grocery():
    """Shopping list helper."""


@grocery.command("list")
@click.option("--days", type=int, default=7, help="Number of days (default 7).")
@click.pass_context
def grocery_list(ctx, days):
    if days <= 0:
        raise click.BadParameter("days must be positive")
    reports.render_grocery(get_db(ctx), days)


# ---------------------------------------------------------------------------
# target
# ---------------------------------------------------------------------------
@cli.group()
def target():
    """View or change nutrition targets."""


@target.command("show")
@click.pass_context
def target_show(ctx):
    from .models import carbs_target
    t = get_db(ctx).get_targets()
    click.echo(f"Calories: {t['calories']:.0f} ({t['calories_min']:.0f}-{t['calories_max']:.0f})")
    click.echo(f"Protein:  {t['protein']:.0f} ({t['protein_min']:.0f}-{t['protein_max']:.0f})")
    click.echo(f"Fat:      {t['fat']:.0f} ({t['fat_min']:.0f}-{t['fat_max']:.0f})")
    click.echo(f"Carbs:    {carbs_target(t):.0f} (derived)")


@target.command("set")
@click.argument("key")
@click.argument("value", type=float)
@click.pass_context
def target_set(ctx, key, value):
    """Set a target, e.g. `target set calories 3300`."""
    try:
        get_db(ctx).set_target(key, value)
    except ValueError as e:
        raise click.BadParameter(str(e))
    click.echo(f"Set {key} = {value:g}.")


# ---------------------------------------------------------------------------
# Interactive menu
# ---------------------------------------------------------------------------
def interactive_menu(db: Database) -> None:
    actions = {
        "1": "Log a quick meal",
        "2": "Log a food by name",
        "3": "Show today's summary",
        "4": "Log weight",
        "5": "Weight trend",
        "6": "Weekly report",
        "7": "History",
        "8": "Grocery list",
        "9": "Search foods",
        "0": "Quit",
    }
    while True:
        click.echo("\n=== Muscle Gain Tracker ===")
        for k, v in actions.items():
            click.echo(f"  {k}. {v}")
        choice = click.prompt("Choose", default="0").strip()
        if choice == "0":
            break
        try:
            _menu_dispatch(db, choice)
        except (click.ClickException, FoodNotFound, MealNotFound, ValueError) as e:
            click.echo(f"! {e}")


def _menu_dispatch(db: Database, choice: str) -> None:
    if choice == "1":
        click.echo("Meals: " + ", ".join(_meal_keys(db)))
        key = click.prompt("Meal").strip().lower()
        db.log_meal(key, today_str())
        reports.render_today(db, today_str())
    elif choice == "2":
        name = click.prompt("Food name").strip()
        qty = click.prompt("Quantity (g or units)", type=float)
        food = db.resolve_food(name)
        db.log_food(food.id, qty, today_str())
        reports.render_today(db, today_str())
    elif choice == "3":
        reports.render_today(db, today_str())
    elif choice == "4":
        kg = click.prompt("Weight (kg)", type=float)
        db.add_weight(kg, today_str())
        click.echo("Logged.")
    elif choice == "5":
        reports.render_weight_trend(db, today_str())
    elif choice == "6":
        reports.render_week(db, today_str())
    elif choice == "7":
        days = click.prompt("Days", type=int, default=14)
        reports.render_history(db, today_str(), days)
    elif choice == "8":
        days = click.prompt("Days", type=int, default=7)
        reports.render_grocery(db, days)
    elif choice == "9":
        q = click.prompt("Search").strip()
        for f in db.search_foods(q):
            click.echo(f"  [{f.id}] {f.name}")
    else:
        click.echo("Unknown choice.")


def main() -> None:
    cli(obj={})


if __name__ == "__main__":
    main()
