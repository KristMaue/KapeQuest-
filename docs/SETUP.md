# KapeQuest setup

This guide covers everything the app needs that can't live in source control: the Firebase project, API keys, sign-in providers and push certificates. Nothing in the repository is a secret. Keys go in git-ignored files or environment variables.

## 1. What works today, and what needs configuration

| Area | State without configuration | What turns it on |
|---|---|---|
| App UI, navigation, onboarding | Works | Nothing |
| Auth, Firestore, Storage, Functions | Works against the **Firebase Emulator Suite** | Section 3 for local use, section 4 for a real project |
| GPS check-in (50 m radius, mock-location rejection, once per day) | Works on a device with the emulators. All checks run in the `checkIn` Cloud Function. | Nothing beyond the emulators |
| Weekly quests, in-app camera, photo upload | Works with the emulators | Nothing |
| Voting, leaderboard, weekly close and announcement | Works with the emulators. Scheduled jobs don't fire in the emulator, so run them from **Admin → Reports & jobs**. | Deploy functions to a real project and the schedules run on their own |
| Map tab | Works, using free OpenStreetMap tiles | Nothing (section 5 covers launch) |
| Google Sign-In | Shows an error until configured | Section 6 |
| Sign in with Apple | iOS only. Needs an Apple Developer account. | Section 6 |
| Push notifications (FCM) | Off with a `demo-` project. The in-app inbox (bell icon) still works. | A real project, even with the emulators (section 7), and on iOS an APNs key |
| App Check | Debug provider in debug builds. Enforcement is off. | Section 8 |

The seeded cafés are fictional, carry `isSample: true`, and show a **Sample** tag in the app. Before launch, replace them with verified cafés (Admin → Cafés, or CSV import) and seed with `--no-sample-cafes`.

These quests from the SDD are seeded as **inactive** because the app can't verify them fairly: `ss08` (needs friends present), `tv04` (needs rain), and `tv09` (happy hour varies by café). Each has an `inactiveReason`. An admin can turn one on after adding a verification method.

## 2. Prerequisites

- Flutter 3.44+ (Dart 3.12+)
- Node.js 22+ and the Firebase CLI: `npm i -g firebase-tools`
- Java 21+ (the current Firebase CLI refuses older versions). Android Studio ships one: on Windows, run `export JAVA_HOME="/c/Program Files/Android/Android Studio/jbr"; export PATH="$JAVA_HOME/bin:$PATH"` in Git Bash before `firebase emulators:start`.
- The start commands below set `FUNCTIONS_DISCOVERY_TIMEOUT=90`. Loading the functions code can take more than the emulator's default 10 seconds on Windows, and without it the functions emulator fails with "Cannot determine backend specification. Timeout after 10000" while the other emulators still start.
- Xcode 16+ for iOS builds (macOS only)

## 3. Run locally with the emulators

```bash
# 1. Install Cloud Functions dependencies and build them
cd functions
npm install
npm run build

# 2. Start the emulators (Auth, Firestore, Storage, Functions; UI at http://localhost:4000)
#    The longer timeout gives slow machines time to load the functions code.
FUNCTIONS_DISCOVERY_TIMEOUT=90 firebase emulators:start

# 3. In a second terminal, seed badges, the quest pool and sample cafés
cd functions
node scripts/seed.mjs --emulator

# 4. Run the app (from the project root)
flutter run --dart-define-from-file=env/dev.json
```

`env/dev.json` is git-ignored. Copy it from `env/example.json`. `EMULATOR_HOST` is `10.0.2.2` for the Android emulator. For a physical phone, use your computer's LAN IP; the phone and computer must be on the same network.

**Make yourself an admin** after signing up in the app:

```bash
cd functions
node scripts/grant-admin.mjs you@example.com --emulator
```

Sign out and back in so the new claim loads. **Profile → Admin** then appears. Later admins can be added from inside the app.

**Rotate quests the first time:** go to Admin → Reports & jobs → Rotate weekly quests. This assigns each café its quest for the week. In production it runs every Monday at 12:00 AM PHT.

**Load real cafés from OpenStreetMap:** `functions/data/cebu-cafes-osm.csv` lists about 340 named cafés in Metro Cebu, in the admin CSV import format. To load them into the emulators and hide the fictional samples:

```bash
cd functions
npm run build
node scripts/osm-cafes.mjs import --emulator --hide-samples
```

