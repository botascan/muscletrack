import GainCore
import GainUI
import SwiftUI

/// The saved meals as buttons (03 Today, F03): one tap logs a meal with Undo, a checkmark
/// shows meals already logged on the viewed day, and a long press offers ½×, 1.5×, 2× and
/// "Edit this time".
struct TodayMealButtons: View {
  let meals: [MealItem]
  let onLog: (UUID, MealMultiplier?) -> Void
  let onEditThisTime: (UUID) -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(FlowLayout(spacing: 8))
    layout {
      ForEach(meals) { meal in
        MealChip(meal: meal, fullWidth: dynamicTypeSize.isAccessibilitySize) {
          onLog(meal.id, nil)
        }
        .mealActions(
          onMultiplier: { onLog(meal.id, $0) },
          onEditThisTime: { onEditThisTime(meal.id) })
      }
    }
    .padding(.vertical, 4)
  }
}

/// One saved meal. Content, not glass: a plain fill on the card's solid background.
private struct MealChip: View {
  let meal: MealItem
  let fullWidth: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: meal.isLogged ? "checkmark.circle.fill" : "plus.circle")
          .foregroundStyle(meal.isLogged ? GainColor.accentFuel : .secondary)
          .accessibilityHidden(true)
        Text(meal.name)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .frame(minHeight: 44)
      .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
      .background(background, in: .capsule)
      .overlay {
        if meal.isLogged {
          Capsule().strokeBorder(GainColor.accentFuel, lineWidth: 1.5)
        }
      }
      .contentShape(.capsule)
    }
    .buttonStyle(MealChipStyle())
    .accessibilityLabel(meal.name)
    .accessibilityValue(
      meal.isLogged
        ? String(
          localized: "Logged", comment: "VoiceOver: this saved meal is logged on the day shown.")
        : ""
    )
    .accessibilityHint(
      Text(
        "Logs this meal. Touch and hold for portions.",
        comment: "VoiceOver hint on a saved meal button.")
    )
    .accessibilityIdentifier("meal-\(meal.name)")
  }

  private var background: AnyShapeStyle {
    meal.isLogged
      ? AnyShapeStyle(GainColor.accentFuel.opacity(0.12)) : AnyShapeStyle(.fill.tertiary)
  }
}

/// Dims while pressed; keeps each chip its own tap target inside a list row.
private struct MealChipStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.6 : 1)
  }
}

/// Lays children out in rows, wrapping when a row is full. A child wider than the row gets the
/// row's width, so its text wraps instead of truncating.
struct FlowLayout: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
    let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
    let width = rows.map(\.width).max() ?? 0
    return CGSize(width: proposal.width ?? width, height: height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let rows = arrange(width: bounds.width, subviews: subviews)
    var y = bounds.minY
    for row in rows {
      var x = bounds.minX
      for item in row.items {
        subviews[item.index].place(
          at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2), anchor: .topLeading,
          proposal: ProposedViewSize(item.size))
        x += item.size.width + spacing
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    var items: [(index: Int, size: CGSize)] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func arrange(width maxWidth: CGFloat, subviews: Subviews) -> [Row] {
    var rows: [Row] = []
    var current = Row()
    for index in subviews.indices {
      var size = subviews[index].sizeThatFits(.unspecified)
      if size.width > maxWidth {
        size = subviews[index].sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
        size.width = min(size.width, maxWidth)
      }
      let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
      if needed > maxWidth, !current.items.isEmpty {
        rows.append(current)
        current = Row()
      }
      current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
      current.height = max(current.height, size.height)
      current.items.append((index, size))
    }
    if !current.items.isEmpty { rows.append(current) }
    return rows
  }
}
