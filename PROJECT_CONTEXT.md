# Notchi project context

Audit date: 2026-12-20. Source is the current working tree, which contains substantial uncommitted work. `git log -30 --oneline` shows just one commit, `a17a587 Add Notchi macOS app and local sharing backend`. Do not reset, regenerate or discard those changes casually. No application code was changed for this audit.

## Product and architecture

Notchi is a macOS 14+ accessory/menu-bar utility (SwiftUI + AppKit, Swift 5 language mode, Swift 5.9+ compiler). It expands from the notch or a floating pill, stages file references on a shelf, and offers local file transformations, OCR/scanning and intentional sharing. The audience is a solo developer's initial 100–1,000 users. Account-based sharing is already implemented for local development; production link hosting remains pending.

| Path | Responsibility |
|---|---|
| `App/` | bootstrap, app delegate, settings, login, Carbon global shortcut, permissions, branding/migration, Sparkle and opt-in diagnostics |
| `Notch/` | NSPanel positioning, silhouette, hover/drag detection, native drop destination, presentation lifecycle and mascot |
| `Shelf/` | reference model/store, security-scoped persistence, import routing, cards, thumbnails, scan and Send workspaces |
| `Actions/` | action descriptors, coordinator, workers, smart compression, ImageIO/PDFKit/Vision, FFmpeg, archives, preflight and queue, share adapters/export |
| `DesignSystem/` | color typography, themed controls, focus, animation presets and effects |
| `Intents/` | App Intents, entities, file staging, runtime and shortcuts settings |
| `Links/` | account/auth flow, Keychain, API, upload journaling, background URLSession, link UI |
| `Backend/` | Hono Cloudflare Worker, Supabase/Postgres, R2-compatible object storage, authentication, link access/download controls; local and unit tests |
| `Design/`, `Resources/` | canonical icon SVG, asset catalog, Poppins fonts, localization, media engines, bundled help/licenses |
| `Packages/`, `Notchi.xcodeproj/` | local Swift package wrappers for pinned Sparkle/Sentry and shared Notchi scheme |
| `Scripts/`, `Release/` | build generation, benchmarks, profiling, installer, signing, appcast and release verification; public configuration |
| `Tests/` | hostless XCTest, compression/large-file fixtures, synthetic action, geometry, settings, link and sharing regressions |
| `build/`, `dist/` | generated local builds, release artifacts and QA logs; preserve existing artifacts and keep private logs local |

Normal entry point `App/main.swift` dispatches isolated file-worker mode before app startup. `App/AppDelegate.swift` owns panel lifecycle and single instance. `Notch/NotchPanelController.swift` connects hover, geometry, shelf and action state. `Shelf/ShelfStore.swift` owns selection and persistence. `Actions/ActionCoordinator.swift` handles per-card jobs, options, progress, cancellation and result insertion; `NativeActionWorker.swift`/`HeavyWorkerProcess.swift` isolate expensive work. `SmartCompressionEngine.swift` selects per-type candidates; `CompressionPolicy.swift` enforces the size gate. `ShareAction.swift` drives native sharing and manual WhatsApp handoff.

## Planned feature audit

Status reflects implementation observed in source and tests; live UI/hardware gates are separate.