To refresh the file from OpenStreetMap, run `node scripts/osm-cafes.mjs fetch`. The public Overpass servers are often busy, so the script retries for a few minutes. On a real project, import the same CSV from **Admin → Reports & jobs → Import cafés from CSV** instead. Most of these cafés have no opening hours or photos yet; the app shows "Hours not listed" for them, and admins can fill in details and verify each café. The data is © OpenStreetMap contributors under the ODbL (see `functions/data/README.md`), so the café page credits it.

**Demo explorers:** to fill the leaderboard, voting and reviews for a demo, add six demo accounts after importing the OpenStreetMap cafés:

```bash
cd functions
npm run build
npm run demo-accounts -- --emulator            # add or refresh
npm run demo-accounts -- --emulator --remove   # delete them and take back their votes
```

They check in, review and vote through the real Cloud Functions, so XP, stamps, ratings and the weekly leaderboard add up. Each one is flagged `isDemo: true`. They all use the password `KapeDemo2026` (emails such as `bloom.demo@example.com`, listed in the script), so you can sign in as one. Check-ins are once per café per day and ballots are per week, so after Monday rerun the script to put them back on the new week's leaderboard. Demo reviews are deliberately short and generic, because the cafés are real businesses.

They also complete the weekly quest at each of the ten demo cafés with a public photo, so the galleries and community covers have pictures. The photos in `functions/data/demo-photos/` are CC0 drink photos from Wikimedia Commons (sources in `CREDITS.md` there): generic "what I ordered" shots, not pictures of the cafés. So that each photo fits its quest, the script sets those cafés' `activeQuestId` (for example "Order something iced" for the iced latte). The Monday rotation then picks new quests as usual. Removing the demo accounts deletes their photos too.

So the home banner and the Hall of Fame have a Café of the Week, the script also adds demo ballots for last week, then closes and announces that week with the same code as the scheduled jobs. This week's voting stays open. It never replaces a real result: if last week already has one, it skips this step. `--remove` deletes the demo result.

To show check-in and a quest live while presenting at CIT-U, add a sample café on the campus: `node scripts/demo-cafe.mjs --emulator`. It is tagged "Sample" in the app, is open 24/7, accepts check-ins within 100 m and has a selfie quest anyone can finish indoors. If your room is farther than 100 m from the main campus point, move the pin with `--at <lat>,<lng>`. Hide it afterwards with `--remove`.

**Testing GPS check-in on an emulator:** set the emulator's location to a café's coordinates (Extended controls → Location). The Android emulator's simulated location is normally not flagged as mocked. A phone running a mock-location app is flagged, and the server rejects the check-in, as the SDD requires.

### Use the emulators from anywhere with Tailscale (free, no card)

