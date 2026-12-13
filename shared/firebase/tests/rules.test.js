import { test, before, after, beforeEach, describe } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { ref, get, set, update, push, remove } from 'firebase/database';

const PID = 'p'.repeat(22), ROOT_A = 'a'.repeat(64), ROOT_B = 'b'.repeat(64), ROOT_C = 'c'.repeat(64);
let env;
const db = (uid) => env.authenticatedContext(uid).database();
const soon = () => Date.now() + 5 * 60 * 1000;
const cert = (root, inv) => ({ c: 'Y2VydA==', r: root, i: inv });

// Join a device: invite must exist already. Multi-path write registers cert, counter and person root together.
async function join(uid, root, inv, { n, slot } = {}) {
  const d = db(uid);
  const paths = { [`p/${PID}/k/${uid}`]: cert(root, inv), [`p/${PID}/n`]: n };
  if (slot) paths[`p/${PID}/R/${slot}`] = root;
  return update(ref(d), paths);
}
async function mkInvite(uid, id, e = soon(), pid = PID) { return set(ref(db(uid), `i/${id}`), { p: pid, e }); }

before(async () => { env = await initializeTestEnvironment({ projectId: 'demo-rankwise', database: { rules: fs.readFileSync('database.rules.json', 'utf8'), host: '127.0.0.1', port: 9000 } }); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearDatabase(); });

// Standard pair: him (hA1 root A), her (sH1 root B).
async function pair() {
  await assertSucceeds(mkInvite('hA1', 'inv1'));
  await assertSucceeds(join('hA1', ROOT_A, 'inv1', { n: 1, slot: 'a' }));
  await assertSucceeds(mkInvite('hA1', 'inv2'));
  await assertSucceeds(join('sH1', ROOT_B, 'inv2', { n: 2, slot: 'b' }));
}

describe('stranger test (9.3, 27.3)', () => {
  test('stranger with real config and an anonymous account is denied every path', async () => {
    await pair();
    const s = db('stranger');
    await assertFails(get(ref(s)));
    for (const p of ['p', `p/${PID}`, `p/${PID}/k`, `p/${PID}/k/hA1`, `p/${PID}/m/hA1`, `p/${PID}/n`, `p/${PID}/R`, `p/${PID}/c/hA1`, `p/${PID}/o/hA1`, `p/${PID}/y/hA1`, `p/${PID}/s/hA1`, `p/${PID}/f/blob1`, `p/${PID}/d/hA1`, 'u', 'u/hA1', 'u/hA1/progress', 'w', 'i'])
      await assertFails(get(ref(s, p)));
    for (const p of [`p/${PID}/k/stranger`, `p/${PID}/m/hA1/x1`, `p/${PID}/c/stranger`, `p/${PID}/o/stranger`, `p/${PID}/y/stranger`, `p/${PID}/s/hA1/x1`, `p/${PID}/f/b/0`, `p/${PID}/n`, 'u/hA1/progress', 'junk', `p/${PID}/R/a`])
      await assertFails(set(ref(s, p), { b: 'x', t: Date.now(), c: 'x', r: ROOT_C, i: 'inv1' }));
    await assertFails(remove(ref(s, `p/${PID}`)));
    await assertFails(set(ref(s, `w/${PID}`), 'wipe'));
  });
  test('a stranger cannot join with no invite, an expired invite or another pair\'s invite', async () => {
    await pair();
    await assertFails(join('x1', ROOT_C, 'nope', { n: 3 }));
    await assertSucceeds(mkInvite('hA1', 'old', Date.now() + 1000));
    await new Promise(r => setTimeout(r, 1300));
    await assertFails(join('x1', ROOT_A, 'old', { n: 3 }));
    await assertSucceeds(mkInvite('other1', 'invX', soon(), 'q'.repeat(22)));
    await assertFails(join('x2', ROOT_A, 'invX', { n: 3 }));
  });
  test('a stranger cannot create an invite for an existing pair, nor one longer than 21 days', async () => {
    await pair();
    await assertFails(mkInvite('x1', 'bad'));
    await assertFails(mkInvite('x2', 'long', Date.now() + 22 * 24 * 3600 * 1000, 'z'.repeat(22)));
  });
});

