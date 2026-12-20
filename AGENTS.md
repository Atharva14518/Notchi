# Notchi standing instructions

Read PROJECT_CONTEXT.md, README.md and the relevant QA/release guides before changing behavior. Preserve the user's worktree changes. Ask before publishing or changing release credentials. Keep work scoped to the requested task.

## Product and design

- Native macOS 14+ SwiftUI/AppKit menu-bar agent, Swift 5.9+ compiler. Use `AppConfig.appName` for Notchi branding. Preserve compatibility migration from Notchly.
- Dark-first tokens in `DesignSystem/Colors.swift`: ink #0B0B0F, surface #15141D, line #272538, text #F4F2FF, muted #A29DBF, lime #D4FF8C with ink text, coral #FF6B6B for destructive actions, mint #3DF5B0 for success.
- Use NotchiButtonStyle, NotchiToggle, NotchiPicker and NotchiSegmented (or the existing themed equivalent). Avoid default gray controls; show focus rings only for keyboard focus. System-owned dialogs keep their native chrome.
- Keep panel messages around six words, preferably one line. Settings tabs are General, Shelf, Actions, Shortcuts and About.
- Preserve the lime blob mascot (two eyes and tiny mouth; idle, hungry, working, happy, sleepy). Never use an asterisk symbol in UI; never redraw the icon. Generate icon assets from `Design/notchi-icon.svg` only.
- Use named animation presets in `DesignSystem/Animations.swift`, cancel stale transitions and respect Reduce Motion.

## File trust and processing

- Never modify original files, including metadata; preserve originals when replacing a shelf card. Never overwrite an existing destination. Existing file drops are references with security-scoped persistence. A drop only adds to the shelf and never starts an action.
- Compression writes a unique temporary candidate, validates it opens, accepts only a reduction of at least 3%, and cleans up rejected output. Show Already small for valid no-gain results and Already compressed for Notchi's own compressed output. Preserve content, reject unsafe rewrites, and keep results truthful.
- PDF compression should compare structure, Quartz and safe page-level hybrid candidates with OCR text layers. Images use ImageIO, preserve orientation/transparency where applicable, strip metadata. Media uses bundled LGPL FFmpeg and VideoToolbox, cap compression bitrate at source. Office recompresses embedded images and rezips safely. Other files use ZIP.
- Hover must require intent/dwell, ignore fast passes and non-file drags, hold open during drags/imports/jobs. Provide Undo, Recent and clear results with Finder, Copy and drag-out. Existing non-file import and link behavior is documented in PROJECT_CONTEXT.md; reconcile changes explicitly.
- Classify large files smooth/heavy/blocked; preflight disk and memory; run work off the main thread, at most two heavy jobs concurrently; cancel promptly and clean temporary outputs. Keep processing local except explicitly authorized sharing/upload or opt-in diagnostics.

## Build and release

- Release is universal arm64/x86_64, macOS 14+. Use stable self-signed identity until Developer ID is available; `SIGNING_MODE` selects selfsigned or developerid. Preserve the signing identity and bundle identifier across updates.
- Use `Scripts/release.sh` and `Release/release.conf` for styled DMG, install help, Sparkle 2 EdDSA-signed appcast and verification. Follow HOW_TO_SHIP.md and MANUAL_QA.md. Never publish/upload/commit release assets without explicit user instruction.
- Never access, print, commit, rotate, recreate or delete private signing keys/secrets. Keep the self-signed certificate and Sparkle private key backed up securely offline by the owner. If a password or administrator rights are needed, stop and provide the exact command. Keep DSN unset until configured; opt-in crash reporting and feedback must redact names, paths and user data.
- Run the build and relevant tests, record actual results separately from historical release validation. Never infer Intel, update, accessibility or performance QA from a build. No release publication has been authorized.
