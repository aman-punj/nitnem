'use strict';

const admin = require('firebase-admin');
const logger = require('./logger');

function parsePositiveInt(raw, fallback) {
  const n = Number.parseInt(String(raw ?? ''), 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function isRejectedContentType(contentType) {
  const ct = contentType.toLowerCase();
  return (
    ct.includes('text/html') ||
    ct.includes('text/plain') ||
    ct.includes('application/json') ||
    ct.includes('application/xml') ||
    ct.includes('text/xml')
  );
}

function isHlsPlaylist(url, contentType) {
  const ct = contentType.toLowerCase();
  const cleanUrl = url.split('?')[0].toLowerCase();
  return (
    ct.includes('mpegurl') ||
    cleanUrl.endsWith('.m3u8') ||
    cleanUrl.endsWith('.m3u')
  );
}

async function readUpToBytes(response, targetBytes, controller) {
  if (!response.body) return { bytes: 0, preview: '' };

  const reader = response.body.getReader();
  const chunks = [];
  let total = 0;

  try {
    while (total < targetBytes) {
      const { done, value } = await reader.read();
      if (done) break;
      if (value && value.byteLength > 0) {
        chunks.push(value);
        total += value.byteLength;
      }
    }
  } finally {
    // Cancel/abort immediately once enough stream bytes are verified so live streams don't hang.
    try {
      await reader.cancel();
    } catch {
      // Ignore cancel errors on already-aborted streams.
    }
    try {
      reader.releaseLock();
    } catch {
      // Ignore lock release errors.
    }
    controller.abort();
  }

  const previewBuffer = Buffer.concat(chunks.map((c) => Buffer.from(c))).subarray(0, 256);
  return { bytes: total, preview: previewBuffer.toString('utf8').trimStart() };
}

async function probeHls(playlistUrl, playlistText, timeoutMs) {
  const lines = playlistText
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('#'));

  if (lines.length === 0) {
    return { ok: false, reason: 'HLS playlist contains no media entries' };
  }

  const firstTarget = new URL(lines[0], playlistUrl).toString();
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const segRes = await fetch(firstTarget, {
      method: 'GET',
      redirect: 'follow',
      signal: controller.signal,
      headers: { 'User-Agent': 'NitnemLiveHealthCheck/1.0' },
    });

    if (!segRes.ok) {
      return { ok: false, reason: `HLS segment returned HTTP ${segRes.status}` };
    }

    const segType = segRes.headers.get('content-type') ?? '';
    if (isHlsPlaylist(firstTarget, segType)) {
      const nestedText = await segRes.text();
      return probeHls(firstTarget, nestedText, timeoutMs);
    }

    const { bytes } = await readUpToBytes(segRes, 512, controller);
    if (bytes < 64) {
      return { ok: false, reason: `HLS segment too small (${bytes} bytes)` };
    }

    return { ok: true, detail: `HLS active (${bytes}+ bytes from segment)` };
  } catch (err) {
    if (err.name === 'AbortError') {
      return { ok: false, reason: 'HLS segment probe timed out' };
    }
    return { ok: false, reason: `HLS segment error: ${err.message}` };
  } finally {
    clearTimeout(timer);
  }
}

async function probeAudioStreamOnce(audioUrl, { timeoutMs, minAudioBytes }) {
  if (!audioUrl || !audioUrl.startsWith('https://')) {
    return { ok: false, reason: 'Missing or non-HTTPS audio_url' };
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const res = await fetch(audioUrl, {
      method: 'GET',
      redirect: 'follow',
      signal: controller.signal,
      headers: {
        'User-Agent': 'NitnemLiveHealthCheck/1.0',
        'Icy-MetaData': '0',
      },
    });

    if (!res.ok) {
      return { ok: false, reason: `HTTP ${res.status} ${res.statusText}`.trim() };
    }

    const contentType = res.headers.get('content-type') ?? '';
    if (isRejectedContentType(contentType)) {
      return { ok: false, reason: `Unexpected content-type: ${contentType}` };
    }

    if (isHlsPlaylist(audioUrl, contentType)) {
      const text = await res.text();
      if (!text.includes('#EXTM3U')) {
        return { ok: false, reason: 'Invalid HLS playlist (missing #EXTM3U)' };
      }
      return await probeHls(audioUrl, text, timeoutMs);
    }

    const { bytes, preview } = await readUpToBytes(res, minAudioBytes, controller);
    if (bytes < minAudioBytes) {
      return { ok: false, reason: `Stream returned only ${bytes} bytes` };
    }

    const lowerPreview = preview.toLowerCase();
    if (lowerPreview.startsWith('<!doctype') || lowerPreview.startsWith('<html')) {
      return { ok: false, reason: 'Stream returned HTML instead of audio bytes' };
    }

    return {
      ok: true,
      detail: `Audio flowing (${bytes}+ bytes, content-type: ${contentType || 'unknown'})`,
    };
  } catch (err) {
    if (err.name === 'AbortError') {
      return { ok: false, reason: `Timed out after ${timeoutMs}ms` };
    }
    return { ok: false, reason: err.message };
  } finally {
    clearTimeout(timer);
  }
}

