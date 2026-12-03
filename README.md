<div align="center">

# PickCopy

**The studio photo picker, done right.**
Copies the original photos your client selected - by filename, extension ignored - from your originals archive to a delivery folder. Preview first, overwrite never.

[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-0078D6.svg)](#requirements)
[![Local-first](https://img.shields.io/badge/local--first-no%20cloud%20%C2%B7%20no%20accounts%20%C2%B7%20no%20telemetry-2ea44f.svg)](#security-and-safety)
[![CI: all checks passing](https://img.shields.io/badge/qualification-all%20checks%20passing-2ea44f.svg)](#tested-not-assumed)

</div>

---

## What it does

A studio shoots thousands of photos. The client marks their picks. Someone then spends an hour hunting filenames in the originals folder and copying them out, praying nothing gets skipped, duplicated, or overwritten. PickCopy is that hour, done in seconds, with proof.

1. **Originals folder** - the archive holding every photo from the shoot.
2. **Client selection** - a folder of the client's picked files, **or** paste names directly, **or** load a `.txt` / `.csv` list (one name per line).
3. **Copy To folder** - where the matched originals land.

Select **Preview**. Check the counts. Select **Copy files**. Done.

## Features

- **Match by name, extension ignored** - the client picked `IMG_2041.jpg`; the original is `IMG_2041.CR2`. Matched. Works with RAW + JPG archives, with optional RAW-only / JPG-only filters and ignore-case matching.
- **Preview before anything moves** - Matched, Not found, and Renamed counts, plus full viewable lists, before a single byte is copied.
- **Never overwrites, ever** - copies go into a dated sub-folder (`PickCopy 2026-12-03\`) by default, so a file already in Copy To is physically impossible to clobber. Same-name conflicts get `(2)` appended. A copy ledger records what went where.
- **Verify options** - optional size check after copy, or full checksum verification (slower) when the delivery has to be provably byte-identical.
- **Progress with a Stop button** - live file count, percentage, time estimate, and a Stop that actually stops.
- **Session log, saved** - every run writes a timestamped log to your chosen folder. Close the window and the log is saved automatically.
- **First-run welcome and a built-in guided tour** - 10 short steps, skippable, never shown twice unless you ask for it from Help.
- **English and Tamil** interface, switchable in Settings, remembered.
- **Small and native** - a single ~6 MB exe, no Java, no bundled runtime. Per-user install into `%LOCALAPPDATA%\Programs`, no admin rights, no UAC prompt.

## Why PickCopy is unique

Studio utilities that do this tend to be ancient, unmaintained, or wrapped around someone else's runtime. PickCopy is a clean-room, native Windows app (Go + Wails v3) built specifically for this one workflow and tested like it matters:

- **It is provably safe with your archive.** The copy engine treats the originals folder as read-only and is verified in CI to leave every original byte-identical after a run.
- **It is honest by design.** Preview shows you exactly what will happen. What the preview says is what the copy does - the CI suite proves the counts, the file set, and the byte equality.
- **It respects your existing files.** Nothing is overwritten, ever - not by accident, not by a same-name collision, not by running the copy twice.

PickCopy is inspired by Sanjay Kumar Swami's Studio Helper Software - a clean-room rebuild with no code, assets, or runtime taken from the original.

## Security and safety

**Fully local-first. No cloud, no accounts, no telemetry.** PickCopy has no network code in its workflow: your photos, your filenames, and your logs never leave the machine. There is nothing to sign into and nothing phoning home.

- **Originals are read-only** - verified by hash comparison before and after copies in CI.
- **No destructive operations in the copy path** - the engine creates; it does not delete or replace.
- **Uninstall safety** - the uninstaller removes only the files the installer put there, never recurses into a folder you may have pointed it at, and preserves your settings and logs by default. Verified with fixtures containing unrelated files.
- **Per-user install** - no admin elevation, no system-wide changes, no driver or service.
- **GPL-3.0** - the whole source is in this repo; the safety claims above are readable code, not marketing.

## Tested, not assumed

Every build runs a private Windows qualification suite on a real `windows-2022` machine (GitHub Actions, workflow dispatch). Latest: **all checks passing** (run `47078599113`, 2026-12-03), including:

- Go tests with the race detector + `go vet`
- First-run welcome on a clean profile (Skip persists, second launch goes straight to the app)
- Native folder-picker drives for all three locations
- Real copy test: byte-identical copies, sub-folder sources, no-overwrite on pre-existing files, dated sub-folder + ledger, missing names reported not created, originals hash-unchanged, second copy idempotent
- Uninstall safety: unrelated files and non-empty folders preserved, shortcuts removed, settings and logs kept
- UI automation: menus, controls, Settings, guided tour, Tamil language apply-and-persist
- Silent install / launch / uninstall round-trip

The screenshots for this README are captured by the same suite from the real app mid-test, never mockups.

## Screenshots

Coming soon - real captures from the qualification suite will be added once the final UI/UX is confirmed.

## Install

Download `PickCopy-v3-Setup.exe` from the latest build and run it. The installer is **unsigned**, so Windows SmartScreen will show a blue prompt on first run: **More info → Run anyway**. That prompt is expected for an unsigned app, not a defect. Per-user install, no admin needed.

## Requirements

Windows 10 or 11 (64-bit). The installer bundles the Microsoft Edge WebView2 bootstrapper, which most Windows 11 machines already have installed.

## Codebase map

| Path | What it is |
| --- | --- |
| `wails-ui/cmd/pickcopy/` | The app shell: Wails entrypoint (`main.go`), the desktop service bridge (`pickcopyservice.go`), and the frontend |
| `wails-ui/cmd/pickcopy/frontend/` | The UI layer: hand-written `index.html`, `style.css`, `app.js`, plus `i18n.js` (English/Tamil) and `tour.js` (guided tour); `bindings/` is Wails-generated glue |
| `wails-ui/core/` | The copy engine: matching, preview planning, no-overwrite copy, ledger, cancel - everything that touches your files |
| `wails-ui/core/*_test.go` | The engine test suite: parity, cancel, review and commit-path tests run with the race detector on every qualification |
| `wails-ui/installer/` | The NSIS installer scripts (`project.nsi`, Wails v3 template base) - per-user install, WebView2 bootstrap, credit line |
| `.github/workflows/` | The CI qualification workflows (v3, v4): build, install, and drive the real app on a Windows runner |
| `.github/*.ps1`, `.github/tourcdp/` | The qualification kit: PowerShell UI-Automation checks (welcome, pickers, UIA, functional copy, uninstall safety) and CDP screenshot checks (tour, Tamil i18n) |

## Tech stack

| Layer | Technology | Version |
| --- | --- | --- |
| Language | Go | 1.26 |
| Desktop shell | Wails | v3.1.0 |
| Frontend | HTML + CSS + vanilla JavaScript (no framework), WebView2 runtime | - |
| Installer | NSIS (Nullsoft Scriptable Install System) | 3.x |
| CI / qualification | GitHub Actions on `windows-2022`, workflow-dispatch private runs | - |
| Engine tests | Go `testing` with `-race`, `go vet` | - |
| UI tests | PowerShell UI Automation + CDP screenshot checks via `playwright-core` | 1.49.1 |

## License

GPL-3.0 - see [LICENSE](LICENSE).

## Thanks

PickCopy is possible because of some very good free and open-source work, and I want to thank them plainly.

- The **Wails** team - for letting a small Go program become a proper Windows app without heavy runtimes.
- The **Go** team and community - for a language that stays simple, fast and honest.
- The **NSIS** project - for a solid free installer system that has served Windows for decades.
- The **Microsoft WebView2** team - for the piece the app window runs on.
- **GitHub Actions** - for free Windows machines that test every build before it reaches anyone.

And a special thanks to **Sanjay Kumar Swami** sir, whose Studio Helper software showed how useful a small tool like this is for working studios. PickCopy is my own clean rebuild, but the inspiration is fully his.
