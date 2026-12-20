# Large files — Notchi RC1 build 7

Validated on 2026-11-08, Apple Silicon MacBook Air, macOS 27.0.1, Xcode 26.1.1.
All processing stays local. Limits use decimal MB/GB, as Finder does.

## Limits

`Actions/Limits.swift` is the policy source, including worker budgets, queue sizes,
disk reserve, timeout, preview, pixel, page and send caps. The shelf stores
security-scoped references; adding a file has no size cap and never duplicates it.
Actions may decline a file that remains available on the shelf.

| Kind | Smooth through | Heavy through |
|---|---:|---:|
| Image | 200 MB | 1 GB |
| PDF | 500 MB and 1,000 pages | 2 GB |
| Video | 4 GB | 20 GB |
| Audio | 1 GB | 4 GB |
| DOCX/PPTX/XLSX | 200 MB | 1 GB |
| Other / ZIP | 4 GB | 20 GB |

Images above 100 MP are heavy regardless of byte size; above 400 MP are blocked.
PDFs above 1,000 pages are heavy even below 500 MB. Equality at a byte cap is
allowed. Heavy files require Start in the panel; Settings → Actions → Large files
is on by default. Headless intents enforce the same caps and run without a prompt.
The first estimate is “Estimate unavailable”; later estimates use measured
throughput for that action/kind, without storing file names.

Writes reserve at least 2.5× aggregate input bytes plus 64 MiB on the temporary
output volume. The final save destination is checked separately. Capacity is
rechecked by writers; ENOSPC/access failures remain recoverable errors.

WhatsApp: 2 GB per document. Email: 25 MB combined attachments. These are editable
product thresholds, not guarantees of acceptance by every provider. Custom Send
tiles check before dispatch; email checks again after folders become ZIPs.
Shrink to fit is available for a single video/audio file, using the existing
FFmpeg target-size planner; images/PDFs do not pretend to support target size.
The system More picker and third-party app policies still govern their own limits.

## Execution and cancellation

- Each native action runs in a separate instance of the same signed executable,
  started with `--notchi-worker` before SwiftUI initializes. No worker windows.
- Two heavy workers maximum; FIFO waiting with the sleepy mascot. Smooth work has
  a separate pool of four workers, so heavy slots cannot block it. Different cards
  can run concurrently. Queue wait time is excluded from throughput measurements.
- Worker/process descendants are sampled every 0.5 s; the worker budget is 768 MiB.
  Crossing it stops the worker safely. This is a sampled guard, not an allocation
  guarantee for every hostile input or multiple concurrent jobs combined.
- After 20 s without real progress: “Taking too long. Cancel?”; hard timeouts are
  5 min smooth / 30 min heavy. Every job has Cancel. Cooperative SIGTERM is followed
  by forced worker/descendant termination after 0.4 s if needed.
- Failed/cancelled work directories are removed. Worker parent-death detection
  stops orphan work; next launch removes dead-owner workspaces. Completed outputs
  stay retained for shelf bookmarks. Jobs do not resume after quitting.
- Output always goes to new temporary files. Original hashes are unchanged.
  “Already small” only follows a valid measured candidate below the saving threshold;
  unsafe rewrites return “No safe reduction”; unsupported operations show a clear error.

## Bounded processing

PDF compression above 8 MB or 40 pages uses one incremental Quartz pass, with
per-page autorelease pools and page counters, followed by per-page validation.
An operator scan permits bounded JPEG rendering only on image-only pages.
It retains selectable text, vector painting and supported URL links; unsupported interactive
annotations/forms are declined, rather than flattened silently. Merge writes a
PDF context incrementally; split releases each one-page document; selectable-text
extraction streams UTF-8 to disk. No large compression OCR retry loop.

ImageIO downsamples before allocating pixels. Processing is bounded to 16.8 MP
and at most 4096 px on a side (preset sizes may be smaller). Above 100 MP, bounded
row tiles handle colour conversion. This exports a smaller-resolution derivative,
not a full-resolution tiled lossless transform. Conversion/resize also use the
safe dimension cap for large images; originals retain their resolution.

Video/audio encoding always uses the bundled LGPL FFmpeg subprocess and real
stderr progress. Office ZIP metadata is bounded and payload extraction/repacking
streams through subprocesses; embedded images are optimized one at a time on
working copies. ZIP64/encrypted/unsafe packages are declined. Office expansion
is capped at 4 GB, central directory at 16 MiB, and entries below 20,000.

OCR processes PDF pages sequentially, keeps at most 20 preview pages, and caps
extracted text at 20 million characters. The scan editor imports at most 20 pages;
searchable export and shelf OCR run in the isolated worker. Bounded scan-import
and preview styling still use a background actor in the app process.

