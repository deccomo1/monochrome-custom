# Patch series

Reference patches for re-applying the custom changes on a clean upstream checkout. They are generated with `git format-patch --zero-commit` from the custom commits on top of each base. Apply with `git am --3way` (keeps commit messages) or use `combined.patch` with `git apply --3way` if you prefer a single diff. Conflicts are expected after upstream moves; use the patches plus the source in the backup repos as the reference for resolution.

| Folder | Base commit | Base branch | Custom HEAD at 2026-12-29 | Backup source |
|---|---|---|---|---|
| `desktop-outer/` | `c54104e` | `monochrome-music/desktop-app` `main` | `fdbbcf7` (12 commits) | `deccomo1/monochrome-desktop-custom` `main` |
| `web-v2/` | `48f4969` (last pre-custom commit in fork v2) | `monochrome-music/monochrome` `v2` | `ef273f2` (6 commits) | `deccomo1/monochrome` `v2` |
| `mobile/` | `c3142bc` | `monochrome-music/mobile` `main` | `de8fa36` (16 commits) | `deccomo1/mobile` `desktop-local-sync` |

Upstream tips observed on 2026-12-29: desktop-app `c54104e`, monochrome v2 `2177bd9`, mobile main `431c172` (upstream had newer commits than the bases above; rebase custom branches onto the new upstream tips rather than applying these patches blindly).

Regenerate after new custom commits — see `README.md` §7.
