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
- Optional automatic releases: `.pkgmeta` is set up for the BigWigs packager, which needs a Git repository (e.g. GitHub), a CurseForge API token and a version tag per release. Do the first upload by hand.
