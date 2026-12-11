import Foundation

// Preset meals and batch recipes. Each is a plain, everyday dish written as a list of library
// foods and amounts (grams, or a count for unit foods). Amounts are meant for people who want
// to eat enough, so portions are generous; every meal can be scaled when logged. Seasoning
// and cooking water are left out because they add no meaningful energy.
//
// Diet suitability is never written here: it is derived from the foods' traits.

extension PresetCatalog {
  private static func c(_ food: String, _ quantity: Double) -> PresetComponent {
    PresetComponent(food: food, quantity: quantity)
  }

  private static func meal(
    _ id: String, _ name: String, _ slot: MealSlot, _ components: [PresetComponent]
  ) -> PresetMeal {
    PresetMeal(id: id, name: name, slot: slot, components: components)
  }

  static let meals: [PresetMeal] =
    breakfasts + lunches + snacks + dinners + eveningSnacks

  // MARK: Breakfast

  private static let breakfasts: [PresetMeal] = [
    meal(
      "bf-pb-banana-oats", "Peanut butter banana oats", .breakfast,
      [
        c("Oats (dry)", 80), c("Milk (semi-skimmed)", 300), c("Banana", 118),
        c("Peanut butter", 20),
      ]),
    meal(
      "bf-berry-yogurt-granola", "Berry yogurt bowl with granola", .breakfast,
      [
        c("Greek yogurt (plain, low fat)", 250), c("Blueberries", 100), c("Granola", 50),
        c("Honey", 15),
      ]),
    meal(
      "bf-scrambled-eggs-toast", "Scrambled eggs on toast", .breakfast,
      [c("Egg", 3), c("Bread slice", 2), c("Butter", 10)]),
    meal(
      "bf-avocado-egg-toast", "Avocado and egg toast", .breakfast,
      [c("Bread slice", 2), c("Avocado", 80), c("Egg", 2), c("Tomato", 50)]),
    meal(
      "bf-overnight-oats", "Overnight oats with chia and strawberries", .breakfast,
      [
        c("Oats (dry)", 70), c("Milk (semi-skimmed)", 250), c("Chia seeds", 15),
        c("Strawberries", 100), c("Maple syrup", 15),
      ]),
    meal(
      "bf-tofu-scramble-wrap", "Tofu scramble wraps", .breakfast,
      [
        c("Tofu (firm)", 200), c("Tortilla wrap (flour)", 2), c("Spinach", 40),
        c("Bell pepper", 60), c("Olive oil", 1),
      ]),
    meal(
      "bf-cottage-mango", "Cottage cheese, mango and walnuts", .breakfast,
      [c("Cottage cheese (low fat)", 250), c("Mango", 150), c("Walnuts", 25)]),
    meal(
      "bf-banana-oat-smoothie", "Banana oat peanut butter smoothie", .breakfast,
      [
        c("Milk (semi-skimmed)", 400), c("Banana", 118), c("Oats (dry)", 50),
        c("Peanut butter", 25),
      ]),
    meal(
      "bf-vegan-porridge", "Soy banana porridge with almond butter", .breakfast,
      [
        c("Oats (dry)", 80), c("Soy milk (unsweetened)", 350), c("Banana", 118),
        c("Almond butter", 20),
      ]),
    meal(
      "bf-cheese-omelette-potatoes", "Cheese omelette with potatoes", .breakfast,
      [c("Egg", 3), c("Cheddar cheese", 30), c("Potatoes (boiled)", 150), c("Olive oil", 1)]),
    meal(
      "bf-salmon-bagel", "Smoked salmon bagel", .breakfast,
      [
        c("Bagel", 1), c("Smoked salmon", 80), c("Quark (low fat)", 80), c("Avocado", 50),
        c("Cucumber", 40),
      ]),
    meal(
      "bf-quark-granola-banana", "Quark with granola and banana", .breakfast,
      [c("Quark (low fat)", 250), c("Granola", 60), c("Banana", 100)]),
    meal(
      "bf-pb-jam-toast", "Peanut butter and jam toast with milk", .breakfast,
      [
        c("Bread slice", 3), c("Peanut butter", 30), c("Jam", 20),
        c("Milk (semi-skimmed)", 250),
      ]),
    meal(
      "bf-pb-banana-toast", "Peanut butter and banana toast", .breakfast,
      [c("Bread slice", 3), c("Peanut butter", 30), c("Banana", 118)]),
    meal(
      "bf-soy-chia-oat-bowl", "Soy chia oat bowl with blueberries", .breakfast,
      [
        c("Oats (dry)", 60), c("Soy milk (unsweetened)", 300), c("Chia seeds", 20),
        c("Blueberries", 100), c("Maple syrup", 15),
      ]),
    meal(
      "bf-quark-berries-almonds", "Quark with berries, banana and almonds", .breakfast,
      [
        c("Quark (low fat)", 250), c("Blueberries", 100), c("Banana", 100), c("Almonds", 25),
      ]),
    meal(
      "bf-eggs-sweet-potato", "Eggs with sweet potato and spinach", .breakfast,
      [c("Egg", 3), c("Sweet potato (baked)", 200), c("Spinach", 50), c("Olive oil", 1)]),
    meal(
      "bf-egg-tacos", "Egg breakfast tacos", .breakfast,
      [
        c("Corn tortilla", 3), c("Egg", 3), c("Cheddar cheese", 30), c("Avocado", 60),
        c("Tomato", 50),
      ]),
    meal(
      "bf-bacon-egg-hash", "Bacon, eggs and potatoes", .breakfast,
      [c("Bacon (cooked)", 50), c("Egg", 3), c("Potatoes (boiled)", 200), c("Tomato", 80)]),
    meal(
      "bf-tofu-sweet-potato", "Tofu scramble with sweet potato and spinach", .breakfast,
      [
        c("Tofu (firm)", 200), c("Sweet potato (baked)", 200), c("Spinach", 50),
        c("Olive oil", 1),
      ]),
    meal(
      "bf-rice-cakes-almond-banana", "Rice cakes with almond butter, banana and pumpkin seeds",
      .breakfast,
      [
        c("Rice cake", 4), c("Almond butter", 30), c("Banana", 118), c("Pumpkin seeds", 20),
      ]),
  ]

