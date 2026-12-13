# Invitee Sponsor: Implementation Plan

> Honeymoon registry: the couple sets a destination, an AI plans the trip and budget from verified, recent prices, and guests sponsor all or part of it.
> Targets: **web app + Android app**, with **Firestore** as the database.

---

## 0. How to read this plan

Every phase has:

| Section | Meaning |
|---|---|
| **Goal** | The single outcome the phase delivers |
| **Scope** | What is in and what is explicitly out |
| **Commits** | The exact atomic commits, in order (Conventional Commits) |
| **Proof** | Checks that must pass before the phase is called done. Each one is a test, a command or a demo script, never "looks fine". |
| **Exit gate** | One sentence. If it isn't true, the phase isn't done. |

Rules for the whole project:
1. **No phase starts until the previous exit gate passes.** Phases 7 and 8 are the only ones that can overlap.
2. **Every commit builds and passes the tests on its own** (`make verify` is green).
3. **The tests are the proof.** A feature without a test that fails when the feature breaks doesn't count as done.
4. **Money and price data are never trusted from the client.** Cloud Functions write them, and Firestore rules enforce that.

---

## 1. Problem analysis

### 1.1 Actors
| Actor | Needs |
|---|---|
| **Couple** (bride + groom, one shared "wedding" with two accounts) | Create account, set honeymoon destination(s), get an AI itinerary and day-wise budget, share with guests, see who sponsored what, track funding progress, receive money (QR, then UPI/bank via KYC) |
| **Guest** | Log in, see the couple's destination and itinerary, sponsor a whole item, part of an item or a free amount, and pay |
| **System / AI** | Research the destination, build the itinerary, price each item, **verify that prices are recent and correct**, and re-verify them on a schedule |
| **Admin** (internal) | Review KYC and flagged prices, handle disputes |

### 1.2 Core flows
1. Couple signs up, creates a wedding, invites their partner and adds a destination and dates.
2. The AI planner produces a draft itinerary, priced line items and a day-wise budget.
3. The price verifier checks every line item (source, freshness and a cross-check), and the couple approves the plan.
4. The approved line items become **sponsorable items**.
5. A guest opens the invite link, logs in, sees the trip and pledges the full item, part of it or a custom amount.
6. Payment: **v1** uses the couple's uploaded QR/UPI ID; the guest pays and submits the UTR, and the couple confirms. **v2** uses gateway checkout, which settles to the couple's KYC-verified linked bank account.
7. The couple's dashboard shows the sponsors, the amount per item and overall % funded.

### 1.3 Key risks and how the plan handles each
| Risk | Mitigation (phase) |
|---|---|
| The AI makes up or uses stale prices | Every price carries a source URL, a fetch timestamp and a confidence score; a cross-check needs 2 sources; anything older than the freshness window is flagged and never shown as verified (P5) |
| Double funding (two guests take the same item at once) | Firestore **transactions** on the item's `fundedAmount`, plus an over-funding policy (P6) |
| Fake payment claims in QR mode | The couple must confirm each claim; only confirmed payments count toward progress (P7) |
| Regulatory risk from holding money | The platform **never holds funds**: v1 is direct peer-to-peer UPI, and v2 uses a gateway's linked-account/route settlement straight to the couple (P9) |
| PII and KYC data leaking | KYC goes to the provider (we store only status and reference IDs); bank details are stored by the provider; strict rules and rules tests (P2, P9) |
| Two client codebases drifting apart | One Flutter codebase for web and Android (see 2.1) |

### 1.4 Assumptions and open questions (confirm before Phase 4 and Phase 9)
- **A1. "anvi repo" for research.** I read this as the Ānvīkṣikī (anvi) framework/repo that is used for verified research. The plan puts research behind a `ResearchProvider` interface (P4), so the anvi-based provider and a web-search provider can be swapped or combined. *Confirm what "anvi repo" exposes: an API, a CLI or a library.*
- **A2. Market: India** (UPI is mentioned). Currency is INR first, and the data model is multi-currency ready.
- **A3. Payment gateway for v2: Razorpay** (Route linked accounts, KYC onboarding, UPI/cards/netbanking). Cashfree Easy Split is the fallback. *Needs business onboarding with the gateway.*
- **A4. AI model:** Claude (`claude-sonnet-5-5` for planning and `claude-haiku-5-5` for cheap re-verification passes), called **only from Cloud Functions**.
- **A5. Over-funding:** an item can't go past 100%; any extra goes to a "general honeymoon fund" item.

