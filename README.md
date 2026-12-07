# KapeQuest: Café Discovery and Quest Passport

KapeQuest is a Flutter app for Android and iOS. Explorers find cafés in Cebu, check in by GPS, complete weekly photo quests for stamps, XP and badges, and vote each week for the Café of the Week. Firebase provides the backend: Auth, Firestore, Storage, Cloud Functions, FCM and App Check.

The Software Design Document (SDD) is the source of truth for business rules.

**To run the app, see [docs/SETUP.md](docs/SETUP.md).** It covers the emulators, a real Firebase project, Maps keys, sign-in providers, push and App Check, and lists which features need external configuration.

## Quick start (emulators)

```bash
cd functions && npm install && npm run build && cd ..
firebase emulators:start                         # terminal 1
cd functions && node scripts/seed.mjs --emulator # terminal 2
cp env/example.json env/dev.json
flutter run --dart-define-from-file=env/dev.json
```

## Structure

```
lib/
  core/        config (Env), routing (go_router + guard), theme, utils (PHT weeks, geo, errors)
  shared/      models (Cafe, Quest, Stamp, Badge, Ballot, …) and widgets
  features/    explore, map, cafe, discovery, checkin, quests, gallery, leaderboard,
               passport, profile, notifications, favorites, authentication, onboarding, admin
functions/src/ checkin, quests, votes, gallery, account, notify, adminTools, shared/ (pure rules)
firestore.rules, storage.rules, firestore.indexes.json
```

State management uses Riverpod. Each feature has `data/`, `application/` and `presentation/` folders.

## Trust model

The client never writes rewards, votes or rankings. Firestore rules allow users to edit only their display name, avatar, photo-privacy default, notification preferences and FCM token. Everything else goes through Cloud Functions:

- `checkIn`: verifies the café radius (50–100 m) and rejects mock locations and accuracy worse than 100 m. Allows one check-in per café per PHT day. Awards the visit stamp and +20 XP on the first visit.
- `startQuest` / `submitQuest`: requires a check-in today, uses a server-timed window (default 30 min), and accepts only in-app camera photos of 500 KB or less. Awards the gold stamp, XP and badge, and tracks combos.
- `castBallot`: accepts only cafés the voter visited this week, with 5..1 points per ballot. Voting closes Sunday 11:59 PM PHT. Rate-limited.
- `closeWeeklyCycle` / `announceCafeOfWeek`: ranks by points, then voter count. Announces Monday 8:00 AM PHT.
- `reportPhoto` / `moderatePhoto`: one report per user per photo. A photo is auto-hidden at 3 reports and admins are notified.
- Admin functions require the `admin` custom claim.

## Tests

```bash
flutter analyze
flutter test                 # levels, PHT weeks, geo, café hours and filters, recommendation order, ballots, route guard
cd functions && npm test     # server rules: time, geo, scoring, quest time rules, CSV
```

## Development data

`functions/scripts/seed-data.mjs` contains the SDD badge set and quest pool, plus 12 **fictional** sample cafés. The cafés are marked `isSample: true` and tagged "Sample" in the UI. They are development data only and are not verified real cafés.
