'use strict';

const { test, describe, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');

const fakes = require('../testSupport/fakes');
fakes.install();
const { state, world, gurbaniNow, baniDb, notPublished } = fakes;

const { runSync, syncHukamnama } = require('../src/syncHandler');
const { indiaDateKey, previousDateKey } = require('../src/indiaDate');
const { isSameText } = require('../src/hukamnamaFetcher');

const TODAY = '2026-12-31';
const YESTERDAY = '2026-12-30';
const BEFORE = '2026-12-29';
const NOW = new Date('2026-12-31T00:30:00Z'); // 06:00 India

const OLD = ['ਸੋਰਠਿ ਮਹਲਾ ੫ ॥', 'ਗੁਰੁ ਪੂਰਾ ਭੇਟਿਓ ਵਡਭਾਗੀ ॥', 'ਮਨਹਿ ਭਇਆ ਪਰਗਾਸਾ ॥', 'ਕੋਇ ਨ ਪਹੁਚਨਹਾਰਾ ਦੂਜਾ ॥', 'ਅਪੁਨੇ ਸਾਹਿਬ ਕਾ ਭਰਵਾਸਾ ॥'];
const NEW = ['ਧਨਾਸਰੀ ਮਹਲਾ ੧ ॥', 'ਜੀਉ ਡਰਤੁ ਹੈ ਆਪਣਾ ॥', 'ਦੂਖ ਵਿਸਾਰਣੁ ਸੇਵਿਆ ॥', 'ਸਾਹਿਬੁ ਮੇਰਾ ਨੀਤ ਨਵਾ ॥', 'ਸਦਾ ਸਦਾ ਦਾਤਾਰੁ ॥'];
const NEXT = ['ਬਿਲਾਵਲੁ ਮਹਲਾ ੪ ॥', 'ਹਰਿ ਹਰਿ ਨਾਮੁ ਸੀਤਲ ਜਲੁ ਧਿਆਵਹੁ ॥', 'ਖੋਜਤ ਖੋਜਤ ਲਾਧਾ ॥', 'ਤੁਮ ਸਮਰਥ ਅਗਥ ਅਗੋਚਰ ॥', 'ਨਾਨਕ ਜਨ ਕਉ ਕਿਰਪਾ ਧਾਰਹੁ ॥'];

const OLDER = ['ਰਾਮਕਲੀ ਮਹਲਾ ੩ ॥', 'ਸਤਿਗੁਰ ਤੇ ਸੋਝੀ ਪਾਇ ॥', 'ਅੰਮ੍ਰਿਤੁ ਪੀਵਹੁ ਭਾਈ ॥', 'ਮਨਮੁਖ ਭਰਮਿ ਭੁਲਾਣੇ ॥', 'ਗੁਰਮੁਖਿ ਲਾਹਾ ਲੈ ਗਏ ॥'];

const doc = (id) => state.docs.get(`hukamnama/${id}`);
const seed = (id, date, lines, extra = {}) =>
  state.docs.set(`hukamnama/${id}`, { date, gurmukhi: lines.join('\n'), ...extra });
const nothingHappened = () => {
  assert.deepEqual(state.writes, []);
  assert.equal(state.sent.length, 0);
};

/** GurbaniNow serves both previous days. */
function publishPrevious(yesterday = OLD, before = OLDER) {
  world.gn(YESTERDAY, gurbaniNow(YESTERDAY, yesterday));
  world.gn(BEFORE, gurbaniNow(BEFORE, before));
}
const baniDbMissing = () => world.bd(TODAY, { status: 404, body: { error: true } });

/** Two previous days published and saved, today published with new text. */
function normalDay() {
  seed(BEFORE, BEFORE, OLDER);
  seed(YESTERDAY, YESTERDAY, OLD);
  seed('today', YESTERDAY, OLD, { fcmSent: true });
  publishPrevious();
  world.gn(TODAY, gurbaniNow(TODAY, NEW));
}

async function handle() {
  const out = { code: 200 };
  const res = {
    status(code) { out.code = code; return this; },
    json(body) { out.body = body; return this; },
  };
  await syncHukamnama({}, res);
  return out;
}

/** Runs the handler as if the clock showed `now`. */
async function handleAt(t, now = NOW) {
  t.mock.timers.enable({ apis: ['Date'], now });
  return handle();
}

beforeEach(() => fakes.reset());
afterEach(() => assert.deepEqual(state.unexpected, [], 'unexpected URL requested'));

describe('normal day', () => {
  test('saves both docs and notifies once, after the save', async () => {
    normalDay();
    const result = await runSync(NOW);

    assert.deepEqual(result, { success: true, status: 'saved', date: TODAY, notified: true });
    for (const id of ['today', TODAY]) {
      assert.equal(doc(id).date, TODAY);
      assert.equal(doc(id).gurmukhi, NEW.join('\n'));
      assert.equal(doc(id).translationEnglish, 'english 0\nenglish 1\nenglish 2\nenglish 3\nenglish 4');
      assert.equal(doc(id).translationPunjabi.split('\n').length, 5);
      assert.equal(doc(id).source, 'Sri Darbar Sahib, Amritsar — Ang 661');
      assert.equal(doc(id).updatedAt, fakes.SERVER_TIME);
    }
    assert.equal(doc('today').fcmSent, true);
    assert.equal(doc(TODAY).fcmSent, undefined);
    assert.equal(state.sent.length, 1);
    assert.equal(state.sent[0].topic, 'hukamnama');
    assert.deepEqual(state.events, ['commit', 'send']);
    assert.ok(state.requests.every((u) => !u.includes('banidb')), 'BaniDB not needed');
    assert.match(state.requests[0], /hukamnama\/2026\/12\/31\?t=\d+$/);
  });

  test('empty database: saves when both GurbaniNow previous days differ', async () => {
    publishPrevious();
    world.gn(TODAY, gurbaniNow(TODAY, NEW));
    assert.equal((await runSync(NOW)).status, 'saved');
    assert.equal(state.sent.length, 1);
  });

  test('yesterday fcmSent true does not suppress the new day', async () => {
    normalDay();
    assert.equal((await runSync(NOW)).notified, true);
    assert.equal(state.sent.length, 1);
  });

  test('handler answers 200 with the result', async (t) => {
    normalDay();
    const out = await handleAt(t);
    assert.equal(out.code, 200);
    assert.equal(out.body.status, 'saved');
  });
});

describe('not ready: nothing written, nothing sent', () => {
  async function expectNotReady(reason) {
    const result = await runSync(NOW);
    assert.deepEqual(result, { success: false, status: 'not_ready', date: TODAY, reason });
    nothingHappened();
  }

  for (const [name, setup, text] of [
    ['the saved yesterday record alone', () => { seed(YESTERDAY, YESTERDAY, OLD); publishPrevious(NEXT); }, OLD],
    ['the saved two-days-old record alone', () => { seed(BEFORE, BEFORE, OLDER); publishPrevious(OLD, NEXT); }, OLDER],
    ['GurbaniNow yesterday alone, saved record wrong', () => { seed(YESTERDAY, YESTERDAY, NEXT); publishPrevious(); }, OLD],
    ['GurbaniNow two days back alone, saved record wrong', () => { seed(BEFORE, BEFORE, NEXT); publishPrevious(); }, OLDER],
    ['GurbaniNow two days back alone, nothing saved', () => publishPrevious(), OLDER],
  ]) {
    test(`older text detected by ${name}`, async () => {
      setup();
      world.gn(TODAY, gurbaniNow(TODAY, text));
      world.bd(TODAY, baniDb(TODAY, NEW));
      await expectNotReady('unconfirmed');
      for (const day of ['2026/12/30?', '2026/12/29?']) {
        assert.equal(state.requests.filter((u) => u.includes(day)).length, 1, day);
      }
    });
  }

  test('older text with small spelling differences is still older', async () => {
    seed(YESTERDAY, YESTERDAY, OLD);
    publishPrevious(NEXT);
    world.gn(TODAY, gurbaniNow(TODAY, OLD.map((l) => l.replace(/[\u0A3E-\u0A4C]/g, ''))));
    baniDbMissing();
    await expectNotReady('unconfirmed');
  });

  test('wrong date label, without retrying', async () => {
    world.gn(TODAY, gurbaniNow(YESTERDAY, OLD));
    await expectNotReady('wrong_date');
    assert.equal(state.requests.length, 1);
  });

  test('not published (HTTP 500 message), without retrying', async (t) => {
    world.gn(TODAY, notPublished());
    await expectNotReady('not_published');
    assert.equal(state.requests.length, 1);
    const out = await handleAt(t);
    assert.equal(out.code, 200);
    assert.equal(out.body.status, 'not_ready');
  });

  for (const [name, edit] of [
    ['empty list', (b) => { b.hukamnama = []; }],
    ['missing list', (b) => { delete b.hukamnama; }],
    ['blank lines', (b) => { b.hukamnama.forEach((e) => { e.line.gurmukhi.unicode = '  '; }); }],
    ['entries without line', (b) => { b.hukamnama = [{}, {}]; }],
  ]) {
    test(`no text: ${name}`, async () => {
      const reply = gurbaniNow(TODAY, NEW);
      edit(reply.body);
      world.gn(TODAY, reply);
      await expectNotReady('no_text');
    });
  }

});

describe('a previous-day page cannot be read: BaniDB must confirm', () => {
  const unreadable = (day) => ({
    'not published': notPublished(),
    'network error': { throws: 'ECONNRESET' },
    'HTTP 502': { status: 502, raw: '<html>' },
    'wrong date': gurbaniNow('2026-12-01', NEXT),
    'no text': gurbaniNow(day, []),
  });

  for (const day of [YESTERDAY, BEFORE]) {
    for (const [name, reply] of Object.entries(unreadable(day))) {
      test(`${day} ${name}: a wrong saved record cannot let old text through`, async () => {
        // The saved records differ from the stale text, so only the page could tell.
        seed(YESTERDAY, YESTERDAY, NEXT);
        seed(BEFORE, BEFORE, NEXT);
        publishPrevious();
        world.gn(day, reply);
        world.gn(TODAY, gurbaniNow(TODAY, day === YESTERDAY ? OLD : OLDER));
        baniDbMissing();
        assert.equal((await runSync(NOW)).reason, 'unconfirmed');
        nothingHappened();
      });
    }

    test(`${day} unreadable: new text waits for BaniDB, then saves`, async () => {
      normalDay();
      world.gn(day, { throws: 'ECONNRESET' });
      baniDbMissing();
      assert.equal((await runSync(NOW)).reason, 'unconfirmed');
      nothingHappened();
      const path = day.split('-').map(Number).join('/');
      assert.equal(state.requests.filter((u) => u.includes(`/${path}?`)).length, 1, 'no retry');

      world.bd(TODAY, baniDb(TODAY, NEW));
      assert.equal((await runSync(NOW)).status, 'saved');
      assert.equal(state.sent.length, 1);
    });
  }
});

describe('genuine repeat', () => {
  function repeat() {
    seed(YESTERDAY, YESTERDAY, OLD);
    seed('today', YESTERDAY, OLD, { fcmSent: true });
    publishPrevious();
    world.gn(TODAY, gurbaniNow(TODAY, OLD));
  }

  test('two-days-old text is saved when BaniDB confirms it', async () => {
    publishPrevious();
    world.gn(TODAY, gurbaniNow(TODAY, OLDER));
    world.bd(TODAY, baniDb(TODAY, OLDER));
    assert.equal((await runSync(NOW)).status, 'saved');
    assert.equal(state.sent.length, 1);
  });

  test('saved and notified when BaniDB confirms', async () => {
    repeat();
    world.bd(TODAY, baniDb(TODAY, OLD));
    assert.equal((await runSync(NOW)).status, 'saved');
    assert.equal(doc(TODAY).gurmukhi, OLD.join('\n'));
    assert.equal(state.sent.length, 1);
  });

  for (const [name, reply] of [
    ['down', { throws: 'ECONNREFUSED' }],
    ['HTTP 503', { status: 503, body: {} }],
    ['not JSON', { status: 200, raw: '<html>' }],
    ['missing day', { status: 404, body: { error: true } }],
    ['other text', baniDb(TODAY, NEW)],
    ['other ang', baniDb(TODAY, OLD, { ang: 700 })],
    ['other date', baniDb(YESTERDAY, OLD)],
    ['no verses', baniDb(TODAY, [])],
  ]) {
    test(`held back when BaniDB is ${name}, saved by a later run`, async () => {
      repeat();
      world.bd(TODAY, reply);
      assert.equal((await runSync(NOW)).reason, 'unconfirmed');
      nothingHappened();

      world.bd(TODAY, baniDb(TODAY, OLD));
      assert.equal((await runSync(NOW)).status, 'saved');
      assert.equal(state.sent.length, 1);
    });
  }
});

describe('dates', () => {
  for (const [instant, key] of [
    ['2026-12-30T18:29:59Z', '2026-12-30'],
    ['2026-12-30T18:30:00Z', '2026-12-31'],
    ['2026-12-31T00:30:00Z', '2026-12-31'],
    ['2026-12-31T18:29:59Z', '2026-12-31'],
    ['2026-12-31T18:30:00Z', '2027-01-01'],
    ['2028-02-28T18:30:00Z', '2028-02-29'],
  ]) {
    test(`${instant} is ${key} in India`, () => assert.equal(indiaDateKey(new Date(instant)), key));
  }

  test('previous day across month, year and leap day', () => {
    assert.equal(previousDateKey('2027-01-01'), '2026-12-31');
    assert.equal(previousDateKey('2026-03-01'), '2026-02-28');
    assert.equal(previousDateKey('2028-03-01'), '2028-02-29');
  });

  test('new year run asks for unpadded paths of both years', async () => {
    seed('today', '2026-12-31', OLD, { fcmSent: true });
    world.gn('2026-12-31', gurbaniNow('2026-12-31', OLD));
    world.gn('2026-12-30', gurbaniNow('2026-12-30', OLDER));
    world.gn('2027-01-01', gurbaniNow('2027-01-01', NEW));
    const result = await runSync(new Date('2026-12-31T18:30:00Z'));
    assert.equal(result.date, '2027-01-01');
    assert.equal(doc('today').date, '2027-01-01');
    assert.equal(state.sent.length, 1);
    assert.ok(state.requests.some((u) => u.includes('/2027/1/1?')));
  });

  test('results do not depend on the process time zone', () => {
    const script = `
      const { indiaDateKey, previousDateKey } = require(${JSON.stringify(require.resolve('../src/indiaDate'))});
      const keys = ['2026-12-30T18:29:59Z', '2026-12-30T18:30:00Z', '2026-12-31T18:30:00Z']
        .map((i) => indiaDateKey(new Date(i)));
      process.stdout.write(JSON.stringify([...keys, ...keys.map(previousDateKey)]));
    `;
    const expected = ['2026-12-30', '2026-12-31', '2027-01-01', '2026-12-29', '2026-12-30', '2026-12-31'];
    for (const TZ of ['UTC', 'Asia/Kolkata', 'Pacific/Kiritimati', 'Pacific/Pago_Pago', 'America/Toronto']) {
      const out = execFileSync(process.execPath, ['-e', script], { env: { ...process.env, TZ } });
      assert.deepEqual(JSON.parse(out), expected, TZ);
    }
  });
});

describe('reruns and concurrency', () => {
  test('second run is unchanged and silent', async () => {
    normalDay();
    await runSync(NOW);
    assert.deepEqual(await runSync(NOW), { success: true, status: 'unchanged', date: TODAY, notified: false });
    assert.equal(doc('today').fcmSent, true);
    assert.equal(state.sent.length, 1);
  });

  for (const count of [2, 4]) {
    test(`${count} concurrent runs send exactly one notification`, async () => {
      normalDay();
      const results = await Promise.all(Array.from({ length: count }, () => runSync(NOW)));
      assert.equal(results.filter((r) => r.notified).length, 1);
      assert.equal(results.filter((r) => r.status === 'saved').length, 1);
      assert.equal(state.sent.length, 1);
      assert.ok(state.txAttempts > count, 'transactions really overlapped');
    });
  }

  test('wrong text already saved today is corrected without a second notification', async () => {
    normalDay();
    seed('today', TODAY, OLD, { fcmSent: true });
    seed(TODAY, TODAY, OLD);
    assert.deepEqual(await runSync(NOW), { success: true, status: 'corrected', date: TODAY, notified: false });
    assert.equal(doc('today').gurmukhi, NEW.join('\n'));
    assert.equal(doc(TODAY).gurmukhi, NEW.join('\n'));
    assert.equal(doc('today').fcmSent, true);
    assert.equal(state.sent.length, 0);
  });

  test('late run for the old day does not overwrite the newer today', async () => {
    seed('today', '2027-01-01', NEXT, { fcmSent: true });
    publishPrevious();
    world.gn(TODAY, gurbaniNow(TODAY, NEW));
    assert.deepEqual(await runSync(NOW), { success: true, status: 'superseded', date: TODAY, notified: false });
    nothingHappened();
    assert.equal(doc('today').gurmukhi, NEXT.join('\n'));
  });
});

describe('failures', () => {
  test('failed send: 500, claim released, next run notifies once', async (t) => {
    normalDay();
    state.sendErrors.push(new Error('FCM unavailable'));
    const out = await handleAt(t);
    assert.equal(out.code, 500);
    assert.deepEqual(out.body, { success: false, status: 'error' });
    assert.equal(doc('today').fcmSent, false);
    assert.ok(!('fcmSentAt' in doc('today')));
    assert.equal(doc('today').gurmukhi, NEW.join('\n'));

    assert.equal((await runSync(NOW)).notified, true);
    assert.equal((await runSync(NOW)).notified, false);
    assert.equal(state.sent.length, 1);
  });

  for (const [name, reply] of [
    ['network error', { throws: 'ECONNRESET' }],
    ['HTTP 502 with HTML', { status: 502, raw: '<html>' }],
    ['HTTP 502 with JSON', { status: 502, body: {} }],
    ['200 with error flag', { status: 200, body: { error: true } }],
    ['200 not JSON', { status: 200, raw: 'oops' }],
    ['response without a date', { status: 200, body: { hukamnama: [], error: false } }],
  ]) {
    test(`${name}: 500 after 3 attempts, nothing written`, async (t) => {
      world.gn(TODAY, reply);
      const out = await handleAt(t);
      assert.equal(out.code, 500);
      assert.deepEqual(out.body, { success: false, status: 'error' });
      assert.equal(state.requests.length, 3);
      assert.deepEqual(state.sleeps, [2000, 4000]);
      nothingHappened();
    });
  }

  test('recovers on the third attempt', async () => {
    normalDay();
    let calls = 0;
    world.gn(TODAY, () => (++calls < 3 ? { throws: 'ECONNRESET' } : gurbaniNow(TODAY, NEW)));
    assert.equal((await runSync(NOW)).status, 'saved');
  });

  test('failed transaction: 500, nothing written or sent', async (t) => {
    normalDay();
    state.failCommit = new Error('ABORTED');
    assert.equal((await handleAt(t)).code, 500);
    nothingHappened();
  });
});

test('isSameText: empty never matches, different shabads differ', () => {
  assert.equal(isSameText('', ''), false);
  assert.equal(isSameText(null, OLD.join('\n')), false);
  assert.equal(isSameText(OLD.join('\n'), NEW.join('\n')), false);
  assert.equal(isSameText(OLD.join('\n'), OLD.slice(0, 4).join('\n')), true);
  assert.equal(isSameText(OLD.join('\n'), OLD.slice(0, 3).join('\n')), false);
});

describe('former defects', () => {
  test('a slow failed send does not release the next day\'s claim', async () => {
    normalDay();
    state.sendErrors.push(new Error('send timeout'));
    state.onSend = async () => {
      // While this send hangs, the next day is saved and notified by another run.
      seed('today', '2027-01-01', NEXT, { fcmSent: true, fcmSentAt: fakes.SERVER_TIME });
    };
    await assert.rejects(runSync(NOW), /send timeout/);
    assert.equal(doc('today').fcmSent, true);
    assert.equal(doc('today').fcmSentAt, fakes.SERVER_TIME);
  });

  for (const status of [503, 500, 200]) {
    test(`"Service temporarily not available" (HTTP ${status}) gives 500 after 3 attempts`, async (t) => {
      world.gn(TODAY, { status, body: { error: { message: 'Service temporarily not available' } } });
      const out = await handleAt(t);
      assert.equal(out.code, 500);
      assert.deepEqual(out.body, { success: false, status: 'error' });
      assert.equal(state.requests.length, 3);
      nothingHappened();
    });
  }
});
