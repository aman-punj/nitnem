---
name: nitnem-content-publisher
description: >-
  Publish or update Nitnem prayers (with audio-synchronized PA/HI/EN transcripts),
  shabads, and live audio streams on the Nitnem Admin panel (https://nitnem-39118.web.app/).
  Use when the user asks to add a new prayer, time/sync prayer lyrics to audio,
  add Hindi/English transcripts to an existing prayer, or add a shabad or live stream.
---

# Nitnem Content Publisher

Runbook for adding or updating `prayer`, `shabad`, and `audio_stream` items in the Nitnem Admin panel (`https://nitnem-39118.web.app/`) backed by Firestore (`nitnem-39118`, collection `content`) and Cloudinary (`dkkczx7db`).

## 1. Pre-Flight Inspection (Always Do First)

1. **Inspect Firestore directly** (read-only) to see existing document paths, `id` fields, `displayOrder`, and current versions:
   ```bash
   curl -s "https://firestore.googleapis.com/v1/projects/nitnem-39118/databases/(default)/documents/content?pageSize=100"
   ```
   - **Check for `docPath != field.id` mismatches**: Legacy docs may have a random Firestore document path (e.g. `content/zxfzd`) while `fields.id` is `chaupai_sahib`. Saving in the admin panel writes to `content/{item.id}`, which creates a duplicate if the old path differed; remove stale legacy docs by exact path via `firebase firestore:delete --project nitnem-39118 --shallow -f content/<oldDocPath> --non-interactive` (never click Delete in the UI on a duplicate, because the UI deletes `content/{item.id}`).
2. **Check git history for existing assets** before transcribing from scratch:
   ```bash
   git log --all --stat -- "assets/"
   ```
   Legacy `.lrc` / `.json` / `.mp3` files may already exist in commit history.

---

## 2. Workflow A: Prayer with Synced Audio (`type: "prayer"`)

### Step 1: Download & Audit Audio + Existing Transcripts
1. Download the track audio and any existing `pa`/`hi`/`en` JSONs to `<Artifact Directory Path>/scratch/` (never inside the workspace).
2. Measure exact audio duration with `ffprobe`:
   ```bash
   ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1 audio.mp3
   ```
3. Decode to 8kHz mono PCM for pause/onset detection:
   ```bash
   ffmpeg -y -v error -i audio.mp3 -ac 1 -ar 8000 -f s16le audio.pcm
   ```
4. **Verify spoken content directly**: Slice key sections (intro, Chhand/section transitions, ending/repetitions) with `ffmpeg` into `<Artifact Directory Path>/scratch/` and inspect them with `read_file` (which supports `audio/mpeg`).
   - Check for spoken intros (`Ik Oankaar...`, prayer title, Patshahi) and repeated final lines + `Waheguru Ji Ka Khalsa / Fateh` that are often missing from text dumps.
   - Check for trailing extra verses in `en`/`hi` that are not in the audio recording.

### Step 2: Align Timestamps & Build `pa` / `hi` / `en` Files
1. Anchor every section/Chhand transition to its observed vocal onset after the breath pause in `audio.pcm`.
2. Within each anchored section, align stanza boundaries to detected breath pauses (`RMS` troughs) using monotonic dynamic programming (equal-meter line weight inside a Chhand) and sub-divide multi-line stanzas across soft pauses.
3. Map `hi` and `en` lines stanza-by-stanza onto the exact `pa` stanza `[startTime, endTime]` spans so all three languages stay synchronized even when line-wrapping differs.
4. **Required JSON segment schema** (compatible with both `mobile_app` `TranscriptSegment.fromJson` / `forLanguage` and `admin_panel` `segmentsJsonToLrc` / `LrcStudio`):
   - Top-level object: `{"segments": [ ... ]}` (compact 1 segment per line keeps file sizes small for browser input).
   - Every segment MUST use numeric `"startTime"` and `"endTime"` (contiguous: `seg[0].startTime = 0.0`, `seg[i].endTime = seg[i+1].startTime`, `seg[-1].endTime = <audio duration>`).
   - Always store the display text in `"pa"`, and also duplicate it in `"hi"` (for Hindi JSON) or `"en"` (for English JSON):
     - `pa`: `{"startTime": 0.0, "endTime": 2.15, "pa": "...", "hi": "", "en": ""}`
     - `hi`: `{"startTime": 0.0, "endTime": 2.15, "pa": "...", "hi": "...", "en": ""}`
     - `en`: `{"startTime": 0.0, "endTime": 2.15, "pa": "...", "hi": "", "en": "..."}`
   - Why `"pa"` is always populated: `PrayerController` defaults `enableHindi`/`enableEnglish` to `false` and `forLanguage()` falls back to `segment.pa`, while `ContentEditor.segmentsJsonToLrc` reads `s.pa || s.hi || s.en`.
5. Validate all generated files with the bundled helper script:
   ```bash
   python3 .agents/skills/nitnem-content-publisher/scripts/validate_transcripts.py <file_timed.json> [--duration <sec>] [--write-lrc <out.lrc>]
   ```

### Step 3: Upload & Save via Admin Panel (`browser` subagent)
1. Stage all `.lrc` and `.json` files in `<Artifact Directory Path>/browser_sandbox/references/` so the `browser` subagent can read them via `read_file` (in chunks if > 45 KB).
2. In `https://nitnem-39118.web.app/` (ensure user is already logged in; never bypass auth):
   - Open `Edit` on the prayer (or `+ Add New Content` → `Prayer (Offline Sync)` with `id`, localized `titles.en`/`pa`/`hi`, `categoryId: "Nitnem"`, `enabled: true`).
   - Open `Edit` on the track (e.g. `track_1`) or `+ Add Track`.
   - For each language tab (`Punjabi`, `Hindi`, `English`):
     1. **First**, update `LRC Input` with the `.lrc` text.
     2. **Second** (after `LRC Input`, because `LRC Input` auto-regenerates JSON!), update `JSON Preview` with the validated `.json` content.
   - Click **Save Track Details** and wait for Cloudinary uploads (`PA vN`, `HI vN`, `EN vN`).
   - Click **Save All Content Changes** to write to Firestore.

### Step 4: Post-Save Verification
1. Reload `https://nitnem-39118.web.app/`, verify no duplicate entries exist in `All Content`, re-open `Edit` → `Edit Track`, and open Timing Studio (`ਪੰਜਾਬੀ Studio`) to verify `<N> / <N> timed`.
2. Confirm via `curl` against Firestore REST API (`content/<id>`) and the new Cloudinary transcript URLs that versions bumped and segments parse cleanly with `validate_transcripts.py`.

---

## 3. Workflow B: Shabad or Live Audio Stream (`type: "shabad"` | `"audio_stream"`)

1. **Metadata rules** (enforced by `admin_panel/src/components/admin/ContentEditor.tsx` & `mobile_app`):
   - `Content ID`: lowercase hyphenated slug (`slugifyTitleToId(titles.en)`), e.g. `bhagta-ki-tek-tu`.
   - `titles`: All three (`en`, `pa`, `hi`) are required.
   - `audio_url`: Public **`https://` URL only** (`http://` is blocked on Android release builds and rejected by the editor). Verify `curl -sI <audio_url>` returns `HTTP 200` with an audio content-type before saving.
   - `categoryId`: `"shabads"` for `shabad`, `"live"` for `audio_stream`.
   - Optional fields: `artist` (Raagi / Gurdwara), `source_name` (e.g. `Archive.org`, `SGPC Live`), `duration_seconds` (`shabad` only, integer seconds via `ffprobe`), `thumbnail` (HTTPS artwork URL or uploaded via Cloudinary image preset).
2. Create/update via the `browser` subagent in `https://nitnem-39118.web.app/`, click **Save All Content Changes**, and verify via Firestore REST API.
