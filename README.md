# BankDistro

A World of Warcraft **Forever** addon. BankDistro shows every item across all your characters in one panel. You give each banker one or two professions, and it tells you, and helps you mail, what belongs where.

- **Game:** WoW Forever, interface 16001 (modern client API: tabbed character bank, `C_Container`, modern Settings and menus)
- **Install:** with the CurseForge app, or copy the `BankDistro` folder to `World of Warcraft\_forever_\Interface\AddOns\`
- **Dependencies:** none. No libraries are bundled.
- **Optional:** [Syndicator](https://www.curseforge.com/wow/addons/syndicator) (fills in characters you haven't opened yet), [Auctionator](https://www.curseforge.com/wow/addons/auctionator) (item values, "not worth mailing" check)
- **Open:** `/bd`, a key binding (Options → Keybindings → AddOns), the minimap button (drag to move it; right-click for options), or the addon compartment. Options are under Esc → Options → AddOns → BankDistro (window size, tooltips, helpers, reset).

## The banking-alt playbook

These ideas come from current WoW Forever guides plus long-standing Classic practice. They are what the addon is built around.

1. **One banker per profession cluster.** Group a banker around the materials of one or two professions, not around "overflow". Typical splits:
   | Banker | Holds | Why it pairs |
   |---|---|---|
   | Cloth / Tailor | Cloth, bolts, dyes, thread | A level 1 tailor already makes Linen Bags, so the banker can craft its own bags |
   | Disenchanter | Enchanting mats, BoE greens to disenchant | A level 1 character can learn Enchanting and disenchant anything |
   | Ore | Ore, bars, stone, gems, engineering parts | Blacksmithing, Engineering and Mining share these |
   | Herb | Herbs, vials, alchemy reagents | Alchemy and Herbalism |
   | Leather | Leather, hides, salt | Leatherworking |
   | Cook | Meat, fish, spices | Cooking and Fishing |

   Elemental mats are shared by many crafts. Give them to the banker whose profession uses the most of them.
2. **Put the profession on the banker.** Materials should sit on the character that can use them. Profession skill is capped by level (about 75 at level 1, 150 at 10, 225 at 20, 300 at 35), so a banker you level a little becomes a useful crafter. If your main already has Enchanting and Tailoring, give your bankers the other crafts.
3. **Materials flow one way.** Mains gather and mail; bankers store, craft and sell. A main should never carry materials for long. Mark a character as *not sending* (Characters tab) only if it really crafts from its own bags.
4. **Park every banker where the bank, mailbox and AH are close.** Ironforge or Stormwind for Alliance, Orgrimmar for Horde. Logging a banker in then takes seconds.
5. **Give them the biggest bags you can.** In Forever every bag recipe makes 2 bags per craft. Keep one free bag for incoming mail and returned auctions.
6. **One set per faction.** Mail can't cross factions or regions, and Forever has no account-wide bank. If you play both factions, build a small banker set on each.
7. **Send only what is worth it.** Postage is 30 copper per attachment. Vendor grey items where you are. Send anything whose AH price beats vendor price plus postage.
8. **Mail is storage you don't control.** Unopened mail returns after 30 days and is deleted 30 days after that. Open it on the banker regularly and bank it.
9. **Name bankers after their job.** It makes mailing by hand easier and the panel easier to read.

## How the addon maps to that

| Tab / helper | What it does |
|---|---|
| **Overview** | Every item × every character (bags + bank + mail). Green = item is home, orange = sitting on the wrong character, blue = still in a mailbox. Search, filter by category, "Misplaced only". Right-click an item to give it its own exception home. Shift-click links it. |
| **Items** | Everything you own as item icons, grouped by category (Cloth, Herb, Metal & Stone, …), like one big bag. The number on an icon is the total across all characters; hover for the per-character split, right-click for home / keep limit, shift-click to link. Click a category heading to fold it. `!` = partly on the wrong character. |
| **Recipes** | Every recipe of a profession (all 2,199 Forever recipes, from ForeverRecipes' data): required skill, which of your characters know it, who can learn it now, who is still too low, and whether you own the recipe item. Filters: known / not known / learnable now / recipe items you own. Hover for reagents and how many of each you have. Recipes are recorded when you open a profession window. |
| **Professions per item** | Item tooltips list the professions that craft with the item (number of recipes, lowest skill) and your characters with that profession. Recipe items show what they teach and who knows / can learn it; crafted items show who can make them. *Items* can group by profession, and Overview can filter "Used by profession". |
| **Homes** | Every item category you own (Cloth, Herb, Metal & Stone, Enchanting, Recipes, …), with the profession that uses it. Pick the home banker for each. |
| **Exclude** | Leave categories or single items out of distribution. They stay wherever they are: no plan, mail, deposit, misplaced flag or keep-limit surplus, but they are still counted everywhere. Tick a category (or a whole class) to leave all its items in place; tick or untick a single item to override its category. Search, "Only left out", and *Clear all*. Also in every item's right-click menu. |
| **Plan** | Every shipment that needs to happen: *From → To*, the items, and whether they are in bags or bank. Shipments you can send from the current character are listed first. |
| **Mail** | Every letter in every recorded mailbox with its contents and time left, soonest first: *within 2 days* (red), *within 7 days: send it around again* (orange), later. Each letter says what to do: a letter from another of your characters can be **returned** (free, and it gets 30 days again); anything else has to be taken and mailed again. **Sent log**: every mail you send or return, with recipient, subject, items, money and COD (the last 500). |
| **Bags** | Free bag and bank slots per character, its equipped bags (icon + size, red `!` = empty bag slot) and purchased bank tabs. Below that: which spare bag you own should be equipped where. Bankers come first, then the smallest bag is replaced. The bag freed by an upgrade is passed on to the next character if it is still an upgrade there. Soulbound bags are only suggested for the character holding them. Empty bag slots with no spare bag are listed too. |
| **Guild banks** | Every guild bank you open is recorded (all tabs you may view) and shows up as an extra column, in totals, the Items tab, tooltips and the Bags tab, sorted after your characters. A guild bank is never a home and is never asked to send anything, since mail can't reach it. Guild banks Syndicator saw are imported too. |
| **Rules** | Homes tab → *Rules & holds*: an ordered list of rules, checked top to bottom, first match wins. Each rule sends matching items to one character and can require a category (or a whole class), **binding** (binds when equipped / doesn't bind), a **minimum quality** and an **item-level range**, e.g. "bind-on-equip, Uncommon or better → auction character". Rules sit between item exceptions (which win) and category homes (which come last). Switch rules off, move them up and down, and see how many item types each one decides. `/bd rules` |
| **Hold amounts** | Right-click an item → *Keep on a character*: that character keeps that many and only the rest is planned, mailed or taken out of the bank (the bags keep theirs, so the bank is emptied first). On the item's own home, *Deposit to bank* leaves that many in the bags. All holds are listed under *Rules & holds*. |
| **Slot view** | Click a character in the Characters tab (or `/bd view [name] [bank]`) to see its bags, bank or guild-bank tabs slot by slot, as last recorded, with a search box that highlights matches. Right-click an item for its menu, shift-click to link it. |
| **Search** | `/bd find <name or item ID>` prints every matching item with the characters holding it (bags / bank / mail), biggest holder first. |
| **Characters** | Faction, level, gold, when bags/bank/mail were last recorded, the "Show" and "Sends items" switches, and Forget. |
| **Shown characters** | The *Characters* dropdown in Overview (or the *Show* box in the Characters tab) turns characters on or off. A hidden character is left out of every column, total, home picker, plan, tooltip and warning, but is still recorded, so switching it back on is instant. |
| **Send helper** (at a mailbox) | Lists bag stacks that belong on other characters, grouped by recipient. **Attach** fills the recipient and up to 12 stacks; you press Send. Mail to your own characters is recorded on the recipient at once. **Collect** takes letters from the inbox by filter (from my characters, everything, gold only, letters with items, Auction House), one by one, stopping when the bags are full; COD letters are never touched. **Gold** fills in a mail with everything above your reserve for the gold character. |
| **Gold routing** | Sell tab: pick a gold character and how much gold every character keeps (default 100). At a mailbox, the rest goes to the gold character: with the **Gold** button, as the last step of **Send all**, or automatically. |
| **Automatic sending** | Options → *Send automatically at the mailbox* (off by default): opening a mailbox sends everything at once without asking, items first, then gold. **Stop** stops it; characters with "Sends items" off are left alone. |
| **Bank helper** (at the bank) | **Deposit to bank** puts bag items whose home is this character into the bank. **Take out to bags** pulls out bank items that belong on other characters, ready for the mailbox. |
| **Tooltips** | One or two short lines: the item's home, where it should go, the professions that craft with it, and for recipe items who knows or can learn them. With Syndicator, the home joins its *Inventory* line and characters holding copies that belong elsewhere get **→ home** on their own line, so BankDistro adds no lines of its own for that; if Syndicator shows its lines only while Shift is held, so does BankDistro. Per-character counts are added only when Syndicator isn't already showing them. |
| **Sell** | Keep limits per item (right-click in Overview → *Set keep limit*). Anything above the limit is surplus. Pick an auction character, and the surplus shows up in Plan and at the mailbox, addressed to that character. |
| **Value** (with Auctionator) | Overview has a Value column, the Characters tab shows what each character's items are worth, and items whose auction price doesn't beat vendor price + 30c postage are left out of mailing ("vendor it here"). Grey items are never mailed. |
| **Suggest homes** | The Homes tab reads every character's professions and suggests homes (Tailoring → Cloth, Enchanting → Enchanting mats and BoE gear…). One click applies the suggestions; categories that already have a home are not touched. |
| **Send all** | At the mailbox: after one confirmation it attaches 12 stacks, sends, and repeats for every recipient. Click again to stop. |
| **Capacity** | Free bag and bank slots per character. Plan warns when a home banker can't fit what's coming. |
| **Mail expiry** | A pop-up when any letter expires within 2 days (at login and every 15 minutes, once per letter; Options can switch it off). At the mailbox, the helper shows how many letters here expire within 7 days, and **Return** / **Take** handles the soonest one per click. COD letters are never touched. |
| **Warnings** | On login: mail about to expire (7 days or less), bankers whose bank hasn't been opened in 7+ days (also marked `!` in Overview), and nearly full banks. |

### First-time setup
1. Log in on each character once, open its bank, and open a mailbox. Bank contents can only be read while the bank is open.
   If **Syndicator** is installed (Baganator includes it), characters you haven't logged in yet are filled in from its data.
2. `/bd homes`: assign each category to a banker.
3. `/bd plan`: see what needs to move. On each listed character: bank → *Take out to bags* → mailbox → *Attach* → Send, repeated until the list is empty.
4. On each banker: mailbox (take the mail) → bank → *Deposit to bank*.

### Slash commands
`/bd` toggle · `/bd items` · `/bd recipes` · `/bd homes` · `/bd rules` · `/bd exclude` · `/bd plan` · `/bd mail` · `/bd sell` · `/bd bags` · `/bd chars` · `/bd view [name] [bank]` (slot by slot) · `/bd find <item>` (search every character) · `/bd minimap` (show/hide button) · `/bd import` (re-read Syndicator) · `/bd options` · `/bd export` (CSV for spreadsheets) · `/bd demo` (made-up characters for screenshots; your data is untouched) · `/bd help`

### Notes
- Data is saved **per account** (WoW's SavedVariables). Characters on another Battle.net account don't show up.
- If another addon already loaded LibDataBroker / LibDBIcon, BankDistro registers with them (minimap button collectors, ElvUI / Titan data texts). Otherwise it uses its own small minimap button.
- Soulbound items are never planned for mailing.
- Item categories come from the game client; items the client doesn't describe yet (WoW Forever hides many until you see them) are sorted with item classes taken from ForeverDB, shipped with BankDistro. If you have ForeverDB installed and another addon has loaded it, newer items are looked up there too. BankDistro never loads it itself.
- Ignored completely (not counted, shown or mailed): arrows and bullets, fishing poles, profession tools (Mining Pick, Skinning Knife, Blacksmith Hammer, Arclight Spanner, runed rods...) and any gear whose tooltip shows a profession bonus (enchants like +Herbalism or built-in +Fishing). Switch off under Options → "Ignore profession gear and ammo".
- At the mailbox, hover the "Still in your bank" line to see each bank item that belongs to someone else.
- Only whole stacks are moved or attached. Mail is only sent when you click **Send** yourself, or after you confirm **Send all**.
- All moves are blocked in combat.
- A guild bank is only read while it is open, and only the tabs your rank may view.
- Data lives in `WTF\Account\<account>\SavedVariables\BankDistro.lua`.

### Sources for the playbook
- Method: [Bank alts in WoW Forever](https://www.method.gg/wow-forever/bank-alts-in-wow-forever-do-you-need-one-what-is-it-for)
- ConquestCapped: [WoW Forever bank alt](https://conquestcapped.com/guides/wow-forever/wow-forever-bank-alt/)
- Guided: [Bank alt, mail and best city](https://guided.news/en/guides/wow-forever-bank-alt-mail-auction-house-best-city/)
- Engadget: [Building the better bank alt](https://www.engadget.com/2010-01-22-insider-trader-building-the-better-bank-alt.html)

## Development

```
BankDistro/         the addon (this folder is what gets packaged)
  Data/             generated recipe, reagent and item-class tables, do not edit by hand
