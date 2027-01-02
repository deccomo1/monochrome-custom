# Patch series

Reference patches for re-applying the custom changes on a clean upstream checkout. They are generated with `git format-patch --zero-commit` from the custom commits on top of each base. Apply with `git am --3way` (keeps commit messages) or use `combined.patch` with `git apply --3way` if you prefer a single diff. Conflicts are expected after upstream moves; use the patches plus the source in the backup repos as the reference for resolution.

| Folder | Base commit | Base branch | Custom HEAD at 2027-01-02 | Backup source |
|---|---|---|---|---|
| `desktop-outer/` | `b06fc1e` | `monochrome-music/desktop-app` `main` | `ab7a98f` (13 commits) | `deccomo1/monochrome-desktop-custom` `main` |
| `web-v2/` | `84ba77e1` | `monochrome-music/monochrome` `v2` | `3307f2f3` (11 commits) | `deccomo1/monochrome` `v2` |
| `mobile/` | `c3142bc` | `monochrome-music/mobile` `main` | `5f419b0` (17 commits) | `deccomo1/mobile` `desktop-local-sync` |

- Upstream tips: run `scripts\status.ps1`. Desktop custom bases above were refreshed on 2027-01-02; rebase custom branches onto newer upstream tips before applying these patches blindly.

Regenerate after new custom commits — see `README.md` §7.
