Synthetic compression corpus. These files contain generated patterns, test text,
geometric shapes and a synthesized tone. No personal documents or downloaded
media are included.

Run `Scripts/benchmark_compression.sh` from the repository root. Use
`REGENERATE_FIXTURES=1 Scripts/benchmark_compression.sh` to regenerate PDFs and
images with AppKit/CoreGraphics/ImageIO, Office/ZIP/audio with Python's standard
library, and the MP4 with the bundled LGPL FFmpeg/VideoToolbox encoder.

The corpus covers text-heavy (~1 MB), scanned, vector and optimized PDFs; JPEG,
PNG, HEIC, MP4, PCM audio, DOCX/PPTX with embedded images, and an existing ZIP.
OOXML fixtures are minimal packages; tests check required parts, ZIP integrity
and image decoding. Compatibility with actual Microsoft Office applications is
a manual QA check, not a claim made by the package validator.

The separate scan regression test generates a noisy image-only document at run
time to exercise the hybrid PDF strategy and verify its searchable OCR layer.
Exact benchmark bytes can vary with macOS codecs, PDF serialization and fonts.
