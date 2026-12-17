import GainCore
import GainUI
import SwiftUI

/// The saved meals on Today. The first press asks what to log (yesterday's serving of that
/// meal, or the saved meal when yesterday has none). After it is saved the plus becomes a
/// minus / count / plus stepper. Minus at 1 clears the meal and brings the plus back. A long
/// press on the plus still offers ½×, 1.5×, 2× and "Edit this time".
struct TodayMealButtons: View {
  let meals: [MealItem]
  let onAdd: (UUID) -> Void
  let onChangeCount: (UUID, Int) -> Void
  let onMultiplier: (UUID, MealMultiplier) -> Void
  let onEditThisTime: (UUID) -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(FlowLayout(spacing: 8))
    layout {
      ForEach(meals) { meal in
        if meal.loggedCount == 0 {
          MealAddButton(meal: meal, fullWidth: dynamicTypeSize.isAccessibilitySize) {
            onAdd(meal.id)
          }
          .mealActions(
            onMultiplier: { onMultiplier(meal.id, $0) },
            onEditThisTime: { onEditThisTime(meal.id) })
        } else {
          MealStepper(meal: meal, fullWidth: dynamicTypeSize.isAccessibilitySize) { delta in
            onChangeCount(meal.id, delta)
          }
        }
      }
    }
    .padding(.vertical, 4)
  }
}

/// The plus button for a meal that is not logged yet. Content, not glass.
private struct MealAddButton: View {
  let meal: MealItem
  let fullWidth: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: "plus.circle")
          .foregroundStyle(.secondary)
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
      .background(.fill.tertiary, in: .capsule)
      .contentShape(.capsule)
    }
    .buttonStyle(MealChipStyle())
    .accessibilityLabel(meal.name)
    .accessibilityHint(
      Text(
        "Asks what to log. Touch and hold for portions.",
        comment: "VoiceOver hint on a saved meal that has not been logged today.")
    )
    .accessibilityIdentifier("meal-\(meal.name)")
  }
}

/// Minus, the logged count, and plus. Minus at 1 is handled by the caller: the count hits
/// zero and this view is replaced by `MealAddButton`.
private struct MealStepper: View {
  let meal: MealItem
  let fullWidth: Bool
  let onChange: (Int) -> Void

  var body: some View {
    HStack(spacing: 4) {
      Text(meal.name)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
      stepButton(
        systemImage: "minus.circle",
        label: String(
          localized: "Remove one \(meal.name)",
          comment: "Removes one logged serving of this meal. Argument: the meal name."),
        identifier: "meal-\(meal.name)-decrement"
      ) { onChange(-1) }
      Text(meal.loggedCount, format: .number)
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(.primary)
        .frame(minWidth: 24)
        .accessibilityIdentifier("meal-\(meal.name)-count")
        .accessibilityHint(
          Text(
            "Times \(meal.name) is logged",
            comment: "VoiceOver hint on the number of servings logged for a meal.")
        )
      stepButton(
        systemImage: "plus.circle",
        label: String(
          localized: "Log another \(meal.name)",
          comment: "Logs one more serving of this meal. Argument: the meal name."),
        identifier: "meal-\(meal.name)-increment"
      ) { onChange(1) }
    }
    .padding(.leading, 14)
    .padding(.trailing, 2)
    .frame(minHeight: 44)
    .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
    .background(GainColor.accentFuel.opacity(0.12), in: .capsule)
    .overlay {
      Capsule().strokeBorder(GainColor.accentFuel, lineWidth: 1.5)
    }
    .accessibilityElement(children: .contain)
  }

  private func stepButton(
    systemImage: String, label: String, identifier: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.title3)
        .foregroundStyle(GainColor.accentFuel)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
        .accessibilityHidden(true)
    }
    .buttonStyle(MealChipStyle())
    .layoutPriority(1)
    .accessibilityLabel(Text(label))
    .accessibilityIdentifier(identifier)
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
