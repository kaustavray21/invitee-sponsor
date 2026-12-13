# Invitee Sponsor: Implementation Plan (v1: basic pass)

> A wedding app with a honeymoon registry and a guest gate. The couple sets the honeymoon destination and a **total amount**, adds their guests by hand and publishes the program and menu. Guests sponsor the honeymoon, and once they reach the minimum amount they unlock the program and menu and can check in at the gate by scanning a QR.
> Targets: **web app + Android app** (one Flutter codebase), with **Firebase** (Auth + Firestore).
>
> The earlier plan (AI trip planner, price verification, payment gateways and KYC) is archived in `docs/archive/PLAN-v0-ai-planner.md`. It was removed from this version on purpose.

---

## 0. Rules for this version

1. **Everything about money is a dummy.** No real transactions, no UPI, no gateway, no KYC. A "Pay (dummy)" button records the sponsorship as paid.
2. **No AI, no price fetching.** The couple types in the destination and the total amount. That's it.
3. **Firebase is the only backend.** In this version there are no Cloud Functions, and the clients write to Firestore directly under security rules.
4. Development runs against the **Firebase Emulator Suite** (project id `demo-invitee-sponsor`), so it works with no cloud project. Switching to a real Firebase project is one step (see §6).
5. Each phase ends with an exit gate. If the gate isn't true, the phase isn't done.

---

## 1. Actors

| Actor | How they get the role | What they can do |
|---|---|---|
| **Admin** | Set by another admin, or by the seed script. A user can't choose this role for themselves. | See every wedding, its funding and head count. See all users and change their roles. |
| **Couple** (bride + groom) | Chosen at sign-up. Both partners' emails are on the wedding, so both accounts manage it. | Create the wedding, set the honeymoon destination, **total goal amount** and **minimum sponsorship**. Add guests by hand, with family size. Edit the program and menu. Show the gate QR. See who sponsored what, funding progress and the live head count. |
| **Guest** | Chosen at sign-up. Linked to a wedding when the couple has added their email. | See the honeymoon goal and progress. Sponsor any amount ≥ the minimum (dummy pay). Once the minimum is reached: see the program and menu, and check in at the gate by scanning the QR. |

---

## 2. Core flows

