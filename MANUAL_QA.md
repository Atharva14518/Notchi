# Notchi release QA

Use a separate macOS user account and harmless sample files. Check each box on
**the exact signed DMG being shipped**. Leave untested boxes empty. Record app
version/build, macOS version, model and signing fingerprint. Do not put private
file names or traces in public issues.

## Install, identity, update
- [ ] Fresh user on macOS 14: download in Safari (real quarantine), mount DMG;
      Notchi, arrow, Applications and help are visible, legible and positioned.
- [ ] Drag to Applications, eject, launch. Self-signed: follow Privacy & Security
      → Open Anyway; verify Terminal alternative only on a trusted download.
- [ ] Open from DMG once: setup says to install first. Reopen installed copy.
- [ ] No Dock icon; one menu-bar item. Second launch opens the existing app.
- [ ] First interactive launch shows welcome/tour; skip and replay both work.
- [ ] Older macOS: Launch Services rejects with minimum-version messaging; help
      clearly says “Requires macOS 14 or later”. Do not expect SwiftUI UI to run.
- [ ] Upgrade from previous bundle/name and previous release: preferences and
      available shelf bookmarks survive. Removing a card leaves source intact.
- [ ] Compare codesign designated requirements between two signed builds.
      Grant Accessibility to v1, replace at same /Applications path with v2 signed
      by the SAME certificate. Verify AX trust in v2; record OS behavior.
- [ ] Ad-hoc/old brand → stable identity transition: follow exact-app reapproval.
      This is expected once; never reset every user's TCC database.
- [ ] Install older signed test build with lower CFBundleVersion; serve a test
      appcast containing the newer signed DMG over HTTPS. Check manually; review,
      install, relaunch. Verify retained cards/settings/AX. Test with jobs stopped.
- [ ] Corrupt a COPY of an archive or change signature: Sparkle rejects it.
- [ ] Automatic checks off produces no scheduled fetch; on persists after restart.
      Offline/bad feed causes a recoverable error. No silent auto-install.
- [ ] Developer ID mode (when available): notarytool Accepted, staple/validate app
      and DMG, spctl accepted. Test fresh downloaded quarantine copy.

## Permissions and onboarding
- [ ] Deny Accessibility: shelf, menu bar, hotkey, mouse hover and file actions
      usable. WhatsApp explains unavailable automation; no repeated prompt loop.
- [ ] Open Privacy & Security → Accessibility, + exact installed app, enable.
      Return: green confirmation within a second; tour advances with celebration.
- [ ] Remove old duplicate approval and enable exact copy; “Check now” works.
- [ ] Revoke while running: polling sees revocation, WhatsApp stops using AX;
      permission help reopens. Regrant and retry without losing files.
- [ ] Screen recording denied / cancelled capture gives a friendly result.
- [ ] Launch at login approval and shortcut collision/focus handling work.

## Displays and sessions
- [ ] Notched built-in: exact collapsed geometry; hot-zone enter/exit during
      expansion; interrupted animation never sticks or steals menu clicks.
- [ ] Physical notch-less Mac and external display: centered floating pill.
- [ ] Two displays, including negative coordinates, different scales and widths:
      follows cursor; fixed display/main display preferences respected.
- [ ] Unplug active/fixed display, reconnect, change resolution or scaling while
      idle and during an open workspace. No invisible, stranded, crashing panel.
- [ ] Switch Spaces, Mission Control, Stage Manager, full-screen app/video.
      Panel neither becomes permanently hidden nor blocks other windows.
- [ ] Sleep/wake, lock/unlock, displays sleep/wake, lid close/open, fast user
      switch. Hover resumes; no zombie event monitors or duplicate panels.
- [ ] Apple Silicon arm64; Rosetta `arch -x86_64 .../Contents/MacOS/Notchi`;
      actual Intel on macOS 14+ when available. Test FFmpeg/ffprobe on both slices.
      Rosetta is an Intel-code smoke test, not an Intel hardware substitute.

## Files and cancellation
- [ ] Drop multiple images/PDFs/media/folder/text/URL; Finder drag expands panel.
- [ ] Drag out; selected files are usable in Finder and destination apps.
- [ ] Convert/compress/resize/OCR/scan/video/cancel/retry/save/export; compare
      originals' SHA-256 before/after. Originals always remain byte-identical.
