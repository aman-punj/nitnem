package com.ryanheise.just_audio;

import androidx.media3.common.C;
import androidx.media3.common.PlaybackException;
import androidx.media3.datasource.HttpDataSource;
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy;

/**
 * PATCH (see PATCH.md): retries connection errors without limit, so that the
 * player stays buffering instead of failing. Every other error keeps the
 * default delay and retry count.
 */
final class NetworkWaitPolicy extends DefaultLoadErrorHandlingPolicy {
    private static final long RETRY_MS = 2000;

    private final Runnable onWaiting;

    NetworkWaitPolicy(Runnable onWaiting) {
        this.onWaiting = onWaiting;
    }

    @Override
    public long getRetryDelayMsFor(LoadErrorInfo info) {
        if (isConnectionError(info.exception)) {
            onWaiting.run();
            return RETRY_MS;
        }
        if (info.errorCount > super.getMinimumLoadableRetryCount(info.mediaLoadData.dataType)) {
            return C.TIME_UNSET;
        }
        return super.getRetryDelayMsFor(info);
    }

    /** The limit for other errors is applied in getRetryDelayMsFor. */
    @Override
    public int getMinimumLoadableRetryCount(int dataType) {
        return Integer.MAX_VALUE;
    }

    private static boolean isConnectionError(java.io.IOException e) {
        return e instanceof HttpDataSource.HttpDataSourceException
                && !(e instanceof HttpDataSource.InvalidResponseCodeException)
                && !(e instanceof HttpDataSource.InvalidContentTypeException)
                && !(e instanceof HttpDataSource.CleartextNotPermittedException)
                && ((HttpDataSource.HttpDataSourceException) e).reason
                        != PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE;
    }
}