| Planned item | Status | Evidence and gap |
|---|---|---|
| Dwell / fast passes | Done | `Notch/HoverDetector.swift` tracks entry/exit timestamps; default 80 ms dwell and 400 ms collapse (`DesignSystem/Animations.swift`); `Tests/NotchiTests.swift` exercises timing. No explicit velocity test; short passes are filtered by duration. Recognized system drags bypass dwell and expand immediately (`Shelf/ShelfStore.swift`). |
| Ignore non-file drags | Partly done | `Notch/SystemDragTracker.swift` requires motion + changed drag pasteboard, but `HoverDetector.swift` checks any nonempty type list. `Shelf/DropImporter.swift` deliberately supports text, URL, images and promises. |
| Hold open and reliable drops | Done | `Notch/NotchPanelController.swift` holds open for drags/imports/jobs/pickers, `Notch/DropHostingView.swift` and `Shelf/ShelfStore.swift` share duplicate-drop claim; `Tests/DropReliabilityTests.swift`, `DropAndPersistenceTests.swift`. Needs real Finder/Mail/display QA. |
| Undo | Not started | `Shelf/ShelfStore.swift` removes cards directly; no undo stack or UI found in shelf/overlay. |
| Recent list | Partly done | `Shelf/ShelfView.swift` displays last four current cards and overflow grid. No separate durable history of removed items/actions; Intents recent suggestions are a different feature. |
| Result cards | Partly done | `Shelf/ShelfView.swift` shows sizes, Finder, errors and dismissal; `Shelf/FileRow.swift` drag-out, Forward and Copy path. No dedicated result Copy button. |
| Preview before saving | Not started | `Actions/ActionOptionsSheet.swift` configures operations and `Actions/ActionCoordinator.swift` inserts results after execution. Video hover and scan page previews exist (`Shelf/VideoHoverPreview.swift`, `ScanWorkspaceView.swift`), but no general pre-save review of an action output. |
| Shrink under custom X MB | Partly done | `Actions/MediaPlanning.swift` has target-byte planning, WhatsApp/email presets and `.fit`; `ShareAction.swift`/`Shelf/SendTrayView.swift` offer service-limit Shrink to fit, single video/audio. No arbitrary target MB editor for all supported files. |
| Copy result to clipboard | Partly done | `ShareAction.swift` and `SendTrayView.swift` copy prepared file URLs; `FileRow.swift` copies path and forwards result. Missing direct one-click Copy in result row. |
| Global shortcut for selected Finder file | Not started | `App/GlobalHotkeyManager.swift` is registered for Show Shelf; `App/AppDelegate.swift` wires it. No Finder selection acquisition or action shortcut found. |
| Size limits / large-file handling | Done | `Actions/Limits.swift`, `PreflightChecker.swift`, `HeavyJobQueue.swift`, `HeavyWorkerProcess.swift`, `JobWorkspace.swift`, `App/LargeFileLimitsView.swift`; `Tests/LargeFileHandlingTests.swift`, `LargeFileBenchmarks.swift`. Hardware extremes remain manual. |
| Video presets | Done | `Actions/MediaPlanning.swift`, `FileAction.swift`, `MediaActionWorker.swift`, `Tests/MediaActionsTests.swift`: WhatsApp, email, Instagram square/story, smallest, high quality, trim/mute and formats. |
| Siri/App Intents | Done | `Intents/FileIntents.swift`, `NotchiShortcuts.swift`, `IntentRuntime.swift`, `Tests/AppIntentsTests.swift`; background compress/convert/add/clear/extract/open shelf/scan. Actual Siri invocation requires manual QA. |
| Get a link with accounts | Partly done | `Links/LinkViews.swift`, `LinkAuthStore.swift`, `LinkCoordinator.swift`, `BackgroundLinkUploader.swift`, `Backend/src/`, `Tests/LinkFeatureTests.swift`: local OAuth/magic-link, password/expiry/download-limit, Copy/Revoke, resume and private storage. No deployed production service or billing; Release URL validation requires non-loopback HTTPS (`LinkConfiguration.swift`). |
| Automation rules | Not started | No user-defined trigger/rule engine found. App Intents and WhatsApp handoff exist independently. |

## Key decisions and discrepancies from the brief

