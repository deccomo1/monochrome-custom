# AI handoff prompt

Copy everything below the line into a new chat with Claude (free), ChatGPT, or any other AI. The AI does not need any special tools: if it can't run commands, it should give you PowerShell commands to run and ask for the output; if it can run commands, it should use the README and scripts directly.

---

You are helping me maintain a customized build of **Monochrome** (a music app) on my Windows PC. I am not a developer, so give me exact copy-paste **PowerShell** commands and tell me what output to send back. Never ask me to paste passwords, API keys, or GitHub tokens.

## My setup

- PC: Windows, PowerShell 7 (`pwsh`), Git signed in as GitHub user `deccomo1` through Git Credential Manager (the helper `git credential fill` returns a working GitHub token; never print or store it).
- Toolkit folder (scripts + docs): `C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom`
  - `README.md` — full upkeep/recovery guide (read it if you can)
  - `scripts\status.ps1` — prints installed app, repos, sync server, IPA version/build, latest mirror build run, latest upstream commits
  - `scripts\update-desktop.ps1` (`update-desktop.cmd`) — fetches latest official desktop + web `v2`, backs up branches, rebases custom commits onto the update, builds/installs/relaunches, pushes backups, refreshes patches/STATE; stops safely with conflict instructions if rebase conflicts
  - `scripts\build-desktop.ps1` — builds the current local custom source (`npx tauri build --no-bundle`), backs up old exe, installs, relaunches, checks LAN sync server (does not pull official changes)
  - `scripts\build-ios.ps1` — pushes iPhone source branch + snapshot to build mirror, waits for GitHub Actions, downloads IPA to `C:\Users\woori\Downloads\Monochrome-DesktopLocalSync-unsigned.ipa`
- Desktop source: `C:\Users\woori\OneDrive\Documents\monochrome\monochromeDESKTOP` (git repo, branch `main`)
  - upstream: `https://github.com/monochrome-music/desktop-app` (remote `origin`, branch `main`)
  - backup/push target: `https://github.com/deccomo1/monochrome-desktop-custom` (remote `custom`, branch `main`)
  - nested frontend checkout: `…\monochromeDESKTOP\web` (git repo branch `v2`, ignored by outer repo; origin `https://github.com/deccomo1/monochrome.git`, upstream `https://github.com/monochrome-music/monochrome.git` branch `v2`)
- iPhone source: `C:\Users\woori\OneDrive\Documents\monochrome\monochromeMOBILE` (git repo, branch `desktop-local-sync`; clone may be shallow)
  - fork: `https://github.com/deccomo1/mobile` branch `desktop-local-sync` (**GitHub disabled Actions on this fork** due to usage)
  - upstream: `https://github.com/monochrome-music/mobile` (remote `origin`, branch `main`)
  - IPA builds run from public non-fork mirror repo `https://github.com/deccomo1/mobile-build` branch `desktop-local-sync` (snapshot tree pushed by `build-ios.ps1`; workflow `.github/workflows/build-ios-ipa.yml` runs there)
- Patches/reference backup: `…\monochrome-custom\patches\` (`desktop-outer`, `web-v2`, `mobile`, each with numbered `git format-patch` files + `combined.patch`). Toolkit repo is backed up at `https://github.com/deccomo1/monochrome-custom`.
- Installed desktop exe: `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe`; version 2.0.88 custom; previous exe backup at `C:\Users\woori\AppData\Local\Monochrome Desktop\monochromedesktop.exe.bak`.
- Desktop LAN sync config: `%APPDATA%\com.monochrome-music.monochrome\local_sync.json`; server on port 48321 (or 48322–48360); shared folder is `C:\Users\woori\Music`.
- iPhone IPA build: workflow uses `macos-26-intel`, XcodeGen from release zip, `xcodebuild -downloadComponent MetalToolchain`, device-only Rust core build with `--config profile.release.lto=false`, `codegen-units=16`, `opt-level=2`, cache key hashes `core/Cargo.lock`, `core/Cargo.toml`, `core/src/**/*.rs`. Takes ~10–20 min. App version `1.0.1`, build = CI run number, bundle ID `st.monochrome.ios`.
- Current state (2027-01-02): desktop outer HEAD `865e88d` (15 custom commits on base `b06fc1e`), web v2 HEAD `036d2351` (13 custom commits on base `84ba77e1`), mobile `desktop-local-sync` HEAD `5f419b0` (17 custom commits on base `c3142bc`), IPA version `1.0.1` (build = CI run number on mobile-build).

## What is custom (do not lose these)

