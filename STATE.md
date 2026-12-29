# State snapshot — 2026-12-29

Run `pwsh -File .\scripts\status.ps1` for live values (this file is static).

- Desktop installed: `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe`, Monochrome Desktop 2.0.87 (custom exe from desktop HEAD `fdbbcf7` + web v2 `ef273f2`, rebuilt/installed after `cargo clean` for the repo move).
- Desktop outer repo: `main` @ `fdbbcf7`, 12 custom commits over upstream base `c54104e`; backup `deccomo1/monochrome-desktop-custom` `main`.
- Desktop web v2 repo: `v2` @ `ef273f2`, 6 custom commits over base `48f4969`; fork `deccomo1/monochrome` `v2`.
- Mobile repo: `desktop-local-sync` @ `5f419b0`, 17 custom commits over base `c3142bc`; fork `deccomo1/mobile` `desktop-local-sync`; build mirror `deccomo1/mobile-build` `desktop-local-sync`.
- Latest IPA: `C:\Users\woori\Downloads\Monochrome-DesktopLocalSync-unsigned.ipa` - bundle `st.monochrome.ios`, version `1.0.1`, build `7` (build = CI run number on `deccomo1/mobile-build`; produced by the tested `scripts\build-ios.ps1`).
- Latest mirror build run: `#7` success (run id `52453087177`), https://github.com/deccomo1/mobile-build/actions/runs/52453087177
- Repo folders moved under `C:\Users\woori\OneDrive\Documents\monochrome\` (`monochromeDESKTOP`, `monochromeMOBILE`, `monochromeLOCAL`, `monochrome-custom`); toolkit defaults updated to the new root.
- Offline iOS scrobbling: `core/src/scrobble/mod.rs` keeps a persistent queue with original timestamps and `ScrobbleHook.swift` flushes on launch, foreground and network return; mobile core tests 293 passed.
- iOS dynamic colors: fixed artwork accent extraction (`Design/Accent.swift`), reactive accent updates on toggle/theme changes, and accent tinting in the full player, mini player, seek bar and liked/active controls; IPA build 7 compiled successfully.
- Shared desktop folder: `C:\Users\woori\Music` (last scan seen: 440 tracks / 42 albums); config `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`.
- Upstream tips checked on 2026-12-29: desktop-app `c54104e` (2026-12-27), monochrome v2 `2177bd9` (2026-12-28), mobile main `431c172` (2026-12-28). Newer upstream commits exist for web/mobile than the local bases — rebase when adopting them.
- Desktop note: desktop app was signed out of the Monochrome account at last check; playlists only sync from desktop to phone through the account, so sign in on desktop for playlist sync. LAN Local Files sharing works signed out.
- No iPhone is connected to the PC; install the IPA over the existing app with the same Apple ID (SideStore/Sideloadly/AltStore) to keep app data.
