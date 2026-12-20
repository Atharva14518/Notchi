# Notchi launch film — revision 4


Revision 4 changes the scene connections. The notch expands once, on the opening
“now”. Feature scenes mostly use clean cuts, with a small squeeze into Compress,
a quick side wipe into Convert, a page lift into Extract, a short picture slide
into Send, and a gentle fade into the end card. The transition map and durations
are editable in `revision_plan.json`.

The 1.4× landscape framing, 4% pointer-following push, compression counters,
Inter captions, source recordings, voice, soundtrack and exact timing are retained.
See `REVIEW_V4.md` for current exports. `REVIEW_V3.md` records the preceding cut.
Versioned MP4 copies ending in `-v4.mp4` provide fresh links for comparison.

`edit.json`, `voice-timing.json`, the voice-only WAV and the music stem remain
byte-identical to revision 2. The BGM still starts at 1:35. `revision_plan.json`
stores the framing, visible-click cues and countdown timing without changing
the approved edit. Only the requested new sound effects change the audio mix.

The landscape recording frame is 1120×1134, exactly 1.4× the previous 800×810.
Its upper/lower empty margins extend off-canvas; important panel controls stay
visible. The headline column is narrower to preserve space beside the footage.
Portrait stays at the maximum safe width: applying 1.4× there would crop controls
and put them under Instagram’s right-side UI. Both formats have a slow 4% push.

The 105 → 2.1 MB countdown and 0 → 98% pill share one tween, starting on “down”
(15.3513 s) and ending on “2.1” (15.9113 s). The unwanted conversion notice is
covered in a prepared copy; both actual file sizes stay visible. Originals are
never altered. Captions use a local weight-600 Inter instance with its OFL and
source notice. The active word turns lime; no narration was regenerated.

Reproduce this revision without resetting the approved timings:

```sh
source env.sh
python3 prepare.py --video-only
python3 mix_audio.py
python3 verify_audio.py
./render.sh 16x9
python3 captions.py --format 16x9
python3 verify_delivery.py --format 16x9 --captions
./render.sh 9x16
python3 captions.py --format 9x16
python3 verify_delivery.py --format 9x16 --captions
```

Deliveries are the **40-second 16:9 cut** at 1920×1080 and the requested
**9:16 Instagram Reels/Stories cut** at 1080×1920, both 60 fps, H.264 CRF 23. This revision adapts the supplied reel’s motion language: bold mask reveals, rolling numbers, quick punch-ins, cream/lime/ink scene changes, and a feature orbit around the unchanged Notchi logo. The previous quiet base is preserved as `renders/notchi-16x9-base-v1.mp4`. The portrait version is separately laid out: footage beneath headings, the compression
proof above the clip, and the handle inside the safe region. Review UI is never
baked into the video. An alpha text overlay is outside this portrait export.

No domain, shelf clip, shelf narration, shelf recap item, or newly recorded screen
footage is included. The end card says **Follow for early access** and
**@TooFarButJustIn**. `Design/notchi-icon.svg` is copied unchanged. Fonts are the
app's Poppins files.

## Source audit

| Source | Duration | What is actually recorded |
|---|---:|---|
| 01- hover open.mov | 5.642 s | Cursor approaches; the empty notch panel opens, then closes. |
| 02-drop-files.mov | 12.123 s | Three demo files drag from Finder into the panel and become cards. |
| 03-compress.mov | 10.755 s | PDF compression, Best preset; 105 MB → 2.1 MB, 98% smaller. |
| 04-convert.mov | 10.267 s | PNG selected, JPG chosen, new JPG appears. No compression saving is claimed. |
| 05-scan.mov | 7.975 s | PDF selectable-text extraction produces a TXT card. It does not show a document scan, OCR preview or Copy text. |
| 06-send.mov | 8.062 s | Send tray and available destinations; no completed delivery is shown. |

The fifth shot is labelled **Extract text**. The unrecorded “Scan a page. Copy the
text.” narration is omitted; the real extraction action plays during a music
pause. The recap contains Hover, Drop, Compress, Convert, Extract text and Send.
The requested Send sentence is retained as supplied; the picture shows only the
recorded tray and never invents a “Sent” confirmation or recipient selection.

If a true scanning shot is added later: record 6–8 seconds of Scan → select a demo
page → run OCR → show the recognized text and Copy text control. No new recording
is needed for this six-clip base.

### Privacy

The Send source has a non-demo document name around source 1.0–2.8 seconds and in
the tray thereafter. The edit starts at 3.0 seconds and blurs the tray filename.
The surrounding editor and desktop are cropped out. Finder's `drop-smoke` folder
and generic demo filenames are visible briefly in the Drop shot. No names,
emails, notifications or readable private document content were found in the
reviewed output frames. The originals were never modified.

## Narration and audio