tools/              data generators, logo and packaging scripts
assets/             CurseForge logo (not part of the addon)
tests/              offline tests with a stubbed WoW API
```

- **In-game checklist:** [TESTING.md](TESTING.md), before each release.
- **Tests:** `sh tests/run.sh` (needs LuaJIT or Lua 5.1; set `LUA=/path/to/luajit` if it isn't on PATH).
- **Recipe data:** generated from the ForeverRecipes addon. After a ForeverRecipes update run
  `luajit tools/gen_reagents.lua <AddOns>/ForeverRecipes/Data/Recipes.lua BankDistro/Data/Reagents.lua BankDistro/Data/Recipes.lua`.
- **Item classes:** generated from the ForeverDB addon (only item ID -> class / subclass, about 76 KB). After a ForeverDB update run
  `luajit tools/gen_itemclasses.lua <AddOns>/ForeverDB BankDistro/Data/ItemClasses.lua`.
- **Release zip:** `python tools/package.py` writes `dist/BankDistro-<version>.zip`, ready for a manual CurseForge upload, plus that version's changelog notes. The version comes from the TOC and must match the top of CHANGELOG.md. Project settings, upload steps and screenshots: [RELEASE.md](RELEASE.md).
- **Automatic releases:** pushing a tag such as `v1.9.0` runs `.github/workflows/release.yml`: tests, then the [BigWigs packager](https://github.com/BigWigsMods/packager) uploads to CurseForge and GitHub. Needs the `CF_API_KEY` repository secret; see [RELEASE.md](RELEASE.md).

## License and credits

BankDistro is free software under the **GNU General Public License v3.0** (see `LICENSE.txt`).

The recipe and reagent tables in `BankDistro/Data/` are generated from the ForeverRecipes addon by Ismail and contributors (GPL-3.0), which builds on [CMaNGOS Classic DB](https://github.com/cmangos/classic-db) (GPL-3.0; credit to its contributors, including the Zero Project and MaNGOS Foundation teams).

The item classes in `BankDistro/Data/ItemClasses.lua` are generated from [ForeverDB](https://github.com/foreverfraddons/forever-db) by Fatedfr (GPL-3.0); they come from the WoW Forever client tables ForeverDB collects.

World of Warcraft is a trademark of Blizzard Entertainment. BankDistro is not affiliated with or endorsed by Blizzard Entertainment or the authors of the addons it works with.