---

## 2. Architecture

### 2.1 Stack decisions
| Layer | Choice | Why |
|---|---|---|
| Web + Android client | **Flutter 3.x** (one codebase, Riverpod for state, go_router for routing) | One codebase for both targets, first-class Firebase plugins |
| Auth | **Firebase Auth** (Google, email/password, phone OTP for guests) | Works natively with Firestore rules |
| Database | **Cloud Firestore** | Required by the problem statement |
| File storage | **Firebase Storage** (QR images, itinerary images) | Rule-protected |
| Backend | **Cloud Functions for Firebase (TypeScript, Node 20)** | AI calls, price verification, payment webhooks, aggregate counters |
| Scheduling | Cloud Scheduler (via `onSchedule`) | Nightly price re-verification |
| AI | Anthropic Claude API plus web search / the anvi research provider | Planning and price research |
| Payments | v1: UPI QR plus deep link (`upi://pay?...`). v2: Razorpay Route plus KYC | Iterative approach, as the brief asks |
| Notifications | Firebase Cloud Messaging | "X sponsored your flight!" |
| CI | GitHub Actions running lint, tests, the Firestore emulator and builds | Proof on every push |

### 2.2 Repo layout (monorepo)
```
invitee-sponsor/
├── app/                      # Flutter (web + android)
│   ├── lib/
│   │   ├── core/             # theme, router, firebase init, env
│   │   ├── features/
│   │   │   ├── auth/
│   │   │   ├── wedding/      # couple onboarding, destination
│   │   │   ├── planner/      # AI itinerary + budget views
│   │   │   ├── registry/     # sponsorable items (guest view)
│   │   │   ├── sponsorship/  # pledge + payment flows
│   │   │   ├── dashboard/    # couple funding dashboard
│   │   │   └── payouts/      # QR upload, KYC, bank linking
│   │   └── shared/           # models (freezed), repositories, widgets
│   └── test/ integration_test/
├── functions/                # Cloud Functions (TS)
│   └── src/
│       ├── planner/          # AI orchestration
│       ├── research/         # ResearchProvider impls (anvi, websearch)
│       ├── verify/           # price verification engine
│       ├── sponsorship/      # pledge txns, aggregates
│       ├── payments/         # QR claims, razorpay, webhooks
│       └── kyc/
├── firestore.rules  storage.rules  firestore.indexes.json
├── rules-tests/              # @firebase/rules-unit-testing
├── docs/                     # ADRs, API contracts
├── .github/workflows/
├── Makefile                  # make verify = all proof gates
└── PLAN.md
```

### 2.3 Firestore data model
```
users/{uid}
  displayName, email, phone, role: 'couple'|'guest'|'admin', createdAt

weddings/{weddingId}
  coupleUids: [uid1, uid2]          # max 2
  names: {partnerA, partnerB}, weddingDate
  inviteCode (unique, 8 chars), visibility: 'invite'|'public'
  status: 'draft'|'planning'|'published'|'closed'
  currency: 'INR'
  totals: {goal, pledged, confirmed, sponsorsCount}   # written ONLY by functions
  payout: {mode: 'qr'|'gateway', qrPath?, upiId?, kycStatus, linkedAccountId?}

weddings/{weddingId}/destinations/{destId}
  name, country, startDate, endDate, travellers: 2, preferences{budgetTier, interests[]}

weddings/{weddingId}/plans/{planId}
  destId, status: 'generating'|'draft'|'verified'|'approved'|'stale'
  model, promptVersion, generatedAt, days: [{day, date, summary}]
  budget: {total, byDay[], byCategory{}}

weddings/{weddingId}/plans/{planId}/lineItems/{itemId}
  day, category: 'flight'|'stay'|'activity'|'food'|'transport'|'misc'
  title, description, qty, unitPrice, amount, currency
  price: {sources:[{url, fetchedAt, observedPrice}], verifiedAt,
          confidence: 0..1, status: 'verified'|'unverified'|'stale'|'flagged'}

weddings/{weddingId}/items/{itemId}            # sponsorable (from approved lineItems)
  lineItemRef, title, category, image, goalAmount
  fundedConfirmed, fundedPledged, allowPartial, minContribution, status: 'open'|'funded'

weddings/{weddingId}/sponsorships/{sid}
  itemId, guestUid, guestName, amount, message, isAnonymous
  status: 'pledged'|'claimed_paid'|'confirmed'|'rejected'|'refunded'
  payment: {method:'upi_qr'|'gateway', utr?, gatewayPaymentId?, claimedAt, confirmedAt}
  createdAt

weddings/{weddingId}/guests/{guestUid}           # membership via invite
  joinedAt, displayName

kyc/{uid}   (functions-only write)               # NO raw documents
  provider, providerRef, status: 'not_started'|'pending'|'verified'|'rejected', updatedAt

priceCache/{hash(query)}                         # shared verification cache
  query, observations[], lastVerifiedAt
```

