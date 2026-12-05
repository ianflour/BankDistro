# Releasing on CurseForge

Everything needed to create the CurseForge project and upload a version by hand.
None of this file goes into the addon zip.

## 1. Before every release

1. Bump `## Version` in `BankDistro/BankDistro.toc` and add a matching `## <version>` section at the top of `CHANGELOG.md`.
2. Run the tests: `sh tests/run.sh` (set `LUA=` to your LuaJIT if it isn't on PATH).
3. Play through `TESTING.md` in the game, at least the parts that changed.
4. Build: `python tools/package.py`. It checks the TOC and changelog, then writes:
   - `dist/BankDistro-<version>.zip`, the file you upload;
   - `dist/changelog-<version>.md`, this version's notes for the upload form.

## 2. Create the project (once)

At <https://authors.curseforge.com> → **Create project**:

| Field | Value |
|---|---|
| Game / class | World of Warcraft → Addons |
| Name | BankDistro |
| Summary | Every item on every character in one window: give each bank alt a job and mail items where they belong. |
| Main category | Bags & Inventory |
| More categories | Mail, Professions, Auction & Economy |
| Description | paste `CURSEFORGE.md` (switch the editor to Markdown) |
| Avatar / logo | `assets/logo.png` (400 × 400; drawn by `python tools/make_logo.py`, which needs `pip install pillow numpy`) |
| License | GNU General Public License version 3 (GPLv3) |
| Source | https://github.com/ianflour/BankDistro |
| Issues | https://github.com/ianflour/BankDistro/issues |

Projects are reviewed by CurseForge moderators before they're public; the first file is part of that review.

## 3. Upload a file

Project → **Files** → **Upload file**:

- **File:** `dist/BankDistro-<version>.zip`
- **Display name:** `BankDistro <version>`
- **Release type:** *Beta* until the in-game checklist has passed for this version, then *Release*.
- **Game version:** the WoW Forever entry for interface 16001. If CurseForge doesn't list WoW Forever yet, contact CurseForge support before uploading, rather than choosing an unrelated flavor.
- **Changelog:** paste `dist/changelog-<version>.md` (type Markdown).
- **Related projects:** optional dependencies Syndicator (or Baganator) and Auctionator.

## 4. Screenshots

Take them with `/bd demo` on, so no real character names are shown (turn it off again with `/bd demo`). Suggested shots:

1. Overview tab with *Misplaced only* on.
2. Items tab grouped by profession.
3. Homes → Rules & holds.
4. Plan tab.
5. The mailbox helper with *Send all* and *Collect*.
6. Mail tab, with expiring letters.
7. Slot view (`/bd view`).
8. An item tooltip showing counts per character.

## 5. After the project exists

- Done: the TOC holds `## X-Curse-Project-ID: 1854387` (project <https://www.curseforge.com/projects/1854387>). The CurseForge app uses it to match installs.
## 6. Automatic releases

`.github/workflows/release.yml` runs when a tag starting with `v` is pushed. It runs the tests, checks that the tag matches `## Version` in the TOC, then the BigWigs packager builds the zip (using `.pkgmeta`) and uploads it to CurseForge and to a GitHub release, with CHANGELOG.md as the notes.

- One-time setup: save a CurseForge API token as the repository secret `CF_API_KEY`
  (`gh secret set CF_API_KEY --repo ianflour/BankDistro`, then paste the token; or GitHub → Settings → Secrets and variables → Actions).
- Release: bump the TOC version and CHANGELOG.md, commit, then `git tag v1.9.0 && git push origin v1.9.0`.
- A tag like `v1.9.0-beta1` is uploaded as *Beta*, one containing `alpha` as *Alpha*, anything else as *Release*.
- The packager picks the CurseForge game version from `## Interface`. If it doesn't know WoW Forever's 16001, the upload step fails: upload that version by hand and set the game version on CurseForge.
