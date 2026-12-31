'use strict';

const {
  fetchHukamnama,
  confirmWithBaniDb,
  isSameText,
  NotReadyError,
} = require('./hukamnamaFetcher');
const { readSavedText, storeHukamnama, releaseNotification } = require('./firestore');
const { sendHukamnamaNotification } = require('./fcm');
const { indiaDateKey, previousDateKey } = require('./indiaDate');
const logger = require('./logger');

/** GurbaniNow's text for an earlier day, or null when it cannot be read. */
async function readPublishedText(dateKey) {
  try {
    return (await fetchHukamnama(dateKey, { retries: 1 })).gurmukhi;
  } catch {
    return null;
  }
}

/**
 * Guards against an older text arriving under today's date label.
 *
 * Compares with the last two days, as text two days old has been served before.
 * Both the saved and the published text are used, because a saved record can itself
 * be wrong. A match may be a genuine repeat, so BaniDB decides.
 */
async function assertNotOlderText(data) {
  const yesterday = previousDateKey(data.date);
  const days = [yesterday, previousDateKey(yesterday)];
  const [saved, published] = await Promise.all([
    Promise.all(days.map(readSavedText)),
    Promise.all(days.map(readPublishedText)),
  ]);

  const isRepeat = [...saved, ...published].some((text) => isSameText(text, data.gurmukhi));
  const canCompare = published.every(Boolean);
  if (canCompare && !isRepeat) return;

  logger.warn('Hukamnama needs a second source', { date: data.date, isRepeat, canCompare });
  if (await confirmWithBaniDb(data)) return;

  throw new NotReadyError(
    'unconfirmed',
    `Text for ${data.date} may be an older day's and is not confirmed by BaniDB`
  );
}

/** Runs one sync. Safe to call many times a day: it notifies once per day at most. */
async function runSync(now = new Date()) {
  const date = indiaDateKey(now);

  let data;
  try {
    data = await fetchHukamnama(date);
    await assertNotOlderText(data);
  } catch (err) {
    if (!(err instanceof NotReadyError)) throw err;
    logger.warn('Hukamnama not ready yet', { date, reason: err.reason, detail: err.message });
    return { success: false, status: 'not_ready', date, reason: err.reason };
  }

  const { status, shouldNotify } = await storeHukamnama(data);
  if (shouldNotify) {
    try {
      await sendHukamnamaNotification();
    } catch (err) {
      await releaseNotification(date);
      throw err;
    }
  }

  return { success: true, status, date, notified: shouldNotify };
}

/**
 * POST /sync-hukamnama
 *   200 { success: true,  status: 'saved' | 'corrected' | 'unchanged' | 'superseded' }
 *   200 { success: false, status: 'not_ready', reason }  nothing written, try again later
 *   500 { success: false, status: 'error' }              a real failure
 */
async function syncHukamnama(req, res) {
  const start = Date.now();
  logger.info('Hukamnama sync started');

  try {
    const result = await runSync();
    logger.info('Hukamnama sync finished', { ...result, duration: Date.now() - start });
    res.json(result);
  } catch (err) {
    logger.error('Hukamnama sync failed', { error: err.message, duration: Date.now() - start });
    res.status(500).json({ success: false, status: 'error' });
  }
}

module.exports = { syncHukamnama, runSync };
