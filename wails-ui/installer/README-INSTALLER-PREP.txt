PickCopy installer preparation. NOT built, NOT run, NOT tested. makensis was not available to the builder.
- Free tooling: NSIS (free software) plus the Wails v3.1.0 NSIS template (MIT).
- No password page. The old Studio Helper installer password is unrelated and must never be reused or written here.
- Install scope proposed per-user (no UAC, no company string). Machine scope needs a company name for the Program Files path: undecided.
- Supported-by / credit text: undecided. Define SUPPORTED_BY in project.nsi to show it on the Welcome and Finish pages.
- WebView2: the template checks the EdgeUpdate registry key; if missing it runs MicrosoftEdgeWebview2Setup.exe /silent /install (internet needed).
  Create that file with `wails3 generate webview2bootstrapper -dir .` (not included in this packet). An offline standalone runtime is the alternative.
- Uninstall (template): removes $INSTDIR, Start Menu and Desktop shortcuts, uninstall registry key and %APPDATA%\\PickCopy.exe (WebView2 data).
  It does NOT remove %APPDATA%\\PickCopy\\settings.json or Documents\\PickCopy\\Logs. Whether to remove those is an open decision; keeping logs is the safer default.
- Needs a real install and uninstall test on Windows before any claim.
