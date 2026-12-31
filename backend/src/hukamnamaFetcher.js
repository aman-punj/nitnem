'use strict';

const logger = require('./logger');

const GURBANINOW_URL = 'https://api.gurbaninow.com/v2/hukamnama';
const BANIDB_URL = 'https://api.banidb.com/v2/hukamnamas';
const MAX_RETRIES = 3;
const RETRY_DELAY_MS = 2000;
const TIMEOUT_MS = 15_000;

// Share of lines that must match for two sources to count as the same Hukamnama.
// Not 100% because the sources differ slightly in spelling and headings.
const SAME_TEXT_RATIO = 0.8;

/** The source answered, but does not have the requested day's Hukamnama yet. */
class NotReadyError extends Error {
  constructor(reason, message) {
    super(message);
    this.name = 'NotReadyError';
    this.reason = reason;
  }
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

/** '2026-01-05' → '2026/1/5', the path both APIs expect. */
function datePath(dateKey) {
  return dateKey.split('-').map(Number).join('/');
}

function toDateKey(year, month, day) {
  return [year, String(month).padStart(2, '0'), String(day).padStart(2, '0')].join('-');
}

function getJson(url) {
  return fetch(url, {
    headers: { Accept: 'application/json' },
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
}

/**
 * Fetches the Hukamnama of one exact day from GurbaniNow.
 *
 * Throws NotReadyError when that day is not published or the response is for
 * another day, and a plain Error when the source cannot be used at all.
 */
async function fetchHukamnama(dateKey, { retries = MAX_RETRIES } = {}) {
  let lastError;

  for (let attempt = 1; attempt <= retries; attempt++) {
    try {
      logger.info('Fetching Hukamnama from GurbaniNow API', { date: dateKey, attempt });

      // GurbaniNow's CDN keeps a dated page for 5 days. The changing query string
      // makes sure we see a page that was published or corrected since then.
      const res = await getJson(`${GURBANINOW_URL}/${datePath(dateKey)}?t=${Date.now()}`);
      const data = await readResponse(res, dateKey);
      logger.info('Parsed Hukamnama from GurbaniNow API', {
        date: data.date,
        ang: data.ang,
        gurmukhiLines: data.gurmukhi.split('\n').length,
        hasEnglish: data.translationEnglish.length > 0,
        hasPunjabi: data.translationPunjabi.length > 0,
      });
      return data;
    } catch (err) {
      if (err instanceof NotReadyError) throw err;
      lastError = err;
      logger.warn(`Fetch attempt ${attempt} failed`, { error: err.message });
      if (attempt < retries) await sleep(RETRY_DELAY_MS * attempt);
    }
  }

  throw new Error(
    `Failed to fetch Hukamnama after ${retries} attempts: ${lastError?.message}`
  );
}

async function readResponse(res, dateKey) {
  const json = await res.json().catch(() => null);

  // A day that is not published yet comes back as HTTP 500 with this message.
  if (/hukamnama not available/i.test(json?.error?.message ?? '')) {
    throw new NotReadyError('not_published', `Hukamnama for ${dateKey} is not published yet`);
  }
  if (!res.ok) throw new Error(`API responded with HTTP ${res.status}`);
  if (!json || json.error) throw new Error('API returned an error or invalid JSON');

  return parseResponse(json, dateKey);
}

function parseResponse(json, dateKey) {
  const { year, monthno, date } = json.date?.gregorian ?? {};
  if (!year || !monthno || !date) throw new Error('Validation failed: no date in response');

  const responseDate = toDateKey(year, monthno, date);
  if (responseDate !== dateKey) {
    throw new NotReadyError('wrong_date', `Asked for ${dateKey} but received ${responseDate}`);
  }

  const gurmukhiLines = [];
  const englishLines = [];
  const punjabiLines = [];

  for (const entry of json.hukamnama ?? []) {
    const line = entry.line;
    if (!line) continue;

    const gurmukhi = line.gurmukhi?.unicode?.trim();
    if (gurmukhi) gurmukhiLines.push(gurmukhi);

    const english = line.translation?.english?.default?.trim();
    if (english) englishLines.push(english);

    const punjabi = line.translation?.punjabi?.default?.unicode?.trim();
    if (punjabi) punjabiLines.push(punjabi);
  }

  if (gurmukhiLines.length === 0) {
    throw new NotReadyError('no_text', `Response for ${dateKey} has no Gurmukhi text`);
  }

  const ang = json.hukamnamainfo?.pageno ?? null;

  return {
    date: dateKey,
    ang,
    gurmukhi: gurmukhiLines.join('\n'),
    translationEnglish: englishLines.join('\n'),
    translationPunjabi: punjabiLines.join('\n'),
    source: ang ? `Sri Darbar Sahib, Amritsar — Ang ${ang}` : 'Sri Darbar Sahib, Amritsar',
  };
}

/**
 * Asks BaniDB whether `data` really is the Hukamnama of `data.date`.
 * Any doubt (day missing, other date, other text, source down) returns false.
 */
async function confirmWithBaniDb(data) {
  try {
    const res = await getJson(`${BANIDB_URL}/${datePath(data.date)}`);
    if (!res.ok) throw new Error(`BaniDB responded with HTTP ${res.status}`);

    const json = await res.json();
    const { year, month, date } = json.date?.gregorian ?? {};
    if (toDateKey(year, month, date) !== data.date) throw new Error('BaniDB sent another date');

    const shabads = json.shabads ?? [];
    const text = shabads
      .flatMap((shabad) => shabad.verses ?? [])
      .map((verse) => verse.verse?.unicode ?? '')
      .join('\n');

    const sameAng = Number(shabads[0]?.shabadInfo?.pageNo) === Number(data.ang);
    const confirmed = sameAng && isSameText(data.gurmukhi, text);
    logger.info('Checked Hukamnama with BaniDB', { date: data.date, confirmed });
    return confirmed;
  } catch (err) {
    logger.warn('Could not confirm Hukamnama with BaniDB', { error: err.message });
    return false;
  }
}

/** Reduces text to its base Gurmukhi letters, one string per line. */
function letterLines(text) {
  return (text ?? '')
    .normalize('NFD')
    .split('\n')
    .map((line) => line.replace(/[^\u0A05-\u0A39\u0A72-\u0A74]/g, ''))
    .filter(Boolean);
}

function isSameText(a, b) {
  const linesA = letterLines(a);
  const linesB = letterLines(b);
  if (linesA.length === 0 || linesB.length === 0) return false;

  const setB = new Set(linesB);
  const shared = linesA.filter((line) => setB.has(line)).length;
  return shared / Math.max(linesA.length, linesB.length) >= SAME_TEXT_RATIO;
}

module.exports = { fetchHukamnama, confirmWithBaniDb, isSameText, NotReadyError };
