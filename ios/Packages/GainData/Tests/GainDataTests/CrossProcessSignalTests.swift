import Foundation
import Testing

@testable import GainData

/// Serialized: every test uses the one system-wide notification name.
@Suite("CrossProcessSignal", .serialized)
@MainActor
struct CrossProcessSignalTests {
  final class Counter {
    var count = 0
    var onMainThread = true
  }

  /// Waits until `condition` holds or `timeout` passes. The Darwin notify center delivers
  /// through the main run loop, which an app runs but the test runner does not, so this pumps
  /// it briefly between main-actor turns. With `reposting`, the signal is posted again every
  /// 250 ms: Darwin notifications coalesce and a loaded machine can drop the first one, and
  /// these tests check that observers hear the signal, not that one post is never lost.
  private func wait(
    _ timeout: Duration, reposting: Bool = false, until condition: () -> Bool
  ) async throws {
    let start = ContinuousClock.now
    var lastPost = start
    while !condition() && ContinuousClock.now < start + timeout {
      if reposting && ContinuousClock.now - lastPost >= .milliseconds(250) {
        CrossProcessSignal.post()
        lastPost = ContinuousClock.now
      }
      pumpMainRunLoop()
      try await Task.sleep(for: .milliseconds(5))
    }
  }

  private func pumpMainRunLoop() {
    _ = CFRunLoopRunInMode(.defaultMode, 0.01, true)
  }

  @Test func nameIsTheBundleAgnosticConstant() {
    #expect(CrossProcessSignal.name == "muscletrack.storeDidChange")
  }

  @Test func observerHearsPostsOnTheMainActorUntilReleased() async throws {
    let counter = Counter()
    var token: AnyObject? = CrossProcessSignal.observe {
      counter.onMainThread = counter.onMainThread && Thread.isMainThread
      counter.count += 1
    }
    #expect(token != nil)
    CrossProcessSignal.post()
    try await wait(.seconds(10), reposting: true) { counter.count > 0 }
    #expect(counter.count >= 1)
    #expect(counter.onMainThread)

    token = nil
    // Let any delivery already in flight land, then check nothing more arrives.
    try await wait(.milliseconds(200)) { false }
    let afterRelease = counter.count
    CrossProcessSignal.post()
    try await wait(.milliseconds(300)) { false }
    #expect(counter.count == afterRelease)
  }

  @Test func everyObserverIsCalled() async throws {
    let a = Counter()
    let b = Counter()
    let tokens = [
      CrossProcessSignal.observe { a.count += 1 }, CrossProcessSignal.observe { b.count += 1 },
    ]
    CrossProcessSignal.post()
    try await wait(.seconds(10), reposting: true) { a.count > 0 && b.count > 0 }
    #expect(a.count >= 1 && b.count >= 1)
    withExtendedLifetime(tokens) {}
  }
}
