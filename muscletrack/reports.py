"""Rendering of summaries and reports with rich.

Callers: cli.py. All date strings are YYYY-MM-DD.
"""

from __future__ import annotations

from datetime import date, datetime, timedelta

from rich.console import Console
from rich.panel import Panel
from rich.table import Table

from .db import Database
from .models import (
    Macros,
    carbs_target,
    gain_rate_message,
    progress_bar,
    status_symbol,
    weekly_gain_rate,
)

console = Console()


def _parse(d: str) -> date:
    return datetime.strptime(d, "%Y-%m-%d").date()


def _macro_line(label: str, value: float, target: float, low: float, high: float,
                unit: str = "g") -> str:
    sym = status_symbol(value, low, high)
    bar = progress_bar(value, target)
    remaining = target - value
    return (
        f"{label:<9} {bar} {value:6.0f}/{target:<5.0f}{unit}  "
        f"remaining {remaining:+6.0f}{unit}  {sym}"
    )


def render_today(db: Database, day: str) -> None:
    t = db.get_targets()
    totals = db.totals_for_date(day)
    ct = carbs_target(t)

    lines = [
        _macro_line("Calories", totals.kcal, t["calories"], t["calories_min"],
                    t["calories_max"], unit="kcal"),
        _macro_line("Protein", totals.protein, t["protein"], t["protein_min"],
                    t["protein_max"]),
        _macro_line("Fat", totals.fat, t["fat"], t["fat_min"], t["fat_max"]),
        # carbs target is derived; band ±15% as a soft guide.
        _macro_line("Carbs", totals.carbs, ct, ct * 0.85, ct * 1.15),
    ]

    entries = db.get_log_entries(day)
    body = "\n".join(lines)
    if entries:
        body += "\n\n[dim]Logged entries:[/dim]\n"
        for e in entries:
            qty = e["quantity"]
            if e["unit_name"] == "g":
                qlabel = f"{qty:g}g"
            else:
                qlabel = f"{qty:g} {e['unit_name']}"
            body += (
                f"  [{e['id']}] {e['food_name']} {qlabel} "
                f"→ {e['kcal']:.0f} kcal, {e['protein']:.0f}P\n"
            )
    console.print(Panel(body.rstrip(), title=f"Today — {day}", expand=False))


def render_week(db: Database, today: str) -> None:
    end = _parse(today)
    start = end - timedelta(days=6)
    totals = db.daily_totals(start.isoformat(), end.isoformat())
    logged_days = len(totals)
    if logged_days == 0:
        console.print(
            f"[yellow]No food entries logged in the last 7 days ({start} → {end}).[/yellow]"
        )
        return
    summed = Macros(0, 0, 0, 0)
    for m in totals.values():
        summed = summed + m
    avg = Macros(
        summed.kcal / logged_days,
        summed.protein / logged_days,
        summed.carbs / logged_days,
        summed.fat / logged_days,
    )
    t = db.get_targets()
    ct = carbs_target(t)

    table = Table(title=f"Weekly average ({logged_days}/7 logged days, {start} → {end})")
    table.add_column("Macro")
    table.add_column("Avg/day", justify="right")
    table.add_column("Target", justify="right")
    table.add_column("", justify="center")
    table.add_row("Calories", f"{avg.kcal:.0f}", f"{t['calories']:.0f}",
                  status_symbol(avg.kcal, t["calories_min"], t["calories_max"]))
    table.add_row("Protein", f"{avg.protein:.0f}", f"{t['protein']:.0f}",
                  status_symbol(avg.protein, t["protein_min"], t["protein_max"]))
    table.add_row("Carbs", f"{avg.carbs:.0f}", f"{ct:.0f}",
                  status_symbol(avg.carbs, ct * 0.85, ct * 1.15))
    table.add_row("Fat", f"{avg.fat:.0f}", f"{t['fat']:.0f}",
                  status_symbol(avg.fat, t["fat_min"], t["fat_max"]))
    console.print(table)


