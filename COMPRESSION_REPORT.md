# Current large-file correction — build 7

See [LARGE_FILES.md](LARGE_FILES.md) for final limits, worker isolation, benchmarks,
real local PDF verification and remaining manual tests. Large PDFs now stream
without a per-page OCR loop. A PDF paint-operator scan protects vectors/text; only
image-only pages receive bounded JPEG recompression. A real 68.14 MB PDF became
2.54 MB in 1.544 s. A 13.19 MB PDF with an unsafe larger rewrite now returns
“No safe reduction”, keeping the original. The current 36-case results are in
[COMPRESSION_BENCHMARK.csv](COMPRESSION_BENCHMARK.csv).

The original repair investigation follows; its numeric table is historical.

# Compression repair

Validated 8 November 2026. All documents in this report are synthetic fixtures.

## Diagnosis, measured before changing the engine

The previous PDF implementation drew **every page** into an RGB bitmap and JPEG,
then rebuilt a PDF. It rasterized inexpensive text/vector instructions, removed
selectable text, and had no size comparison before publishing the result.

| Fixture | Original bytes | Old Balanced output bytes | Selectable text |
|---|---:|---:|---|
| Text-heavy PDF | 1,030,656 | 44,995,517 | 962,066 characters → 0 |
| Vector slides | 59,648 | 502,541 | 89 characters → 0 |
| Optimized PDF | 7,555 | 36,756 | 40 characters → 0 |
| Scanned PDF | 18,751,736 | 230,742 | 29 characters → 0 |

Image compression also forced every input into JPEG, flattening transparency.
ZIP actions did not distinguish an existing archive from compressible content.
Video presets used fixed bitrates that could exceed the source bitrate. The UI
shortened unrecognized status/error messages to “Try again”, hiding useful detail.

## Behavior now

- All compression and file-ZIP paths use a shared acceptance rule: a validated,
  nonempty candidate must be **strictly smaller than 97% of the original**.
  Otherwise temporary candidates are removed and “Already small” is successful,
  with no output/New card. Original bytes and original xattrs are never modified.
- Results carry a SHA-256 xattr. Re-running compression verifies the hash and
  returns “Already compressed”; the compress chip is quietly disabled on those
  cards. A changed file does not pass the engine's hash check. Compression cards
  are deduplicated by this hash; redundant New badges/size lines were removed.
- PDF strategies: native structural rewrite; the system Reduce File Size Quartz
  filter when available; a per-page hybrid for both original and Quartz bases.
  Text/vector pages, annotations and forms remain native. Image-only pages may be
  rasterized at 100/150/200 dpi and JPEG 0.45/0.65/0.8 only when the complete page,
  including an invisible Vision OCR layer, saves at least 25%. Failed OCR keeps
  the original page. Candidate validation checks page count, bounds, annotations
  and existing selectable text. The smallest valid complete document wins.
- PDFKit exposes native writing and image optimization options, but **does not
  expose qpdf's object-stream generation or unused-object tuning**. This repair
  uses the requested native PDFKit alternative; qpdf/Ghostscript are not bundled.
  See [Apple's PDFKit write options](https://developer.apple.com/documentation/pdfkit/pdfdocumentwriteoption).
- JPEG/HEIC retain their format, strip source metadata, normalize orientation,
  use sRGB, never upscale, and use quality 0.5/0.7/0.85 with long-edge limits
  2048/3000/4096. PNG tries metadata-free lossless encoding and, for opaque
  Tiny/Balanced images, an indexed 256-color candidate. JPEG/WebP candidates are
  opt-in and require opaque pixels. Transparent pixels are retained. Animated
  and sub-8-bit images are kept unchanged rather than flattened/inflated.
- Video uses 480p/720p/1080p and a bitrate capped at 90% of the source. Audio
  uses AAC 64/96/128 kbps capped at source bitrate. Already-efficient media is
  skipped. AVAsset playability and stream/duration checks precede acceptance.
- DOCX/PPTX/XLSX are extracted into a private working folder; embedded JPEG/PNG
  images retain their names and formats. Packages are rezipped with deflate 9.
  ZIP central-directory safety, expansion size, required OOXML parts and CRC
  checks protect extraction and validate output. Existing compressed archives
  stay unchanged. Other files try maximum-deflate ZIP. Folder ZIP is an archive
  operation with no savings claim; directory inode size is not file content size.
- Cancellation now works for native jobs as well as FFmpeg jobs. Processes are
  reaped, candidates are discarded, low-space/access errors remain actionable,
  and progress uses short strategy labels rather than “Try again”. Results stay visible until dismissed. Stage logs
  contain only fixed stage labels and byte counts, never filenames or URLs.
- Shelf controls and Shortcuts use the same engine. A no-gain Shortcut returns
  the unchanged input file, retaining its staged copy until the consumer reads it.
  Explicit format conversions/merge/extract actions retain their requested
  transformation semantics; the 3% rule applies to compression/archive actions.

## Verification

**127 tests passed, 0 failures.** The corpus runs all three presets, validates
every output, verifies input hashes and unmodified xattrs, and rejects a second
compression of each result. Additional tests cover the 1 MB text-PDF regression,
searchable raster pages, transparent/oriented PNGs, bitrate caps, malformed ZIPs,
no-gain shelf behavior, cancellation, disk space and access errors.

The Release app builds for arm64 and x86_64 with macOS 14.0 minimum. Actual Intel
runtime testing and opening OOXML results in Microsoft Office remain manual QA.
The signed build was opened and checked through its real UI: the scanned PDF
became 434 KB, repeat compression was disabled, and the optimized PDF displayed
“Already small · 8 KB” with one original card and no New card. The result stayed
visible until dismissed. Generated test cards were removed after verification;
their fixture files remain untouched. The fixed app is
`build/Build/Products/Release/Notchi.app` (build 3); existing DMGs were not repackaged.

Run `Scripts/benchmark_compression.sh` to reproduce the table. Exact bytes may
vary with the host's codecs/fonts. Raw results are in
[COMPRESSION_BENCHMARK.csv](COMPRESSION_BENCHMARK.csv).

## Files that stayed unchanged

- Text/vector/optimized PDFs: existing native text/vector data was already more
  efficient; rewriting did not clear the 3% threshold. Text stays selectable.
- PNG with Best: preserving all pixel colors did not yield a useful saving.
- Video with Best: the source was already below the 1080p/bitrate ceiling.
- Existing ZIP: already compressed; wrapping it again would add overhead.

All PDF presets chose the same Quartz candidate for the scanned fixture. That
filter has its own settings; preset-specific hybrid candidates were also tested
where eligible and only win if smaller and valid. These are lossy operations;
Tiny/Balanced palette PNGs and recompressed photos can change appearance.

## Benchmark (actual bytes)

| File | Preset | Before | After | Saved | State |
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
| video.mp4 | Balanced | 1,116,742 | 333,731 | 70% | Smaller |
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