1. **Couple setup.** The couple signs up, creates the wedding (bride, groom, date, venue, honeymoon destination, goal amount, minimum sponsorship, partner's email). The app generates a secret gate code.
2. **Guest list (the third section).** The couple adds each guest by hand: name, email, phone and the number of **family members coming with them**. A guest with 2 family members shows as "Ravi Sharma + 2" and counts as a party of 3. The couple can edit this at any time.
3. **Guest sign-in.** A guest signs up with the email the couple used. The app finds their guest record and shows the wedding. An email that isn't on any guest list sees "You're not on a guest list yet".
4. **Sponsorship (dummy).** The guest enters an amount (at least the minimum) and an optional message, then presses **Pay (dummy)**. This records a sponsorship, adds to the guest's total and adds to the wedding's funding.
5. **Unlock.** When the guest's total reaches the minimum, the **Program**, **Menu** and **Check in at the gate** sections open. Until then they show as locked, with the amount still needed.
6. **Gate check-in.** The couple (or a helper on their account) opens **Gate QR** on a tablet at the entrance. The guest scans it in the app. The app checks the code and the minimum, marks the guest checked in, and shows **"Welcome, <guest name>, to the wedding of <groom> & <bride>"** with the party size. Without a scan there's no check-in, and the gate staff only let in guests whose app shows the welcome screen.
7. **Head count.** The couple's dashboard shows checked-in people (sum of party sizes) against expected people, updating live.
8. **Dashboard.** The couple sees: funded vs goal (progress bar), the sponsor list (name, amount, message, time) and the head count.

---

## 3. Architecture

| Layer | Choice |
|---|---|
| Web + Android client | **Flutter** (one codebase). Plain `StreamBuilder` state for v1. |
| Auth | Firebase Auth, email + password (Google and phone sign-in come later) |
| Database | Cloud Firestore |
| QR | `qr_flutter` shows the gate QR, `mobile_scanner` scans it (camera on Android and web). A typed-code fallback is available. |
| Local backend | Firebase Emulator Suite (Auth + Firestore + UI) |
| Seed data | `scripts/seed.mjs` (firebase-admin against the emulators) |

### 3.1 Repo layout
```
invitee-sponsor/
├── app/                    # Flutter app (web + android)
│   └── lib/
│       ├── main.dart       # Firebase init + emulator wiring
│       ├── models.dart     # Wedding, Guest, Sponsorship, AppUser
│       ├── repo.dart       # all Firestore reads/writes
│       └── screens/        # auth, admin, couple, guest, scanner
├── firestore.rules
├── firebase.json           # emulator config
├── scripts/seed.mjs        # demo admin, couple, guests
├── docs/archive/           # the earlier plan
└── PLAN.md
```

### 3.2 Firestore data model
```
users/{uid}
  name, email, role: 'admin'|'couple'|'guest', createdAt

weddings/{weddingId}
  brideName, groomName, weddingDate, venue
  coupleEmails: [email1, email2]
  honeymoon: {destination, goalAmount, currency: 'INR'}
  minSponsorAmount
  totals: {funded, sponsorsCount}
  program: [{time, title}]
  menu: [{course, items}]
  createdAt

weddings/{weddingId}/private/gate         # couple and admin only
  code                                    # secret encoded in the gate QR

weddings/{weddingId}/guests/{email}       # doc id = lowercase email
  name, email, phone, familyCount         # partySize = 1 + familyCount
  sponsoredTotal
  checkedIn, checkedInAt, gateCode (written at check-in)

weddings/{weddingId}/sponsorships/{sid}
  guestEmail, guestName, amount, message, status: 'paid_dummy', createdAt

guestIndex/{weddingId}_{email}            # lets a guest find their wedding
  email, weddingId
```

### 3.3 Security invariants (in `firestore.rules`)
- **S1.** Only the couple (email in `coupleEmails`) or an admin can edit a wedding's details, guest list, program or menu.
- **S2.** A guest can read a wedding only if their email has a guest doc in it. They read their own guest doc, never other guests' docs.
- **S3.** A guest can create a sponsorship only for their own email, with `amount > 0` (the minimum applies to their running total, not to each payment). A guest can raise only `totals` on the wedding and only `sponsoredTotal` on their own guest doc, and only upward.
- **S4.** A guest can set `checkedIn: true` only if the `gateCode` they send equals `private/gate.code`, and only if `sponsoredTotal ≥ minSponsorAmount`. This is why scanning is required.
- **S5.** Nobody can set their own role to `admin`. Only an admin can change roles.
- **S6.** Only the couple and admins can read the gate code and the full sponsor list.

> Known v1 limit: because the clients write totals directly, the numbers are trustworthy only for a demo. Real money will need Cloud Functions to write totals (see §5).

---

## 4. Phases

### Phase 0: Bootstrap ✅ (this pass)
- git repo, Flutter app with web + Android targets, emulator config, rules, seed script.
- **Exit gate:** `flutter build web` and `flutter build apk --debug` succeed, and the emulators start.

### Phase 1: Auth and roles ✅ (this pass)
- Email/password sign-up and sign-in. The user chooses Couple or Guest. Admin comes only from the seed script or another admin.
- Each role is routed to its own home screen.
- **Exit gate:** the admin, couple and guest seed accounts each land on the right home screen on web and on the tablet.

### Phase 2: Couple setup and guest list ✅ (this pass)
- Create and edit the wedding: names, date, venue, destination, **goal amount**, **minimum sponsorship**, partner email.
- Guest list: add, edit and remove a guest, with the family member count. The list shows "Name + N" and the expected head count.
- Program and menu editors.
- **Exit gate:** the couple adds a guest with 2 family members, and the guest list and expected head count show 3 people.

### Phase 3: Guest sponsorship (dummy) and unlock ✅ (this pass)
- The guest home shows the goal and progress. The sponsor sheet has an amount and message, then **Pay (dummy)**.
- Program, menu and check-in stay locked until `sponsoredTotal ≥ minSponsorAmount`.
- **Exit gate:** a guest below the minimum sees locked sections. After one dummy payment at the minimum they open, and the couple's dashboard shows the sponsor and the new total.

### Phase 4: Gate QR and head count ✅ (this pass)
- The couple's **Gate QR** screen shows the QR (wedding id + secret code).
- The guest's **Check in** opens the camera scanner (with a typed-code fallback). On success it shows the welcome screen.
- The couple's dashboard shows the live head count: checked-in people vs expected.
- **Exit gate:** the tablet shows the gate QR, a guest scans it from another device (phone or web) and gets the welcome screen, and the head count goes up by the party size.

### Phase 5: Admin ✅ (this pass)
- Lists every wedding (couple, goal, funded, head count) and every user, with role changes.
- **Exit gate:** the admin sees both seed weddings and can promote a user.

### Phase 6: Tests and hardening (next)
- Rules tests (`@firebase/rules-unit-testing`) with an allow case and a deny case for S1 to S6.
- Widget tests for the lock/unlock logic and the welcome screen.
- Tablet layout pass (two columns at ≥ 700 dp wide).
- **Exit gate:** the rules tests pass, and a deliberately broken S4 rule makes them fail.

### Phase 7: Real Firebase project and deploy (next)
- Create the dev Firebase project, run `flutterfire configure`, deploy the rules, host the web app on Firebase Hosting, build a release APK.
- **Exit gate:** the web app on its Hosting URL and the APK on the tablet share the same live data.

### Later (out of scope for now)
- Real payments: UPI QR or UPI ID first, then a gateway with KYC. Cloud Functions take over writing totals.
- Google and phone sign-in, push notifications, CSV export of sponsors.

---

## 5. What changes when money becomes real
- Sponsorship totals, `sponsoredTotal` and check-in move to **callable Cloud Functions**, and rules block client writes to them.
- Each sponsorship gets a payment state machine (`pledged → paid → confirmed`).
- A payment provider is chosen then. The archived plan has the earlier analysis.

## 6. Running it
See `README.md`. Short version:
```
npm run emulators            # Auth + Firestore + UI on localhost
npm run seed                 # demo accounts and weddings
cd app && flutter run -d chrome
adb reverse tcp:9099 tcp:9099 && adb reverse tcp:8080 tcp:8080
cd app && flutter run -d <tablet-serial>
```
Switching to a real project: `flutterfire configure`, then set `USE_EMULATOR=false` (`--dart-define=USE_EMULATOR=false`).