async function probeYoutubeLiveOnce(youtubeUrl, { timeoutMs }) {
  if (!youtubeUrl || !youtubeUrl.startsWith('https://')) {
    return { ok: false, reason: 'Missing or non-HTTPS youtube_url' };
  }

  try {
    const res = await fetch(youtubeUrl, {
      method: 'GET',
      redirect: 'follow',
      signal: AbortSignal.timeout(timeoutMs),
      headers: {
        'User-Agent':
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    });

    if (!res.ok) {
      return { ok: false, reason: `YouTube returned HTTP ${res.status}` };
    }

    const html = await res.text();
    const isLiveNow =
      html.includes('"isLiveNow":true') ||
      (html.includes('"isLive":true') && !html.includes('"endDate"'));

    return isLiveNow
      ? { ok: true, detail: 'YouTube page indicates active live stream' }
      : { ok: false, reason: 'YouTube page does not indicate an active live broadcast' };
  } catch (err) {
    return { ok: false, reason: err.message };
  }
}

async function probeWithRetries(probeFn, { probeRetries, retryDelayMs }) {
  let lastResult = { ok: false, reason: 'Not probed' };

  for (let attempt = 1; attempt <= probeRetries; attempt++) {
    lastResult = await probeFn();
    if (lastResult.ok) {
      return { ...lastResult, attempts: attempt };
    }
    if (attempt < probeRetries) {
      await sleep(retryDelayMs);
    }
  }

  return { ...lastResult, attempts: probeRetries };
}

function getEffectiveEnabled(data) {
  if (data.type === 'audio_stream') {
    return data.stream_enabled ?? data.enabled ?? false;
  }
  return Boolean(data.enabled);
}

async function checkSingleDoc(docSnap, options) {
  const data = docSnap.data();
  const docId = docSnap.id;
  const title = data.titles?.en || data.id || docId;

  if (data.auto_health_check === false) {
    return {
      id: docId,
      title,
      type: data.type,
      status: 'SKIPPED',
      reason: 'auto_health_check is false',
      updated: false,
    };
  }

  const wasEnabled = getEffectiveEnabled(data);
  let result;

  if (data.type === 'audio_stream') {
    result = await probeWithRetries(
      () => probeAudioStreamOnce(data.audio_url, options),
      options
    );
  } else if (data.type === 'youtube_live') {
    result = await probeWithRetries(
      () => probeYoutubeLiveOnce(data.youtube_url, options),
      options
    );
  } else {
    return {
      id: docId,
      title,
      type: data.type,
      status: 'SKIPPED',
      reason: `Unsupported type "${data.type}"`,
      updated: false,
    };
  }

  const nextEnabled = result.ok;
  const statusLabel = nextEnabled ? 'LIVE' : 'OFFLINE';
  const stateChanged = wasEnabled !== nextEnabled;
  const shouldWrite = !options.dryRun && (stateChanged || data.health_status !== statusLabel);

  if (shouldWrite) {
    const updatePayload = {
      health_status: statusLabel,
      health_reason: nextEnabled ? null : result.reason,
      last_checked_at: admin.firestore.FieldValue.serverTimestamp(),
      probe_attempts: result.attempts,
      updated_at: admin.firestore.FieldValue.serverTimestamp(),
    };

    if (data.type === 'audio_stream') {
      // Keep `enabled: false` so legacy Play Store builds never query audio_stream docs.
      updatePayload.enabled = false;
      updatePayload.stream_enabled = nextEnabled;
    } else {
      updatePayload.enabled = nextEnabled;
    }

    await docSnap.ref.set(updatePayload, { merge: true });
  }

  return {
    id: docId,
    title,
    type: data.type,
    status: statusLabel,
    wasEnabled,
    nextEnabled,
    attempts: result.attempts,
    detail: nextEnabled ? result.detail : result.reason,
    updated: shouldWrite,
  };
}

/**
 * Probes live content documents in Firestore and toggles visibility based on availability.
 */
async function checkLiveStreams(rawOptions = {}) {
  const options = {
    dryRun: Boolean(rawOptions.dryRun),
    targetContentId: String(rawOptions.targetContentId ?? '').trim(),
    timeoutMs: parsePositiveInt(rawOptions.timeoutMs ?? process.env.PROBE_TIMEOUT_MS, 10_000),
    probeRetries: parsePositiveInt(rawOptions.probeRetries ?? process.env.PROBE_RETRIES, 2),
    retryDelayMs: parsePositiveInt(rawOptions.retryDelayMs ?? process.env.RETRY_DELAY_MS, 8_000),
    minAudioBytes: parsePositiveInt(rawOptions.minAudioBytes ?? process.env.MIN_AUDIO_BYTES, 2048),
  };

  const db = admin.firestore();
  const collection = db.collection('content');

  let docs = [];
  if (options.targetContentId) {
    const doc = await collection.doc(options.targetContentId).get();
    if (!doc.exists) {
      throw new Error(`Document content/${options.targetContentId} does not exist.`);
    }
    docs = [doc];
  } else {
    const snap = await collection.where('type', 'in', ['audio_stream', 'youtube_live']).get();
    docs = snap.docs;
  }

  const results = await Promise.all(docs.map((docSnap) => checkSingleDoc(docSnap, options)));

  const summary = {
    dryRun: options.dryRun,
    total: results.length,
    working: results.filter((r) => r.status === 'LIVE').length,
    offline: results.filter((r) => r.status === 'OFFLINE').length,
    skipped: results.filter((r) => r.status === 'SKIPPED').length,
    firestoreWrites: results.filter((r) => r.updated).length,
    results,
  };

  logger.info('Live stream health check completed', {
    dryRun: summary.dryRun,
    total: summary.total,
    working: summary.working,
    offline: summary.offline,
    skipped: summary.skipped,
    firestoreWrites: summary.firestoreWrites,
  });

  return summary;
}

module.exports = { checkLiveStreams };
