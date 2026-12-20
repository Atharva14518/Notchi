# Notchi privacy

Shelf cards store local references and security-scoped bookmarks. Removing a card does not delete its original. Vision scanning and OCR run on your Mac. Image, PDF and media actions process files locally.

Sharing sends the selected files to the destination you choose. WhatsApp automation prepares its recipient picker; you choose recipients and confirm Send in WhatsApp. Accessibility permission is used for this automation. Hover and drag monitoring do not need Accessibility access.

Get link uploads a staged copy of the selected file to your configured link service. Folders are zipped. That service stores file metadata and a private object until expiration or revocation cleanup. Anyone holding an active link can download it, subject to its password and download limit. Downloaded copies cannot be recalled. Local setup uses a loopback service; public sharing requires deployment.

Authentication uses the configured Supabase service. Refresh credentials, PKCE secrets and pending upload passwords are stored in the macOS Keychain. Application logs do not include file contents, credentials or full share/upload URLs. Hosting and authentication providers control their own infrastructure diagnostics.

Recent-action suggestions contain action identifiers, not file contents or filenames. Disable them in Settings → Shortcuts. No analytics or billing integration is included. Optional Sentry crash reporting is off by default and only available when the build has a configured project. Reports use an allowlist containing app version, crash addresses and binary UUIDs; file names, paths, exception reasons, user data, breadcrumbs, screenshots and attachments are withheld. Automatic tracing and session tracking are disabled. Turning reporting off stops the SDK. The SDK may keep pending reports locally between launches while opted in.

Feedback opens a public GitHub issue draft for your review. App and macOS versions are included. Only if you enable “Include redacted log” are the most recent fixed session event codes added. No file contents, names or paths enter this in-memory log. Nothing is posted until you submit the issue yourself. Review any extra details you write before posting.

Optional update checks contact the configured HTTPS Sparkle appcast and release host, which can see normal network connection information. Automatic checks are off by default. Signed updates are installed only after confirmation. Self-signed releases require macOS Open Anyway approval and are not Apple notarized.
