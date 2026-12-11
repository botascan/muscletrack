# 06. Safety and privacy

These rules override every other document.

## Why this matters

Research links calorie and fitness tracking apps with disordered eating and body-image concerns
in some users, including muscle-focused patterns. The evidence is mostly correlational and does
not test particular safeguards, so these are careful product choices, not proven protections.
An app for people who want to be bigger can feed muscle-focused body-image worries as easily as
a diet app can feed restriction, so both directions matter.

## Rules

- **Adults only.** Onboarding asks year of birth; under 18 can log food but gets no targets,
  coach, check-ins, waist measurement or weight-rate verdicts.
- **Gentle screening.** Onboarding asks, optionally: "Have you been treated for or worried about
  an eating disorder?" If yes: say the app may not be right for this and suggest talking to a
  professional, turn the coach's target changes off, turn numbers-light mode on (the person can
  change it), and hide waist measurement. The answer can be changed in Settings.
- **Numbers-light mode.** Shows meals and gauges without calorie figures. The Method screen
  (08) hides its calorie examples behind a reveal in this mode.
- **Food questionnaire.** Dietary restrictions are hard rules for preset meals, never a goal. The
  questionnaire never asks for a weight goal or a "foods to avoid for weight" list, only
  allergies, eating patterns and tastes.
- **Doctor prompts**, calm and dismissible: BMI under 18.5; unplanned loss (trend below
  −0.5 kg/week over 3 weeks, unless the days are tagged sick, in which case still show it once
  the person is well); trend above +1.0 kg/week over 3 weeks; before first use if the person
  reports a relevant medical condition.
- **Hard limits** on targets (02 §4). The app never suggests skipping meals, purging,
  "earning" food, compensating for a day, or eating less of a specific food. Being over target
  is described neutrally and answered only with process options.
- **No** body photos, physique ratings, body-fat estimates, leaderboards, public sharing, daily
  streaks, or shaming notifications. No appearance-focused copy ("get huge", "skinny").
- **Waist measurement** is opt-in, monthly at most, framed only as a pace signal, and never
  shown as a chart of the body.
- **No** supplement, drug or hormone advice. A "routine change" tag lets people note a new
  supplement without the app commenting on it.
- A plain statement that this is not medical advice, available from onboarding and settings.
- A "Pause coaching" switch that silences all coach prompts and keeps logging.

## Privacy

- All data stays on the device, in backups the user places in a folder of their choosing, and
  later in the user's own iCloud.
- Backups and exports are plain JSON. Say so when choosing a folder: anyone with access to that
  folder can read them.
- No accounts, analytics, ads, tracking or third-party SDKs.
- The only network traffic is a barcode lookup the user starts. It sends the barcode and the
  app's User-Agent to Open Food Facts; say so on the scan screen.
- Health data never leaves the device except in the user's own exports and backups, and is
  never used for anything but the features shown.
- Cycle mode is a single setting. The app never reads or stores menstrual data.
- Ship `PrivacyInfo.xcprivacy` and clear usage descriptions for camera and Health.
- Settings offers "Delete all data", with confirmation, and export first. It does not delete
  backup files the user owns; it says where they are.
- No personal data in logs.

## Open-source hygiene

Never commit a team identifier, contact address, provisioning profile, certificate, real health
export, backup file or anyone's database. Check this before every commit. Test data is
synthetic.

## If it ever ships to the App Store

Re-check the then-current App Review Guidelines on health, privacy and HealthKit, add a privacy
policy, and have the safety wording reviewed by someone qualified.
