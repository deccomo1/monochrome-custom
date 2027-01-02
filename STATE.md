# State snapshot - 2027-01-02

Run `pwsh -File .\scripts\status.ps1` for live values (this file is static).

- Desktop installed: `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe`, Monochrome Desktop 2.0.88 (custom exe from desktop HEAD `865e88d` + web v2 `8db61ecc`, rebuilt/installed by `update-desktop.ps1`).
- Desktop outer repo: `main` @ `865e88d`, 15 custom commits over upstream base `b06fc1e`; backup `deccomo1/monochrome-desktop-custom` `main`.
- Desktop web v2 repo: `v2` @ `8db61ecc`, 14 custom commits over base `84ba77e1`; fork `deccomo1/monochrome` `v2`.
- Mobile repo: `desktop-local-sync` @ `5f419b0`, 17 custom commits over base `c3142bc`; fork `deccomo1/mobile` `desktop-local-sync`; build mirror `deccomo1/mobile-build` `desktop-local-sync`.
- Playback sources: Source menu lists the four backend sources (`newapi`/Neon, `fallback`, `fallback2`, `index`/Cesium) plus **Spectrima**; Source 1, Source 4 and Spectrima deliver lossless on supported catalog tracks. Automatic checks jukebox sources first, then Spectrima when jukebox play fails (streaming and downloads). Spectrima uses the desktop Rust bridge `spectrima_play` (WebView origin blocked upstream) and jukebox media proxy for playback/downloads. Apple Music full lossless is not available via the jukebox API (preview-only public API, DRM/licensing).
- Bundled CSS theme: `themes\Liquid Glass Apple Music.css` — blurred current-cover background (`--cover-art-url` / `data-cover-backdrop`), cover-palette accents/tints/rims (`--cover-accent-rgb`, `--cover-accent-2-rgb`, `--cover-on-accent`), milky glassmorphic panes with neumorphic raised/inset controls, circular glass orbs, embossed card frames, glossy capsule player bar and exact-size SDF/Snell refraction runtime in `web/src/features/theme/liquidGlass.ts`.
- Latest IPA: `C:\Users\woori\Downloads\Monochrome-DesktopLocalSync-unsigned.ipa` - bundle `st.monochrome.ios`, version `1.0.1`, build `7` (build = CI run number on `deccomo1/mobile-build`; produced by the tested `scripts\build-ios.ps1`).
- Latest mirror build run: `#7` success (run id `52453087177`), https://github.com/deccomo1/mobile-build/actions/runs/52453087177
- Repo folders moved under `C:\Users\woori\OneDrive\Documents\monochrome\` (`monochromeDESKTOP`, `monochromeMOBILE`, `monochromeLOCAL`, `monochrome-custom`); toolkit defaults updated to the new root.
- Offline iOS scrobbling: `core/src/scrobble/mod.rs` keeps a persistent queue with original timestamps and `ScrobbleHook.swift` flushes on launch, foreground and network return; mobile core tests 293 passed.
- iOS dynamic colors: fixed artwork accent extraction (`Design/Accent.swift`), reactive accent updates on toggle/theme changes, and accent tinting in the full player, mini player, seek bar and liked/active controls; IPA build 7 compiled successfully.
- Shared desktop folder: `C:\Users\woori\Music` (last scan seen: 440 tracks / 42 albums); config `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`.
- Upstream tips checked on 2026-12-31: desktop-app `b06fc1e` (v2.0.88), monochrome v2 `ab2f59c5`, mobile main `282ee11`; desktop custom commits are rebased onto the current desktop/web tips (run `update-desktop.cmd` after future desktop updates).
- Desktop note: desktop app was signed out of the Monochrome account at last check; playlists only sync from desktop to phone through the account, so sign in on desktop for playlist sync. LAN Local Files sharing works signed out.
- No iPhone is connected to the PC; install the IPA over the existing app with the same Apple ID (SideStore/Sideloadly/AltStore) to keep app data.