### 2.4 Security invariants (enforced in rules and proven in `rules-tests/`)
- I1: Only `coupleUids` can write a wedding's profile, destinations, payout QR or item visibility.
- I2: Only members (couple or a joined guest) can read a wedding with `visibility: 'invite'`.
- I3: **No client can write** `totals`, `fundedConfirmed`, `fundedPledged`, `price.*`, `kyc/*` or the `status: 'confirmed'` state of a sponsorship.
- I4: A guest can create a sponsorship only with `guestUid == request.auth.uid` and `status == 'pledged'`.
- I5: Only the couple can move a sponsorship from `claimed_paid` to `confirmed`/`rejected`, and that happens through a callable function, not a direct write.
- I6: A guest can't read other guests' anonymous sponsorship identities; the couple can.

---

## 3. Phases

### Phase 0: Repository bootstrap and the proof harness
**Goal:** An empty but fully wired monorepo where `make verify` runs every gate.
**Scope:** git, Flutter skeleton, Functions skeleton, emulators, CI. No features.

**Commits**
1. `chore: init repository with README, .gitignore, PLAN.md`
2. `chore(app): scaffold Flutter app with web and android targets`
3. `chore(functions): scaffold TypeScript Cloud Functions with eslint, jest`
4. `chore(firebase): add firebase.json, emulator config, empty rules and indexes`
5. `chore: add Makefile with verify target (lint, analyze, unit, rules, build)`
6. `ci: add GitHub Actions running make verify with Firestore emulator`

**Proof**
- [ ] `make verify` exits 0 locally and in CI.
- [ ] `flutter build web` and `flutter build apk --debug` both succeed.
- [ ] `firebase emulators:exec "npm --prefix functions test"` runs (even with 0 tests).
- [ ] CI badge is green on `main`.

**Exit gate:** a fresh clone, `make verify` green with no manual steps beyond the documented prerequisites.

---

### Phase 1: Firebase project and authentication with roles
**Goal:** Couple and guest can sign up and sign in on web and Android, and each user gets a `users/{uid}` doc.
**Scope:** Auth methods (Google, email, phone OTP), role selection at onboarding, auth-guarded routing. No weddings yet.

**Commits**
1. `feat(firebase): configure dev/prod Firebase projects via flutterfire, env flavors`
2. `feat(auth): add AuthRepository with Google, email/password and phone OTP`
3. `feat(functions): onUserCreate trigger creates users/{uid} profile`
4. `feat(auth): role selection screen (couple | guest) persisted to profile`
5. `feat(router): auth + role guarded routes with go_router redirect`
6. `test(auth): widget tests for sign-in flows, functions test for onUserCreate`

**Proof**
- [ ] Functions unit test: creating an auth user (emulator) produces `users/{uid}` with the correct defaults.
- [ ] Widget test: an unauthenticated user hitting `/dashboard` is redirected to `/login`.
- [ ] Manual demo script (`docs/demos/p1.md`): sign up on web, sign in on the Android emulator with the same account, and the same profile appears.

**Exit gate:** the same user authenticates on both platforms, and role-based routing works.

---

### Phase 2: Data model, security rules and the rules test suite
**Goal:** The whole schema from §2.3 exists as typed models, and invariants I1 to I6 are **proven** by rules tests before any feature writes data.
**Scope:** Models, repositories, rules and indexes. No UI.

