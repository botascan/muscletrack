"""Pure data models and macro/weight calculation logic.

No I/O here so the math is easy to unit-test.

Callers: db.py (default targets on seed), reports.py, cli.py.
"""

from __future__ import annotations

from dataclasses import dataclass

# ---------------------------------------------------------------------------
# Default user targets (configurable; stored in the `settings` table once
# seeded, but these are the hardcoded fall-backs from the spec).
# ---------------------------------------------------------------------------

DEFAULT_TARGETS: dict[str, float] = {
    "calories": 3200.0,
    "calories_min": 3100.0,
    "calories_max": 3400.0,
    "protein": 155.0,
    "protein_min": 150.0,
    "protein_max": 160.0,
    "fat": 95.0,
    "fat_min": 80.0,
    "fat_max": 110.0,
}

# Weekly weight-gain band (kg/week).
WEIGHT_GAIN_MIN = 0.25
WEIGHT_GAIN_MAX = 0.50


@dataclass(frozen=True)
class Food:
    """A reusable food.

    basis is either "100g" (macros are per 100 grams, quantity is grams) or
    "unit" (macros are per single unit, quantity is a count of units).
    unit_name is a label like "g", "egg", "slice", "tbsp".
    """

    id: int
    name: str
    kcal: float
    protein: float
    carbs: float
    fat: float
    basis: str
    unit_name: str


@dataclass(frozen=True)
class Macros:
    kcal: float
    protein: float
    carbs: float
    fat: float

    def __add__(self, other: "Macros") -> "Macros":
        return Macros(
            self.kcal + other.kcal,
            self.protein + other.protein,
            self.carbs + other.carbs,
            self.fat + other.fat,
        )

    def rounded(self, ndigits: int = 1) -> "Macros":
        return Macros(
            round(self.kcal, ndigits),
            round(self.protein, ndigits),
            round(self.carbs, ndigits),
            round(self.fat, ndigits),
        )


ZERO_MACROS = Macros(0.0, 0.0, 0.0, 0.0)


def scale_factor(basis: str, quantity: float) -> float:
    """How much to multiply the stored per-basis macros by."""
    if quantity < 0:
        raise ValueError("quantity must not be negative")
    if basis == "100g":
        return quantity / 100.0
    if basis == "unit":
        return quantity
    raise ValueError(f"unknown basis: {basis!r}")


def compute_macros(food: Food, quantity: float) -> Macros:
    """Macros for `quantity` of `food` (grams if basis 100g, else unit count)."""
    f = scale_factor(food.basis, quantity)
    return Macros(
        kcal=food.kcal * f,
        protein=food.protein * f,
        carbs=food.carbs * f,
        fat=food.fat * f,
    )


def carbs_target(targets: dict[str, float]) -> float:
    """Carbs = calories remaining after protein (4 kcal/g) and fat (9 kcal/g)."""
    remaining = targets["calories"] - targets["protein"] * 4 - targets["fat"] * 9
    return max(0.0, remaining / 4.0)


def status_symbol(value: float, low: float, high: float) -> str:
    """✅ within range, ⚠️ close (within 10% of a bound), ❌ outside."""
    if low <= value <= high:
        return "✅"
    span = (high - low) or 1.0
    if value < low and (low - value) <= 0.1 * span:
        return "⚠️"
    if value > high and (value - high) <= 0.1 * span:
        return "⚠️"
    return "❌"


def progress_bar(value: float, target: float, width: int = 10) -> str:
    """Text progress bar like [████████░░]."""
    if target <= 0:
        pct = 0.0
    else:
        pct = max(0.0, min(1.0, value / target))
    filled = round(pct * width)
    return "[" + "█" * filled + "░" * (width - filled) + "]"


def gain_rate_message(rate_kg_per_week: float) -> str:
    """Human-readable verdict for a weekly gain rate."""
    if rate_kg_per_week < WEIGHT_GAIN_MIN:
        return "Gain rate low — consider increasing calories by 100-200 kcal/day"
    if rate_kg_per_week > WEIGHT_GAIN_MAX:
        return "Gain rate high — likely excess fat gain, consider reducing surplus"
    return "On track ✅"


def linregress_slope(xs: list[float], ys: list[float]) -> float:
    """Least-squares slope dy/dx. Returns 0.0 if undetermined."""
    n = len(xs)
    if n < 2:
        return 0.0
    mean_x = sum(xs) / n
    mean_y = sum(ys) / n
    denom = sum((x - mean_x) ** 2 for x in xs)
    if denom == 0:
        return 0.0
    num = sum((x - mean_x) * (y - mean_y) for x, y in zip(xs, ys))
    return num / denom


def weekly_gain_rate(entries: list[tuple[float, float]]) -> float:
    """Weekly gain rate (kg/week) from (day_offset, weight_kg) points.

    day_offset is days relative to any fixed origin. Slope is per-day, *7.
    """
    if len(entries) < 2:
        return 0.0
    xs = [e[0] for e in entries]
    ys = [e[1] for e in entries]
    return linregress_slope(xs, ys) * 7.0
