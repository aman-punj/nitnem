# Local copy of just_audio

Base: just_audio 0.10.4 from pub.dev, without `example/` and `test/`.

## Changes (marked `PATCH` in the code)

- `lib/just_audio.dart`: `ProgressiveAudioSource(retryOnNetworkError:)`, off by default.
- `android/.../NetworkWaitPolicy.java` (new): retries connection errors every 2 s
  with no limit. HTTP status and format errors behave as before.
- `android/.../RetryPositionGuard.java` (new): media3 1.4.1 overwrites the retry
  position with the previous load's byte position when `open()` fails (HTTP 416
  at the end of a file, otherwise the wrong audio). The guard reports the input
  position as unset until the extractor is initialised for the new load. Drop it
  once media3 does this itself.
- `android/.../AudioPlayer.java`: uses that policy and guard for opted-in sources, and
  reports a first load that is waiting for the network as buffering (tied to the load's
  `loadId` so a late callback cannot complete a newer `load()`).

iOS/macOS code is unchanged.

## Why

On any load error ExoPlayer goes idle and just_audio releases the player, which
removes the foreground service and notification. Android then blocks the
network and a new service start in the background, so playback cannot continue
while the phone is locked.

## Updating

Copy the new release over this folder (no `example/`, `test/`), re-apply the
`PATCH` blocks, and set the version in `pubspec.lock` via `flutter pub get`.
Drop the copy if just_audio gains an equivalent option.