**Commits**
1. `feat(models): freezed/json models for User, Wedding, Destination, Plan, LineItem, Item, Sponsorship`
2. `feat(functions): shared TS types mirroring Dart models (docs/contracts.md)`
3. `feat(rules): firestore.rules implementing invariants I1–I6`
4. `feat(rules): storage.rules (QR images: couple write, members read; size/type limits)`
5. `test(rules): rules-unit-testing suite, one describe block per invariant`
6. `feat(firestore): composite indexes for sponsorships by item/status/createdAt`

**Proof**
- [ ] `npm --prefix rules-tests test` covers **each invariant with an allow and a deny case** (at least 30 assertions).
- [ ] A deliberately broken rule (removing the I3 check) makes the suite fail; this is recorded in the PR description as a mutation check.
- [ ] Model round-trip tests: `fromJson(toJson(x)) == x` for every model.

**Exit gate:** every invariant has a passing allow test and a passing deny test.

---

### Phase 3: Couple onboarding, wedding, destination and invites
**Goal:** A couple creates a wedding, links their partner, adds a honeymoon destination and dates, and gets a shareable invite link.
**Scope:** Wedding CRUD, partner invite, destination form, invite code, guest join. No AI yet.

**Commits**
1. `feat(wedding): create wedding flow (names, date, currency)`
2. `feat(functions): callable linkPartner(inviteToken) adds 2nd couple uid (max 2)`
3. `feat(wedding): destination form (place, dates, travellers, budget tier, interests)`
4. `feat(functions): generate unique inviteCode + deep link (https://<host>/j/<code>)`
5. `feat(guest): join wedding via link/code → weddings/{id}/guests/{uid}`
6. `feat(android): app links (assetlinks.json) so invite URL opens the app`
7. `test(wedding): functions tests for linkPartner/joinWedding; rules tests for membership`

**Proof**
- [ ] A test adding a 3rd couple member is rejected.
- [ ] The invite code is unique: a collision test generates 10k codes with a mocked collision and the retry path is exercised.
- [ ] A guest who hasn't joined gets **permission-denied** reading the wedding (rules test).
- [ ] Demo: the couple shares a link, the guest opens it on Android, lands in the app and is joined.

**Exit gate:** a couple with a destination plus a guest who joined through the link, end to end on both platforms.

---

### Phase 4: AI trip planner (itinerary and day-wise budget)
**Goal:** From a destination, the planner generates a structured day-by-day itinerary with priced line items and a budget, stored as `plans/{planId}` with `status: 'draft'`.
**Scope:** Research provider abstraction, Claude orchestration, structured output, UI for viewing and regenerating. Prices are **unverified** at this point; verification is Phase 5.

**Design**
- `ResearchProvider` interface: `search(query) -> Observation[]`, where `Observation = {url, title, snippet, price?, currency?, fetchedAt}`.
  - `AnviResearchProvider`: the integration with the anvi repo (A1).
  - `WebSearchProvider`: Claude web search tool or a search API.
  - `CompositeProvider`: merges and deduplicates results from both.
- Planner pipeline (a Cloud Function triggered on `plans` doc create):
  1. **Outline:** days and a theme per day, based on dates and interests.
  2. **Itemize:** concrete line items per day (flight, stay, activities, food, local transport).
  3. **Price research:** for each item, `ResearchProvider.search` collects observations.
  4. **Assemble:** structured JSON validated with zod; amounts and the budget are computed **in code, not by the LLM**.
- Cost and safety: per-wedding rate limit, a token budget per plan, and the prompt version stored on the plan.

**Commits**
1. `feat(research): ResearchProvider interface + Observation type + composite provider`
2. `feat(research): WebSearchProvider implementation with fixtures`
3. `feat(research): AnviResearchProvider adapter (behind feature flag)`
4. `feat(planner): Claude client wrapper (model config, retries, token accounting)`
5. `feat(planner): outline → itemize → research → assemble pipeline with zod schemas`
6. `feat(planner): deterministic budget calculator (byDay, byCategory, total)`
7. `feat(planner): onPlanCreate trigger, status transitions, error state`
8. `feat(app): planner screen — request plan, progress state, itinerary + budget view`
9. `feat(planner): regenerate a single day / item`
10. `test(planner): fixture-based pipeline tests (recorded LLM + search responses)`

