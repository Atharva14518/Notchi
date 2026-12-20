# Release validation — Notchi 1.0.0-rc1 (7)

Validated locally on **2026-11-08**, Apple Silicon MacBook Air, macOS 27.0.1,
Xcode 26.1.1. **Nothing published or uploaded.** Build 7 supersedes local builds
5/6 and includes the final large-file and real-PDF compression corrections.

| Check | Latest result |
|---|---|
| Full suite | **149 tests, 1 separately-run stress test skipped, 0 failures**, 40.084 s |
| Separate generated stress test | **Passed, seven cases**, 57.770 s including fixture generation |
| Existing compression corpus | 36 cases, 22 smaller / 14 unchanged, originals unchanged |
| Queue/cancel | Two-heavy limit, queued cancellation, smooth independence, real worker cleanup passed |
| PDF content | Text, vector paint protection, page counts, rotation, annotation validation passed |
| Scanner | Isolated searchable-PDF export regression passed |
| Main-queue responsiveness | Largest gap **20.69 ms**, every case below 100 ms |
| Stress footprint | Largest sampled physical footprint **174.4 MiB**, every case below 1 GB |
| Real local image PDF | **68.14 MB → 2.54 MB**, 1.544 s, original SHA-256 unchanged |
| Real local 312-page PDF | 13.19 MB retained, **No safe reduction**, 3.732 s, original SHA-256 unchanged |
| Release | Universal arm64/x86_64 app, FFmpeg and ffprobe; macOS 14.0 minimum |
| Signing | Stable Notchi Local Release identity, hardened runtime; nested signatures passed |
| Appcast | Build 7, RC1 label, EdDSA signature checked against embedded public key |
| Mounted DMG | `codesign --verify --deep --strict` passed; help exact source match; Applications link present |
| Running app | About visibly shows **Version 1.0.0-rc1 (7)** |
| UI smoke | Large-file table/toggle, heavy badge, sleepy state, Start/Cancel and restart-after-cancel verified on build 6 |
| Signed Release worker | Generated 1,001-page PDF completed without a stuck state in build 7 |

The UI smoke build predates only the last safe image-only PDF pass; build 7's
worker was also executed after signing. Source catalog includes new status and
limit strings. `git diff --check` passed. Non-failing Contacts/XPC and invalid-image
diagnostics occurred in the tests; hdiutil printed deprecation warnings.

The first stress attempt exceeded 1 GB by 6 MB because chunked SHA-256 reads
retained autoreleased buffers. Per-chunk pools fixed this. Real-PDF validation
then found an unsafe text-changing rewrite: it is now discarded with “No safe
reduction”, rather than Retry or a false size claim. No final automated failures.

See [LARGE_FILES.md](LARGE_FILES.md) for limits, methodology, final benchmark table,
implementation constraints and remaining manual coverage. Main-queue timer gaps
are **not** a claim of measured 60 fps rendering. Intel/macOS 14 runtime, Instruments
frame profiling, actual low-memory/ENOSPC and 20 GB inputs remain untested here.
Large image derivatives downsample; scan import remains limited to 20 pages.
External service acceptance and system More-picker limits require manual checks.

## Local artifact

DMG: `dist/v1.0.0-rc1-7/updates/Notchi-1.0.0-rc1.dmg`

SHA-256:

```text
f2ac742161890e456e73c1fc7594d25bee195928c57c4a8813e72a7499a6a2eb
```

The DMG was mounted read-only and ejected. It is self-signed, not Apple notarized.
Raw logs/anonymized metrics are in `dist/v1.0.0-rc1-7/qa/`; do not publish raw logs.
The two user PDFs were read locally, never uploaded; diagnostic derivatives were
removed. Signing certificate SHA-1 remains
`3D20087EA0853810AAF192617A9AC13846F6A98D`.

## Archived build 4 validation

The earlier release validation follows for history. Its metrics and paths apply
to build 4, **not** the current artifact.

# Release validation — Notchi 1.0.0-rc1 (4)

Validated locally on **2026-11-08**, Apple Silicon MacBook Air, macOS 27.0.1
(26A434), Xcode 26.1.1 (17B100). Compression repair included.
**Local release candidate only. Nothing published or uploaded.**

## Version and identity

| Field | Verified value |
|---|---|
| Release label / NotchiReleaseVersion | `1.0.0-rc1` |
| Standard CFBundleShortVersionString | `1.0.0` |
| CFBundleVersion / Sparkle version | `4` (after the local compression build 3) |
| About, checked in the running RC1 app | `Version 1.0.0-rc1 (4)` |
| Sparkle shortVersionString / title | `1.0.0-rc1` / `Version 1.0.0-rc1` |
| Minimum macOS | `14.0`, including actual Mach-O app/engine targets |
| Signing mode | `selfsigned`, existing Notchi Local Release identity |
| Certificate SHA-1 pin | `3D20087EA0853810AAF192617A9AC13846F6A98D` |