  // MARK: Lunch

  private static let lunches: [PresetMeal] = [
    meal(
      "ln-chicken-rice-bowl", "Chicken rice bowl", .lunch,
      [
        c("Chicken breast (cooked)", 160), c("Rice (cooked)", 200), c("Broccoli (cooked)", 100),
        c("Olive oil", 1),
      ]),
    meal(
      "ln-turkey-hummus-wrap", "Turkey and hummus wraps", .lunch,
      [
        c("Tortilla wrap (flour)", 2), c("Turkey breast (cooked)", 120), c("Hummus", 50),
        c("Mixed salad leaves", 40), c("Tomato", 50),
      ]),
    meal(
      "ln-tuna-pasta-salad", "Tuna pasta salad", .lunch,
      [
        c("Pasta (cooked)", 250), c("Canned tuna (in water, drained)", 120), c("Sweetcorn", 60),
        c("Tomato", 80), c("Olive oil", 1),
      ]),
    meal(
      "ln-beef-burrito-bowl", "Beef burrito bowl", .lunch,
      [
        c("Rice (cooked)", 180), c("Ground beef (10% fat, cooked)", 130),
        c("Black beans (cooked)", 100), c("Canned chopped tomatoes", 60),
        c("Cheddar cheese", 20), c("Avocado", 50),
      ]),
    meal(
      "ln-lentil-sweet-potato", "Lentil and sweet potato bowl", .lunch,
      [
        c("Lentils (cooked)", 200), c("Sweet potato (baked)", 200), c("Spinach", 50),
        c("Olive oil", 1), c("Tahini", 15),
      ]),
    meal(
      "ln-salmon-quinoa", "Salmon, quinoa and broccoli", .lunch,
      [
        c("Salmon (cooked)", 150), c("Quinoa (cooked)", 180), c("Broccoli (cooked)", 100),
        c("Olive oil", 1),
      ]),
    meal(
      "ln-chickpea-couscous", "Chickpea and feta couscous", .lunch,
      [
        c("Couscous (cooked)", 200), c("Chickpeas (cooked)", 150), c("Feta cheese", 40),
        c("Cucumber", 60), c("Tomato", 60), c("Olive oil", 1),
      ]),
    meal(
      "ln-tofu-noodles", "Tofu noodle stir-fry", .lunch,
      [
        c("Rice noodles (cooked)", 200), c("Tofu (firm)", 150),
        c("Frozen mixed vegetables", 120), c("Soy sauce", 1), c("Peanuts", 20),
      ]),
    meal(
      "ln-chicken-avocado-sandwich", "Chicken avocado sandwich", .lunch,
      [
        c("Bread slice", 3), c("Chicken breast (cooked)", 120), c("Avocado", 60),
        c("Tomato", 50), c("Mixed salad leaves", 30),
      ]),
    meal(
      "ln-egg-fried-rice", "Egg fried rice with peas", .lunch,
      [
        c("Rice (cooked)", 250), c("Egg", 2), c("Peas (frozen, cooked)", 70), c("Soy sauce", 1),
        c("Rapeseed oil", 1),
      ]),
    meal(
      "ln-shrimp-rice-bowl", "Shrimp rice bowl", .lunch,
      [
        c("Shrimp (cooked)", 150), c("Rice (cooked)", 200), c("Edamame (cooked)", 60),
        c("Carrot", 50), c("Soy sauce", 1),
      ]),
    meal(
      "ln-cottage-jacket-potato", "Cottage cheese and sweetcorn potatoes", .lunch,
      [
        c("Potatoes (boiled)", 350), c("Cottage cheese (low fat)", 200), c("Sweetcorn", 50),
        c("Butter", 10),
      ]),
    meal(
      "ln-pork-fried-rice", "Pork and vegetable fried rice", .lunch,
      [
        c("Pork loin (cooked)", 130), c("Rice (cooked)", 200),
        c("Frozen mixed vegetables", 120), c("Soy sauce", 1), c("Rapeseed oil", 1),
      ]),
    meal(
      "ln-bean-quesadilla", "Bean and cheese quesadillas", .lunch,
      [
        c("Tortilla wrap (flour)", 2), c("Black beans (cooked)", 120), c("Cheddar cheese", 50),
        c("Bell pepper", 60),
      ]),
    meal(
      "ln-hummus-veg-pita", "Hummus and chickpea veg pitas", .lunch,
      [
        c("Pita bread", 2), c("Hummus", 80), c("Chickpeas (cooked)", 80), c("Cucumber", 60),
        c("Tomato", 60), c("Carrot", 40),
      ]),
  ]