- Branding and appearance match the requested palette (`DesignSystem/Colors.swift`), canonical source icon (`Design/notchi-icon.svg`, `Scripts/MakeIcons.swift`, app icon asset catalog), menu agent (`Resources/Info.plist`, `LSUIElement`), themed controls (`DesignSystem/NotchiControls.swift`, `NotchiButtonStyle.swift`, `KeyboardFocus.swift`) and five tabs (`App/PreferencesView.swift`). `App/AppConfig.swift` provides appName; historical Notchly references are needed by `App/BrandMigration.swift`. Bundle ID `com.notchi.Notchi`. No literal asterisk UI symbol found in searched Swift view sources; `DesignSystem/PlayfulEffects.swift` uses SF sparkle and dots for decorative confetti. Visual focus/gray-control/copy-length compliance needs UI inspection; several error lines and tooltips exceed six words, including two-line error rows in `ShelfView.swift`. Settings/onboarding/help contain intentionally longer copy.
- Named animation presets and cancellable overlay transitions are in `DesignSystem/Animations.swift`, `Notch/OverlayPresentation.swift`, with Reduce Motion tests in `Tests/NotchiTests.swift`; global visual compliance remains manual. Mascot changes from lime to mint while targeted and coral on failure. Mascot and state machinery live in `Notch/BlobMascot.swift`, `DesignSystem/NotchiState.swift`.
- Existing URL drops are referenced and persisted as bookmarks (`Shelf/ShelfPersistence.swift`); raw images, text, web URLs and promised attachments are materialized into owned Imports, and Intents may stage transient input (`Intents/IntentFileStager.swift`). Sharing creates attachment copies (`Actions/SendAttachmentPreparer.swift`); link upload sends bytes only when explicitly selected. Thus “never copies / everything local” applies to ordinary file drops and transformations, with these real exceptions. No action is started by a drop.
- Mouse-only hover no longer requires Accessibility permission. `Notch/NotchPanelController.swift` and `App/PermissionManager.swift` retain AX for explicit WhatsApp integration. README has contradictory older permission descriptions. Drop detection accepts any advertised payload, not only file drags. Undo and independent recent history are missing as described above.
- Smart compression writes owned candidates, chooses smallest and checks strict `< before × 0.97` (`Actions/SmartCompressionEngine.swift`, `CompressionPolicy.swift`). Exactly 3% savings is rejected; a valid larger/no-gain candidate becomes Already small. Hash-backed xattr marks accepted output; changed content or lost xattrs can bypass the marker. Already efficient and No safe reduction are additional legitimate states. Folder ZIP is treated as archive without size comparison, and format conversions may grow. Originals are preserved by result folders, output safety and staged save refusals (`Actions/OutputSafety.swift`, `SendFileExporter.swift`); fixture tests exercise hashes and destination collisions. No blanket guarantee for every external file type/client.
- PDF structure/Quartz/hybrid and OCR exist in `Actions/PDFCompression.swift`; large PDFs take a streaming/native-safe path, decline interactive features and preserve text/vector pages. Image candidate validation/metadata policy in `ImageCompression.swift`, `ImageConversion.swift`, `PNGMetadataStripper.swift`. Office ZIP/OOXML validation in `ArchiveCompression.swift` supports DOCX/PPTX/XLSX and rejects traversal/bombs; actual Office app interoperability pending. Smart media compression uses source-capped planning and playable/duration/track checks; other media actions in `MediaActionWorker.swift` perform a playable check only for compression, so universal output-open validation is not established. Presets/fit have target checks; targeted video fit/email/WhatsApp use fixed 64 kbps audio and a video floor of 16 kbps, which can exceed a very low source bitrate; Instagram and other conversions use fixed export rates (`MediaPlanning.swift`). Smallest and High quality route through the smart compression engine (`NativeActionWorker.swift`). The final size gate applies to operations classified as compression. Audio/video conversion can grow. Bundled engines use LGPL and VideoToolbox, with software fallback where supported.
- Large-file preflight checks bytes, image pixels, PDF pages, disk capacity (2.5× plus 64 MiB) and memory pressure. `Limits.swift` has 2 heavy slots, 4 smooth workers and 768 MiB worker footprint bound. Memory-pressure detection is advisory/isolated-path selection rather than a hard low-memory refusal. Cancellation returns UI promptly then terminates/reaps workers and removes workspace; cleanup is asynchronous. Shelf references themselves have no size cap. Scan preview limit 20 pages, image work dimension 4096, large images downsample. See `LARGE_FILES.md`.
- Native Send exposes compatible OS services dynamically (AirDrop/Messages/Notes if available), More picker and Finder/ZIP/path fallback. WhatsApp fallback requires AX and user chooses recipient and presses Send (`Actions/WhatsAppAutomation.swift`). Copy in Send uses prepared file URLs. Send success requires delegate confirmation. Service availability is per machine; no delivery guarantee.
- Link is beyond the placeholder: real account/UI/back-end implementation with local integration documented in `README.md`, `Backend/README.md`, `Resources/LINKS.md`. No production deployment. Release excludes loopback development endpoint by validation; verify unconfigured behavior before shipping.
- Release config is RC1 `1.0.0-rc1` build 7, standard bundle version `1.0.0`, macOS 14.0; release script builds both slices, ad-hoc Debug is active architecture. `Scripts/release.sh` signs nested items and outer app, packages styled DMG/help, generates and verifies signed appcast. `App/UpdateManager.swift` defaults automatic checks off and disables automatic downloads, user reviews installation. Stable self-signed identity continuity historically checked, actual TCC update survival unverified. Developer ID/notarization path implemented but untested. No shipping run during this audit.
- `App/Diagnostics.swift`, `App/FeedbackView.swift` provide default-off Sentry with unset DSN, opt-in sanitized diagnostic event codes and preview of feedback via GitHub draft. Real ingestion and redaction on actual crash remain untested.
- README is stale in several sections (no packages, no app icon, fonts, updates placeholder, AX requirement, settings tab name). Source has local Sparkle/Sentry package wrappers, AppIcon catalog, Poppins, real UpdateManager and AX-independent hover. `RELEASE_VALIDATION.md` records newer tests than the 118 in the handoff: 149 tests including one skipped stress test, separately passed seven-case stress test, November 8 build 7. Prior build 2 idle 0.557% one-core and 40.50 MiB physical footprint are historical, not current.

