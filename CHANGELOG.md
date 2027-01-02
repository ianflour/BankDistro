# Changelog

## 1.11.7

- **Data:** refreshed from WoW Forever client build 1.60.1.71619 and ForeverDB 2027-01-01.

## 1.11.6

- **Data:** refreshed from WoW Forever client build 1.60.1.71619 and ForeverDB 2026-12-31.

## 1.11.5

- **Data:** refreshed from WoW Forever client build 1.60.1.71619 and ForeverDB 2026-12-30.

## 1.11.4

- **Data:** refreshed from WoW Forever client build 1.60.1.71619 and ForeverDB 2026-12-29.

## 1.11.3

- **Data:** refreshed from WoW Forever client build 1.60.1.71619 and ForeverDB 2026-12-28.

## 1.11.2

- **Professions from the skill list again:** WoW Forever replaced the old skill-list functions with `C_SkillInfo`, so professions were only read through the profession API. BankDistro now reads the new skill list too (by skill ID, so also on non-English clients).
- **Recipe data** regenerated from ForeverRecipes 2.15.7 (2201 recipes, 2 new): corrected skill levels for many Blacksmithing and Leatherworking recipes, reagent counts and recipe items.
- **Item classes** from ForeverDB 2026-12-27 (32,100 items).

## 1.11.1

- **Tooltip title:** BankDistro's lines (Used by, Crafted by, Teaches) get a "BankDistro" title when they don't follow Syndicator's inventory block, as on an item none of your characters holds. Before, they ran on under the previous addon's lines and looked like part of them.

## 1.11.0

- **Most valuable category:** the status line under the item list names the category whose items are worth the most, and the category menu shows each category's value, the top one in gold.
- **Values:** Auctionator's auction price first. Items with no auction price, and soulbound items that can't go on the auction house, count at their vendor price or disenchant value, whichever is more. Soulbound items used to count as nothing in a character's worth.

## 1.10.0

- **More items get a category:** the item class list now comes from ForeverDB 2026-12-14 and reads every part of it (it used to stop after the fourth file) (about 630 more items). Items neither the game files nor ForeverDB know take their class from the item data the server sends, so they show up under Homes and in the plan once the game has loaded them.
- **Mailbox helper closes with the mailbox**, also when you walk away or press Escape; a running Send all or Collect stops.
- **Click an item** in the mailbox helper to attach just that item's stacks for that character.

## 1.9.1

- Tooltips no longer show the item's home (or "no home" / "not distributed"); the window still does. Characters holding copies that belong elsewhere keep their **→ home** mark in Syndicator's lines.

## 1.9.0

- **Tidier tooltips with Syndicator:** the item's home now joins Syndicator's *Inventory / Total* line, and each character holding copies that should be mailed home gets an orange **→ home** on its own Syndicator line. The separate *BankDistro* and *Should go to* lines are gone when Syndicator shows its block (they stay when Syndicator isn't installed or can't fit a character in).
- If Syndicator is set to show its tooltip lines only while Shift is held, BankDistro's home lines wait for Shift too.

## 1.8.1

- First version released automatically to CurseForge and GitHub. No in-game changes since 1.8.0.
- The TOC now carries the CurseForge project ID, so the CurseForge app matches existing installs.

## 1.8.0

- First-run welcome screen, and a **Reset all data** button (with confirmation) in Options.
- **Window size** setting, and a **key binding** to open the window.
- Minimap button joins LibDBIcon / LibDataBroker when another addon already loaded them (button collectors, ElvUI / Titan data texts). Still no bundled libraries.
- **Send all** turns itself off for the session, with an explanation, if the game blocks automatic sending.
- **Guild banks:** every guild bank you open is recorded and shown as an extra column, in totals, tooltips and the Bags tab. Never a home or a sender. Syndicator's guild banks are imported too.
- **Rules:** ordered rules (category, binding, minimum quality, item-level range), first match wins, between item exceptions and category homes. Homes tab → *Rules & holds*, `/bd rules`.
- **Hold amounts:** keep N of an item on a character; only the rest is planned, mailed or taken out, and Deposit leaves N in the bags.
- **Gold routing:** a gold character and a reserve (Sell tab); the Gold button, Send all and automatic sending mail the rest.
- **Collect** the inbox by filter: from my characters, everything, gold only, letters with items, Auction House. COD letters are never touched.
- **Automatic sending** at the mailbox (Options, off by default).
- **Slot view:** any character's bags, bank or guild-bank tabs slot by slot (click a character, or `/bd view [name] [bank]`). **Search:** `/bd find <item>`.
- Tests now also compile every addon file.
- **Item categories from ForeverDB:** items the game client can't describe yet (WoW Forever hides many) are still sorted into the right category, using item classes from ForeverDB (31,000+ items, shipped packed, about 76 KB).
- **Exclude** tab: leave categories, whole classes or single items out of distribution (still counted everywhere); single items can override their category either way. Also in the item right-click menu.
- **Mail** tab: every letter in every mailbox with its time left and what to do before it expires, plus a **sent log** of every mail you send or return (contents, money, COD).
- **Mail expiry:** pop-up when a letter expires within 2 days; reminders from 7 days; at the mailbox, **Return** (letters from your own characters: free, 30 days again) or **Take** handles the soonest letter.
- Recipes: new filter **Craftable from your materials** (×N).
- **CSV export**: `/bd export`.
- Non-English clients: profession names come from the game, and the profession-gear check also works with enchant IDs and the client's own "Requires" text.
- The one-time clean-up of data from 1.0.0 now runs once only, never on new installs.
- **Performance:**
  - Totals, character lists, crafter lists and recipe status are cached until your items change.
  - Moving items inside your bags no longer triggers a refresh.
  - The mailbox and bank helpers only listen to events while they're open.
  - Recipe data takes about 360 KB of memory instead of about 900 KB.
- **Robustness:** an error in one part of BankDistro no longer stops the others from loading; a change in Syndicator's data format can't break login.

## 1.7.0 - first public release

- **Overview:** every item × every character (bags, bank, mail) with home, misplaced and mailbox colors, search, category and profession filters, value column (Auctionator), right-click exception homes and keep limits.
- **Items** tab: all items as icons, grouped by category or by profession.
- **Recipes** tab: every WoW Forever recipe per profession, with who knows it, who can learn it now, who is too low, recipe-item owners, and reagents with your stock.
- **Homes** tab with profession-based suggestions.
- **Plan** tab with shipments, space warnings and auction-character surplus.
- **Sell** tab: keep limits and an auction character.
- **Bags** tab: free bag and bank slots, equipped bags, bank tabs, and where each spare bag should be equipped.
- **Characters** tab: level, gold, value, free slots, last recorded times, and the "show" and "sends items" switches.
- Mailbox **Send helper** with Attach, Send all, and a list of bank items still to take out.
- Bank **Deposit / Take out** helper.
- Compact item tooltips: home, where the item should go, professions that use it, recipe status.
- Login warnings: expiring mail, stale banks, full banks.
- Syndicator import, Auctionator prices, minimap button, addon compartment, options panel.
- Ignores projectiles, fishing poles, profession tools and gear with profession bonuses.
- `/bd demo`: made-up characters and items for screenshots.
