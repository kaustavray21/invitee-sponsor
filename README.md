# Invitee Sponsor

A wedding app for **web and Android** (one Flutter codebase) on **Firebase**.

- **Couple (bride and groom):** set the honeymoon destination and total amount, add guests by hand with family counts, publish the program and menu, show the gate QR, and watch funding and the live head count.
- **Guest:** sponsor the honeymoon (dummy payment). Once they reach the couple's minimum, the program and menu unlock and they can check in by scanning the QR at the gate.
- **Admin:** see every wedding and user, and change roles.

All payments are **dummies**: no real money moves. See [PLAN.md](PLAN.md) for the plan and the security rules.

## Prerequisites
- Node 20+ and Java 21 (a full JDK; the Firebase emulators and Gradle need it)
- Flutter 3.50+
- Android SDK with platform-tools. Use the SDK's `adb`: older distro builds (for example Debian's 34.x) break `adb reverse`.

```
npm install
```

## Run locally (no Firebase project needed)
The app talks to the Firebase Emulator Suite under the demo project `demo-invitee-sponsor`.

```
npm run emulators        # terminal 1: Auth :9099, Firestore :8080, UI http://localhost:4000
npm run seed             # terminal 2: demo accounts and two weddings
```

**Web:**
```
cd app && flutter run -d chrome
```

**Android tablet or phone over USB:**
```
adb reverse tcp:9099 tcp:9099 && adb reverse tcp:8080 tcp:8080
cd app && flutter run -d <device-serial>
```
On Android the app reaches the emulators at `0.0.0.0` (the device's own loopback, where `adb reverse` listens). FlutterFire rewrites `localhost` and `127.0.0.1` to the Android-emulator-only `10.0.2.2`. Over Wi-Fi instead of USB, pass `--dart-define=EMULATOR_HOST=<this PC's LAN IP>`, and open ports 9099 and 8080 in this PC's firewall.

### Demo accounts (password `password123`)
| Email | Role |
|---|---|
| admin@demo.test | admin |
| priya@demo.test, arjun@demo.test | couple: Priya & Arjun |
| ananya@demo.test | couple: Ananya & Rohan |
| ravi@demo.test | guest, +2 family, nothing sponsored yet (locked), on both weddings |
| meera@demo.test | guest, sponsored ₹5,000 (unlocked) |
| sam@demo.test | guest, +1 family, sponsored ₹1,000 (still locked, minimum is ₹2,000) |

### Try the gate
1. Sign in as `priya@demo.test` on the tablet and open **Gate QR**.
2. Sign in as `ravi@demo.test` on another device (or the web), sponsor at least ₹2,000 and tap **Scan gate QR**. On the web, or if the camera can't scan, type the code shown under the QR.
3. The guest sees the welcome screen, and the couple's head count goes up by 3.

## Tests
```
npm run test:rules       # starts fresh emulators, seeds, runs 20 allow/deny checks as real clients
cd app && flutter analyze
```

## Moving to a real Firebase project
1. Create the project, enable Email/Password sign-in and Firestore.
2. `dart pub global activate flutterfire_cli && cd app && flutterfire configure`
3. In `app/lib/main.dart`, replace `demoOptions` with `DefaultFirebaseOptions.currentPlatform`.
4. `npx firebase deploy --only firestore:rules --project <id>`
5. Run or build with `--dart-define=USE_EMULATOR=false`.