## Reproduce

```sh
python3 Scripts/generate_project.py
xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug \
  -derivedDataPath build -destination 'platform=macOS' \
  -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO
Scripts/benchmark_large_files.sh
```

Stress fixtures are valid PDFs with distinct raw page images, uncompressed RGB
TIFFs, and a ~1 GB lavfi raw-video AVI; generated in a temporary directory and
removed afterwards. No large fixtures are committed. The lavfi generator uses a
test-only system FFmpeg at `/opt/homebrew/bin/ffmpeg`; the shipped encoder remains
the bundled LGPL build. Change that generator path on an Intel/Homebrew host.

## Measured results

149 full-suite tests: 148 passed, 1 stress test intentionally skipped, zero failures
(40.084 s). Separate stress test: passed, seven cases (57.770 s including generation).
The existing 36-case Tiny/Balanced/Best corpus also passes: 22 smaller, 14 unchanged.
Queue capacity, smooth-worker independence, sparse boundary files, aggregate batch
preflight, disk denial, real worker cancellation/cleanup, multi-card prompts,
service caps, measured estimates, and isolated searchable export are covered.

Peak is physical footprint of the test host **plus all worker descendants**,
sampled every 20 ms. Main gap is the largest gap between 60 Hz main-queue timer
callbacks during each action; it is not an Instruments frame-rate measurement.
Times exclude fixture generation and hashing. Balanced preset:

| Type | Input MB | Output MB | Seconds | Peak MiB | Main gap ms |
|---|---:|---:|---:|---:|---:|
| pdf | 50.0 | 23.013 | 3.003 | 62.6 | 20.69 |
| image | 50.0 | 0.069 | 1.508 | 123.4 | 20.22 |
| pdf | 200.1 | 92.040 | 10.429 | 137.7 | 20.65 |
| image | 200.0 | 0.137 | 1.653 | 125.7 | 20.65 |
| pdf | 800.4 | 118.040 | 28.218 | 174.4 | 19.80 |
| image | 800.0 | 0.234 | 2.033 | 126.7 | 20.26 |
| video | 1001.6 | 1.408 | 1.635 | 90.5 | 17.64 |

The first stress attempt exceeded 1 GB by 6 MB on the final case. A chunked SHA-256
loop retained autoreleased read buffers across cases; per-chunk autorelease pools
fixed it. All seven cases then passed below 1 GB and 100 ms. The final largest
sampled footprint was 174.4 MiB; no source hash changed.

## Real local PDF check

Results are anonymized; no document contents, names or paths are included.
The worker read the originals and wrote private temporary derivatives, deleted
after validation. Both SHA-256 hashes remained unchanged.

| Case | Input | Output | Seconds | Worker peak MiB | Result |
|---|---:|---:|---:|---:|---|
| A, image-only pages | 68.14 MB | 2.54 MB | 1.544 | 128.4 | 96% smaller |
| B, 312 lecture pages | 13.19 MB | unchanged | 3.732 | 102.4 | No safe reduction |

Before the image-only path, A incorrectly fell through to a valid no-gain native
rewrite. The new bounded JPEG pass reduces it. B's native candidate was 37.98 MB
and changed extraction on two pages, so it is discarded without Retry or a false
“Already small”. Strict validation remains intact. Private hashes/text were not
printed. Timing is a Debug worker run, separate from synthetic host+descendant
memory measurements.

Panel smoke test on signed build 6: Settings table/toggle, heavy tortoise badge,
1,001-page confirmation, sleepy/waiting mascot, Cancel, immediate new job, Start,
and completion all passed. The generated card was removed afterwards. The final
build 7 carries the additional real-file compression correction.

## Remaining manual coverage

- Actual 60 fps panel rendering in Instruments, not just main-queue responsiveness.
- Intel hardware / Rosetta, macOS 14, very slow disks, true low-memory pressure,
  and real disk exhaustion (disk denial is injected in unit tests).
- 20 GB media, 2 GB PDFs, hostile/malformed decoder inputs and highly compressed
  huge-resolution images; configured caps are not promises every decoder succeeds.
- Simultaneous real multi-GB workers and peak footprint between sample ticks.
- Actual WhatsApp/email upload acceptance, system More-picker size policies.
- Recovery after forcibly killing the entire app/worker tree mid-write; dead-owner
  cleanup and individual worker cancellation are automated tests.
- The exact screenshot attachment was not identified. Two other local PDFs were
  checked below. Compressibility still depends on actual contents.
