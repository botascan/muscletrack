# Rules for agents working in ios/

The specification is in `../docs/ios/`. Start with its README. Authority when documents
disagree: 06 safety, 02 coach, 01 product, 04 architecture, 03 design, 05 plan.

## Hard rules

- Safety rules in `06-safety-privacy.md` are never traded for a feature.
- Free Apple account: no iCloud, push, Siri or Time Sensitive entitlements.
- No third-party runtime dependencies. No analytics or tracking.
- Never commit team identifiers, email addresses, profiles, certificates, backups or real user
  data. Test data is synthetic, including the CLI fixture database.
- Do not modify `../muscletrack/` or `../tests/` without asking the owner.
- Do not push, merge or publish without asking the owner.

## Engineering

- Swift 6 strict concurrency. iOS 26 and watchOS 26 minimum; gate newer APIs.
- `GainCore` stays pure: Foundation only, injected clock and calendar, deterministic. Tests first.
  Every threshold lives in `CoachConfig`.
- SwiftData models stay CloudKit-compatible (no unique attributes, defaults everywhere,
  optional relationships with inverses). Enums are stored as `String` raw values. Dated records
  carry a denormalised `dayKey`.
- Every food-log write goes through `LogService`, is idempotent by UUID, and triggers widget
  reload, Live Activity update, watch snapshot and notification rescheduling.
- The widget extension writes to the same store from another process: never assume the app's
  context is current; merge SwiftData history on activation.
- Keep pending local notifications under 64 (schedule 7 days ahead and refill).
- Debug tools (synthetic histories, clock control) compile only in debug builds.
- Edit `project.yml`, never the generated `.xcodeproj`.
- Run `swift format lint --recursive --strict` before committing.
- All user-facing text goes in the String Catalog and follows the copy rules in `02-coach.md` §10.
- Check unfamiliar Apple APIs against the installed SDK before using them.

## Evidence

Say "done" only with passing output or a simulator screenshot. Name what could not be verified,
especially anything needing a real device or a paid account. Log judgment calls in
`DECISIONS.md` with date, choice and reason.
