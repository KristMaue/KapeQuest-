# KapeQuest: Café Discovery and Quest Passport

KapeQuest is a Flutter app for Android and iOS. Explorers find cafés in Cebu, check in by GPS, complete weekly photo quests for stamps, XP and badges, and vote each week for the Café of the Week. Firebase provides the backend: Auth, Firestore, Storage, Cloud Functions, FCM and App Check.

The Software Design Document (SDD) is the source of truth for business rules.

**To run the app, see [docs/SETUP.md](docs/SETUP.md).** It covers the emulators, a real Firebase project, Maps keys, sign-in providers, push and App Check, and lists which features need external configuration.

## Quick start (emulators)

Everything runs on your computer with the Firebase Emulator Suite: no billing account and no card. You need Flutter, Node.js 22+, the Firebase CLI and Java 21+ (section 2 of SETUP.md).

```bash
# Once: build the Cloud Functions and create your env file
cd functions && npm install && npm run build && cd ..
cp env/example.json env/dev.json

# Terminal 1: the emulators (UI at http://localhost:4000)
# First run: emulator-data/ doesn't exist yet, so leave out --import.
FUNCTIONS_DISCOVERY_TIMEOUT=90 firebase emulators:start --import=./emulator-data --export-on-exit=./emulator-data

# Terminal 2, first run only: badges and quests, real Cebu cafés, demo data
cd functions
node scripts/seed.mjs --emulator
node scripts/osm-cafes.mjs import --emulator --hide-samples
npm run demo-accounts -- --emulator

# Run the app (from the project root)
flutter run --dart-define-from-file=env/dev.json
```

Stop the emulators with Ctrl+C. They save to `emulator-data/` (git-ignored), so the next start keeps your accounts and data.

Ctrl+C is the only time the emulators save on their own, so a crash or a Windows restart loses everything since the last start. To keep that to a few minutes, run `npm --prefix functions run emulator-autosave` in another terminal while the emulators are up. It saves to `emulator-data/` every 10 minutes (`-- --every 5` to change it, `-- --once` to save right now).

**Which `EMULATOR_HOST`:** `10.0.2.2` for the Android emulator. For a physical phone, use your computer's LAN IP, or its Tailscale IP so the phone works on any network. The Tailscale setup is in SETUP.md section 3, and it is how this project is usually run (`env/tailscale.json`).

**After you sign up in the app:** make yourself an admin with `node scripts/grant-admin.mjs you@example.com --emulator` (in `functions/`), then sign out and back in. Scheduled jobs don't run in the emulator, so start them from **Admin → Reports & jobs**, for example "Rotate weekly quests" to give every café its quest.

**Demo accounts:** six explorers (Bloom, Stella, Flora, Musa, Tecna, Aisha) with check-ins, reviews, quest photos, this week's votes and last week's Café of the Week. Sign in as `bloom.demo@example.com` (and so on) with the password `KapeDemo2026`. Remove them with `npm run demo-accounts -- --emulator --remove`.

**Email verification:** the Auth emulator never sends email, so a new email account can't verify itself. To get real verification and password-reset emails, run the Gmail relay (`npm --prefix functions run email-relay`, set up in SETUP.md section 3). The demo accounts are already verified.

**Optional extras:** MapTiler map style, Google sign-in, real push notifications and App Check are covered in SETUP.md sections 5–8. Without them the app still runs: the map uses OpenStreetMap tiles and push falls back to the in-app inbox.

## Structure

```
lib/
  core/        config (Env), routing (go_router + guard), theme, utils (PHT weeks, geo, errors)
  shared/      models (Cafe, Quest, Stamp, Badge, Ballot, …) and widgets
  features/    explore, map, cafe, discovery, checkin, quests, gallery, leaderboard,
               passport, profile, notifications, favorites, authentication, onboarding, admin
functions/src/ checkin, quests, votes, gallery, reviews, account, notify, adminTools, shared/ (pure rules)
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
- `submitReview` / `reportReview` / `moderateReview`: one review per user per café, only after a visit stamp. Ratings are averaged on the server. A review is auto-hidden at 3 reports.
- Admin functions require the `admin` custom claim.

## Tests

```bash
flutter analyze
flutter test                 # levels, PHT weeks, geo, café hours and filters, recommendation order, ballots, route guard; sign-in, map, café details, check-in and quest screens
cd functions && npm test     # server rules: time, geo, scoring, quest time rules, CSV
npm run test:emulator        # quests, stamps, reviews, weekly winner, gallery, accounts (emulators)
```

`test:emulator` needs the Firestore, Storage and Auth emulators running. It uses its own project (`demo-kapequest-test`), so it never touches your `kapequest` emulator data.

## Development data

`functions/scripts/seed-data.mjs` contains the SDD badge set and quest pool, plus 12 **fictional** sample cafés. The cafés are marked `isSample: true` and tagged "Sample" in the UI. They are development data only and are not verified real cafés.

`functions/data/cebu-cafes-osm.csv` lists about 340 real cafés in Metro Cebu from OpenStreetMap (© OpenStreetMap contributors, ODbL). `functions/scripts/demo-accounts.mjs` adds the demo explorers. Their reviews are short and generic, and their quest photos are CC0 drink photos from Wikimedia Commons (`functions/data/demo-photos/CREDITS.md`), not pictures of the cafés.