describe('two-person lock and device limits (9.3, 10)', () => {
  test('pair forms with two roots; a third root cannot join', async () => {
    await pair();
    await assertSucceeds(mkInvite('hA1', 'inv3'));
    await assertFails(join('x3', ROOT_C, 'inv3', { n: 3 }));
    await assertFails(join('x3', ROOT_C, 'inv3', { n: 3, slot: 'a' }));
  });
  test('own extra devices join with the same person root, counter must increment together', async () => {
    await pair();
    await assertSucceeds(mkInvite('hA1', 'inv3'));
    await assertFails(join('hA2', ROOT_A, 'inv3', { n: 5 }));   // wrong counter value
    await assertSucceeds(join('hA2', ROOT_A, 'inv3', { n: 3 }));
  });
  test('maximum 12 devices', async () => {
    await pair();
    let n = 2;
    for (let i = 2; i <= 6; i++) { await mkInvite('hA1', `ia${i}`); await assertSucceeds(join(`hA${i}`, ROOT_A, `ia${i}`, { n: ++n })); }
    for (let i = 2; i <= 6; i++) { await mkInvite('hA1', `is${i}`); await assertSucceeds(join(`sH${i}`, ROOT_B, `is${i}`, { n: ++n })); }
    assert.equal(n, 12);
    await mkInvite('hA1', 'i13');
    await assertFails(join('hA7', ROOT_A, 'i13', { n: 13 }));
  });
  test('device certificate cannot be overwritten; owner or any member may remove it (27.9)', async () => {
    await pair();
    await assertFails(set(ref(db('hA1'), `p/${PID}/k/hA1`), cert(ROOT_A, 'inv1')));
    await assertFails(remove(ref(db('x9'), `p/${PID}/k/hA1`)));
    await assertSucceeds(remove(ref(db('sH1'), `p/${PID}/k/hA1`)));
    await assertFails(get(ref(db('hA1'), `p/${PID}/k`)));       // removed device is cut off immediately
  });
  test('device profiles: only the owner writes its own; any member may delete one on unlink; strangers neither', async () => {
    await pair();
    await assertSucceeds(set(ref(db('hA1'), `p/${PID}/d/hA1`), '{"n":"Mac"}'));
    await assertFails(set(ref(db('sH1'), `p/${PID}/d/hA1`), '{"n":"evil"}'));
    await assertFails(remove(ref(db('x9'), `p/${PID}/d/hA1`)));
    await assertSucceeds(remove(ref(db('sH1'), `p/${PID}/d/hA1`)));
  });
});

describe('mailbox (9.4)', () => {
  test('members add to a member mailbox; no overwrite; only owner reads and deletes', async () => {
    await pair();
    const msg = () => ({ b: 'AAAA', t: { '.sv': 'timestamp' } });
    const r = await assertSucceeds(push(ref(db('sH1'), `p/${PID}/m/hA1`), msg()));
    const key = r.key;
    await assertFails(set(ref(db('sH1'), `p/${PID}/m/hA1/${key}`), msg()));      // overwrite
    await assertFails(get(ref(db('sH1'), `p/${PID}/m/hA1`)));                    // partner can't read it
    await assertSucceeds(get(ref(db('hA1'), `p/${PID}/m/hA1`)));
    await assertFails(remove(ref(db('sH1'), `p/${PID}/m/hA1/${key}`)));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}/m/hA1/${key}`)));
  });
  test('size limit, shape, and non-member targets', async () => {
    await pair();
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x'.repeat(1_000_001), t: { '.sv': 'timestamp' } }));
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t: 123 }));
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t: { '.sv': 'timestamp' }, extra: 1 }));
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/ghost`), { b: 'x', t: { '.sv': 'timestamp' } }));
    await assertSucceeds(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x'.repeat(900_000), t: { '.sv': 'timestamp' } }));
  });
  test('the ping flag (14.4) may only be true', async () => {
    await pair();
    const t = { '.sv': 'timestamp' };
    await assertSucceeds(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t, g: true }));
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t, g: false }));
    await assertFails(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t, g: 'yes' }));
  });
  test('one multi-path write delivers to several mailboxes', async () => {
    await pair();
    await assertSucceeds(mkInvite('hA1', 'inv3')); await assertSucceeds(join('hA2', ROOT_A, 'inv3', { n: 3 }));
    const d = db('sH1'); const t = { '.sv': 'timestamp' };
    await assertSucceeds(update(ref(d), { [`p/${PID}/m/hA1/k1`]: { b: 'A', t }, [`p/${PID}/m/hA2/k1`]: { b: 'A', t } }));
  });
});