  // MARK: Snack

  private static let snacks: [PresetMeal] = [
    meal(
      "sn-apple-pb", "Apple with peanut butter", .snack, [c("Apple", 180), c("Peanut butter", 32)]),
    meal(
      "sn-yogurt-honey-walnuts", "Greek yogurt with honey and walnuts", .snack,
      [c("Greek yogurt (plain, low fat)", 200), c("Honey", 15), c("Walnuts", 20)]),
    meal(
      "sn-trail-mix", "Almond, raisin and chocolate mix", .snack,
      [c("Almonds", 30), c("Raisins", 30), c("Dark chocolate (70%)", 15)]),
    meal(
      "sn-rice-cakes-almond-banana", "Rice cakes with almond butter and banana", .snack,
      [c("Rice cake", 3), c("Almond butter", 25), c("Banana", 100)]),
    meal(
      "sn-cottage-mango", "Cottage cheese with mango", .snack,
      [c("Cottage cheese (low fat)", 200), c("Mango", 100)]),
    meal(
      "sn-hummus-carrot-pita", "Hummus, carrots and pita", .snack,
      [c("Hummus", 80), c("Carrot", 100), c("Pita bread", 1)]),
    meal("sn-eggs-orange", "Boiled eggs and an orange", .snack, [c("Egg", 2), c("Orange", 150)]),
    meal(
      "sn-chia-pudding", "Chia pudding with blueberries", .snack,
      [
        c("Chia seeds", 30), c("Soy milk (unsweetened)", 250), c("Maple syrup", 12),
        c("Blueberries", 60),
      ]),
    meal(
      "sn-ham-cheese-wrap", "Ham and cheese roll-up", .snack,
      [c("Tortilla wrap (flour)", 1), c("Ham (lean, sliced)", 50), c("Cheddar cheese", 25)]),
    meal(
      "sn-edamame-rice-cakes", "Edamame and rice cakes", .snack,
      [c("Edamame (cooked)", 150), c("Rice cake", 3)]),
    meal(
      "sn-strawberry-oat-smoothie", "Strawberry oat smoothie", .snack,
      [c("Milk (semi-skimmed)", 300), c("Oats (dry)", 30), c("Strawberries", 100)]),
    meal(
      "sn-quark-berries-honey", "Quark with berries and honey", .snack,
      [c("Quark (low fat)", 250), c("Blueberries", 80), c("Honey", 15)]),
    meal(
      "sn-tuna-rice-cakes", "Tuna on rice cakes", .snack,
      [c("Canned tuna (in water, drained)", 80), c("Rice cake", 3), c("Cucumber", 40)]),
    meal(
      "sn-pb-dates", "Dates with peanut butter", .snack,
      [c("Dates (dried)", 60), c("Peanut butter", 20)]),
  ]

