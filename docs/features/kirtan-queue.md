# Kirtan Queue

Kirtan plays one shabad after another, so you do not have to press anything.

## What it does

- When a shabad ends, the next shabad plays by itself.
- You can turn this off (Auto-play).
- Next and Previous work in the player and in the notification.
  With Auto-play off, the notification has no Next button. Use Next in the player.
- Shuffle plays the shabads in a random order.
- Your Auto-play and Shuffle choices are saved. They are still set after you close the app.
- A broken recording is skipped, and the queue goes on.
- The queue does not loop. It stops at the last shabad.

## When the internet drops

- Kirtan stays on the same shabad and waits.
- If the internet comes back within 2 minutes, kirtan starts again by itself.
- After 2 minutes, press Play.

## Stop and Play

- Press Stop in the notification, then press Play in the app.
- Kirtan continues from the same place.

## For developers

- The app uses a slightly changed copy of the just_audio plugin. See `mobile_app/third_party/just_audio/PATCH.md`.
- Main code:
  - `mobile_app/lib/controllers/kirtan_queue_controller.dart` (queue order, Auto-play, Shuffle)
  - `mobile_app/lib/services/audio_playback_service.dart` (playback, skips, waiting for the internet)
- Run the app for tests with `flutter run --dart-define=USE_MOCK_DATA=true`.
