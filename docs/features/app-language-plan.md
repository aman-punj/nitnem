# App Language Plan

Status: built on the `feat/app-language` branch, 25 December 2026. Not released, and nothing is published to Cloudinary yet.

## How to use it

- App text lives in `mobile_app/assets/translations/app_strings.json`. In code, use `tr('key')`, or `trCount('key', n)` for plurals (`lib/services/localization_service.dart`). A test fails if a key or language is missing.
- To change wording without an app release, use Translations in the admin panel. It publishes to the live app, and phones show the new text from the next launch after downloading it.
- Rebuild and redeploy the admin panel whenever `app_strings.json` changes. An old panel leaves out new keys and may publish too low a version.

## Goal

The app's own text (buttons, headings, messages) follows one chosen language. Today it is almost all hardcoded English, with a few Punjabi strings, mostly on the Hukamnama screens. The Language setting only changes prayer titles and which prayer text file loads.

The app has 258 strings, including dates and weekday letters.

## Recommendation

Keep one JSON file on Cloudinary, and a small version key in Firestore. Do not download the file on every launch.

1. The app ships with a copy of the file, so it always has text, even offline on first launch.
2. Firestore `app_config/mobile` holds `translations: { url, version }`. The app already reads this document at launch and listens for changes, so checking costs no extra request.
3. If that version is higher than the saved one, the app downloads the new file in the background, checks it is valid and saves it.
4. The new text is used from the next launch, so words do not change while someone is reading.

Each publish uploads a new file with a new URL, so nobody gets an old copy from Cloudinary's cache. Prayer transcripts already use the same `{ url, version }` pattern.

| Option | Problem |
|---|---|
| Download on every launch | Slower, uses data every time, needs internet, and the file rarely changes |
| Only inside the app | Every wording fix needs a Play Store release |
| **Bundled copy + version key** | Recommended |

## File format

```json
{
  "schema": 1,
  "version": 3,
  "strings": {
    "settings.title": { "en": "Settings", "pa": "ਸੈਟਿੰਗਾਂ" },
    "streak.days.one": { "en": "{count} day", "pa": "{count} ਦਿਨ" },
    "streak.days.other": { "en": "{count} days", "pa": "{count} ਦਿਨ" }
  }
}
```

When looking up a string, the app tries, in order:

1. the downloaded file in the chosen language
2. the bundled file in the chosen language
3. bundled English

The user never sees a blank or a raw key. Hindi can be added later as `hi` without changing the format.

## What stays in English

- The name Bani Sagar, and Ko-fi, YouTube, UPI, email addresses and version numbers.
- Names of shabad artists and sources, unless a Punjabi name is entered for them.
- Any string with no good Punjabi word yet. It shows English until one is added.

Common borrowed words should be in Gurmukhi script, such as ਸੈਟਿੰਗਾਂ for Settings, so a Punjabi screen does not switch alphabets.

Prayer names stay in the content data, not this file. Jaap Sahib's Punjabi title is currently in English and needs correcting in the admin panel.

## Fix first

1. **Separate app language from prayer script.** One setting controls both today. Rehras and Kirtan Sohila downloaded only a Punjabi text file, so choosing English would leave them with no text. Add a separate prayer script setting, and fall back to the Punjabi file when the chosen one is missing.
2. **Admin panel save.** `saveRemoteConfig` replaces the whole `app_config/mobile` document, which would delete the translations key. It must merge instead.
3. **Hukamnama tabs.** `hukamnama_screen.dart` picks its font by comparing the tab label to "ਗੁਰਬਾਣੀ". Translating the label would break that.
4. **Punjabi font.** The app does not bundle a Gurmukhi font, so the look depends on the phone. Bundle one.

## Steps

1. Make the four fixes above.
2. Add the bundled file, the lookup code, and the download with version check.
3. Move strings screen by screen: Home, drawer, listings and Settings first. Then the prayer and stream players, Hukamnama, streak and reminders. Then support, feedback, FAQ, splash and error messages.
4. Have a fluent Punjabi reader check every translation before release.
5. Add a Translations page in the admin panel: edit both languages side by side, flag missing ones, publish. Publishing uploads the file and raises the version.
6. Show the Language setting, which is currently hidden in the live app.

Tests should cover missing keys, matching placeholders such as `{count}`, an invalid download, offline first launch, and long Punjabi text at the largest reading size. About 50 existing test checks look for English text, so those tests must be set to English.

## Later

These do not read the app's file and need their own work:

- **Push notifications:** sent in English to everyone. Needs one topic per language.
- **Android home screen widget:** its text is in native code.
- **Text typed in the admin panel:** quotes, FAQ, category names, reminder and update messages. Each needs a Punjabi and an English field.

Reminders set on the phone are part of step 3. Any already scheduled must be rescheduled when the language changes.

## Decisions made

| Question | Choice |
|---|---|
| Which languages first? | Punjabi and English. Add Hindi once those are stable. |
| What do existing users see after the update? | Ask once which language they want. The saved default is Punjabi, so without asking, their English buttons would suddenly change. |
| Are push notifications and the widget included? | Not in the first release. |