  // MARK: Dinner

  private static let dinners: [PresetMeal] = [
    meal(
      "dn-chicken-curry-rice", "Chicken curry with rice", .dinner,
      [
        c("Chicken thigh (cooked, skinless)", 180), c("Coconut milk (canned)", 100),
        c("Rice (cooked)", 200), c("Canned chopped tomatoes", 100), c("Onion", 60),
      ]),
    meal(
      "dn-spaghetti-bolognese", "Spaghetti bolognese", .dinner,
      [
        c("Pasta (cooked)", 280), c("Ground beef (10% fat, cooked)", 130),
        c("Canned chopped tomatoes", 150), c("Onion", 50), c("Parmesan", 10),
      ]),
    meal(
      "dn-salmon-potatoes-broccoli", "Salmon, potatoes and broccoli", .dinner,
      [
        c("Salmon (cooked)", 160), c("Potatoes (boiled)", 300), c("Broccoli (cooked)", 120),
        c("Butter", 10),
      ]),
    meal(
      "dn-turkey-chilli-rice", "Turkey chilli with rice", .dinner,
      [
        c("Ground turkey (cooked)", 150), c("Kidney beans (cooked)", 120),
        c("Canned chopped tomatoes", 150), c("Rice (cooked)", 180), c("Onion", 50),
      ]),
    meal(
      "dn-lentil-dal-rice", "Lentil dal with rice", .dinner,
      [
        c("Lentils (cooked)", 250), c("Rice (cooked)", 200), c("Canned chopped tomatoes", 80),
        c("Onion", 50), c("Coconut milk (canned)", 60),
      ]),
    meal(
      "dn-beef-broccoli-rice", "Beef and broccoli with rice", .dinner,
      [
        c("Beef steak (lean, cooked)", 150), c("Broccoli (cooked)", 150),
        c("Rice (cooked)", 220), c("Soy sauce", 1), c("Rapeseed oil", 1),
      ]),
    meal(
      "dn-tofu-coconut-curry", "Tofu and vegetable coconut curry", .dinner,
      [
        c("Tofu (firm)", 200), c("Coconut milk (canned)", 120),
        c("Frozen mixed vegetables", 150), c("Rice (cooked)", 200),
      ]),
    meal(
      "dn-cod-sweet-potato", "Cod with sweet potato and peas", .dinner,
      [
        c("White fish, cod (cooked)", 180), c("Sweet potato (baked)", 300),
        c("Peas (frozen, cooked)", 80), c("Olive oil", 1),
      ]),
    meal(
      "dn-pork-potatoes-peas", "Pork loin, potatoes and peas", .dinner,
      [
        c("Pork loin (cooked)", 160), c("Potatoes (boiled)", 300),
        c("Peas (frozen, cooked)", 100), c("Butter", 5),
      ]),
    meal(
      "dn-chicken-fajitas", "Chicken fajita wraps", .dinner,
      [
        c("Tortilla wrap (flour)", 3), c("Chicken breast (cooked)", 150), c("Bell pepper", 100),
        c("Onion", 50), c("Cheddar cheese", 30), c("Avocado", 50),
      ]),
    meal(
      "dn-shrimp-tomato-pasta", "Shrimp and tomato pasta", .dinner,
      [
        c("Pasta (cooked)", 260), c("Shrimp (cooked)", 150), c("Canned chopped tomatoes", 120),
        c("Spinach", 50), c("Olive oil", 1),
      ]),
    meal(
      "dn-bean-chilli-rice", "Two-bean chilli with rice", .dinner,
      [
        c("Kidney beans (cooked)", 150), c("Black beans (cooked)", 100),
        c("Canned chopped tomatoes", 200), c("Rice (cooked)", 200), c("Sweetcorn", 60),
      ]),
    meal(
      "dn-egg-potato-hash", "Egg and potato hash with spinach", .dinner,
      [
        c("Potatoes (boiled)", 300), c("Egg", 3), c("Spinach", 60), c("Cheddar cheese", 30),
        c("Rapeseed oil", 1),
      ]),
    meal(
      "dn-chicken-noodle-stir-fry", "Chicken noodle stir-fry", .dinner,
      [
        c("Rice noodles (cooked)", 220), c("Chicken breast (cooked)", 150),
        c("Frozen mixed vegetables", 150), c("Soy sauce", 1), c("Rapeseed oil", 1),
      ]),
    meal(
      "dn-tempeh-rice-bowl", "Tempeh rice bowl", .dinner,
      [
        c("Tempeh", 150), c("Brown rice (cooked)", 200), c("Edamame (cooked)", 60),
        c("Carrot", 60), c("Soy sauce", 1),
      ]),
    meal(
      "dn-lamb-bulgur-bowl", "Lamb and bulgur bowl with yogurt", .dinner,
      [
        c("Lamb leg (cooked, lean)", 180), c("Bulgur (cooked)", 250), c("Tomato", 80),
        c("Cucumber", 60), c("Greek yogurt (plain, low fat)", 80), c("Olive oil", 1),
      ]),
    meal(
      "dn-cauliflower-chickpea-rice", "Cauliflower and chickpea tray bake with rice", .dinner,
      [
        c("Chickpeas (cooked)", 200), c("Cauliflower (cooked)", 200), c("Rice (cooked)", 200),
        c("Tahini", 20), c("Olive oil", 1),
      ]),
    meal(
      "dn-turkey-polenta", "Turkey, polenta and zucchini", .dinner,
      [
        c("Turkey breast (cooked)", 150), c("Polenta (cooked)", 300), c("Zucchini", 150),
        c("Canned chopped tomatoes", 120), c("Parmesan", 15), c("Olive oil", 1),
      ]),
  ]

