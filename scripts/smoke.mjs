// End-to-end smoke test of the security rules and core flows, as real
// clients (not admin). Run after `npm run seed` against fresh emulators.
import { initializeApp } from 'firebase/app';
import { getAuth, connectAuthEmulator, signInWithEmailAndPassword } from 'firebase/auth';
import {
  getFirestore, connectFirestoreEmulator, collection, query, where, getDocs, getDoc,
  doc, runTransaction, updateDoc, setDoc, serverTimestamp, increment,
} from 'firebase/firestore';

let n = 0;
async function as(email) {
  const app = initializeApp({ projectId: 'demo-invitee-sponsor', apiKey: 'demo-key' }, `a${n++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
  const cred = await signInWithEmailAndPassword(auth, email, 'password123');
  return { db, uid: cred.user.uid };
}

let failed = 0;
async function expectOk(name, fn) {
  try { await fn(); console.log(`  ok    ${name}`); }
  catch (e) { failed++; console.log(`  FAIL  ${name}: ${e.message}`); }
}
async function expectDenied(name, fn) {
  try { await fn(); failed++; console.log(`  FAIL  ${name}: was allowed`); }
  catch (e) {
    if (String(e.code).includes('permission-denied')) console.log(`  ok    ${name} (denied)`);
    else { failed++; console.log(`  FAIL  ${name}: ${e.message}`); }
  }
}

const W = 'priya-arjun';
const couple = await as('arjun@demo.test');
const ravi = await as('ravi@demo.test');
const sam = await as('sam@demo.test');
const meera = await as('meera@demo.test');
const ananya = await as('ananya@demo.test');

console.log('couple');
let gateCode;
await expectOk('couple lists own weddings', async () => {
  const s = await getDocs(query(collection(couple.db, 'weddings'), where('coupleEmails', 'array-contains', 'arjun@demo.test')));
  if (s.size !== 1) throw new Error(`got ${s.size}`);
});
await expectOk('couple reads gate code', async () => {
  gateCode = (await getDoc(doc(couple.db, `weddings/${W}/private/gate`))).data().code;
});
await expectOk('couple lists guests', () => getDocs(collection(couple.db, `weddings/${W}/guests`)));
await expectDenied('other couple reads this wedding', () => getDoc(doc(ananya.db, `weddings/${W}`)));

console.log('guest');
await expectOk('guest finds weddings via guestIndex', async () => {
  const s = await getDocs(query(collection(ravi.db, 'guestIndex'), where('email', '==', 'ravi@demo.test')));
  if (s.size !== 2) throw new Error(`got ${s.size}`);
});
await expectOk('guest reads wedding', () => getDoc(doc(ravi.db, `weddings/${W}`)));
await expectDenied('guest reads gate code', () => getDoc(doc(ravi.db, `weddings/${W}/private/gate`)));
await expectDenied('guest lists all guests', () => getDocs(collection(ravi.db, `weddings/${W}/guests`)));
await expectDenied('guest lists all sponsorships', () => getDocs(collection(ravi.db, `weddings/${W}/sponsorships`)));
await expectDenied('guest makes self admin', () => updateDoc(doc(ravi.db, `users/${ravi.uid}`), { role: 'admin' }));
await expectDenied('guest edits wedding goal', () => updateDoc(doc(ravi.db, `weddings/${W}`), { 'honeymoon.goalAmount': 1 }));
await expectDenied('guest lowers wedding totals', () => updateDoc(doc(ravi.db, `weddings/${W}`), { 'totals.funded': 0 }));
await expectDenied('locked guest checks in with right code', () =>
  updateDoc(doc(ravi.db, `weddings/${W}/guests/ravi@demo.test`), { checkedIn: true, checkedInAt: serverTimestamp(), gateCode }));

await expectOk('guest sponsors (dummy) in a transaction', () => runTransaction(ravi.db, async (t) => {
  const g = doc(ravi.db, `weddings/${W}/guests/ravi@demo.test`);
  const w = doc(ravi.db, `weddings/${W}`);
  const gs = await t.get(g);
  await t.get(w);
  t.set(doc(collection(ravi.db, `weddings/${W}/sponsorships`)), {
    guestEmail: 'ravi@demo.test', guestName: 'Ravi Sharma', amount: 2500, message: 'test',
    status: 'paid_dummy', createdAt: serverTimestamp(),
  });
  t.update(g, { sponsoredTotal: increment(2500) });
  t.update(w, { 'totals.funded': increment(2500), 'totals.sponsorsCount': increment(gs.data().sponsoredTotal === 0 ? 1 : 0) });
}));
await expectDenied('sponsorship in someone else\'s name', () =>
  setDoc(doc(collection(ravi.db, `weddings/${W}/sponsorships`)), {
    guestEmail: 'meera@demo.test', guestName: 'x', amount: 1, status: 'paid_dummy',
  }));
await expectDenied('unlocked guest checks in with wrong code', () =>
  updateDoc(doc(ravi.db, `weddings/${W}/guests/ravi@demo.test`), { checkedIn: true, checkedInAt: serverTimestamp(), gateCode: 'nope' }));
await expectOk('unlocked guest checks in with right code', () =>
  updateDoc(doc(ravi.db, `weddings/${W}/guests/ravi@demo.test`), { checkedIn: true, checkedInAt: serverTimestamp(), gateCode }));
await expectDenied('guest below minimum (sam, 1000 < 2000) checks in', () =>
  updateDoc(doc(sam.db, `weddings/${W}/guests/sam@demo.test`), { checkedIn: true, checkedInAt: serverTimestamp(), gateCode }));
await expectDenied('guest updates another guest', () =>
  updateDoc(doc(meera.db, `weddings/${W}/guests/sam@demo.test`), { sponsoredTotal: 99999 }));

console.log('head count');
await expectOk('couple sees ravi checked in, party of 3', async () => {
  const g = (await getDoc(doc(couple.db, `weddings/${W}/guests/ravi@demo.test`))).data();
  if (!g.checkedIn || g.familyCount + 1 !== 3) throw new Error(JSON.stringify(g));
});

console.log(failed ? `\n${failed} FAILED` : '\nall passed');
process.exit(failed ? 1 : 0);
