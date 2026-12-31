package com.ryanheise.just_audio;

import android.net.Uri;

import androidx.media3.common.C;
import androidx.media3.common.DataReader;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.TransferListener;
import androidx.media3.exoplayer.source.BundledExtractorsAdapter;
import androidx.media3.exoplayer.source.ProgressiveMediaExtractor;
import androidx.media3.exoplayer.source.ProgressiveMediaSource;
import androidx.media3.extractor.ExtractorOutput;
import androidx.media3.extractor.ExtractorsFactory;
import androidx.media3.extractor.PositionHolder;

import java.io.IOException;
import java.util.List;
import java.util.Map;

/**
 * PATCH (see PATCH.md): media3 saves getCurrentInputPosition() as the retry
 * position after every load, also when open() failed. The extractor then still
 * holds the previous load's input, so the retry after a seek would start at
 * that load's position. Between open() and init() this reports "unset", which
 * keeps the position that was asked for.
 */
final class RetryPositionGuard {
    /** Per loader thread: every media period loads on its own. */
    private final ThreadLocal<Boolean> stale = new ThreadLocal<>();

    ProgressiveMediaSource.Factory factory(DataSource.Factory dataSources, ExtractorsFactory extractors) {
        return new ProgressiveMediaSource.Factory(
                () -> guard(dataSources.createDataSource()),
                playerId -> guard(new BundledExtractorsAdapter(extractors)));
    }

    private DataSource guard(DataSource source) {
        return new DataSource() {
            @Override
            public void addTransferListener(TransferListener listener) {
                source.addTransferListener(listener);
            }

            @Override
            public long open(DataSpec dataSpec) throws IOException {
                stale.set(true);
                return source.open(dataSpec);
            }

            @Override
            public int read(byte[] buffer, int offset, int length) throws IOException {
                return source.read(buffer, offset, length);
            }

            @Override
            public Uri getUri() {
                return source.getUri();
            }

            @Override
            public Map<String, List<String>> getResponseHeaders() {
                return source.getResponseHeaders();
            }

            @Override
            public void close() throws IOException {
                source.close();
            }
        };
    }

    private ProgressiveMediaExtractor guard(ProgressiveMediaExtractor extractor) {
        return new ProgressiveMediaExtractor() {
            @Override
            public void init(DataReader dataReader, Uri uri, Map<String, List<String>> responseHeaders,
                    long position, long length, ExtractorOutput output) throws IOException {
                stale.set(false);
                extractor.init(dataReader, uri, responseHeaders, position, length, output);
            }

            @Override
            public void release() {
                extractor.release();
            }

            @Override
            public void disableSeekingOnMp3Streams() {
                extractor.disableSeekingOnMp3Streams();
            }

            @Override
            public long getCurrentInputPosition() {
                return Boolean.TRUE.equals(stale.get()) ? C.INDEX_UNSET : extractor.getCurrentInputPosition();
            }

            @Override
            public void seek(long position, long seekTimeUs) {
                extractor.seek(position, seekTimeUs);
            }

            @Override
            public int read(PositionHolder positionHolder) throws IOException {
                return extractor.read(positionHolder);
            }
        };
    }
}
