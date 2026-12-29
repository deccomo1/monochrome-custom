# State snapshot — 2026-12-29

Run `pwsh -File .\scripts\status.ps1` for live values (this file is static).

- Desktop installed: `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe`, Monochrome Desktop 2.0.87 (custom exe from desktop HEAD `40166cf`).
- Desktop outer repo: `main` @ `40166cf`, 11 custom commits over upstream base `c54104e`; backup `deccomo1/monochrome-desktop-custom` `main`.
- Desktop web v2 repo: `v2` @ `57ad15c`, 5 custom commits over base `48f4969`; fork `deccomo1/monochrome` `v2`.
- Mobile repo: `desktop-local-sync` @ `5d2fe80`, 15 custom commits over base `c3142bc`; fork `deccomo1/mobile` `desktop-local-sync`; build mirror `deccomo1/mobile-build` `desktop-local-sync`.
- Latest IPA: `C:\Users\woori\Downloads\Monochrome-DesktopLocalSync-unsigned.ipa` — bundle `st.monochrome.ios`, version `1.0.1`, build `4` (build = CI run number on `deccomo1/mobile-build`).
- Latest mirror build run: `#4` success (run id `52427833265`), https://github.com/deccomo1/mobile-build/actions/runs/52427833265
- Shared desktop folder: `C:\Users\woori\Music` (last scan seen: 440 tracks / 42 albums); config `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`.
- Upstream tips checked on 2026-12-29: desktop-app `c54104e` (2026-12-27), monochrome v2 `2177bd9` (2026-12-28), mobile main `431c172` (2026-12-28). Newer upstream commits exist for web/mobile than the local bases — rebase when adopting them.
- Desktop note: desktop app was signed out of the Monochrome account at last check; playlists only sync from desktop to phone through the account, so sign in on desktop for playlist sync. LAN Local Files sharing works signed out.
- No iPhone is connected to the PC; install the IPA over the existing app with the same Apple ID (SideStore/Sideloadly/AltStore) to keep app data.