def render_history(db: Database, today: str, days: int) -> None:
    end = _parse(today)
    start = end - timedelta(days=days - 1)
    totals = db.daily_totals(start.isoformat(), end.isoformat())

    table = Table(title=f"Daily totals — last {days} days")
    table.add_column("Date")
    for col in ("kcal", "Protein", "Carbs", "Fat"):
        table.add_column(col, justify="right")
    for i in range(days):
        d = (start + timedelta(days=i)).isoformat()
        m = totals.get(d)
        if m is None:
            table.add_row(d, "-", "-", "-", "-")
        else:
            table.add_row(d, f"{m.kcal:.0f}", f"{m.protein:.0f}",
                          f"{m.carbs:.0f}", f"{m.fat:.0f}")
    console.print(table)


def render_weight_trend(db: Database, today: str) -> None:
    end = _parse(today)
    four_weeks_ago = end - timedelta(days=27)
    entries = db.get_weights_since(four_weeks_ago.isoformat())

    if not entries:
        console.print("[yellow]No weight entries yet. Log one with "
                      "`muscletrack weight log <kg>`.[/yellow]")
        return

    table = Table(title="Weight — last 4 weeks")
    table.add_column("Date")
    table.add_column("kg", justify="right")
    for d, w in entries:
        table.add_row(d, f"{w:.1f}")
    console.print(table)

    # Weekly averages (7-day buckets back from today).
    for wk in range(4):
        bucket_end = end - timedelta(days=7 * wk)
        bucket_start = bucket_end - timedelta(days=6)
        vals = [w for d, w in entries
                if bucket_start <= _parse(d) <= bucket_end]
        if vals:
            label = f"Week of {bucket_start} → {bucket_end}"
            console.print(f"  {label}: avg {sum(vals)/len(vals):.2f} kg "
                          f"({len(vals)} entries)")

    # Rate over trailing 2 weeks.
    two_weeks_ago = end - timedelta(days=13)
    recent = [(d, w) for d, w in entries if _parse(d) >= two_weeks_ago]
    if len(recent) < 2:
        console.print("[yellow]Need ≥2 weigh-ins in the last 2 weeks to compute "
                      "a trend.[/yellow]")
        return
    origin = _parse(recent[0][0])
    points = [((_parse(d) - origin).days, w) for d, w in recent]
    span_days = points[-1][0] - points[0][0]
    if span_days < 5:
        console.print(
            f"[yellow]Weigh-ins span only {span_days} day(s) in the last 2 weeks; "
            "need ≥5 days span for a reliable trend.[/yellow]"
        )
        return
    rate = weekly_gain_rate(points)
    msg = gain_rate_message(rate)
    console.print(Panel(f"Trailing 2-week rate: [bold]{rate:+.2f} kg/week[/bold]\n{msg}",
                        title="Trend", expand=False))


def render_grocery(db: Database, days: int) -> None:
    table = Table(title=f"Grocery list — {days} days, all 5 meals/day")
    table.add_column("Ingredient")
    table.add_column("Total needed", justify="right")
    for name, qty, unit in db.grocery_ingredients(days):
        if unit == "g":
            label = f"{qty:.0f} g" if qty < 1000 else f"{qty/1000:.2f} kg"
        else:
            label = f"{qty:.0f} {unit}"
        table.add_row(name, label)
    console.print(table)

    items, total = db.grocery_cost_estimate(days)
    cost_table = Table(title="Estimated cost (scaled from weekly reference)")
    cost_table.add_column("Item")
    cost_table.add_column("Qty")
    cost_table.add_column("EUR", justify="right")
    for name, qty, cost in items:
        cost_table.add_row(name, qty, f"{cost:.2f}")
    cost_table.add_row("[bold]TOTAL[/bold]", "", f"[bold]{total:.2f}[/bold]")
    console.print(cost_table)