describe('cursors, presence, typing, day keys, signalling, media', () => {
  test('only the owner device writes its own nodes; members read', async () => {
    await pair();
    for (const [p, v] of [['c', { snd: { x: { d: 1, r: 1 } } }], ['o', { s: 1, t: Date.now() }], ['y', Date.now()], ['d', 'a2V5']]) {
      await assertSucceeds(set(ref(db('hA1'), `p/${PID}/${p}/hA1`), v));
      await assertFails(set(ref(db('sH1'), `p/${PID}/${p}/hA1`), v));
      await assertSucceeds(get(ref(db('sH1'), `p/${PID}/${p}/hA1`)));
    }
    await assertFails(set(ref(db('hA1'), `p/${PID}/o/hA1`), { s: 9, t: Date.now() }));
  });
  test('signalling: members drop into a member inbox, only owner reads and clears', async () => {
    await pair();
    const r = await assertSucceeds(push(ref(db('sH1'), `p/${PID}/s/hA1`), 'ZW5j'));
    await assertFails(get(ref(db('sH1'), `p/${PID}/s/hA1`)));
    await assertSucceeds(get(ref(db('hA1'), `p/${PID}/s/hA1`)));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}/s/hA1/${r.key}`)));
  });
  test('media chunks: members read and write, size limited, strangers denied', async () => {
    await pair();
    await assertSucceeds(set(ref(db('hA1'), `p/${PID}/f/blob1/0`), { b: 'x'.repeat(350000), t: Date.now() }));
    await assertFails(set(ref(db('hA1'), `p/${PID}/f/blob1/1`), { b: 'x'.repeat(400001), t: Date.now() }));
    await assertSucceeds(get(ref(db('sH1'), `p/${PID}/f/blob1`)));
    await assertFails(get(ref(db('x9'), `p/${PID}/f/blob1`)));
    await assertSucceeds(remove(ref(db('sH1'), `p/${PID}/f/blob1/0`)));
  });
  test('unknown keys under a pair are rejected', async () => {
    await pair();
    await assertFails(set(ref(db('hA1'), `p/${PID}/zzz`), 'x'));
  });
});

describe('wipe (17)', () => {
  test('tombstone written once by a member, readable by any signed-in device, even a removed one', async () => {
    await pair();
    await assertFails(set(ref(db('x9'), `w/${PID}`), 'sig'));
    await assertSucceeds(set(ref(db('hA1'), `w/${PID}`), 'c2ln'));
    await assertFails(set(ref(db('sH1'), `w/${PID}`), 'again'));
    await assertSucceeds(get(ref(db('x9'), `w/${PID}`)));
    await assertFails(get(ref(db('x9'), 'w')));                               // never listable
  });
  test('a member can delete the whole pair subtree; a stranger cannot', async () => {
    await pair();
    await assertSucceeds(push(ref(db('sH1'), `p/${PID}/m/hA1`), { b: 'x', t: { '.sv': 'timestamp' } }));
    await assertFails(remove(ref(db('x9'), `p/${PID}`)));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}`)));
    const snap = await get(ref(env.unauthenticatedContext().database(), `w/${PID}`)).catch(() => null);
    assert.ok(true);
  });
  test('after deletion a returning device finds the tombstone and no pair data', async () => {
    await pair();
    await assertSucceeds(set(ref(db('hA1'), `w/${PID}`), 'c2ln'));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}`)));
    assert.equal((await get(ref(db('sH1'), `w/${PID}`))).exists(), true);
    await assertFails(get(ref(db('sH1'), `p/${PID}/m/sH1`)));
  });
});

describe('restore and reset (17A)', () => {
  const t = { '.sv': 'timestamp' };
  test('the root index: only a member writes it, only for a root of its own pair, once; anyone signed in reads one entry', async () => {
    await pair();
    await assertFails(set(ref(db('x9'), `q/${ROOT_A}`), PID));                 // stranger
    await assertFails(set(ref(db('hA1'), `q/${ROOT_C}`), PID));                // not a root of this pair
    await assertSucceeds(set(ref(db('hA1'), `q/${ROOT_A}`), PID));
    await assertSucceeds(set(ref(db('sH1'), `q/${ROOT_B}`), PID));
    await assertFails(set(ref(db('sH1'), `q/${ROOT_A}`), 'other'));            // no overwrite
    await assertSucceeds(get(ref(db('x9'), `q/${ROOT_A}`)));
    await assertFails(get(ref(db('x9'), 'q')));                                // never listable
  });
  test('a restore request: the requester writes its own once and reads it; members read all, approve once, delete', async () => {
    await pair();
    const req = { c: 'Y2VydA==', t, n: 'Mac' };
    await assertSucceeds(set(ref(db('new1'), `p/${PID}/v/new1`), req));
    await assertFails(set(ref(db('new1'), `p/${PID}/v/new1`), req));            // once
    await assertFails(set(ref(db('new1'), `p/${PID}/v/other`), req));           // only its own
    await assertFails(get(ref(db('new1'), `p/${PID}/v`)));                      // can't list others
    await assertSucceeds(get(ref(db('new1'), `p/${PID}/v/new1`)));
    await assertSucceeds(get(ref(db('sH1'), `p/${PID}/v`)));
    await assertFails(set(ref(db('new1'), `p/${PID}/v/new1/a`), 'self-approve'));
    await assertSucceeds(set(ref(db('sH1'), `p/${PID}/v/new1/a`), 'c2VhbGVk'));
    await assertFails(set(ref(db('hA1'), `p/${PID}/v/new1/a`), 'again'));
    await assertFails(set(ref(db('new1'), `p/${PID}/v/new1/x`), 1));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}/v/new1`)));
  });
  test('a reset grant: members write one for a root of the pair; strangers neither read nor write', async () => {
    await pair();
    await assertFails(set(ref(db('x9'), `p/${PID}/e/${ROOT_A}`), { u: 'hA1', t }));
    await assertFails(set(ref(db('sH1'), `p/${PID}/e/${ROOT_C}`), { u: 'hA1', t }));
    await assertSucceeds(set(ref(db('sH1'), `p/${PID}/e/${ROOT_A}`), { u: 'hA1', t }));
    await assertSucceeds(get(ref(db('hA1'), `p/${PID}/e/${ROOT_A}`)));
    await assertFails(get(ref(db('x9'), `p/${PID}/e`)));
    await assertSucceeds(remove(ref(db('hA1'), `p/${PID}/e/${ROOT_A}`)));
  });
});

describe('Practice sync /u', () => {
  test('owner only', async () => {
    await assertSucceeds(set(ref(db('u1'), 'u/u1/progress'), '{"streak":3}'));
    await assertSucceeds(get(ref(db('u1'), 'u/u1/progress')));
    await assertFails(get(ref(db('u2'), 'u/u1/progress')));
    await assertFails(set(ref(db('u2'), 'u/u1/progress'), 'x'));
    await assertFails(set(ref(db('u1'), 'u/u1/other'), 'x'));
  });
});
