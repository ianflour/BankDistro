# BankDistro

Every item on every character in one window; gives bank alts jobs and mails items where they belong. `/bd`.
GitHub ianflour/BankDistro, CurseForge 1854387, GPL-3.0. Addon folder: `BankDistro/` (junctioned into AddOns).

- Files: Core.lua (data model, recording), UI.lua + Viewer.lua (window), Rules.lua (homes, rules, holds),
  Mail.lua (mailbox helper, send all), Guild.lua (guild bank), Space.lua, Value.lua, Professions.lua,
  Tooltip.lua (item tooltip lines; sits under Syndicator's block if present), Alerts.lua, Export.lua, Demo.lua,
  Options.lua, Minimap.lua, Helpers.lua.
- Generated data: `Data/ItemClasses.lua` ← `luajit tools/gen_itemclasses.lua <ForeverDB dir> <out>`;
  `Data/Reagents.lua`, `Data/Recipes.lua` ← `tools/gen_reagents.lua` (from ForeverRecipes' data, GPL-3.0).
- Tests: `sh tests/run.sh` (syntax check of every file + test_core/test_features/test_surname).
  In-game checklist: `TESTING.md`.
- Release (see RELEASE.md): **bump `## Version` in BankDistro/BankDistro.toc** (not @project-version@ here),
  add `## X.Y.Z` to CHANGELOG.md, test, commit, push, push tag `vX.Y.Z`; release.yml uploads.