## Build, test and release workflow

From repository root with full Xcode selected. Fresh checkouts need the pinned framework bootstrap (network required) and project generation. The current checkout already has those dependencies and generated project, so the audit used it directly. Do not regenerate project files merely to run tests.

```sh
Scripts/bootstrap_release_tools.sh
python3 Scripts/generate_project.py
xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug \
  -derivedDataPath build/context-audit -destination 'platform=macOS,arch=arm64' CODE_SIGN_IDENTITY=- build
xcodebuild -project Notchi.xcodeproj -scheme Notchi -configuration Debug \
  -derivedDataPath build/context-audit -destination 'platform=macOS,arch=arm64' CODE_SIGN_IDENTITY=- test
```

The destination above is for the current Apple Silicon workstation; use My Mac/appropriate architecture on other machines. Quit an existing Notchi instance before running a different Debug build. The hostless tests do not intentionally launch a production shelf. Run `Scripts/benchmark_large_files.sh` separately for the opt-in generated large corpus; compression benchmark script is `Scripts/benchmark_compression.sh`. Backend unit tests and TypeScript check use `cd Backend`, `npm test` and `npm run check`; local Supabase/Worker integration is a separate procedure in `Backend/README.md` requiring configured local services.

For a future explicitly authorized release, follow `HOW_TO_SHIP.md` and `MANUAL_QA.md`. Have the owner back up existing private signing assets offline using the guide and confirm identity continuity. Never recreate keys just because they are unavailable. Set a fresh monotonically increasing build and version in public configuration or environment overrides. With existing signing credentials and approved version, the command pattern is:

```sh
SIGNING_MODE=selfsigned APP_VERSION=<version> BUILD_NUMBER=<new-build> Scripts/release.sh
python3 Scripts/verify_mounted_dmg.py dist/v<version>-<new-build>/updates/Notchi-<version>.dmg --version <version> --build <new-build>
```

Replace angle-bracket placeholders before running. Release artifacts go in a new `dist/v<version>-<new-build>` directory; script refuses overwrite, uses hardened runtime and verifies the appcast, checksums, mounted installer separately. It does not publish. See `HOW_TO_SHIP.md` for the later GitHub authentication/draft/manual publication process and Developer ID transition. No signing, release packaging or publication performed during this context audit, and private keys were not accessed.

## Known issues and release gates