- Local Kokoro-82M voice `af_heart`, speed 0.75; each line is an editable WAV.
- `Notchi` is supplied phonetically as `Notchy` to obtain **NOTCH-ee**. The
  phonemizer produces `/nˈɑːtʃi/`; Whisper confirms the spoken token. Captions use
  the brand's spelling, Notchi, and correct the recognizer's `tab` to `tap`.
- Local Whisper.cpp v1.9.5, pinned English base model with SHA-256 verification.
  Full voice transcription is retained, plus per-line word timing so narration
  words are not interpolated across silent action/recap holds.
- Prepared music: the user-selected [Flashing Lights alternate intro](https://youtu.be/PWpp3yCfOOU).
  The source starts at **1:35 (95 seconds)**, set by `musicSourceStartSeconds` in `edit.json`. This is a commercial source, **not CC0**. No music ownership or publication
  license is implied. Nothing is uploaded or published by these scripts.
- Effects: [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds),
  CC0, quiet clicks and one selection chime. Source license is included locally.
- Narration joins have 10 ms fades; music ducks under every line. Minimum measured
  narration-to-combined-bed margin in premix stems: **13.19 LU**. Rendered-file
  loudness and true peak are recorded in `review/delivery.json` after export.

## Reproduce locally

Whisper and the voice dependencies were installed **inside this workspace**,
without sudo, a password, or a global Homebrew installation. This app's Swift
sources and release pipeline were not changed for the film.

```sh
cd Videos/LaunchFilm
source ./env.sh

# One line can be regenerated without touching the other narration.
node_modules/.bin/hyperframes tts --text-file assets/voice/05.txt \
  --voice af_heart --speed 0.75 --output assets/voice/05.wav

python3 voice_plan.py
python3 align_voice.py
python3 prepare.py --video-only
python3 mix_audio.py  # also supports music-only revisions without retiming voice
python3 verify_audio.py
python3 build.py --format 16x9
node_modules/.bin/hyperframes check --json
./render.sh 16x9

# Instagram version (same audio, separate vertical layout)
python3 build.py --format 9x16
./render.sh 9x16
python3 verify_delivery.py --format 9x16
python3 make_reels_proof.py
```

`voice_plan.py` normalizes clean narration, places it into 40 seconds, and calls `mix_audio.py` for
the prepared music and CC0 effects. For changes to the music offset alone, run
`mix_audio.py` directly; this preserves the final word-aligned scene timings. `align_voice.py` uses per-line Whisper word
timestamps, then creates `voice-timing.json` and draft captions.
`prepare.py` crops, retimes and redacts **copies** of the supplied recordings.
`build.py --format 9x16` re-lays out every scene for portrait; it does not crop a
landscape render. `edit.json` is the shared timing and copy source.

The scene layout stays editable in the local HyperFrames preview:
`http://127.0.0.1:4317/#project/LaunchFilm`.
The project uses the pinned official `hyperframes@0.9.23` package with telemetry
disabled. Its optional desktop editor is available from
[HyperFrames](https://hyperframes.studio/studio/download?src=cli).

Local tools and models: `../../build/video-tools/` and
`../../build/hyperframes-cache/`. `source env.sh` exposes the compiled
`whisper-cli` to the current shell and points HyperFrames at those paths.

## Reference and review

The public [Instagram reference](https://www.instagram.com/reel/DfEWcKnSGCa/)
was reviewed as a local reference copy. Its subscription ad uses acid lime and
cream backgrounds, large counters, snap zooms, orbiting labels, and playful
character motion. This cut borrows those motion ideas using Notchi’s own type,
logo and six real recordings. No reference footage, characters, subscription
numbers, or physical-laptop camera shot is included in the output.

- HyperFrames lint, runtime, layout, motion, contrast, craft and audio checks:
  zero errors. Two intentional layout warnings come from off-screen wipe backgrounds before their entrance.
- Scene labels are now 28 px; the rolling size proof is also at least 28 px.
- The clip 05 scene still says Extract text, since scanning was not recorded.
- 160 approximately quarter-second snapshots were reviewed and are retained in
  `review/kinetic-quarter/`; the opening overlap was fixed and rechecked in
  `review/kinetic-intro-fix/`. The earlier base review is preserved separately.
- Capture speed is not presented as an app performance benchmark; recordings
  are retimed for narration.
- Current measured export results are in `REVIEW.md` and `review/delivery.json`.

Output media, reference copies and model caches are ignored by Git. Keep the
source recordings and requested music locally to reproduce the cut.

## Instagram delivery

`renders/notchi-9x16.mp4` is 1080×1920 at 60 fps. The supplied brief's
safe region is x=108…918, y=192…1536; important text and settled footage
fit within it. The top-edge notch symbol is decorative. App footage remains at
its natural aspect ratio, using newly positioned 790×800 frames.

All 160 frames at exact 0.25-second intervals were reviewed. Illustrative Reels
control overlays are in `review/reels-safe-end.png` and
`review/reels-safe-compression.png`; Instagram's interface can vary.
Portrait export verification is saved separately in `review/delivery-9x16.json`
so the landscape verification remains intact.