  // MARK: Evening snack

  private static let eveningSnacks: [PresetMeal] = [
    meal(
      "ev-cheese-toast", "Cheese on toast", .eveningSnack,
      [c("Bread slice", 2), c("Cheddar cheese", 40)]),
    meal(
      "ev-pb-toast", "Peanut butter toast", .eveningSnack,
      [c("Bread slice", 2), c("Peanut butter", 25)]),
    meal(
      "ev-yogurt-granola", "Greek yogurt with granola", .eveningSnack,
      [c("Greek yogurt (plain, low fat)", 150), c("Granola", 40)]),
    meal(
      "ev-banana-milk", "Banana and a glass of milk", .eveningSnack,
      [c("Banana", 118), c("Milk (semi-skimmed)", 250)]),
    meal(
      "ev-small-porridge", "Small bowl of porridge", .eveningSnack,
      [c("Oats (dry)", 50), c("Milk (semi-skimmed)", 250)]),
    meal(
      "ev-hummus-toast", "Hummus and tomato toast", .eveningSnack,
      [c("Bread slice", 2), c("Hummus", 60), c("Tomato", 50)]),
    meal(
      "ev-egg-toast", "Egg on toast", .eveningSnack,
      [c("Egg", 2), c("Bread slice", 1)]),
    meal(
      "ev-soy-oats-dates", "Soy milk oats with dates", .eveningSnack,
      [c("Oats (dry)", 40), c("Soy milk (unsweetened)", 250), c("Dates (dried)", 30)]),
    meal(
      "ev-tuna-sandwich", "Tuna sandwich", .eveningSnack,
      [c("Bread slice", 2), c("Canned tuna (in water, drained)", 80), c("Cucumber", 30)]),
    meal(
      "ev-yogurt-banana-almonds", "Greek yogurt with banana and almonds", .eveningSnack,
      [c("Greek yogurt (plain, low fat)", 150), c("Banana", 100), c("Almonds", 15)]),
    meal(
      "ev-rice-cakes-pb", "Rice cakes with peanut butter", .eveningSnack,
      [c("Rice cake", 3), c("Peanut butter", 25)]),
    meal(
      "ev-cheese-apple", "Cheddar and an apple", .eveningSnack,
      [c("Cheddar cheese", 40), c("Apple", 150)]),
  ]