- Incomplete interaction goals in the feature table, particularly non-file drag filtering, Undo, independent Recent history and result Copy. Resolve the intended handling of text/URL/image and promised files before narrowing drop acceptance.
- Compression validation and bitrate edge cases above; stress limits, low-memory and low-disk outcomes, Office compatibility, old Intel VideoToolbox coverage and real share services require further QA.
- The worktree contains important uncommitted release and feature changes. `.gitignore` excludes local secrets, keys, generated builds and distribution artifacts. Before committing, review the exact staged paths and ensure secrets are absent without reading or printing their contents.
- GitHub publication authentication pending; public feed not proven reachable; real two-version Sparkle upgrade and installed-path Accessibility/TCC continuity pending. Developer ID/notarization path untested. Owner must confirm offline backups of both signing assets.
- Physical Intel/macOS 14, multi-display/notch-less, sleep/Spaces/full-screen, VoiceOver/keyboard/focus, Reduce Motion, login item and fresh quarantine install require manual checks from MANUAL_QA.md. No UI run done in this audit.
- Earlier Instruments observations of AppIntents/LinkServices NSXPC retention are unresolved. The probable framework origin is historical evidence, not confirmed by Apple. Re-profile shipping candidate idle and repeated interactions (target <1% of one core and <80 MiB physical footprint, record RSS separately).
- Production link service and real Sentry ingestion are unconfigured. Keep optional paths safe and review the local-vs-production documentation.

## Next steps (in priority order)

1. Establish a clean, reproducible source baseline from the existing worktree, use the current build/test results, and resolve any regressions; review staged paths for secrets before a user-authorized commit. Reconcile inaccurate README sections with actual behavior.
2. Finish the drop trust UX (payload intent, Undo, recent history, direct Copy) and validate originals, drag/import retention, keyboard and cross-display interaction on real hardware.
3. Complete release gates including keys backup by owner, actual Intel/macOS 14 and Sparkle/TCC upgrade QA, performance/leak cycle checks, and a GitHub draft only after publication authorization. Then schedule the remaining preview/target-size/Finder shortcut work and production links as separate updates.

## Current verification (2026-12-20)

- Environment: arm64, macOS 27.0.1, Xcode 26.1.1 (17B100).
- Fresh isolated Debug build (`build/context-audit`): **passed**. First sandboxed attempt failed because SwiftPM could not write the normal user cache; rerun with normal Xcode service/cache access succeeded. Ad-hoc signing only. Build warnings include deprecated NSSharingService enumeration and stripping skipped for signed Sparkle binary.
- Backend `npm test`: **26 passed / 5 files** (0 failures, 0.820 s); `npm run check`: **passed**. No local integration/deployment was attempted.
- Expected private signing/credential path patterns returned zero tracked paths from `git ls-files`; this path-only check is not a full historical secret scan. `git diff --check` passed. No secret contents read.
- Full standard XCTest run: **149 total, 147 passed, 1 failed, 1 skipped** (182.345 s test time). All 36 compression corpus combinations and all 10 compression engine tests passed. The lone failure was `AppIntentsTests.testExtractTextIntentRunsVisionAndReturnsText` (`Intents/IntentRuntime.swift:97`), OCR watchdog timeout after 46.156 s. The scanner's English/Hindi OCR, searchable export and searchable PDF tests did pass. Contacts/XPC diagnostics appeared. Treat the initial OCR timeout as a release risk until reproduced/explained; a targeted retry passed in 0.839 s without code changes, suggesting an intermittent or environment-initialization issue whose cause remains unverified. The opt-in generated stress test was intentionally skipped in the standard run. Results bundle `build/context-audit/Logs/Test/Test-Notchi-2026.12.20_17-21-16-+0530.xcresult` (private local artifact).
- Targeted retry and opt-in stress run: **2 passed, 0 failed** (54.822 s). App Intent OCR passed on retry without any source change. The independently generated seven-case large corpus passed (53.984 s), including 800 MB PDF/image and 1 GB video. Peak sampled physical footprint 183,847,192 bytes (175.33 MiB), worst main-queue timer gap 22.51 ms, every accepted output no larger and every input digest unchanged. These synthetic measurements do not establish idle performance or rendered frame rates. Standard run still recorded one failure; all 149 distinct XCTest cases have now passed across the two runs. Generated benchmark CSV is `build/large-file-benchmark.csv`; existing root benchmark reports were preserved.
