# Monochrome custom build — upkeep & recovery guide

This folder is the standalone toolkit for the customized **Monochrome Desktop** (Windows) and **Monochrome iOS IPA**. It documents every custom change, how to rebuild both apps, how to re-apply the changes after an official Monochrome update, and how to keep going without an OpenCode Go subscription.

Everything here is plain **PowerShell + Git + GitHub**. No OpenCode-specific tooling or paid AI is needed to rebuild or recover the build. If you want an AI to walk you through a repair or update, paste the contents of [`AI-HANDOFF.md`](AI-HANDOFF.md) into Claude (free tier works), ChatGPT, or any other chat AI.

---

## 1. What is custom

### Desktop app (`monochromeDESKTOP`)
- **Share local music folder over LAN** (`src-tauri/src/local_sync.rs` + `src-tauri/src/lib.rs`):
  - “Choose music folder” native picker (`rfd`), scans supported audio with `lofty` (tags, durations, embedded covers), groups files into albums.
  - HTTP server on `0.0.0.0:48321` (falls back up to `48360`), token-protected via `?token=` or `X-Monochrome-Token`.
  - Endpoints: `/api/library` (tracks include `localPath` = folder-relative path), `/api/stream/<id>` (Range-capable), `/api/cover/<id>`, `/api/ping`.
  - Config saved to `%APPDATA%\com.monochrome-music.monochrome\local_sync.json` (`folder`, `token`). Server auto-starts on launch while the desktop app is open (tray counts).
- **Local Files panel** in the v2 frontend (`web/`): Library → Local Files → “Sync with Monochrome for iPhone”, shows address + pairing code, Rescan/Stop.
- **v2 frontend customizations**:
  - Local files grouped into albums, resilient folder scan (skip unreadable entries).
  - Local files in desktop playlists + CSV import search over local files.
  - Phone sync panel (`DesktopSyncPanel.tsx`, engine `desktop/localSync.ts`).
  - Streaming stall recovery (faster mid-play retry).
  - Per-song **Audio Source → Downloaded** option plays the offline-downloaded copy even when online (stored as `offline` in per-track source choices; Automatic also uses the saved copy when available).
  - **All four backend playback sources + Spectrima exposed**: the per-track **Source** submenu lists Source 1 (`newapi` / Neon), Source 2, Source 3, Source 4 (`index` / Cesium), and **Spectrima**, matching System → Lock Source. The jukebox backend returns lossless FLAC from Source 1 for most tracks and Source 4 for some catalog tracks. **Spectrima** is requested through the desktop Rust bridge (`spectrima_play` in `src-tauri/src/spectrima.rs`) because `api.spectrima.org` rejects browser/WebView origins; its audio is played and downloaded through the jukebox media proxy (`/v2/media?u=`) and the quality card credits Spectrima. It returns FLAC lossless for the tested catalog track; selected-source failure falls back to Automatic like the other sources. **Automatic now checks Spectrima too**: it tries the jukebox sources first, then falls back to Spectrima for both streaming and downloads when the jukebox reports no source (or its play request fails), keeping the Automatic selection and crediting Spectrima when it supplies the stream. This bridge requires the desktop build (plain web has no Spectrima access). Apple Music full-track lossless cannot be added through this API: public Apple APIs only expose 30-second previews, full lossless playback requires FairPlay/MusicKit DRM and licensing, and unknown `only=` source keys are rejected by the backend.
  - **Import CSS theme** button in Appearance → Theme loads a `.css` file (THEME_GUIDE.md variables like `--background`, `--card`, `--primary`, `--radius`, `--font-family`, plus desktop `--color-*` names), maps it into the custom theme, injects the raw CSS overrides, saves it under **Imported CSS themes** for reuse/deletion, and persists across restarts.
  - **Size-aware liquid glass runtime + cover-coloured theme**: `web/src/features/theme/liquidGlass.ts` opts elements in through a CSS theme's `--liquid-glass-targets`, then builds a rounded-rect SDF + Snell-refracted convex-squircle displacement map at each element's exact size (optional `--liquid-glass-bezel`, `--liquid-glass-thickness`, `--liquid-glass-strength`); `web/index.html` keeps the inline `#liquid-glass*` filters as fallback markers. `useCoverPaletteSync` samples the current song cover and exposes `--cover-accent-rgb`, `--cover-accent-2-rgb`, `--cover-on-accent`, plus `--cover-art-url` / `data-cover-backdrop` for the theme's blurred cover backdrop (follows Settings → Appearance → Dynamic Colors). The ready-to-import **Liquid Glass Apple Music** theme at `themes\Liquid Glass Apple Music.css` blends Apple Liquid Glass refraction with glassmorphism and neumorphic depth: a heavily blurred, darkened copy of the current song cover as the background, milky frosted panes, a glossy capsule player bar, embossed glass card/artwork frames, raised/inset controls, circular glass utility buttons and brighter specular rims; accents, glass tints and rims follow the current cover.