**Proof**
- [ ] Pipeline test with recorded fixtures: the output passes the zod schema; `sum(lineItems.amount) == budget.total`; `sum(byDay) == total`.
- [ ] Budget calculator property test: random line items always give consistent totals.
- [ ] Malformed LLM JSON is retried, then the plan gets `status: 'error'` and nothing partial is written (test).
- [ ] Live smoke test (manual, logged in `docs/demos/p4.md`): 3 real destinations generate plans in under 2 minutes each.

**Exit gate:** a real destination produces a schema-valid, arithmetically consistent itinerary and budget visible in the app.

---

### Phase 5: Price verification engine ("recent and correct")
**Goal:** Every line item price is **verified** before the plan can be approved, and verification is measurable and repeatable.
**Scope:** The verification rules, confidence scoring, the scheduled re-verification and the UI badges.

**Verification rules (written down in `docs/adr/0002-price-verification.md`)**
| Rule | Pass condition |
|---|---|
| R1 Source | At least 1 observation with a resolvable URL (HTTP 200 at fetch time) |
| R2 Freshness | `fetchedAt` within **7 days** for flights and stays, **30 days** for activities, food and transport |
| R3 Cross-check | At least 2 independent domains, with prices within **±20%** of the median |
| R4 Sanity | Within category bounds per destination tier (e.g. stay > 0, flight > 0, no 10x outliers versus the median) |
| R5 Currency | Converted to the wedding currency using an FX rate under 24 hours old (rate and timestamp stored) |

`confidence = weighted(R1..R5)`. **verified** needs R1, R2 and R4 plus confidence ≥ 0.7. If R3 fails, the item is **flagged** for review. If R2 fails, it is **stale**.

**Commits**
1. `docs(adr): price verification rules R1–R5 and confidence formula`
2. `feat(verify): rule engine with pure functions per rule`
3. `feat(verify): FX rate fetch + cache (priceCache/fx_*)`
4. `feat(verify): onLineItemWrite → verify → write price.status/confidence`
5. `feat(verify): nightly scheduled re-verification; plan → 'stale' if any item stale`
6. `feat(app): price badges (verified/flagged/stale + sources + "checked 2d ago")`
7. `feat(app): couple approves plan only when all items verified or manually acknowledged`
8. `test(verify): table-driven tests per rule + golden tests for confidence`

**Proof**
- [ ] Table-driven tests: at least 5 pass and 5 fail cases **per rule**.
- [ ] Time-travel test: with the clock advanced 8 days, a flight item becomes `stale`, and so does its plan.
- [ ] Rules test: a client can't write `price.*`.
- [ ] **Accuracy audit** (manual, recorded): for 20 random line items across 3 destinations, a human checks the cited source, and at least 90% of verified prices match their source within 10%. The result goes in `docs/audits/price-audit-1.md`.

**Exit gate:** the couple can't approve a plan with unverified or stale prices unless they explicitly acknowledge them, and the accuracy audit is at least 90%.

---

### Phase 6: Registry and guest sponsorship (pledge)
**Goal:** Approving the plan creates sponsorable items; guests browse the trip and pledge the full or a partial amount, with no race conditions.
**Scope:** Item generation, the guest registry UI and the pledge transaction. Payment collection is Phase 7.

**Commits**
1. `feat(functions): onPlanApproved → create items/{id} from line items (+ general fund item)`
2. `feat(app): couple can edit item visibility, allowPartial, minContribution`
3. `feat(app): guest registry — destination hero, itinerary by day, items with progress bars`
4. `feat(functions): callable createPledge(itemId, amount, message, anonymous) in a Firestore transaction`
5. `feat(functions): over-funding policy (cap at remaining; overflow → general fund)`
6. `feat(app): pledge sheet (full / custom amount / message / anonymous)`
7. `test(sponsorship): concurrency test — 50 parallel pledges never exceed goal`

**Proof**
- [ ] **Concurrency test** (emulator): 50 concurrent `createPledge` calls on one item give `fundedPledged ≤ goalAmount`, and the overflow is routed correctly.
- [ ] A pledge below `minContribution`, or a partial pledge on an `allowPartial:false` item, is rejected.
- [ ] Rules test: a guest can't write `fundedPledged` directly.
- [ ] Demo: 2 guests on 2 devices pledge the same item at once, and the result is correct.

**Exit gate:** pledges are atomic and can't over-fund an item, as the concurrency test shows.

---

