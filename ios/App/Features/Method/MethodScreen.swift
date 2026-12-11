import GainCore
import GainData
import GainUI
import SwiftData
import SwiftUI

/// "How the numbers work": every method the app uses, with its equation, a worked example
/// computed by the app's own code, its limits and its sources. Open to everyone from Settings
/// and from onboarding (06 and docs/ios/08-method.md).
struct MethodScreen: View {
  /// Onboarding passes its own answer; elsewhere the profile decides.
  var numbersLightOverride: Bool?

  var body: some View {
    let topics = MethodCatalog.topics
    List {
      Section {
        Text(
          "Every number in MuscleTrack comes from a method written down here: the equation, a worked example, its limits and where it comes from. Nothing is hidden, and nothing here is medical advice."
        )
        .font(.subheadline)
        .foregroundStyle(Color.primary)
        .fixedSize(horizontal: false, vertical: true)
      }

      Section {
        ForEach(topics.filter(\.isActive)) { topic in row(topic) }
      } header: {
        Text("In use now")
          .foregroundStyle(Color.primary)
      }

      Section {
        ForEach(topics.filter { !$0.isActive }) { topic in row(topic) }
      } header: {
        Text("Not active yet")
          .foregroundStyle(Color.primary)
      }

      Section {
        NavigationLink {
          MethodSourcesView()
        } label: {
          IconText(systemImage: "books.vertical") { Text("All sources") }
        }
        .accessibilityIdentifier("method-sources")
      }
    }
    .navigationTitle("How the numbers work")
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("method-screen")
  }

  private func row(_ topic: MethodTopic) -> some View {
    NavigationLink {
      MethodTopicView(topic: topic, numbersLightOverride: numbersLightOverride)
    } label: {
      IconText(systemImage: topic.systemImage) {
        VStack(alignment: .leading, spacing: 2) {
          Text(topic.title)
          Text(topic.summary)
            .font(.subheadline)
        }
      }
    }
    .accessibilityIdentifier("method-topic-\(topic.id.rawValue)")
  }
}

/// One method in full.
struct MethodTopicView: View {
  let topic: MethodTopic
  var numbersLightOverride: Bool?

  @Query(sort: \Profile.createdAt) private var profiles: [Profile]
  @State private var revealed = false

  private var numbersLight: Bool {
    numbersLightOverride ?? profiles.first?.numbersLight ?? false
  }

  var body: some View {
    let content = MethodContentBuilder.content(for: topic.id)
    List {
      Section {
        IconText(systemImage: "checkmark.seal") {
          Text(topic.basis.label)
            .font(.subheadline)
        }
        if !topic.isActive {
          IconText(systemImage: "clock") {
            Text("Not active yet")
              .font(.subheadline.weight(.semibold))
          }
        }
      }

      Section {
        ForEach(content.plain, id: \.self) { paragraph in
          Text(paragraph)
            .fixedSize(horizontal: false, vertical: true)
        }
      } header: {
        Text("In plain words")
          .foregroundStyle(Color.primary)
      }

      ForEach(Array(content.equations.enumerated()), id: \.offset) { _, equation in
        Section {
          VStack(alignment: .leading, spacing: 6) {
            ForEach(equation.lines, id: \.self) { line in
              Text(verbatim: line)
                .font(.system(.callout, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(equation.spoken))
          ForEach(equation.legend, id: \.self) { note in
            Text(note)
              .font(.subheadline)
              .fixedSize(horizontal: false, vertical: true)
          }
        } header: {
          Text(equation.title)
            .foregroundStyle(Color.primary)
        }
      }

      if let example = content.example {
        exampleSection(example)
      }

      if !content.limits.isEmpty {
        Section {
          ForEach(content.limits, id: \.self) { limit in
            Text(limit)
              .fixedSize(horizontal: false, vertical: true)
          }
        } header: {
          Text("Limits")
            .foregroundStyle(Color.primary)
        }
      }

      if !topic.sources.isEmpty {
        Section {
          ForEach(topic.sources) { source in MethodSourceRow(source: source) }
        } header: {
          Text("Sources")
            .foregroundStyle(Color.primary)
        }
      }
    }
    .navigationTitle(topic.title)
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("method-topic-view-\(topic.id.rawValue)")
  }

  @ViewBuilder
  private func exampleSection(_ example: MethodExample) -> some View {
    Section {
      if example.showsEnergy && numbersLight && !revealed {
        Text("This example shows calorie figures, which numbers-light mode keeps hidden.")
          .font(.subheadline)
          .fixedSize(horizontal: false, vertical: true)
        Button("Show the example") { revealed = true }
          .accessibilityIdentifier("method-reveal-example")
      } else {
        Text(example.title)
          .font(.subheadline.weight(.semibold))
          .fixedSize(horizontal: false, vertical: true)
        ForEach(example.lines, id: \.self) { line in
          Text(verbatim: line)
            .font(.system(.callout, design: .monospaced))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    } header: {
      Text("Worked example")
        .foregroundStyle(Color.primary)
    } footer: {
      Text("Computed by the same code the app runs.")
        .foregroundStyle(Color.primary)
    }
  }
}

struct MethodSourceRow: View {
  let source: MethodSource

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(Self.kindLabel(source.kind))
        .font(.caption.weight(.semibold))
        .textCase(.uppercase)
      Text(verbatim: source.citation)
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
      if let url = source.url {
        Link(destination: url) {
          Text("Open the source")
            .font(.subheadline)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }

  static func kindLabel(_ kind: MethodSource.Kind) -> String {
    switch kind {
    case .journal: String(localized: "Journal article", comment: "Kind of source.")
    case .book: String(localized: "Book or report", comment: "Kind of source.")
    case .database: String(localized: "Reference database", comment: "Kind of source.")
    case .convention: String(localized: "Common convention", comment: "Kind of source.")
    }
  }
}

/// Every source in one list.
struct MethodSourcesView: View {
  var body: some View {
    List {
      Section {
        ForEach(MethodSources.all) { source in MethodSourceRow(source: source) }
      } footer: {
        Text(
          "Reference details were compiled by the developers. If you spot a mistake, please report it so it can be fixed."
        )
        .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("Sources")
    .navigationBarTitleDisplayMode(.inline)
  }
}
