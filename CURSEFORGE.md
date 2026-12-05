# BankDistro

**See every item across all your characters in one window, give each banker a job, and get the right items to the right banker.**

BankDistro is built for **WoW Forever** players who keep their materials on bank alts. Give each banker one or two professions (cloth for the tailor, ore and bars for the blacksmith, herbs for the alchemist…). BankDistro shows where everything is, what is on the wrong character, and helps you mail and bank it where it belongs.

## Features

- **Overview:** every item × every character (bags, bank and mailbox) in one table. Green = at home, orange = on the wrong character, blue = still in the mailbox. Search, category filter, "misplaced only", and a value column (with Auctionator).
- **Items:** all your items as icons, like one big bag, grouped by category or by profession.
- **Homes:** choose a home banker for each item category. BankDistro reads your characters' professions and suggests homes for you.
- **Exclude:** leave categories or single items out of distribution: they stay where they are but are still counted. Items can override their category either way.
- **Rules:** ordered rules on top of category homes, by category, binding, minimum quality and item level (e.g. "BoE greens and better → auction character"), first match wins.
- **Hold amounts:** "keep 20 Runecloth on my main": only the rest is mailed or taken out.
- **Plan:** a list of every shipment still needed: *from → to*, which items, bags or bank. It also warns when a banker is running out of space.
- **Send helper at the mailbox:** one click fills in the recipient and up to 12 stacks. **Send all** works through every recipient after a single confirmation.
- **Collect the inbox by filter** (from my characters, gold only, Auction House...) and **gold routing**: everything above a reserve goes to your gold character.
- **Optional automatic sending:** open a mailbox and everything is sent without asking (off by default).
- **Slot view and search:** any character's bags, bank or guild bank slot by slot, and `/bd find <item>` across all characters.
- **Bank helper at the bank:** **Deposit to bank** stores everything that belongs on this character. **Take out to bags** gets ready everything that belongs elsewhere.
- **Recipes:** every recipe of a profession, who knows it, who can learn it now, who is still too low, and whether you own the recipe item. *Craftable from your materials* lists what you can make right now. Hover a recipe for its reagents and how many of each you own.
- **Professions per item:** tooltips show which professions craft with an item and which of your characters have them.
- **Bags:** free bag and bank slots per character, equipped bags, and which spare bag you own should be equipped where (bankers first).
- **Sell:** keep limits per item. Anything above the limit is sent to your auction character.
- **Value check:** items whose auction price doesn't beat vendor price + 30c postage are left out of mailing (needs Auctionator). Grey items are never mailed.
- **Mail:** every letter in all your mailboxes with its time left, and a log of every mail you send. A pop-up warns when a letter expires within 2 days; at the mailbox, one click returns a letter to the alt that sent it (free, 30 days again) or takes it out to mail again.
- **Warnings:** mail about to expire, banks not checked for a week, nearly full banks.
- **Guild banks:** every guild bank you open (or Syndicator saw) is counted as an extra column, in totals and in tooltips. It is never a home and is never asked to send anything.
- **Show or hide characters:** leave out characters you don't want in any list.
- **Ignores** arrows, bullets, fishing poles, profession tools and gear with a profession bonus.
- **Export** everything to CSV (`/bd export`) for spreadsheets.
- **Lightweight:** no required addons and no bundled libraries. Results are cached and only recalculated when your items change.

## How to start

1. Log in on each character once, and open its bank and a mailbox. If you use **Syndicator** (included with Baganator), characters you haven't opened yet are filled in from its data.
2. `/bd homes`: pick a home banker for each category, or click **Apply suggestions**.
3. `/bd plan`: see what needs to move. Use **Take out to bags** at the bank, then **Attach** or **Send all** at the mailbox.
4. On each banker: take the mail, then **Deposit to bank**.

## Commands

`/bd` open or close · `/bd items` · `/bd recipes` · `/bd homes` · `/bd rules` · `/bd exclude` · `/bd plan` · `/bd mail` · `/bd sell` · `/bd bags` · `/bd chars` · `/bd view [name]` · `/bd find <item>` · `/bd minimap` · `/bd import` · `/bd export` · `/bd options` · `/bd help`

There's also a key binding (Options → Keybindings → AddOns), a minimap button (drag it to move it; right-click for options; it joins LibDBIcon / data-text bars if you use them), and BankDistro is in the addon compartment.

## Works with (optional)

- **Syndicator / Baganator:** fills in characters you haven't logged into with BankDistro yet.
- **Auctionator:** item values and the "not worth mailing" check.

## Notes

- Bank contents can only be read while that character's bank is open. Counts are as fresh as your last visit, and a `!` marks banks not opened for a week.
- Guild banks are read while open, only the tabs your rank may view.
- Mail can't cross factions, so homes on the other faction are shown in red.
- Only whole stacks are moved. Soulbound items are never planned for mailing.
- Data is saved per account: characters on another Battle.net account don't show up.
- The window is in English; it works on clients in any language.

## License and credits

GPL-3.0. Recipe and reagent data are generated from the ForeverRecipes addon (Ismail and contributors, GPL-3.0), which builds on CMaNGOS Classic DB (GPL-3.0). Item classes are generated from ForeverDB (Fatedfr, GPL-3.0). Not affiliated with Blizzard Entertainment.