### Phase 7: Payments v1, QR and UPI with couple confirmation
**Goal:** Real money moves **directly from guest to couple** through the couple's UPI QR or UPI ID; the platform records and confirms it but never holds funds.
**Scope:** QR upload, UPI deep link, UTR submission, the couple's confirm/reject, aggregates. No gateway or KYC yet.

**Flow**
`pledged` → guest pays via QR or `upi://pay?pa=<upiId>&pn=<names>&am=<amt>&tn=<ref>` → guest submits UTR → `claimed_paid` → couple confirms → `confirmed` (or `rejected`).

**Commits**
1. `feat(payouts): couple uploads payment QR (Storage) + optional UPI ID; QR decode to extract VPA`
2. `feat(app): guest pay screen — show QR (web) / UPI intent button (Android) with amount + reference`
3. `feat(functions): callable submitPaymentClaim(sponsorshipId, utr) with UTR format validation + uniqueness`
4. `feat(functions): callable reviewClaim(sponsorshipId, approve|reject) couple-only`
5. `feat(functions): aggregate trigger updates item.fundedConfirmed + wedding.totals`
6. `feat(notify): FCM to couple on claim, to guest on confirm/reject`
7. `test(payments): state machine tests — every illegal transition rejected`

**Proof**
- [ ] State-machine test: every pair (from, to) outside the allowed transitions is rejected (exhaustive matrix).
- [ ] A duplicate UTR for the same wedding is rejected.
- [ ] Aggregate idempotency: replaying the trigger 3 times leaves the totals unchanged.
- [ ] Only `confirmed` sponsorships count toward `fundedConfirmed` (test).
- [ ] Live demo with a ₹1 UPI payment: the guest pays, enters the UTR, the couple confirms and the totals update.

**Exit gate:** a real UPI payment goes from guest to couple and is reflected as confirmed funding.

---

### Phase 8: Couple dashboard (who sponsored what, overall progress)
**Goal:** The couple sees funding progress and every sponsor in real time. *(Can overlap with Phase 7 after its commit 5.)*

**Commits**
1. `feat(dashboard): overall progress ring (confirmed vs pledged vs goal)`
2. `feat(dashboard): per-day and per-category funding breakdown`
3. `feat(dashboard): sponsor list (name/anonymous, item, amount, message, status) with filters`
4. `feat(dashboard): pending claims inbox with confirm/reject actions`
5. `feat(dashboard): CSV export of sponsorships (thank-you notes list)`
6. `test(dashboard): widget tests with fake repos; golden tests for progress components`

**Proof**
- [ ] Dashboard totals equal a fresh recompute from the raw sponsorships (an integration test with seeded data compares the two).
- [ ] The real-time update shows a new confirmation in under 2 seconds on the emulator (integration test).
- [ ] Anonymous sponsors show as "Anonymous" to other guests but by name to the couple (rules plus a widget test).

**Exit gate:** the dashboard numbers match a recomputation from the ground-truth data.

---

### Phase 9: Payments v2, KYC and bank linking through a gateway
**Goal:** The couple completes KYC and links a bank account; guests pay by gateway checkout (UPI, card, netbanking), and money settles **directly** to the couple's linked account.
**Scope:** Razorpay Route linked accounts (A3), hosted KYC, checkout and webhooks. QR mode stays as a fallback.

**Commits**
1. `docs(adr): gateway choice, money flow diagram, no-custody guarantee, data we store`
2. `feat(kyc): callable startKyc → create Razorpay linked account + stakeholder; store providerRef only`
3. `feat(kyc): hosted KYC / bank details collected by provider; status webhook → kyc/{uid}`
4. `feat(payments): callable createOrder(sponsorshipId) with transfer to couple linked account`
5. `feat(app): checkout integration (razorpay_flutter on Android, Checkout.js on web)`
6. `feat(payments): webhook handler — signature verify, idempotency key, payment.captured → confirmed`
7. `feat(payments): refunds + failed payment handling`
8. `feat(app): payout settings — switch qr ↔ gateway once kycStatus == verified`
9. `test(payments): webhook signature tests, replay/idempotency tests, sandbox e2e`

**Proof**
- [ ] A webhook with a bad signature gets 401, and the state is unchanged.
- [ ] The same webhook delivered 5 times gives exactly one confirmation.
- [ ] Sandbox end to end: KYC (test mode) is verified, a guest pays ₹100, the transfer goes to the linked account, the sponsorship is `confirmed` and the totals update.
- [ ] Data audit: `grep` and a Firestore export show **no** account numbers, IFSC codes or ID documents stored by us.
- [ ] Gateway mode can't be turned on until `kycStatus == 'verified'` (rules test plus a UI test).

