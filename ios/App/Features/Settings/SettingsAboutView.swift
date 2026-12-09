import GainUI
import SwiftUI

/// The plain not-medical-advice statement (06). Shown from onboarding and from About.
struct SettingsDisclaimerView: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(SettingsCopy.notMedicalAdvice)
          .font(.body)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("disclaimer-text")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(20)
    }
    .navigationTitle(SettingsCopy.notMedicalAdviceTitle)
  }
}

/// About: not medical advice, the safety note, the version, "No third-party code", and the
/// Open Food Facts attribution once barcode lookup exists (phase 6).
struct SettingsAboutView: View {
  var body: some View {
    List {
      Section {
        Text(SettingsCopy.notMedicalAdvice)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("settings-about-disclaimer")
      } header: {
        Text(SettingsCopy.notMedicalAdviceTitle)
          .foregroundStyle(Color.primary)
      }

      Section {
        Text(SettingsCopy.safetyNote)
          .fixedSize(horizontal: false, vertical: true)
      } header: {
        Text("Safety")
          .foregroundStyle(Color.primary)
      }

      Section {
        LabeledContent {
          Text(Self.version)
            .foregroundStyle(Color.primary)
        } label: {
          Text("Version")
        }
        .accessibilityElement(children: .combine)
        SettingsNote(
          text: String(
            localized: "No third-party code. No accounts, ads, analytics or tracking.",
            comment: "About: dependencies and privacy."))
        SettingsNote(
          text: String(
            localized:
              "Food data from Open Food Facts will be credited here once barcode lookup arrives.",
            comment: "About: placeholder for the Open Food Facts attribution."))
      } header: {
        Text("MuscleTrack")
          .foregroundStyle(Color.primary)
      }
    }
    .navigationTitle("About")
  }

  /// "1.0 (12)" from the bundle.
  static var version: String {
    let info = Bundle.main.infoDictionary ?? [:]
    let short = info["CFBundleShortVersionString"] as? String ?? ""
    let build = info["CFBundleVersion"] as? String ?? ""
    switch (short.isEmpty, build.isEmpty) {
    case (false, false): return "\(short) (\(build))"
    case (false, true): return short
    case (true, false): return build
    case (true, true): return "–"
    }
  }
}