- [ ] Save to existing filename is refused. Same source/descendant/symlink target
      refused. Multi-save duplicate names disambiguated; cancelled staging removed.
- [ ] Read-only input/output, missing bookmark/volume, disk full and low capacity:
      useful error, no crash or automatic deletion. Test on a disposable small disk
      image; NEVER fill the system disk. Preflight does not guarantee final capacity.
- [ ] Cancel while waiting/progress/writing. No “Sent!” on cancellation; no stuck
      busy state. Finish/cancel before Quit/update.
- [ ] Share services/WhatsApp: prepare attachment, choose recipient yourself, confirm
      send yourself. Unsupported app versions offer Finder/manual fallback.
- [ ] Public Get link hidden/unavailable unless a real service is configured.
      A localhost development link is not usable by other people.

## Accessibility, localization, privacy
- [ ] VoiceOver: all icon buttons announced; cards read name/size/state; order is
      logical; errors and success are discoverable; decorative mascot ignored.
- [ ] Keyboard only: Tab/Shift-Tab, Return/Space, Escape, arrow pickers, dropdowns,
      sheets, selection, settings tabs, hotkey, share tray, feedback report preview.
      Lime focus ring visible; no keyboard trap or inaccessible close button.
- [ ] Reduce Motion on before launch AND toggle while running: short fades,
      no repeating mascot/chip/plane movement. Increase Contrast: readable borders.
- [ ] macOS light and dark, large text/display scaling: themed controls readable,
      labels not clipped; user filenames/Hindi/long translated strings truncate safely.
- [ ] Crash reporting off by default: no Sentry ingestion/network. Enable with test
      DSN; induce a crash ONLY in an isolated QA build, restart; inspect raw envelope
      and Sentry event for names, paths, exception reasons, user data, attachments.
      UUID/address-only stacks allowed. Revoke consent: no further transmission.
- [ ] Feedback checkbox off: version/OS only. On: preview only fixed event codes.
      “Send feedback” opens a GitHub draft, not an automatic post. Review public data.

## Performance gate (do not check based on a build succeeding)
- [ ] Release build, no debugger, settled 60s, panel collapsed, no work, no pointer
      movement. Run Scripts/profile_release.sh. Record 30s CPU average (<1% of one
      core), physical footprint (<80 MiB target) AND RSS; say which metric is used.
- [ ] Instruments Time Profiler + Allocations/Leaks after 100 open/close and action
      cycles. No retained monitors, tasks, players, thumbnails or ever-growing heap.
      Leaks on an empty idle run alone does not establish leak freedom.
- [ ] Repeat with representative shelf, both architectures and all target OSes.
      If the target fails, keep the release a draft and record the measured gap.

## Publish
- [ ] Keys backed up offline; `.gitignore` verified; private keys absent from Git.
- [ ] Signed archive hash/signature, minimum OS, universal app/engines and nested
      signatures verified. Public feed/key match the installed build.
- [ ] Known limitations and privacy doc updated; all applicable gates above signed
      off. Create GitHub draft; verify URLs/assets before making latest.

## Large-file regression

- [ ] Run `Scripts/benchmark_large_files.sh`; retain the table and test results.
- [ ] Add >1,000-page PDF: heavy badge, estimate, Start and Cancel appear.
- [ ] Cancel at confirmation, start again, then cancel while pages advance.
- [ ] Start three heavy jobs: two run, one waits; a small conversion still starts.
- [ ] Turn Large files off: heavy actions decline, shelf references remain.
- [ ] Over-limit input: reason, cap and Show limits open Actions settings.
- [ ] Low-space output: bytes needed appear; originals and existing outputs survive.
- [ ] Check text/vector PDF content, links, rotation and page count after compression.
- [ ] Image-only PDF shrinks; unsafe rewrites say No safe reduction without Retry.
- [ ] Large image output dimensions reflect downsampling; originals retain resolution.
- [ ] WhatsApp >2 GB / email >25 MB: warning; target shrink for single video/audio.
- [ ] Quit/force-quit during work; next launch removes abandoned job directories.
- [ ] Profile panel rendering under load with Instruments; main-queue timer tests alone do not prove 60 fps.