**Exit gate:** a sandbox payment settles to the couple's linked account with no funds held by the platform, and no bank or KYC PII is stored.

---

### Phase 10: Android and web production hardening
**Goal:** Both clients are store and host ready.

**Commits**
1. `feat(android): release signing, app icon, splash, min/target SDK, R8 rules`
2. `feat(web): Firebase Hosting config, SEO meta for invite pages, PWA manifest`
3. `feat(app): offline/empty/error states for every screen`
4. `feat(app): accessibility pass (semantics labels, contrast, text scale)`
5. `perf: Firestore query audit (indexes, pagination for sponsor lists)`
6. `ci: build signed AAB + deploy web preview channel on PR`

**Proof**
- [ ] `flutter build appbundle --release` succeeds in CI, and an internal testing track upload succeeds.
- [ ] Lighthouse on the web invite page scores at least 90 for performance and accessibility.
- [ ] Integration tests (`integration_test/`) run the full couple and guest journey on the Android emulator in CI.

**Exit gate:** the internal-testing APK and the web preview both pass the full journey test.

---

### Phase 11: Security, observability and launch
**Goal:** Ready for real users.

**Commits**
1. `feat(security): App Check (Play Integrity + reCAPTCHA Enterprise) enforced on functions/firestore`
2. `feat(obs): structured logging, error reporting (Crashlytics + Cloud Error Reporting), AI cost metrics`
3. `feat(ops): budget alerts, rate limits on planner and pledges`
4. `docs: privacy policy, terms, data retention + account deletion flow`
5. `feat(account): delete account → anonymize sponsorships, remove PII`
6. `chore(release): v1.0.0`

**Proof**
- [ ] A request without App Check is rejected (staging test).
- [ ] An account deletion test leaves no PII for that uid across all collections.
- [ ] Security review checklist (`docs/security-checklist.md`) has every item ticked, including the rules test results and secrets only in Secret Manager.

**Exit gate:** a staging run of the full journey with App Check on, monitoring dashboards live and the checklist signed off.

---

## 4. Traceability: requirement to phase to proof

| Requirement (from the brief) | Phase | Proof |
|---|---|---|
| Web app and Android app | 0, 10 | builds plus a journey test on both |
| Couple creates an account | 1 | auth tests |
| Set honeymoon destination | 3 | wedding tests plus demo |
| AI plans the whole trip | 4 | pipeline fixture tests |
| Budget based on days | 4 | budget calculator property test |
| Research using the anvi repo | 4 | `AnviResearchProvider` adapter tests |
| Verify prices are recent and correct | 5 | rule tests, time-travel test, accuracy audit ≥ 90% |
| Guests log in and see destinations | 1, 3, 6 | join plus registry tests |
| Sponsor part or all of the trip | 6 | concurrency and over-funding tests |
| Couple sees who sponsored what | 8 | sponsor list plus anonymity tests |
| Funding progress dashboard | 8 | totals equal the recompute test |
| Share QR or bank details (first iteration) | 7 | live ₹1 UPI demo |
| KYC and bank linking (next iteration) | 9 | sandbox end to end plus the no-PII audit |
| Persistent database in Firestore | 2+ | rules suite, emulator tests |

## 5. Commit conventions
- Format: `type(scope): imperative summary`, where type is one of `feat|fix|test|docs|chore|ci|perf|refactor`.
- One logical change per commit, and each commit passes `make verify`.
- Each phase is a branch `phase/NN-name` with a PR into `main`; the PR description lists the phase's **Proof** checklist with links to the evidence.
- Tag at each exit gate: `p0-done`, `p1-done`, … `v1.0.0`.

## 6. Rough effort (one dev)
| Phase | Estimate |
|---|---|
| P0–P2 | 1 week |
| P3 | 3–4 days |
| P4 | 1.5 weeks |
| P5 | 1 week |
| P6 | 4–5 days |
| P7–P8 | 1 week |
| P9 | 1.5 weeks (plus gateway onboarding lead time) |
| P10–P11 | 1 week |
| **Total** | **about 8–9 weeks** |