  // MARK: Batch recipes

  private static func batch(
    _ id: String, _ name: String, _ components: [PresetComponent], _ yield: PresetBatch.Yield
  ) -> PresetBatch {
    PresetBatch(id: id, name: name, components: components, yield: yield)
  }

  static let batches: [PresetBatch] = [
    batch(
      "bt-beef-bean-chilli", "Beef and bean chilli (batch)",
      [
        c("Ground beef (10% fat, cooked)", 600), c("Kidney beans (cooked)", 400),
        c("Canned chopped tomatoes", 800), c("Onion", 200), c("Bell pepper", 200),
      ], .cookedFraction(0.9)),
    batch(
      "bt-turkey-bolognese", "Turkey bolognese sauce (batch)",
      [
        c("Ground turkey (cooked)", 600), c("Canned chopped tomatoes", 800), c("Onion", 200),
        c("Carrot", 150), c("Mushrooms", 200),
      ], .cookedFraction(0.88)),
    batch(
      "bt-chicken-rice-prep", "Chicken and rice meal prep (batch)",
      [
        c("Chicken breast (cooked)", 700), c("Rice (cooked)", 1000),
        c("Broccoli (cooked)", 400), c("Olive oil", 3),
      ], .cookedFraction(1.0)),
    batch(
      "bt-lentil-dal", "Lentil dal (batch)",
      [
        c("Lentils (cooked)", 900), c("Canned chopped tomatoes", 400), c("Onion", 200),
        c("Coconut milk (canned)", 300), c("Spinach", 150),
      ], .cookedFraction(0.92)),
    batch(
      "bt-chicken-coconut-curry", "Chicken coconut curry (batch)",
      [
        c("Chicken thigh (cooked, skinless)", 700), c("Coconut milk (canned)", 400),
        c("Canned chopped tomatoes", 400), c("Onion", 200), c("Peas (frozen, cooked)", 200),
      ], .cookedFraction(0.9)),
    batch(
      "bt-chickpea-veg-curry", "Chickpea and vegetable curry (batch)",
      [
        c("Chickpeas (cooked)", 800), c("Canned chopped tomatoes", 600),
        c("Coconut milk (canned)", 300), c("Frozen mixed vegetables", 400), c("Onion", 150),
      ], .cookedFraction(0.9)),
    batch(
      "bt-black-bean-sweet-potato-chilli", "Black bean and sweet potato chilli (batch)",
      [
        c("Black beans (cooked)", 800), c("Sweet potato (baked)", 600),
        c("Canned chopped tomatoes", 800), c("Onion", 200), c("Bell pepper", 200),
      ], .cookedFraction(0.9)),
    batch(
      "bt-tofu-fried-rice", "Tofu fried rice (batch)",
      [
        c("Rice (cooked)", 1200), c("Tofu (firm)", 500), c("Frozen mixed vegetables", 400),
        c("Soy sauce", 3), c("Rapeseed oil", 3),
      ], .cookedFraction(1.0)),
    batch(
      "bt-overnight-oats", "Overnight oats, 4 jars",
      [
        c("Oats (dry)", 280), c("Milk (semi-skimmed)", 1000), c("Chia seeds", 60),
        c("Blueberries", 300), c("Maple syrup", 60),
      ], .servings(4)),
    batch(
      "bt-egg-muffins", "Egg and vegetable muffins, 6 servings of two",
      [
        c("Egg", 12), c("Cheddar cheese", 120), c("Spinach", 120), c("Bell pepper", 120),
      ], .servings(6)),
    batch(
      "bt-banana-oat-bars", "Banana oat peanut butter bars, 12",
      [
        c("Oats (dry)", 300), c("Peanut butter", 150), c("Banana", 300), c("Honey", 100),
        c("Chia seeds", 30),
      ], .servings(12)),
    batch(
      "bt-turkey-meatballs", "Turkey meatballs in tomato sauce (batch)",
      [
        c("Ground turkey (cooked)", 600), c("Egg", 2), c("Bread slice", 2),
        c("Canned chopped tomatoes", 800), c("Onion", 100),
      ], .cookedFraction(0.9)),
    batch(
      "bt-beef-potato-stew", "Beef and potato stew (batch)",
      [
        c("Beef steak (lean, cooked)", 500), c("Potatoes (boiled)", 800), c("Carrot", 300),
        c("Onion", 150), c("Peas (frozen, cooked)", 100),
      ], .cookedFraction(0.95)),
    batch(
      "bt-chicken-pasta-bake", "Chicken tomato pasta bake (batch)",
      [
        c("Pasta (cooked)", 800), c("Chicken breast (cooked)", 400),
        c("Canned chopped tomatoes", 600), c("Mozzarella (part-skim)", 200), c("Spinach", 100),
      ], .cookedFraction(0.95)),
    batch(
      "bt-bean-burritos", "Bean and rice burritos, 8",
      [
        c("Tortilla wrap (flour)", 8), c("Rice (cooked)", 600), c("Black beans (cooked)", 500),
        c("Cheddar cheese", 160), c("Bell pepper", 200),
      ], .servings(8)),
    batch(
      "bt-quinoa-chickpea-salad", "Quinoa and chickpea salad (batch)",
      [
        c("Quinoa (cooked)", 600), c("Chickpeas (cooked)", 400), c("Cucumber", 300),
        c("Tomato", 300), c("Olive oil", 4),
      ], .cookedFraction(1.0)),
    batch(
      "bt-fish-pie", "Fish and potato pie (batch)",
      [
        c("White fish, cod (cooked)", 600), c("Potatoes (boiled)", 900),
        c("Peas (frozen, cooked)", 200), c("Milk (semi-skimmed)", 400), c("Butter", 40),
        c("Cheddar cheese", 80),
      ], .cookedFraction(0.95)),
    batch(
      "bt-pulled-chicken", "Pulled chicken in tomato sauce (batch)",
      [
        c("Chicken thigh (cooked, skinless)", 800), c("Canned chopped tomatoes", 400),
        c("Onion", 150),
      ], .cookedFraction(0.92)),
    batch(
      "bt-pork-veg-rice", "Pork and vegetable rice (batch)",
      [
        c("Pork loin (cooked)", 600), c("Rice (cooked)", 1000),
        c("Frozen mixed vegetables", 400), c("Soy sauce", 3),
      ], .cookedFraction(1.0)),
    batch(
      "bt-tempeh-veg-stir-fry", "Tempeh and vegetable stir-fry (batch)",
      [
        c("Tempeh", 500), c("Brown rice (cooked)", 900), c("Edamame (cooked)", 200),
        c("Carrot", 200), c("Soy sauce", 3),
      ], .cookedFraction(1.0)),
  ]
}
