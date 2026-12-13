// Seeds the Firebase emulators with demo accounts and two weddings.
// Usage: npm run seed   (emulators must be running)
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { randomBytes } from 'node:crypto';

initializeApp({ projectId: 'demo-invitee-sponsor' });
const auth = getAuth();
const db = getFirestore();
const PASSWORD = 'password123';

async function user(email, name, role) {
  let u;
  try {
    u = await auth.getUserByEmail(email);
  } catch {
    u = await auth.createUser({ email, password: PASSWORD, displayName: name });
  }
  await db.doc(`users/${u.uid}`).set({ name, email, role, createdAt: FieldValue.serverTimestamp() });
  return u;
}

async function wedding(id, w, guests, sponsorships) {
  await db.doc(`weddings/${id}`).set({
    ...w,
    totals: { funded: 0, sponsorsCount: 0 },
    createdAt: FieldValue.serverTimestamp(),
  });
  await db.doc(`weddings/${id}/private/gate`).set({ code: randomBytes(9).toString('base64url') });
  const sponsored = {};
  for (const s of sponsorships) sponsored[s.email] = (sponsored[s.email] ?? 0) + s.amount;
  for (const g of guests) {
    await db.doc(`weddings/${id}/guests/${g.email}`).set({
      name: g.name, email: g.email, phone: g.phone ?? '', familyCount: g.familyCount,
      sponsoredTotal: sponsored[g.email] ?? 0, checkedIn: false, checkedInAt: null,
    });
    await db.doc(`guestIndex/${id}_${g.email}`).set({ email: g.email, weddingId: id });
  }
  let funded = 0;
  for (const s of sponsorships) {
    const g = guests.find((x) => x.email === s.email);
    await db.collection(`weddings/${id}/sponsorships`).add({
      guestEmail: s.email, guestName: g.name, amount: s.amount, message: s.message ?? '',
      status: 'paid_dummy', createdAt: FieldValue.serverTimestamp(),
    });
    funded += s.amount;
  }
  await db.doc(`weddings/${id}`).update({
    totals: { funded, sponsorsCount: Object.keys(sponsored).length },
  });
}

await user('admin@demo.test', 'Site Admin', 'admin');
await user('priya@demo.test', 'Priya', 'couple');
await user('arjun@demo.test', 'Arjun', 'couple');
await user('ananya@demo.test', 'Ananya', 'couple');
for (const [email, name] of [
  ['ravi@demo.test', 'Ravi Sharma'],
  ['meera@demo.test', 'Meera Iyer'],
  ['sam@demo.test', 'Sam Thomas'],
]) await user(email, name, 'guest');

await wedding('priya-arjun', {
  brideName: 'Priya', groomName: 'Arjun',
  weddingDate: new Date('2027-02-14T18:00:00+05:30'),
  venue: 'The Leela Palace, Udaipur',
  coupleEmails: ['priya@demo.test', 'arjun@demo.test'],
  honeymoon: { destination: 'Bali, Indonesia', goalAmount: 300000, currency: 'INR' },
  minSponsorAmount: 2000,
  program: [
    { time: '17:00', title: 'Guest arrival & welcome drinks' },
    { time: '18:00', title: 'Baraat' },
    { time: '19:30', title: 'Varmala & pheras' },
    { time: '21:00', title: 'Dinner & sangeet' },
  ],
  menu: [
    { course: 'Starters', items: 'Paneer tikka, Hara bhara kebab, Fish amritsari' },
    { course: 'Mains', items: 'Dal makhani, Butter chicken, Veg biryani, Naan' },
    { course: 'Desserts', items: 'Gulab jamun, Rasmalai, Kulfi' },
  ],
}, [
  { name: 'Ravi Sharma', email: 'ravi@demo.test', phone: '+91 98000 00001', familyCount: 2 },
  { name: 'Meera Iyer', email: 'meera@demo.test', phone: '+91 98000 00002', familyCount: 0 },
  { name: 'Sam Thomas', email: 'sam@demo.test', phone: '+91 98000 00003', familyCount: 1 },
], [
  { email: 'meera@demo.test', amount: 5000, message: 'Have the best time in Bali!' },
  { email: 'sam@demo.test', amount: 1000, message: 'For the first dinner' },
]);

await wedding('ananya-rohan', {
  brideName: 'Ananya', groomName: 'Rohan',
  weddingDate: new Date('2027-03-20T11:00:00+05:30'),
  venue: 'Taj Exotica, Goa',
  coupleEmails: ['ananya@demo.test', 'rohan@demo.test'],
  honeymoon: { destination: 'Kyoto, Japan', goalAmount: 450000, currency: 'INR' },
  minSponsorAmount: 3000,
  program: [{ time: '11:00', title: 'Ceremony on the beach' }],
  menu: [{ course: 'Lunch', items: 'Goan fish curry, Xacuti, Bebinca' }],
}, [
  { name: 'Ravi Sharma', email: 'ravi@demo.test', familyCount: 0 },
], []);

console.log(`Seeded. All accounts use password "${PASSWORD}":
  admin@demo.test   (admin)
  priya@demo.test, arjun@demo.test   (couple: Priya & Arjun)
  ananya@demo.test  (couple: Ananya & Rohan)
  ravi@demo.test    (guest, +2 family, not sponsored yet, on both weddings)
  meera@demo.test   (guest, sponsored 5000, unlocked)
  sam@demo.test     (guest, +1 family, sponsored 1000, still locked)`);
process.exit(0);
