<div align="center">

![PickCopy - Select. Preview. Copy.](assets/banner.png)

</div>

# PickCopy

A small, free, lightweight Windows 10/11 app for photo studios. It copies the original photos your client picked.

Inspired by Sanjay Kumar Swami's Studio Helper Software.

![PickCopy demo: install, pick folders, preview, copy](docs/pickcopy-demo.gif)

*Screen recording of the real app on a Windows test machine: setup wizard, three folders, Preview (8 names matched, 1 not found), Copy files.*

## What it does

1. Choose the **Originals folder** (all your photos).
2. Choose the **Client Selection** (the folder of picked photos, a pasted list of names, or a list file).
3. Choose the **Copy To folder**.
4. Click **Preview**: you see how many names matched, how many were not found, and how many files will be renamed. Nothing is copied yet.
5. Click **Copy files**. Progress, time left and a **Stop** button are shown.

Names are matched by file name, extension ignored. Sub-folders are searched.

## Features

- Preview with Matched / Not found / Renamed counts, and a **View lists** dialog
- Save the not-found list to a file
- Ignore case, RAW only / JPG only filters, keep sub-folders, dated copy folder
- Optional size and checksum verification after copy
- Guided tour and Help section with topic pages
- English and Tamil
- Local log files, export logs from Help
- No installer password. Crash reporting, update check and licence gate are off by default and send nothing until enabled

## Install

Download the setup file from the Windows build artifact (Actions, "PickCopy v4 Windows check"), run it and follow the wizard: Next, Install, Finish. The app starts with an optional Welcome page (log folder and default folders). You can skip it and change everything later in Settings.

![Setup wizard](docs/screenshots/welcome.png)

![Preview](docs/screenshots/preview.png)

Tamil interface (Settings, Language):

![Tamil settings](docs/screenshots/tamil-settings.png)

## Build from source

Go and Wails v3 (`wails-ui/`). The Windows installer script is NSIS (`wails-ui/installer/project.nsi`).

```
cd wails-ui
go test ./core/... ./cmd/pickcopy
go build -trimpath -ldflags "-H windowsgui -s -w" -o bin/PickCopy.exe ./cmd/pickcopy
```

Windows builds, tests and the screen recording run in GitHub Actions (manual dispatch).

## Status

Version 1.1.0.0 (branch v1.01-final), test build. Checked on a Windows runner: installer, first launch, folder pickers, preview, copy, Tamil, tour, uninstall. Not yet checked on a real studio PC.

## License

GPL-3.0, see [LICENSE](LICENSE).

## Thanks

Special thanks to **Sanjay Kumar Swami** sir, whose Studio Helper software showed how useful a small tool like this is for working studios. PickCopy is my own clean rebuild, but the inspiration is fully his.

The previous code line is kept on branch `old-main-5a86f50`.

Copyright (c) 2026 Lakshan I R. Licensed under GPL-3.0.