- **Build tweak**: `src-tauri/tauri.conf.json` runs `cd web && npm run build:tauri` instead of `bun` (bun isn't available here).

### iPhone app (`monochromeMOBILE`, branch `desktop-local-sync`)
- **Library → Local Files tab** (`DesktopLibraryScreen.swift`, `DesktopLibraryStore.swift`):
  - Connect with desktop address + pairing code; caches `/api/library` to `Application Support/desktop-library.json`; albums grid, album sheet, songs list, Play/Shuffle.
  - Streams through `DesktopStreams` → `CoreData.resolveStream` / `PlayerEngine.resolve`; works even if Offline Mode is toggled on.
  - **Offline downloads**: per-track and per-album download; **Download All / Download Rest** for the whole shared library with progress (`Downloading X of Y`), three parallel transfers, screen kept awake. Files stored in `Application Support/DesktopDownloads/<desktopTrackId>.<format>`; playback prefers the phone copy over LAN.
  - **Offline artwork**: every successful refresh prefetches all album/track covers into `Application Support/DesktopCovers/` and registers URL→file mappings in `DesktopCoverCache`; `ImagePipeline.offlineCopy` falls back to them so Local Files, playlist local-file art and Now Playing art keep rendering offline. One refresh with the desktop reachable is needed after installing/updating to cache covers.
- **Desktop playlists on iPhone**:
  - Desktop playlists sync through the Monochrome account (cloud `/api/sync`, shared `/api/shared`), not the LAN server. Desktop local entries use IDs `local-<folder-relative path>`.
  - iOS maps `local-<path>` → phone's `desktop-<fnv1a16(path)>` track via the `localPath` field (or FNV-1a hash fallback), hydrates rows/covers from the phone's shared library, and aliases `DesktopStreams` so playback/downloads use the phone's downloaded copy or LAN stream.
  - **Add local files to playlists on iPhone**: add-to-playlist button on Local Files rows, **Add album to playlist** in album sheet, and playlist `…` → **Add local files…** searchable multi-select picker. Stored in portable `local-<path>` form and synced back to desktop.
  - Local-file track menu offers Download to iPhone / Remove download instead of cloud actions.
- **Download reliability** (`core/src/streams.rs`, `core/src/downloads.rs`):
  - Resolves relative `/a/...` stream URLs (Cesium source) against the API root.
  - Automatic download failures exclude the failed source via `failed=<grant rid>` and retry another source (up to 5 attempts, partial file discarded); if no alternative exists it retries the original source with a fresh grant.
  - Downloads tab lists failed tracks with their error message (`No stream available (404)`, etc. — tracks the streaming API reports as `NOT_AVAILABLE` have no source and can't be downloaded until the service adds them).
- **Dynamic artwork colors** (`Design/Accent.swift`, `UI/RootView.swift`, `UI/Player/*`, `UI/Screens/AppearanceScreen.swift`):
  - The artwork accent extractor now reads pixels through a safely pinned RGBA buffer and selects the most vibrant mid-tone hue (with a neutral fallback), instead of averaging toward gray.
  - The Dynamic colors toggle updates the global player accent and detail page accents immediately (task keys include the toggle/theme/accent state), including when casting remotely or changing themes.
  - The full player, mini player, seek bar, like button and active toggles now tint with the artwork accent; turning Dynamic colors off swaps back to the theme/picked accent.
- **Offline scrobbling** (`core/src/scrobble/mod.rs`, `ios/Monochrome/Playback/ScrobbleHook.swift`):
  - Plays that cross the scrobble threshold while offline are written to `Application Support/core/scrobble-queue.json` with the original play timestamp.
  - The queue retries in the background and flushes immediately when the app launches, returns to the foreground, or comes back online (`NWPathMonitor` in `ScrobbleHook`); `ScrobblingScreen` shows **Waiting to send** with a Retry button while items are pending.
  - Network failures keep queued items and do not consume retry attempts; retry backoff caps at 10 minutes and is reset when a flush is requested. Disabling a service keeps its queue; disconnecting discards it. Last.fm's 14-day timestamp limit applies.
- **App updates**: version `1.0.1`, build number = CI run number; bundle ID stays `st.monochrome.ios`. Settings → Updates shows `short-version (build)`. Installing a new IPA **over** the old app with the same Apple ID keeps all app data (pairing, downloads, covers, playlists, settings).

---

## 2. Repository / folder map

| Layer | Local path | Backup / push target | Upstream to rebase on |
|---|---|---|---|
| Desktop outer repo | `C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP` | `https://github.com/deccomo1/monochrome-desktop-custom` branch `main` (local remote `custom`) | `https://github.com/monochrome-music/desktop-app` branch `main` (local remote `origin`) |
| Desktop v2 frontend | `…\monochromeDESKTOP\web` (nested git checkout, ignored by outer repo) | `https://github.com/deccomo1/monochrome` branch `v2` (local remote `origin`) | `https://github.com/monochrome-music/monochrome` branch `v2` |
| iPhone source | `C:\Users\woori\OneDrive\Documents\monochrome\monochromeMOBILE` | `https://github.com/deccomo1/mobile` branch `desktop-local-sync` (fork; **Actions disabled by GitHub**) | `https://github.com/monochrome-music/mobile` branch `main` (local remote `origin`) |
| iPhone build mirror | — | `https://github.com/deccomo1/mobile-build` branch `desktop-local-sync` (**public non-fork; Actions run here**) | — |
| This toolkit | `C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom` | `https://github.com/deccomo1/monochrome-custom` | — |
| Patches | `…\monochrome-custom\patches` | included in this repo | base commits listed in `patches\README.md` |

Installed paths:
- Desktop exe: `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe`
- Desktop official backup exe: `…\monochromeDESKTOP\src-tauri\target\monochromedesktop-2.0.87-official-backup.exe`
- Desktop config/logs: `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`, `%LOCALAPPDATA%\com.monochrome-music.monochrome\logs\monochrome.log`
- iPhone IPA: `C:\Users\woori\Downloads\Monochrome-DesktopLocalSync-unsigned.ipa`
- Desktop music folder currently shared: `C:\Users\woori\Music`

> GitHub disabled Actions on the `deccomo1/mobile` fork (“Workflows are not currently being run on this fork due to the scale of GitHub Actions usage”). The IPA is therefore built from a snapshot pushed to the non-fork **`deccomo1/mobile-build`** repo. `build-ios.ps1` handles the snapshot push and artifact download. If that repo ever gets disabled too, create another empty public non-fork repo and pass `-MirrorRepo <owner>/<repo>`.

---

## 3. Prerequisites on this PC (already installed, listed for recovery)

- **PowerShell 7** (`pwsh`) or Windows PowerShell; run scripts from the toolkit folder.
- **Git** with GitHub credential helper signed in as `deccomo1` (the scripts get a GitHub API token via `git credential fill`; no token is stored in files or printed).
- **Node.js/npm/npx** (for Tauri CLI + frontend build). Desktop `node_modules` and `web\node_modules` contain the installed dependencies; if missing run `npm install` in `monochromeDESKTOP` and in `monochromeDESKTOP\web`.
- **Rust toolchain (rustup)** with MSVC target and **Visual Studio C++ Build Tools** + WebView2 (standard Tauri Windows prerequisites). The current desktop build works with `LIBCLANG_PATH` set by the script to `%APPDATA%\Python\Python310\site-packages\clang\native`.
- **Python 3** (used only to read IPA version/build info; optional).
- GitHub repos above must exist under `deccomo1` (restore from patches/backups if lost).

---

## 4. Everyday commands (no AI needed)

From `C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom` (or double-click `update-desktop.cmd`, `status.cmd`, `build-desktop.cmd`, `build-ios.cmd` in that folder if you prefer not to type commands):

```powershell
# 1. Official Monochrome Desktop update? Fetch it, re-apply your custom changes on top, build + install
pwsh -File .\scripts\update-desktop.ps1

# 2. Check installed exe, repos, sync server, latest IPA and upstream commits
pwsh -File .\scripts\status.ps1

# 3. Rebuild + install + relaunch your CURRENT local custom source (does not pull official changes)
pwsh -File .\scripts\build-desktop.ps1

# 4. Build a fresh iPhone IPA via GitHub Actions (pushes fork + mobile-build snapshot, downloads IPA)
pwsh -File .\scripts\build-ios.ps1
```

`update-desktop.ps1` is the "get the new official update + keep my custom changes" command. It fetches the latest `desktop-app` `main` and `monochrome` `v2`, saves `backup/pre-update-<timestamp>` branches, rebases your custom commits onto them, runs `npm install` if web dependencies changed, builds/installs/relaunches the desktop app, pushes the updated branches to the backup/fork remotes, and refreshes patches + `STATE.md`. If official edits conflict with custom edits it stops before building, leaves the installed app untouched, and prints the conflicting files + continue/abort commands. Options: `-NoBuild`, `-NoPush`, `-SkipPatches`, `-InstallWebDeps`, `-DesktopDir`, `-InstalledExe`.
`build-desktop.ps1` options: `-NoInstall`, `-NoRelaunch`, `-InstallWebDeps` (run `npm install` in `web`), `-DesktopDir`, `-InstalledExe`.
`build-ios.ps1` options: `-SkipForkPush`, `-MirrorRepo`, `-Branch`, `-OutIpa`, `-TimeoutMinutes` (default 90).

Manual equivalents if a script ever needs debugging:

```powershell
# Desktop
cd C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP
$env:LIBCLANG_PATH = "$env:APPDATA\Python\Python310\site-packages\clang\native"
npx tauri build --no-bundle
# stop monochromedesktop, copy src-tauri\target\release\monochromedesktop.exe over the installed exe, relaunch

# iPhone IPA (run from monochromeMOBILE; requires clean working tree)
# build-ios.ps1 does this for you:
#  1) git push https://github.com/deccomo1/mobile.git HEAD:desktop-local-sync
#  2) snapshot HEAD tree: git commit-tree HEAD^{tree} -m "snapshot"
#  3) git push --force https://github.com/deccomo1/mobile-build.git <snapshot>:refs/heads/desktop-local-sync
#  4) wait for "Build unsigned iOS IPA" run, download ios-ipa artifact, copy .ipa to Downloads
```

### Installing the IPA without losing data
- Sideload the new IPA **over the existing Monochrome app** with the **same tool and same Apple ID**; do **not** delete the app first. iOS then treats it as an update and preserves the app container (pairing, local-file downloads, covers, playlists, account session, settings).
- The bundle ID is `st.monochrome.ios`; version is `1.0.1`, build = CI run number. Verify in **Settings → Updates → Current version** (`1.0.1 (build)`).
- If you uninstall or change signing identity/bundle ID, iOS deletes the old container. Then recover cloud data by signing in, restore **Settings → Data → Library Backup / Settings Backup** if you exported them, and re-enter the desktop pairing code in Local Files (desktop files can be re-downloaded).

---

## 5. When an official Monochrome update comes out

First run `pwsh -File .\scripts\status.ps1` — it prints the latest upstream commits for desktop (`desktop-app main`), frontend (`monochrome v2`), and mobile (`mobile main`). Also regenerate patch backups before changing history (see §7).

### A. Desktop app was overwritten by its auto-updater (or a new official version came out)
The official desktop app checks `https://github.com/monochrome-music/desktop-app/releases/latest/download/latest.json` and can replace the custom exe. You have two choices:
1. **Get the official update + keep your custom changes (recommended)**: double-click **`update-desktop.cmd`** (or run `pwsh -File .\scripts\update-desktop.ps1`). It:
   - fetches latest official `desktop-app` `main` and `monochrome` `v2`;
   - creates local `backup/pre-update-<timestamp>` branches;
   - rebases your custom commits onto the new official commits (outer repo + nested `web` repo);
   - runs `npm install` automatically if upstream changed web package files;
   - builds, backs up the installed exe, installs, and relaunches the combined build;
   - force-with-lease pushes the updated branches to `deccomo1/monochrome-desktop-custom` and `deccomo1/monochrome` `v2`;
   - refreshes `patches\desktop-outer`, `patches\web-v2`, `patches\README.md`, `STATE.md` and the current-state line in `AI-HANDOFF.md`.
   If an official change conflicts with a custom change, the script stops **before** building/installing, leaves the installed app untouched, prints the conflicting files, and tells you the abort/continue commands. Resolve the conflict markers, run `git -C <repo> add <file>` + `git -C <repo> rebase --continue` (or send the output + `AI-HANDOFF.md` to an AI), then run `update-desktop.cmd` again to build/install and finish.
2. **Just restore the previous custom build without the official update**: run `scripts\build-desktop.ps1`; it rebuilds from current local source and overwrites the new official exe with your older custom version.

Manual fallback if a script fails or a conflict needs resolving:
```powershell
# Desktop outer
cd C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP
git status                      # commit any local work first
git fetch origin
git rebase origin/main          # replays custom commits onto new upstream
# resolve conflicts (key custom files listed below), then:
pwsh -File C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\scripts\build-desktop.ps1
git push --force-with-lease custom main
```
```powershell
# Frontend v2 (nested repo)
cd C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP\web
git status
git fetch upstream v2           # remote upstream = https://github.com/monochrome-music/monochrome.git
git rebase upstream/v2
npm install --no-audit --no-fund  # only if package.json/package-lock changed
git push --force-with-lease origin v2
# then rebuild desktop with build-desktop.ps1 (or rerun update-desktop.ps1)
```
If a rebase goes wrong: `git rebase --abort` returns to the pre-rebase state; the patches in `patches\` are a fallback (`git am --3way patches\web-v2\*.patch` on a fresh upstream branch, or `git apply --3way patches\web-v2\combined.patch`).
Desktop conflicts are most likely in `src-tauri/src/local_sync.rs`, `src-tauri/src/lib.rs`, `src-tauri/tauri.conf.json` (`beforeBuildCommand`), `src-tauri/Cargo.toml`, and `src-tauri/Cargo.lock`. Frontend conflicts are most likely around `src/features/library/LocalFilesTab.tsx`, `DesktopSyncPanel.tsx`, `engine/local/*`, `engine/import/*`, playlist/storage modules.

### B. Re-applying cleanly from patches (if history is messy)
```powershell
# Example: fresh upstream desktop checkout on top of latest origin/main
git fetch origin
git checkout -b custom-reapply origin/main
git am --3way C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\patches\desktop-outer\*.patch
# (or: git apply --3way ...\combined.patch; then commit manually)
```
Patches are informational; they carry pre-image context from the base commit, so conflicts after upstream changes are expected — resolve them using the patch + custom source in `deccomo1/monochrome-desktop-custom` / `deccomo1/monochrome` as reference. An AI can help here (see `AI-HANDOFF.md`).

### C. Official iPhone app update came out (new upstream mobile main)
```powershell
cd C:\Users\woori\OneDrive\Documents\monochrome\monochromeMOBILE
git status
git checkout desktop-local-sync
git fetch origin                # origin = monochrome-music/mobile (may need: git fetch --unshallow origin)
git rebase origin/main          # replays custom commits c3142bc..5f419b0 onto new upstream main
# resolve conflicts (see key files below)
git push https://github.com/deccomo1/mobile.git HEAD:desktop-local-sync
pwsh -File C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\scripts\build-ios.ps1
```
Key mobile custom files: `core/src/streams.rs` (relative URLs, `mark_download_failed`, `has_failed_source`, `reset_failed_source`), `core/src/downloads.rs` (download failover/retry logic), `core/src/scrobble/mod.rs` (persistent offline scrobble queue/retry), `ios/Monochrome/Playback/ScrobbleHook.swift` (network/foreground flush), `Screens/ScrobblingScreen.swift`, `Design/Accent.swift` (artwork color extraction), `UI/RootView.swift` + `UI/Player/*` + `UI/Screens/DetailScreens.swift` (dynamic accent updates/tinting), `Screens/AppearanceScreen.swift`, `ios/Monochrome/Data/DesktopLibraryStore.swift`, `DesktopLibraryScreen.swift`, `CoreData.swift` (offline copy wiring / desktop stream guards), `Data/DownloadStore.swift`, `UI/Components/Downloads.swift`, `Sheets.swift`, `TrackMenuExtras.swift`, `TrackSelection.swift`, `Screens/DetailScreens.swift`, `HomeScreen.swift`, `PlaylistTools.swift`, `QueueActions.swift`, `Screens/LibraryScreen.swift`, `ios/project.yml` + `Info.plist` (ATS/local network, version/build), `.github/workflows/build-ios-ipa.yml`.
If you don't want to rebase, an alternative is to build the custom IPA from the last good branch and simply test whether the official update's server/API still works with it; but you'll miss upstream bug fixes/features.
If the local mobile clone is shallow and history is missing: `git fetch --unshallow origin` (or clone `deccomo1/mobile` fresh).

### After any update: validation checklist
1. `scripts\build-desktop.ps1` succeeds; app relaunches; `scripts\status.ps1` shows `Sync server ... tracks / albums`.
2. Desktop → Library → Local Files shows address + pairing code and shared folder; phone can connect/refresh.
3. On iPhone **Local Files**: play, download one album/track, enable airplane mode/offline, confirm local downloads + covers still show.
4. A desktop-synced playlist with local files lists them, plays the downloaded copy offline, and `… → Add local files…` adds a local track.
5. Desktop **Download for offline** a track, then track menu → **Audio Source → Downloaded** plays the local copy while online (switching back to Automatic/Source 1–3 returns to streaming).
6. If downloads fail on some tracks, check Downloads tab error text (`No stream available (404)` means the streaming service has no source, not a build bug).
7. Offline scrobbling: with Last.fm connected and enabled, play a downloaded track in airplane mode past the scrobble threshold, confirm **Settings → Scrobbling** shows **Waiting to send**, then reconnect (or foreground the app) and confirm the queue clears and Last.fm shows the track at the original play time.
8. Dynamic colors: play a colorful cover, open **Settings → Appearance** and toggle **Dynamic colors** off/on; the full player backdrop wash, play button, seek bar, liked heart/active toggles, mini player, track rows and album page tint should switch between the artwork color and the theme/picked accent.
9. CSS theme import + cover colors + liquid glass: **Settings → Appearance → Theme → Import CSS theme**, choose `themes\Liquid Glass Apple Music.css`; the background becomes a blurred, darkened copy of the current song cover, the accent/buttons/active row/sidebar/player tints follow that cover's palette (with Dynamic Colors on), and the capsule player bar/header/menus/dialogs/queue panel refract content behind them through stronger exact-size SDF/Snell maps with bright directional rims. Skip tracks with different covers to confirm both the backdrop and palette change; the file appears under **Imported CSS themes** and survives a restart.
10. Install new IPA over old app with same Apple ID; verify data preserved and **Settings → Updates** shows new version/build.
11. Regenerate patches (§7) and update `STATE.md`.

---

## 6. If something stops working

| Symptom | Check / fix |
|---|---|
| Desktop build: `Unable to find libclang` / bindgen error | Confirm `C:\Users\woori\AppData\Roaming\Python\Python310\site-packages\clang\native\libclang.dll` exists; otherwise install LLVM/clang and set `LIBCLANG_PATH` to its `bin` folder. |
| Desktop build fails reading Tauri permissions from an old folder path (after moving the repo) | Stale `src-tauri\target` build output references the old absolute path. Run `cargo clean` in `monochromeDESKTOP\src-tauri`, then run `scripts\build-desktop.ps1` again. |
| `npx tauri` not found / frontend build fails | Run `npm install` in `monochromeDESKTOP`; run `npm install` in `monochromeDESKTOP\web`. The Tauri config runs `cd web && npm run build:tauri`. |
| Sync server not reachable on 48321 (phone can't connect) | Desktop app must be running (tray ok). Check firewall rule allowing `monochromedesktop.exe` on Private network; check `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`; try Rescan in Library → Local Files; port may fall back to 48322–48360 if 48321 is busy (panel shows actual address). |
| Phone says cannot reach desktop / pairing code incorrect | Same Wi-Fi/LAN, address `http://<LAN-IP>:48321`, pairing code from desktop panel (case-insensitive; script/panel shows it). Keep desktop awake/connected; corporate/guest Wi-Fi may block LAN. |
| Playlists from desktop missing on phone, or local tracks not updating | Playlists sync via the Monochrome account (cloud `/api/sync`, shared via `/api/shared`), **not** the LAN server. Sign in on both desktop and phone with the same account, and make sure desktop has a saved login (it was signed out at one point). |
| Local-file covers blank offline | Open Local Files once with desktop reachable and press Refresh/foreground the app; check `Application Support/DesktopCovers` gets populated. Covers are prefetched on successful refresh and cleared on Disconnect. |
| Some songs won't download | Downloads tab shows the reason. `No stream available (404)` = the streaming API has no source for that track (`NOT_AVAILABLE`), cannot be fixed in the app; wait/retry later or add a local file copy to the shared folder and add it to the playlist. Slow/dead upstream sources (e.g. Bromine) are handled by retrying another source; core failover lives in `core/src/streams.rs`/`downloads.rs`. |
| Offline plays not showing on Last.fm | **Settings → Scrobbling** should show Last.fm as Connected with **Enable scrobbling** on. After offline plays that pass the threshold it lists **Waiting to send**; the queue flushes on reconnect, app foreground or launch (or tap Retry). Disconnecting Last.fm discards unsent scrobbles, and Last.fm ignores scrobbles older than 14 days. |
| IPA workflow fails with Metal toolchain error | Workflow installs it (`xcodebuild -downloadComponent MetalToolchain`); keep that step. Archive errors are in logs downloaded by `build-ios.ps1` (or the run URL). |
| IPA build never starts / “Workflows are not currently running on this fork” | GitHub disabled Actions on `deccomo1/mobile` (fork usage). Build from `deccomo1/mobile-build` (script does this). Re-enable fork workflows from the fork's Actions page if you prefer; or create another public non-fork repo and pass `-MirrorRepo`. |
| IPA build takes >45 min / runner cancelled during core build | The workflow builds the device core with `--config profile.release.lto=false`, `codegen-units=16`, `opt-level=2`; keep those flags and the source-hash cache key. Full LTO was too slow on the Intel runner. |
| SideStore/Sideloadly build fails or doesn't update | Make sure `ios/Monochrome/Info.plist` still has `CFBundleIdentifier=$(PRODUCT_BUNDLE_IDENTIFIER)` → `st.monochrome.ios`; new build version must be higher (project.yml + workflow `CURRENT_PROJECT_VERSION=${{ github.run_number }}`). |
| Data missing after updating IPA | You probably uninstalled the old app or signed with a different Apple ID/team/bundle ID. Install over the existing app with the same Apple ID (see §4). Cloud account sync + Library/Settings backups recover cloud data; local files re-download after re-entering pairing code. |
| Official desktop auto-update overwrote custom app | Run `update-desktop.cmd` to get the official update + re-apply your custom changes (or `scripts\build-desktop.ps1` to just restore the older custom build). See §5A. |
| GitHub credential/API 401/403 | Sign in via Git Credential Manager on this PC (`git ls-remote https://github.com/deccomo1/mobile.git`), ensure the account has push access to `deccomo1/*` repos. Scripts never store/print the token. |
| Any script is missing or this PC is lost | Clone `https://github.com/deccomo1/monochrome-custom` (this toolkit), `deccomo1/monochrome-desktop-custom`, `deccomo1/monochrome` (v2), `deccomo1/mobile` (`desktop-local-sync`) and follow this README (`AI-HANDOFF.md` can guide you). |

---

## 7. Keeping patches / state current

After you make and verify new custom commits, refresh the reference patches (from the toolkit root):

```powershell
$p = 'C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\patches'
# Desktop outer: base is the upstream commit you last rebased onto (here c54104e); adjust <BASE> if newer
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP format-patch origin/main..HEAD -o "$p\desktop-outer" --zero-commit
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP diff origin/main..HEAD | Set-Content "$p\desktop-outer\combined.patch" -Encoding UTF8
# Web v2: base 48f4969 is the last pre-custom commit; use upstream/<base> after future rebases
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP\web format-patch 48f4969..HEAD -o "$p\web-v2" --zero-commit
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP\web diff 48f4969..HEAD | Set-Content "$p\web-v2\combined.patch" -Encoding UTF8
# Mobile: base is local main (upstream base before custom commits)
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeMOBILE format-patch main..desktop-local-sync -o "$p\mobile" --zero-commit
git -C C:\Users\woori\OneDrive\Documents\monochrome\monochromeMOBILE diff main..desktop-local-sync | Set-Content "$p\mobile\combined.patch" -Encoding UTF8
```
Delete old `.patch` files in each folder before regenerating if commit counts change. Update `STATE.md` with new commit hashes and IPA version/build. Push this toolkit repo (`git push origin main`).

**Push rules for custom repos** (your standing preference is commit + push each change):
- Desktop outer: commit on `main`, push to `custom` (`git push custom main`); `origin` push is upstream and should not be attempted.
- Web nested: commit on `v2`, `git push origin v2` (fork `deccomo1/monochrome`).
- Mobile: commit on `desktop-local-sync`, `git push https://github.com/deccomo1/mobile.git HEAD:desktop-local-sync`; `scripts\build-ios.ps1` also pushes/creates the `mobile-build` snapshot.
- This toolkit + desktop backup: push to `deccomo1/monochrome-custom` / `deccomo1/monochrome-desktop-custom` with the same `deccomo1` GitHub credentials.

---

## 8. Using a free AI (Claude free, etc.) instead of OpenCode

- You do **not** need OpenCode or a subscription to rebuild: use the scripts and this README.
- When you want an AI to help (update conflicts, Swift/Rust errors, a feature tweak), open a free chat (e.g. claude.ai) and paste the prompt in [`AI-HANDOFF.md`](AI-HANDOFF.md). It works in two modes: if the AI can run commands on the PC (agentic tool) tell it to follow the README; if it is web chat only, it will give you PowerShell commands to run and ask you to paste back outputs.
- Paste only terminal output/code/error messages; **never paste GitHub tokens, Apple ID passwords, or account secrets**. The pairing code is local and low-risk but you usually don't need to share it with the AI either.
- If you prefer OpenCode itself with another provider/free models, that also works — nothing here depends on OpenCode-specific commands or the OpenCode Go subscription.
