"""Seed data: pre-built foods, quick-add meals, grocery price reference.

Consumed by db.py during first-time database initialisation.
"""

from __future__ import annotations

# (name, kcal, protein, carbs, fat, basis, unit_name)
# basis "100g": macros per 100g, quantity logged in grams.
# basis "unit": macros per single item, quantity logged as a count.
SEED_FOODS: list[tuple[str, float, float, float, float, str, str]] = [
    ("Oats (dry)", 375, 13, 60, 7, "100g", "g"),
    ("Milk (full fat)", 64, 3.3, 4.8, 3.6, "100g", "g"),
    ("Banana", 89, 1.1, 23, 0.3, "100g", "g"),
    ("Peanut butter", 588, 25, 20, 50, "100g", "g"),
    ("Rice (cooked)", 130, 2.7, 28, 0.3, "100g", "g"),
    ("Ground beef (10% fat, cooked)", 217, 26, 0, 12, "100g", "g"),
    ("Ground turkey (cooked)", 203, 27.4, 0, 10.4, "100g", "g"),
    ("Quark (low fat)", 67, 12, 4, 0.3, "100g", "g"),
    ("Egg", 78, 6.5, 0.5, 5.5, "unit", "egg"),
    ("Potatoes (boiled)", 87, 1.9, 20, 0.1, "100g", "g"),
    ("Canned tuna (in water, drained)", 116, 26, 0, 1, "100g", "g"),
    ("Bread slice", 80, 3, 14, 1, "unit", "slice"),
    ("Cheese (Gouda)", 356, 25, 2, 28, "100g", "g"),
    ("Honey", 304, 0.3, 82, 0, "100g", "g"),
    ("Frozen mixed vegetables", 65, 2.6, 11, 0.5, "100g", "g"),
    ("Rapeseed oil", 124, 0, 0, 14, "unit", "tbsp"),
]

# Quick-add meals. Each component is (food_name, quantity).
# Quantity is grams for 100g-basis foods, count for unit-basis foods.
SEED_MEALS: dict[str, list[tuple[str, float]]] = {
    "breakfast": [
        ("Oats (dry)", 80),
        ("Milk (full fat)", 500),
        ("Banana", 118),
        ("Peanut butter", 16),
    ],
    "lunch": [
        ("Rice (cooked)", 150),
        ("Ground beef (10% fat, cooked)", 150),
        ("Rapeseed oil", 1),
    ],
    "snack": [
        ("Quark (low fat)", 250),
        ("Honey", 21),
    ],
    "dinner": [
        ("Potatoes (boiled)", 250),
        ("Egg", 2),
        ("Canned tuna (in water, drained)", 120),
    ],
    "evening_snack": [
        ("Bread slice", 2),
        ("Cheese (Gouda)", 50),
    ],
}

# Weekly grocery cost reference (7 days, all 5 meals/day) — Austrian discounter.
# (item, qty_label, approx_cost_eur)
GROCERY_PRICES: list[tuple[str, str, float]] = [
    ("Oats", "1kg", 1.20),
    ("Milk", "6L", 4.50),
    ("Bananas", "2kg", 2.50),
    ("Peanut butter", "1 jar", 2.50),
    ("Rice", "1kg", 1.30),
    ("Ground beef/turkey mince", "1.5kg", 10.50),
    ("Onions", "1kg", 1.00),
    ("Frozen veg mix", "1kg", 1.50),
    ("Quark (Magertopfen)", "6x250g", 4.50),
    ("Eggs", "20", 4.00),
    ("Potatoes", "2kg", 1.50),
    ("Canned tuna", "6 cans", 5.50),
    ("Bread", "2 loaves", 2.50),
    ("Cheese (block)", "400g", 3.00),
    ("Honey/jam", "1 jar", 2.00),
    ("Rapeseed oil", "1L", 2.50),
]
