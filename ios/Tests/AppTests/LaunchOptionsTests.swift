import GainCore
import Testing

@testable import MuscleTrack

struct LaunchOptionsTests {
  @Test func noArgumentsMeansNormalLaunch() {
    let options = LaunchOptions(arguments: ["/path/MuscleTrack"])
    #expect(!options.uiTesting)
    #expect(!options.skipOnboarding)
    #expect(!options.hostingUnitTests)
    #expect(!options.usesInMemoryStore)
    #expect(options.toastDuration == .seconds(5))
  }

  @Test func uiTestingUsesInMemoryStore() {
    let options = LaunchOptions(arguments: ["app", "-ui-testing", "-skip-onboarding"])
    #expect(options.uiTesting)
    #expect(options.skipOnboarding)
    #expect(options.usesInMemoryStore)
  }

  @Test func unitTestHostUsesInMemoryStore() {
    let options = LaunchOptions(
      arguments: ["app"], environment: ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"]
    )
    #expect(options.hostingUnitTests)
    #expect(options.usesInMemoryStore)
    #expect(!options.uiTesting)
  }

  @Test func unknownArgumentsAreIgnored() {
    let options = LaunchOptions(arguments: ["app", "-AppleLanguages", "(en)", "-ui-testing"])
    #expect(options.uiTesting)
    #expect(!options.skipOnboarding)
  }

  #if DEBUG
    @Test func parsesPersonaAndToday() {
      let options = LaunchOptions(
        arguments: ["app", "-persona", "underEater", "-today", "2026-12-06", "-ui-testing"])
      #expect(options.persona == "underEater")
      #expect(options.today == DayKey(year: 2026, month: 12, day: 6))
      #expect(options.uiTesting)
    }

    @Test(arguments: ["2026-13-01", "2026-02-30", "06.12.2026", "yesterday", ""])
    func rejectsMalformedToday(_ text: String) {
      let options = LaunchOptions(arguments: ["app", "-today", text])
      #expect(options.today == nil)
    }

    @Test func parsesToastSeconds() {
      let options = LaunchOptions(arguments: ["app", "-toast-seconds", "30", "-ui-testing"])
      #expect(options.toastDuration == .seconds(30))
      #expect(options.uiTesting)
    }

    @Test(arguments: ["0", "soon", ""])
    func malformedToastSecondsKeepTheDefault(_ text: String) {
      let options = LaunchOptions(arguments: ["app", "-toast-seconds", text])
      #expect(options.toastDuration == .seconds(5))
    }

    @Test func parsesTabAndSheet() {
      let options = LaunchOptions(arguments: ["app", "-tab", "progress", "-sheet", "log"])
      #expect(options.tab == "progress")
      #expect(options.sheet == "log")
      #expect(AppTab(rawValue: "progress") == .progress)
      #expect(ShellSheet(rawValue: "log") == .log)
    }

    @Test func flagWithoutValueDoesNotSwallowTheNextFlag() {
      let options = LaunchOptions(arguments: ["app", "-today", "-skip-onboarding", "-persona"])
      #expect(options.today == nil)
      #expect(options.persona == nil)
      #expect(options.skipOnboarding)
    }
  #endif
}
