# Revision 3 validation

The story, copy, voice-only WAV, exact edit/word timings and music stem are
unchanged (SHA-256 comparison with revision 2). Music still begins at 1:35.
The six supplied clips and untouched logo remain; no new screen recording,
domain, shelf scene or publication.

Completed changes:

1. Landscape recording frames: 800×810 → 1120×1134 (1.4×), beside a narrower
   headline column. Empty top/bottom margins are cropped; panel controls remain
   visible. Every recording has a slow 4% eased push and keyframed pointer-following pans.
2. One shared black top-notch expansion at each scene/color boundary, ending on
   the existing cut: 0.48 / 0.50 / 0.52 seconds, power3.inOut. The notch becomes
   the incoming background color. No edit or voice timing shifts.
3. One single numeric 105 → 2.1 MB countdown and synchronized 0 → 98% pill.
   Both share one progress value; start 15.3513 s on “down”, end 15.9113 s on
   “2.1”. The 60 fps export represents this on its nearest frame (within 1/60 s).
4. A 140 ms low-passed soft CC0 hit on “nothing” (2.52 s), quiet ticks at
   the visible clicks, and retained quiet logo/recap sounds. Click cue positions
   are in revision_plan.json; hovers/scrolls do not receive click sounds.
5. The “new file, larger size” notice is covered in the prepared convert clip
   after 2.56 s. Real input/output cards and sizes are still visible. Original
   recordings and original user files are never modified.
6. Separate captioned renders: short word-timed phrases, Inter weight 600,
   white words with the active word in lime, lower third, ink backing for contrast.
   Portrait captions are centered at (513,1470), inside the brief's safe area.

One constraint: portrait already uses almost all available safe width.
It retains its 790×800 safe-width recording frame and receives the new push/pan;
a literal 1.4× portrait enlargement would crop controls and place them under
Instagram's right-side controls. The landscape enlargement is exactly 1.4×.

All outputs: 40.000 seconds, 60 fps, 2,400 frames, H.264 CRF 23, AAC stereo 48 kHz.
Caption renders copy the clean master audio packets byte-for-byte.

| File (renders/) | Resolution | Bytes | LUFS | dBTP |
|---|---|---:|---:|---:|
| notchi-16x9.mp4 | 1920×1080 | 6,688,788 (6.69 MB) | -14.24 | -1.11 |
| notchi-16x9-captions.mp4 | 1920×1080 | 4,287,811 (4.29 MB) | -14.24 | -1.11 |
| notchi-9x16.mp4 | 1080×1920 | 5,701,880 (5.70 MB) | -14.24 | -1.11 |
| notchi-9x16-captions.mp4 | 1080×1920 | 3,638,714 (3.64 MB) | -14.24 | -1.11 |

Validation:

- Both formats: zero HyperFrames lint, runtime, layout, motion, contrast, craft
  and audio errors or warnings.
- 160 exact quarter-second frames reviewed in each format before rendering.
- Every caption phrase inspected from each final output (20 frames per format).
- Font renderer selected the bundled Inter Film SemiBold face: a static weight-600
  Inter instance with no glyph edits. OFL and source notice included.
- Caption recognizer artifacts corrected to the actual script (MacBook / does).
- Captioned portrait with illustrative Reels controls reviewed in
  review/reels-safe-compression.png and review/reels-safe-end.png.
- All four MP4 files fully decoded; dimensions, duration, frame rate/frame count,
  true peak and integrated loudness assertions passed.
- Voice-to-combined-music/effects margin: minimum 13.19 LU.
- Original voice WAV, music stem, edit.json and voice-timing.json byte-identical.
- Earlier films preserved as renders/notchi-16x9-v2.mp4 and notchi-9x16-v2.mp4.
- Project restored to 16:9 for review; switch formats with build.py --format.

Detailed hashes and metrics: review/delivery-v3-*.json.
No subjective listening claim beyond the instrumented audio checks.
