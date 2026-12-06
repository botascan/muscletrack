import Foundation

/// Batch-cook recipes (01 F07): ingredients in, a per-100 g or per-serving food out.
///
/// A divisor that is zero, negative or not finite returns `.zero` instead of throwing:
/// the recipe editor shows an empty result until a valid cooked weight or serving count is
/// entered, and `GainData` validates before saving.
public enum RecipeMath {
  public static func total(_ items: [Macros]) -> Macros {
    items.sum()
  }

  /// Macros per 100 g of the cooked dish.
  public static func perHundredGrams(total: Macros, cookedGrams: Double) -> Macros {
    guard cookedGrams > 0, cookedGrams.isFinite else { return .zero }
    return total.scaled(by: 100 / cookedGrams)
  }

  /// Macros per serving.
  public static func perServing(total: Macros, servings: Double) -> Macros {
    guard servings > 0, servings.isFinite else { return .zero }
    return total.scaled(by: 1 / servings)
  }
}
