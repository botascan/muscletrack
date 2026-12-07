import GainCore
import GainUI
import SwiftUI

/// One logged entry on Today. Tap to edit; swipe to delete (set by the list).
struct TodayEntryRow: View {
  let entry: EntryItem
  let numbersLight: Bool
  let onEdit: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    Button(action: onEdit) {
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
      layout {
        VStack(alignment: .leading, spacing: 2) {
          Text(entry.displayName)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
          Text(EntryRowText.detail(entry))
            .font(.subheadline)
            .foregroundStyle(TodayColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        if !dynamicTypeSize.isAccessibilitySize {
          Spacer(minLength: 8)
        }
        if !numbersLight {
          Text(GainFormat.kcal(entry.macros.kcal))
            .font(.gainNumber(.subheadline))
            .foregroundStyle(TodayColor.secondaryText)
        }
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(entry.displayName)
    .accessibilityValue(EntryRowText.spoken(entry, numbersLight: numbersLight))
    .accessibilityHint(
      Text("Opens the entry to change it.", comment: "VoiceOver hint on a logged entry.")
    )
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("entry-\(entry.displayName)")
  }
}

/// The title row of a meal group in the logged entries.
struct TodayGroupHeader: View {
  let group: EntryGroup
  let numbersLight: Bool

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(group.title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 8)
      if !numbersLight {
        Text(GainFormat.kcal(group.totals.kcal))
          .font(.gainNumber(.subheadline))
          .foregroundStyle(TodayColor.secondaryText)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(group.title)
    .accessibilityValue(numbersLight ? "" : GainFormat.kcalSpoken(group.totals.kcal))
    .accessibilityAddTraits(.isHeader)
  }
}

/// Row text for a logged entry.
enum EntryRowText {
  /// "150 g · 39 g protein", or "Estimate · 40 g protein" for a quick add.
  static func detail(_ entry: EntryItem, locale: Locale = .autoupdatingCurrent) -> String {
    let protein = String(
      localized: "\(GainFormat.grams(entry.macros.protein, locale: locale)) protein",
      comment: "Protein amount, like 40 g protein.")
    let first =
      entry.isEstimate
      ? estimate
      : (EntryText.quantity(entry.quantity, unitName: entry.unitName, locale: locale) ?? "")
    return first.isEmpty ? protein : "\(first) · \(protein)"
  }

  /// What VoiceOver reads after the name: amount, energy (unless numbers-light), protein.
  static func spoken(
    _ entry: EntryItem, numbersLight: Bool, locale: Locale = .autoupdatingCurrent
  ) -> String {
    var parts: [String] = []
    if entry.isEstimate {
      parts.append(estimate)
    } else if let amount = EntryText.quantitySpoken(
      entry.quantity, unitName: entry.unitName, locale: locale)
    {
      parts.append(amount)
    }
    if !numbersLight {
      parts.append(GainFormat.kcalSpoken(entry.macros.kcal, locale: locale))
    }
    parts.append(
      String(
        localized: "\(GainFormat.gramsSpoken(entry.macros.protein, locale: locale)) protein",
        comment: "VoiceOver: protein amount, like 40 grams protein."))
    return parts.joined(separator: ", ")
  }

  static var estimate: String {
    String(localized: "Estimate", comment: "Marks a quick add, which is an estimate (F24).")
  }
}
