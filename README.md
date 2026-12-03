# PickCopy

Free, lightweight Windows 10/11 desktop app for photo studios. Copies the original photos that match a client's picked filenames (extension ignored): originals folder, client selection folder, output folder, Preview with matched / not found / renamed counts, progress with Stop, and a session log. No silent overwrites; optional dated sub-folders, keep-subfolders, RAW/JPG filters, ignore-case, checksum verify.

Native Windows app: Go + Wails v3 (no Java, no bundled runtime; single small exe). Per-user NSIS installer, no admin needed. Interface in English and Tamil, first-run welcome, guided tour.

Inspired by Sanjay Kumar Swami's Studio Helper Software. This is a clean-room build: no code, assets or runtime from the original were used.

## Layout

- `wails-ui/` - the whole app: `cmd/pickcopy` (Wails app + frontend), `core` (copy engine + tests), `installer` (NSIS script)
- `.github/` - private Windows qualification: workflows `pickcopy-v4-tour-i18n.yml` (latest; run it via Actions > Run workflow) plus the PowerShell/CDP check scripts (welcome, folder pickers, tour + Tamil i18n, UIA, functional copy, uninstall safety)

## Build and test

CI does everything on windows-2022: `go test -race ./core`, `go vet`, build, NSIS installer, silent install, first-run/picker/copy/uninstall checks, tour and Tamil screenshots. Run it from the Actions tab (workflow_dispatch). Local build needs Go and NSIS; see `wails-ui/installer/README-INSTALLER-PREP.txt`.

Source state: kstudio-next `qualification/pickcopy-v4-tour-i18n-7-20261130` (7c613e2), qualification run 47078599113 all-PASS on 2026-12-03. License: GPL-3.0 (see LICENSE).