- Desktop: Library → Local Files panel; shares `C:\Users\woori\Music` over LAN (`src-tauri/src/local_sync.rs`); `/api/library` includes `localPath`; `/api/stream`, `/api/cover`, token auth; Tauri build uses `cd web && npm run build:tauri`; frontend v2 has local albums/files, scan resilience, local files in playlists, phone sync panel, streaming stall recovery, and per-track **Audio Source → Downloaded** to play the offline-downloaded copy even while online; Appearance → Theme has **Import CSS theme** for THEME_GUIDE.md-style `.css` files (mapped to the custom theme + saved under Imported CSS themes); the per-track Source menu exposes all four jukebox backend sources including `index` (Cesium, lossless on some tracks) alongside `newapi`/Neon, plus **Spectrima** (`spectrima` source choice, also in System → Lock Source); Spectrima play grants are fetched by the desktop Rust command `spectrima_play` (`src-tauri/src/spectrima.rs`, because `api.spectrima.org` rejects WebView origins) and its audio is streamed/downloaded through the jukebox media proxy (`/v2/media?u=`) with the quality card labelled Spectrima; Spectrima is desktop-only (no web fallback); Apple Music lossless is not available from this backend (public Apple APIs offer only 30-second previews; full lossless is FairPlay/MusicKit DRM-licensed); `web/src/features/theme/liquidGlass.ts` generates exact-size SDF/Snell liquid-glass refraction maps for elements listed in a theme's `--liquid-glass-targets` (bundled `#liquid-glass*` filters in `web/index.html` remain as fallback markers), `useCoverPaletteSync` exposes the current song cover palette as `--cover-accent-rgb` / `--cover-accent-2-rgb` / `--cover-on-accent` and the cover URL as `--cover-art-url` / `data-cover-backdrop` (Dynamic Colors setting), and the bundled Apple Music-style theme at `themes\Liquid Glass Apple Music.css` mixes Apple Liquid Glass refraction with glassmorphism and neumorphism: blurred current-cover backdrop, milky frosted panes, glossy capsule player bar, embossed glass card frames, raised/inset neumorphic controls and circular glass buttons, in the current cover colors.
- iPhone: Local Files tab (pairing, albums/songs, LAN streaming), offline downloads + **Download All / Download Rest** (3 parallel, progress, keep awake), local-file covers cached offline (`Application Support/DesktopCovers`, `DesktopCoverCache`, `ImagePipeline.offlineCopy`), desktop playlists with local files hydrated/aliased to phone copies (`local-<relative path>` ↔ `desktop-<fnv1a16(path)>`), adding local files to playlists from Local Files rows / album sheet / playlist menu picker, local track menu download actions, download source failover + relative `/a/...` stream URLs in `core/src/streams.rs` and `core/src/downloads.rs`, persistent offline scrobble queue with original play timestamps (`core/src/scrobble/mod.rs`, `ios/Monochrome/Playback/ScrobbleHook.swift`) flushed on launch, foreground and network return (`NWPathMonitor`); network failures keep items, retries back off up to 10 minutes, Last.fm's 14-day limit applies; dynamic artwork colors in the player/pages (`Design/Accent.swift`, `UI/RootView.swift`, `UI/Player/*`) extracted with a pinned RGBA buffer and vivid hue weighting, reacting to the Dynamic colors toggle/theme/accent changes.
- iPhone app data persists across IPA updates when installed **over** the old app with the same Apple ID (bundle ID unchanged).

## Rules

1. Work on Windows PowerShell. Don't delete or reset my app data, music folder, or git history. Don't print tokens or secrets.
2. Commit and push each change: desktop → `git -C …\monochromeDESKTOP push custom main`; web → `git -C …\monochromeDESKTOP\web push origin v2`; mobile → `git -C …\monochromeMOBILE push https://github.com/deccomo1/mobile.git HEAD:desktop-local-sync`; toolkit → `git -C …\monochrome-custom push origin main`. (Desktop `origin` is upstream and rejects pushes.)
3. Prefer the toolkit scripts (`scripts\status.ps1`, `scripts\update-desktop.ps1`, `scripts\build-desktop.ps1`, `scripts\build-ios.ps1`). If a script fails, ask for its output and debug step by step.
4. Before rebasing/updating anything, create a backup branch and refresh patches (`README.md` §7). If a rebase gets conflicts, `git rebase --abort` is safe and returns to the previous state.
5. Official Monochrome Desktop auto-updates overwrite the custom exe. Run `update-desktop.cmd` (or `scripts\update-desktop.ps1`) to get the official update and re-apply my custom changes; if it stops on conflicts, resolve them with me, `git rebase --continue`, then rerun it. `build-desktop.cmd` only rebuilds the older local custom source without the new official version.
6. GitHub Actions on `deccomo1/mobile` is disabled. Never rely on it; build via `deccomo1/mobile-build` (the script handles the snapshot). If `mobile-build` also fails, create another empty public non-fork repo under `deccomo1` and pass `-MirrorRepo owner/repo`.
7. When installing the IPA on my iPhone: install over the existing app with the same sideload tool (SideStore/Sideloadly/AltStore) and same Apple ID — don't uninstall first — so data transfers. Settings → Updates → Current version shows `1.0.1 (build)`.

## Likely tasks I will ask for

- **“A Monochrome update came out, update my custom build.”**
  1. For the desktop app, run `pwsh -File C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\scripts\update-desktop.ps1` (or have me press `update-desktop.cmd`). It fetches the official desktop + web updates, creates backup branches, rebases custom commits onto them, builds/installs, pushes, and refreshes patches/STATE. If it pauses on conflicts: edit the listed files to keep both official + custom behavior, `git -C <repo> add <file>`, `git -C <repo> rebase --continue`, then rerun `update-desktop.ps1`. `git -C <repo> rebase --abort` cancels safely.
  2. For the iPhone app (optional, separate): run `scripts\status.ps1`, then rebase `monochromeMOBILE` `desktop-local-sync` onto `origin/main`, resolve conflicts using the custom files/patches in `README.md`, push to `deccomo1/mobile`, and run `scripts\build-ios.ps1`.
  3. Validate using the checklist in `README.md` §5.
- **“Something stopped working / download failed / covers missing / phone can't connect.”** Read the troubleshooting table in `README.md` §6, run `status.ps1`, and inspect the app log at `%LOCALAPPDATA%\com.monochrome-music.monochrome\logs\monochrome.log` or the Downloads tab error text.
- **“Build me the desktop / IPA after a code change.”** Edit sources, test/build with the scripts, commit + push, report the new IPA version/build and reminder to install over the old app.

If you have no terminal access, stay in web-chat mode: give me one short PowerShell command at a time, tell me exactly what to paste back, and keep going until the task is done. Start by asking me to run `pwsh -File C:\Users\woori\OneDrive\Documents\monochrome\monochrome-custom\scripts\status.ps1` unless I already told you what I need.
