'use strict';

const { checkLiveStreams } = require('./liveStreamChecker');
const logger = require('./logger');

async function checkLiveStreamsHandler(req, res) {
  const start = Date.now();
  const rawDryRun = req.body?.dryRun ?? req.query?.dryRun ?? false;
  const dryRun = rawDryRun === true || String(rawDryRun).toLowerCase() === 'true';
  const targetContentId = String(
    req.body?.targetContentId ?? req.query?.targetContentId ?? ''
  ).trim();

  logger.info('Live stream check started', { dryRun, targetContentId: targetContentId || null });

  try {
    const summary = await checkLiveStreams({ dryRun, targetContentId });
    res.json({
      success: true,
      durationMs: Date.now() - start,
      ...summary,
    });
  } catch (err) {
    const statusCode = err.message.includes('does not exist') ? 404 : 500;
    logger.error('Live stream check failed', {
      error: err.message,
      durationMs: Date.now() - start,
    });
    res.status(statusCode).json({
      success: false,
      error: err.message,
    });
  }
}

module.exports = { checkLiveStreamsHandler };
