# Revision 4 — less repetitive transitions

This pass changes only the connections between scenes. The story, six recordings,
copy, colors, narration, soundtrack, captions, compression proof, enlarged framing
and all edit/word timings are retained from revision 3.

The notch expansion appears once: on the opening “now”. The feature sequence
uses quieter edits that follow each action:

| Into | Connection |
|---|---|
| Until | Clean cut |
| Now | One 0.42 s notch expansion |
| Hover | Small 0.28 s picture reframe |
| Drop | Cut between recordings in the same position |
| Compress | Small squeeze and 0.22 s settle |
| Convert | Quick 0.24 s side wipe |
| Extract | Page rises over 0.26 s |
| Send | Short 0.24 s picture slide |
| Recap | Clean cut |
| End | Gentle 0.32 s fade into ink |

No transition pushes the cut time or voice timing. The outgoing Drop/Extract
pictures have tiny movements into the next action. There are fewer full-screen
effects and longer uninterrupted views of the app.

| Versioned file (renders/) | Size | Resolution |
|---|---:|---|
| notchi-16x9-v4.mp4 | 6.92 MB | 1920×1080 |
| notchi-16x9-captions-v4.mp4 | 4.45 MB | 1920×1080 |
| notchi-9x16-v4.mp4 | 5.90 MB | 1080×1920 |
| notchi-9x16-captions-v4.mp4 | 3.78 MB | 1080×1920 |

All four files are 40.000 seconds, 60 fps, 2,400 frames. H.264 CRF 23, AAC stereo
48 kHz. Audio remains −14.24 LUFS / −1.11 dBTP, with a minimum 13.19 LU voice-to-bed
margin. AAC audio packets are byte-identical to the corresponding revision 3 file.

Validation:

- Both formats: zero HyperFrames lint, runtime, layout, motion, contrast, craft
  or audio errors/warnings at the revised boundaries.
- Reviewed 35 landscape and 25 portrait transition stills, including incoming and
  outgoing frames and the ending. Existing v3 body/caption framing is retained.
- All four files fully decoded. Resolution, duration, frame count/rate, peak and
  loudness assertions passed.
- Voice WAV, music stem, edit.json and voice-timing.json remain byte-identical to
  the protected originals. No soundtrack remix or voice generation was run.
- Exactly one artificial notch expansion in the transition map.
- Prior files preserved with -v3.mp4 suffixes; new -v4.mp4 links avoid cached previews.
- Details and hashes are saved under review/delivery-v4-*.json.
- No publication, new recording or app source changes.