Without the Blaze plan, the emulators on your PC are the backend. [Tailscale](https://tailscale.com) puts your PC and phones on one private network, so the app reaches the emulators over any Wi-Fi or mobile data. Your PC must be on with the emulators running.

1. Install Tailscale on the PC and on each phone, and sign in to the same Tailscale account. Testers using their own account can be given access with **Share** on your PC in the [admin console](https://login.tailscale.com/admin/machines).
2. Find the PC's Tailscale IP (it starts with `100.`): run `tailscale ip -4`, or open the Tailscale tray icon.
3. Allow the phones through Windows Firewall, only from Tailscale addresses. Run once in PowerShell **as administrator**:
   ```powershell
   New-NetFirewallRule -DisplayName "KapeQuest emulators (Tailscale)" -Direction Inbound -Protocol TCP -LocalPort 9099,8080,9199,5001 -RemoteAddress 100.64.0.0/10 -Action Allow
   ```
4. Set `"EMULATOR_HOST": "<tailscale-ip>"` in `env/dev.json`.
5. Start the emulators and keep their data between restarts:
   ```bash
   FUNCTIONS_DISCOVERY_TIMEOUT=90 firebase emulators:start --import=./emulator-data --export-on-exit
   ```
   The first time, `emulator-data/` doesn't exist yet, so `--import` fails. Start with `FUNCTIONS_DISCOVERY_TIMEOUT=90 firebase emulators:start --export-on-exit=./emulator-data`, seed the data, then stop with Ctrl+C to save it. Use the full command from then on. The emulators save only on a clean Ctrl+C. To also save every 10 minutes, so a crash or restart can't wipe your data, run `npm --prefix functions run emulator-autosave` in a second terminal. For real push notifications with the emulators, see section 7.
6. Run on a connected phone with `flutter run --dart-define-from-file=env/dev.json`, or build an APK for testers with `flutter build apk --debug --dart-define-from-file=env/dev.json`. Use a **debug** build: release builds block the plain-HTTP connections the emulators use.

To check the connection, open `http://<tailscale-ip>:9099` in the phone's browser with Tailscale on. It should answer with a short JSON message from the Auth emulator.

#### Send real verification and password-reset emails (optional)

The Auth emulator never sends email, so new email accounts can't verify themselves and nobody can reset a password. `functions/scripts/email-relay.mjs` emails each new verification and password-reset link from a Gmail account, with the link pointing at your Tailscale IP.

1. Turn on 2-Step Verification for the Gmail account, then create an app password at <https://myaccount.google.com/apppasswords>.
2. Copy `functions/email-relay.env.example` to `functions/email-relay.env.local` (git-ignored) and fill in `GMAIL_USER`, `GMAIL_APP_PASSWORD` and `LINK_HOST` (your Tailscale IP).
3. With the emulators running, start the relay in another terminal and leave it open:
   ```bash
   npm --prefix functions run email-relay
   ```

Links open on a phone with Tailscale on.

- **Verification:** after tapping the link, go back to the app and continue from the verify screen.
- **Password reset:** the link opens a page served by the relay at `http://<LINK_HOST>:9180/reset`, because the emulator's own reset link has no password form. It listens only on the Tailscale IP and checks the same password rules as the app. Set `RESET_PORT` in the env file to use another port.

## 4. Connect a real Firebase project

1. Create a project in the [Firebase console](https://console.firebase.google.com). Upgrade it to the **Blaze** plan; Cloud Functions and scheduled jobs require it.
2. Enable **Authentication** with Email/Password, Google and Apple. Enable **Firestore** (choose `asia-southeast1`) and **Storage**.
3. Generate the app configuration. This overwrites the placeholder `lib/firebase_options.dart`:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<your-project-id> --platforms=android,ios
   ```
4. Point the CLI at the project: edit `.firebaserc`, or run `firebase use <your-project-id>`.
5. Deploy the rules, indexes and functions:
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage
   cd functions && npm run build && firebase deploy --only functions
   ```
6. Seed the reference data with a service-account key. Never commit the key.
   ```bash
   cd functions
   GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json node scripts/seed.mjs --project=<id> --no-sample-cafes
   GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json node scripts/grant-admin.mjs you@example.com --project=<id>
   ```
7. Run the app without emulators:
   ```bash
   flutter run --dart-define=USE_EMULATORS=false --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>
   ```

All callable functions and schedules run in `asia-southeast1` with the `Asia/Manila` time zone:

| Schedule | Function |
|---|---|
| Mon 12:00 AM | `rotateQuests` |
| Sat 6:00 PM | `voteReminder` |
| Sun 11:59 PM | `closeWeeklyCycle` |
| Mon 8:00 AM | `announceCafeOfWeek` |

## 5. Map tiles

The Map tab uses [flutter_map](https://pub.dev/packages/flutter_map) with raster tiles from [MapTiler](https://www.maptiler.com/). The free plan needs no card.

1. Create a free account at <https://cloud.maptiler.com/> and copy your API key from **API keys**.
2. Put it in your env file (`env/dev.json`, `env/tailscale.json` and so on; all git-ignored): `"MAPTILER_KEY": "<your key>"`.
3. Optional: `"MAPTILER_STYLE"` picks the map style (default `streets-v4`), and `"MAPTILER_DARK_STYLE"` picks the dark-mode style (default `streets-v4-dark`; set it to `""` to use the same style in both themes). Style IDs are listed in the MapTiler Cloud **Maps** page.

The key ends up inside the app, as with any map key. Watch its usage in MapTiler Cloud. If it's ever misused, delete it there and make a new one.

The map shows "© MapTiler © OpenStreetMap contributors", linked to their copyright pages, and MapTiler's logo, which the free plan requires. Both sit at the top of the map, because the café sheet covers the bottom.

Without `MAPTILER_KEY`, the map falls back to OpenStreetMap's own tile servers. Their [tile usage policy](https://operations.osmfoundation.org/policies/tiles/) only allows light use such as development and testing, so set a key before a public launch.

## 6. Google and Apple sign-in

- **Google (Android):** add your debug and release SHA-1 and SHA-256 fingerprints in Firebase → Project settings → Android app, then run `flutterfire configure` again. Pass the OAuth **Web client ID** (Firebase → Authentication → Google → Web SDK configuration) as `GOOGLE_SERVER_CLIENT_ID`.
- **Google (iOS):** add the `REVERSED_CLIENT_ID` from `GoogleService-Info.plist` as a URL scheme in `ios/Runner/Info.plist` (`CFBundleURLTypes`).
- **Apple:** in Xcode, add the *Sign in with Apple* capability to the Runner target. Enable the Apple provider in Firebase with your Services ID, Team ID, Key ID and private key.

## 7. Push notifications

- **Android:** works once the app uses a real project. Android 13+ asks for notification permission in context, after the first check-in or quest, not at launch.

### Real push while everything else runs on the emulators (free, no card)

FCM is free on the Spark plan, so pushes can work before you deploy anything. The app gets a real FCM token from the project in `lib/firebase_options.dart`. The Functions emulator sends through real FCM with a service account key, while Auth, Firestore, Storage and Functions stay on your machine.

1. `.firebaserc` and `lib/firebase_options.dart` must name the real project (here `kapequest`). With a `demo-` project id the app turns push off.
2. In Firebase → Project settings → Service accounts, click **Generate new private key**. Keep the file **outside** this repository; it is a password to your project.
3. Start the emulators with the key and the project's storage bucket:
   ```bash
   export GOOGLE_APPLICATION_CREDENTIALS="C:/path/outside/repo/kapequest-firebase-adminsdk-xxxx.json"
   export STORAGE_BUCKET_URL=kapequest.firebasestorage.app
   FUNCTIONS_DISCOVERY_TIMEOUT=90 firebase emulators:start --project kapequest --import=./emulator-data --export-on-exit=./emulator-data
   ```
   Without the key, everything works except push. `STORAGE_BUCKET_URL` makes the Functions emulator use the same bucket as the app, since the CLI can't look it up unless you run `firebase login`.

The CLI warns that services without an emulator (Realtime Database, Pub/Sub, Hosting) would reach the real project. KapeQuest's functions don't use them. Set `GOOGLE_APPLICATION_CREDENTIALS` only in the terminal that runs the emulators, never system-wide, so the seed and admin scripts can't reach the real project by accident.
- **iOS:** in Xcode, add the *Push Notifications* capability and *Background Modes → Remote notifications*. `Info.plist` already declares `remote-notification`. Upload an APNs authentication key in Firebase → Project settings → Cloud Messaging.

Each user's notification categories (new quests, winner, vote reminder, rewards) are stored in `users/{uid}.notifPrefs`. Cloud Functions check these preferences before sending.

## 8. App Check

1. Firebase → App Check: register **Play Integrity** for Android and **DeviceCheck** (or App Attest) for iOS.
2. Debug builds use the debug provider. Copy the debug token from the run log into App Check → Manage debug tokens.
3. Turn on enforcement for callable functions by creating `functions/.env.<project-id>`:
   ```
   ENFORCE_APP_CHECK=true
   ```
   Then redeploy functions. Leave this off for the emulator.

## 9. Before release

- Replace the sample cafés with verified ones and set `verified: true` after an on-site visit.
- Create the Android release (upload) key. Without it, release builds are signed with the debug key, which the Play Store rejects. See below.
- Change `applicationId` and the iOS bundle id if you aren't using `com.kapequest.kapequest`.
- Run `flutter analyze`, `flutter test`, `cd functions && npm test`, and, with the emulators running, `npm run test:emulator`.
- Check the Firestore rules in the emulator with real accounts: a regular user, an unverified user, and an admin.

### Android release signing

1. Create the upload keystore once, from the `android/` folder. `keytool` asks for a password and your name or organization. Use the same password for the store and the key.
   ```bash
   cd android
   keytool -genkeypair -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Copy `android/key.properties.example` to `android/key.properties` and fill in the passwords.
3. Build with the same defines as section 4, step 7, for example `flutter build appbundle --dart-define=USE_EMULATORS=false --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>`. The release build is now signed with your key.
4. Back up `upload-keystore.jks` and its password somewhere safe outside the project, such as a password manager. Both files are git-ignored. If you lose the key, you must ask Google Play to reset it.
5. Add the release key's SHA-1 and SHA-256 (`cd android && ./gradlew signingReport`) in Firebase → Project settings → Android app. Google sign-in needs them too. If you use Play App Signing, also add the **app signing key** fingerprints shown in Play Console → App integrity.

On CI, set `KEYSTORE_PATH`, `KEYSTORE_PASSWORD`, `KEYSTORE_KEY_ALIAS` and `KEYSTORE_KEY_PASSWORD` instead of writing `key.properties`.
