# In-game test checklist

Run through this on WoW Forever before each release. Install **BugSack** + **!BugGrabber** so every Lua error is caught, and type `/reload` after updating.

## First run
- [ ] Fresh install (or Options → *Reset all data*): the welcome screen appears over the window. *Let's go* closes it for good; *Show a demo* starts demo mode.
- [ ] `/bd`, the minimap button, the addon compartment and the key binding (Options → Keybindings → AddOns → BankDistro) all open and close the window.
- [ ] Options → *Window size* − / + rescales the window; the size survives `/reload`.

## Recording
- [ ] Log in: the character shows up in Characters with level, gold and bag space. No duplicate of the logged-in character.
- [ ] Open the bank: the bank columns fill in, and Bags shows free bank slots and the number of tabs.
- [ ] Open a mailbox: mail counts appear, and the expiry warning works with mail that's ≤ 5 days old.
- [ ] Send a mail to an alt: it shows up in Mail → *Sent log* with its items, and in Mail → *Mailboxes* on the alt with 30 days left.
- [ ] Log in on the alt, open the mailbox: its letters are listed with the right time left. With a letter ≤ 7 days old (or edit `exp` in SavedVariables): the mailbox helper shows "expire soon" and **Return** sends it back to the sender, logged as *returned*; a letter from the Auction House shows **Take** and lands in the bags; a COD letter is left alone.
- [ ] A letter within 2 days: a pop-up appears about 8 s after login; *Show mail* opens the Mail tab; it doesn't repeat for the same letter. Options → *Pop-up when mail is about to expire* off: no pop-up.
- [ ] Open a profession window: Recipes shows the known recipes for that profession; Characters tooltip shows "X recipes known".
- [ ] Arrows, a fishing pole, a Mining Pick and enchanted +Herbalism gloves are **not** counted anywhere.
- [ ] Open a guild bank and click through no tabs: after a second all viewable tabs are counted, the guild shows up as a green column after your characters, and it never appears as a home, in Plan or in Bags advice.
- [ ] Moving items around inside the bags doesn't make the window flicker or refresh.

## Moving items
- [ ] Bank helper → *Take out to bags*: only bank items whose home is another character move to the bags.
- [ ] Bank helper → *Deposit to bank*: bag items whose home is this character move into the bank (bank tabs that aren't bought are skipped).
- [ ] Mailbox → *Attach*: the recipient and up to 12 stacks get filled in; Send works; the recipient's mail count goes up right away.
- [ ] Mailbox → *Send all*: confirm → it sends mail after mail and stops at the end. **If the game blocks it**, the message says so and the button stays disabled with an explanation for the rest of the session.
- [ ] "Still in your bank" line at the mailbox: hover lists the items.

## Rules, holds, gold, collect
- [ ] Homes → *Rules & holds* → *Add rule*: "Binds when equipped, Uncommon or better → auction character". A BoE green moves to that character in Plan; an item exception still wins; switching the rule off restores the category home. Up / Down / Edit / Delete work; the count of item types is right.
- [ ] Right-click an item, then *Keep on a character*, then 20: Plan shows only the rest; *Take out to bags* takes the rest from the bank first; the mailbox never attaches a stack that would leave fewer than 20.
- [ ] Sell tab: gold character + "each keeps 50": the mailbox helper shows "Gold: ... » Name"; **Gold** fills recipient and money; Send all ends with the gold mail; the gold character itself shows nothing.
- [ ] Collect with each filter: only matching letters are taken; it stops when the bags are full; a COD letter stays.
- [ ] Options → *Send automatically at the mailbox*: opening a mailbox sends everything (items, then gold), **Stop** works, nothing happens on a character with "Sends items" off.
- [ ] Characters tab → click a character: its bags slot by slot; Bank button; a guild row shows its tabs with their names; the search box highlights; `/bd view <part of a name> bank` and `/bd find runecloth` work.

## Tabs
- [ ] Overview: search, category filter, "Used by profession", "Misplaced only", "All factions", "Characters" dropdown, column paging with 9+ characters.
- [ ] Items: group by category / profession, fold headings, icons with counts and markers, right-click menu.
- [ ] Recipes: every filter, including *Craftable from your materials* (shows ×N).
- [ ] Homes: *Apply suggestions* fills only empty categories.
- [ ] Exclude: tick a category → its items leave Plan, the Send helper and *Deposit to bank*, lose the `!` misplaced flag, and the tooltip says "not distributed"; untick one item of it → that item is planned again. "Only left out", search, *Clear all* and the right-click entry work.
- [ ] Plan, Sell, Bags, Characters: no overlapping text with long gold amounts or names.
- [ ] `/bd export`: CSV window; Ctrl+A / Ctrl+C pastes cleanly into a spreadsheet.

## Integrations
- [ ] With Syndicator: characters not yet logged in and guild banks it saw are imported; tooltips don't repeat Syndicator's counts.
- [ ] With Auctionator: Value column and the "not worth mailing" check work; without it, nothing errors.
- [ ] With an addon that ships LibDBIcon (e.g. BugSack): the BankDistro icon follows that library (minimap button collectors, ElvUI / Titan data texts).
- [ ] Demo mode: `/bd demo` on and off; your real data is unchanged afterwards.

## Other clients
- [ ] A non-English client (if available): no errors, profession names show in that language.