The public defaults in `Release/release.conf` feed the Xcode project generator;
Debug and Release both use build 4. `NotchiReleaseVersion` carries the prerelease
label for About, support reports, and crash release metadata. The standard bundle
short version remains numeric per [Apple's format](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring).
Sparkle uses the increasing integer build for update ordering and the full RC
label for display, following [Sparkle's version guidance](https://sparkle-project.org/documentation/publishing/).

The designated requirement matches build 2 exactly. This establishes signing
identity continuity, not a completed installed-path Accessibility/TCC upgrade test.
The app and helpers use hardened runtime; no profiling tag/get-task-allow is
packaged. This is self-signed and is **not Apple notarized**.

## Tests and benchmark

| Check | Result |
|---|---|
| Full Swift suite | **128 tests passed, 0 failures**, 44.614 seconds |
| Dedicated CompressionEngineTests | **9 tests passed, 0 failures**, 33.050 seconds |
| Corpus | **36 cases**: 12 files × Tiny/Balanced/Best |
| Size outcomes | 22 smaller, 14 unchanged; no accepted output grew |
| Original-file safety | Hashes and original compression xattrs unchanged |
| Second compression | Accepted outputs report Already compressed |
| Structural/output validation | PDFs, decoded images, playable media, Office/ZIP checks passed |
| Regression coverage | 1 MB text PDF, searchable hybrid scans, transparent/oriented PNG, bitrate caps, archive safety, cancellation, no-gain shelf and result dismissal |
| Release build | Universal Release build passed |
| Shell/Python/whitespace checks | Passed |

No test, benchmark, build, signing or verification failures in this RC1 run.
Non-failing system Contacts/XPC diagnostics appeared during tests. macOS also
printed hdiutil deprecation warnings; packaging, mount, verification and ejection
all succeeded.

Raw private logs and benchmark artifacts are in `dist/v1.0.0-rc1-4/qa/`.
Do not publish raw test/build logs; only the release assets are distribution files.
The numeric table below comes from the dedicated benchmark run, not an estimate.

### Compression benchmark (bytes)

| File | Preset | Before | After | Saved | Result |
|---|---|---:|---:|---:|---|
| text-heavy.pdf | Tiny | 1,030,656 | 1,030,656 | 0% | Already small |
| text-heavy.pdf | Balanced | 1,030,656 | 1,030,656 | 0% | Already small |
| text-heavy.pdf | Best | 1,030,656 | 1,030,656 | 0% | Already small |
| scanned.pdf | Tiny | 18,751,736 | 433,955 | 98% | Smaller |
| scanned.pdf | Balanced | 18,751,736 | 433,955 | 98% | Smaller |
| scanned.pdf | Best | 18,751,736 | 433,955 | 98% | Smaller |
| vector-slides.pdf | Tiny | 59,648 | 59,648 | 0% | Already small |
| vector-slides.pdf | Balanced | 59,648 | 59,648 | 0% | Already small |
| vector-slides.pdf | Best | 59,648 | 59,648 | 0% | Already small |
| large.jpg | Tiny | 5,430,118 | 527,125 | 90% | Smaller |
| large.jpg | Balanced | 5,430,118 | 2,770,534 | 49% | Smaller |
| large.jpg | Best | 5,430,118 | 4,654,826 | 14% | Smaller |
| screenshot.png | Tiny | 32,495 | 21,035 | 35% | Smaller |
| screenshot.png | Balanced | 32,495 | 21,035 | 35% | Smaller |
| screenshot.png | Best | 32,495 | 32,495 | 0% | Already small |
| photo.heic | Tiny | 1,707,257 | 291,686 | 83% | Smaller |
| photo.heic | Balanced | 1,707,257 | 673,615 | 61% | Smaller |
| photo.heic | Best | 1,707,257 | 770,268 | 55% | Smaller |
| video.mp4 | Tiny | 1,116,742 | 123,078 | 89% | Smaller |
| video.mp4 | Balanced | 1,116,742 | 333,730 | 70% | Smaller |
| video.mp4 | Best | 1,116,742 | 1,116,742 | 0% | Already efficient |
| audio.wav | Tiny | 264,644 | 25,814 | 90% | Smaller |
| audio.wav | Balanced | 264,644 | 37,875 | 86% | Smaller |
| audio.wav | Best | 264,644 | 48,917 | 82% | Smaller |
| images.docx | Tiny | 5,432,720 | 523,884 | 90% | Smaller |
| images.docx | Balanced | 5,432,720 | 2,770,015 | 49% | Smaller |
| images.docx | Best | 5,432,720 | 4,637,917 | 15% | Smaller |
| images.pptx | Tiny | 5,433,282 | 524,799 | 90% | Smaller |
| images.pptx | Balanced | 5,433,282 | 2,770,930 | 49% | Smaller |
| images.pptx | Best | 5,433,282 | 4,638,832 | 15% | Smaller |
| archive.zip | Tiny | 5,430,518 | 5,430,518 | 0% | Already compressed |
| archive.zip | Balanced | 5,430,518 | 5,430,518 | 0% | Already compressed |
| archive.zip | Best | 5,430,518 | 5,430,518 | 0% | Already compressed |
| optimized.pdf | Tiny | 7,555 | 7,555 | 0% | Already small |
| optimized.pdf | Balanced | 7,555 | 7,555 | 0% | Already small |
| optimized.pdf | Best | 7,555 | 7,555 | 0% | Already small |

Unchanged cases are expected: text/vector/optimized PDFs did not save more than
3% while preserving their content; existing ZIP was already compressed; Best PNG
kept all colors; Best video was already below the size/bitrate ceiling. The scanned
PDF chose the same smallest valid Quartz candidate for all three presets.
See [COMPRESSION_REPORT.md](COMPRESSION_REPORT.md) for strategy details and limits.

## Release pipeline and mounted-DMG verification

Executed locally (no publishing step):

```sh
SIGNING_MODE=selfsigned APP_VERSION=1.0.0-rc1 BUILD_NUMBER=4 Scripts/release.sh
python3 Scripts/verify_mounted_dmg.py \
  dist/v1.0.0-rc1-4/updates/Notchi-1.0.0-rc1.dmg --version 1.0.0-rc1 --build 4
```

The pipeline built both architectures, signed nested code before the outer app,
created the styled DMG, generated the EdDSA-signed appcast and verified it against
the public key embedded in the app. The appcast's version, build, length, minimum
OS and archive signature were verified. `hdiutil verify` passed.

The final DMG was then **mounted read-only** at a temporary mount point:

- `codesign --verify --deep --strict` passed on the app **inside the mounted DMG**.
- `lipo -archs` returned `x86_64 arm64` for Notchi, ffmpeg and ffprobe.
- Mounted Info.plist confirmed RC1, build 4 and macOS 14.0 minimum.
- `If macOS blocks it.txt` was present and byte-for-byte identical to its source.
  It includes Open Anyway and `xattr -dr com.apple.quarantine /Applications/Notchi.app`.
- The Applications symlink targets `/Applications`.
- The volume was ejected successfully after verification.

The staged signed RC1 app was also launched, and Settings → About visibly showed
**Version 1.0.0-rc1 (4)**. No check-for-updates or publishing action was triggered.

## Artifacts and checksums

- DMG: `dist/v1.0.0-rc1-4/updates/Notchi-1.0.0-rc1.dmg`
- Size: **81,027,514 bytes**
- SHA-256: **`5b4a60c99233f1618d616ce6f558fed65b3fc560e35e2658a89435931dc104ed`**
- Appcast: `dist/v1.0.0-rc1-4/updates/appcast.xml`
- Checksums: `dist/v1.0.0-rc1-4/updates/SHA256SUMS`
- Mounted verification: `dist/v1.0.0-rc1-4/qa/mounted-verification.json`
- Full benchmark: `dist/v1.0.0-rc1-4/qa/compression-benchmark.csv`
- Staged app: `dist/v1.0.0-rc1-4/staging/Notchi.app`
- Private symbols: `dist/v1.0.0-rc1-4/Notchi.app.dSYM` — do not publish.

Prior release images were retained. No GitHub release/draft, R2 upload, commit or
push was performed. Appcast URLs are prospective download locations, not evidence
that hosting is live.

## Remaining manual gates

This RC is prepared for local review; public-release QA remains outstanding:

1. Follow [MANUAL_QA.md](MANUAL_QA.md): fresh quarantined install, macOS 14,
   notch-less and multi-display Macs, Spaces/full-screen/Stage Manager/sleep-wake,
   VoiceOver, keyboard, reduced motion/contrast and light/dark appearance.
2. Test Intel execution on a real Intel Mac or authorized Rosetta setup. Universal
   slices are verified; this is not an Intel runtime certification.
3. Open produced Office packages in Microsoft Office; ZIP/OOXML integrity checks
   do not replace application compatibility testing.
4. Test an actual Sparkle update and same-certificate installed-path permissions.
   The feed has not been published. Back up both existing private signing keys.
5. Sentry remains unconfigured and off by default; real ingestion is untested.
   Get link remains backed by the previously authorized local-only service.
6. Repeat performance/leak QA on this RC. Earlier build 2 measured 0.557% one-core
   idle CPU and 40.50 MiB physical footprint. Those are **historical**, not new RC1
   measurements. Earlier Leaks runs found AppIntents/LinkServices NSXPC cycles
   (413 allocations / 19,792 bytes; 416 / 26,400 with stack logging), with root
   stacks in Apple's LNProcessInstanceRegistryClient.makeXPCConnection. This is
   local evidence, not an Apple-confirmed diagnosis; leak-free is not claimed.

Developer ID/notarization remains configured but untested without paid credentials.
