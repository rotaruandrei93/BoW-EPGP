# BoW-EPGP: the full guide

Every page, button and slash command, in detail. New here? Start with the
[README](../README.md) for a quick tour with pictures.

## Install

Download `BoW-EPGP-vX.Y.zip` from the
[Releases](https://github.com/rotaruandrei93/bow-epgp/releases) page and unzip
it into `Interface/AddOns`, so you get `Interface/AddOns/BoW-EPGP/BoW-EPGP.toc`.
(GitHub's green "Code → Download ZIP" button gives a folder called
`bow-epgp-main`; rename it to `BoW-EPGP` or WoW won't load it.)

**Everyone in the guild should run the same version.** Settings sync and bid
windows only work properly between up-to-date copies.

## How it works

- **EP** (effort points) are earned for raiding: boss kills, on-time EP, manual awards.
- **GP** (gear points) are charged when you win an item.
- **PR = EP / GP.** The highest PR wins. Decay periodically shrinks EP and GP
  so old points matter less.
- Everything is stored in the **officer notes** as `{EP:GP}`, e.g. `{120:45}`.
  Your rank must be able to *view* officer notes to see standings, and must be
  able to *edit* them to award points (officer).

## The window

Click the **minimap icon** (or type `/bowepgp window`) to open the BoW-EPGP
window. Drag its title to move it; Esc closes it.

Four menus at the top, each with a side menu of its pages on the left:

- **Raid**: Standings, EP/GP Log, Wishlist, Calendar, Soft-res, Resets (with
  the next raid under the menu)
- **Guild**: Bank alts, Vault, Requests, Boards, Crafters, Attunements (with
  the bank alts' gold and the requests waiting under the menu)
- **Officer** (officers only): Points, Loot, Raid night, Vault templates,
  Guild config, Decay & Backups
- **Settings**

| Page | Who | What |
|---|---|---|
| **Standings** | everyone | Everyone's place, EP, GP and PR (with a PR bar), highest first; **Att.**: raid nights with raid EP out of the last 10 in the log; **Week**: the PR change over the last 7 days (green up, red down, *new*). Views on the top line: **In the raid**, **Guild** and **Alts** (each alt with its main's points), with *Group by class*, the class filter and **Find**. Your own row stays pinned above the list (click it to scroll to you). Players below minimum EP are greyed with a note, in place. Click a column header to sort by it (again to flip, a third time for PR order). Right-click a name for their history or loot (officers: Give EP / Give GP). Officers: **Manage alts** links an alt to its main. |
| **Points** | officers | EP to the raid (reason presets for the bosses of the zone you are in), EP or GP to one player with a reason, boss-kill and on-time EP status, and the **Standby** list. |
| **EP/GP Log** | everyone | Every EP/GP change. Filter by player, EP, GP or *Loot only* (items and what was paid). Officers get **Undo** and **Move** on each award. |
| **Loot** | officers | The loot by night (weekday, zone, items and GP of the night): the item's icon, the winner (*to trade* while a trade is pending), the bid as a coloured tag (MS, FLEX, OS, TM, D/E) and the GP. A totals strip on top follows **Find** (player or item) and the bid filter. Shift+click links an item, Ctrl+click tries it on. Pending trades, clear list. |
| **Raid night** | officers | A night's summary: bosses killed (when, how many wipes), who left early, each EP award, each item and its GP, and who missed on-time EP. At the top of the night list: *Attendance report* (nights attended, who missed the last 3) and *Loot report* (4 or 8 weeks: items, GP and nights per player, and dry spells). **Select all**, Ctrl+C, paste into Discord. **Wanted tonight**: this raid's items on raiders' wishlists, and who wants each. **Raid addon check**: who in the raid has BoW-EPGP and which version. |
| **Soft-res** | everyone | Loot mode (auto / EPGP / soft-reserve), roll time, import soft-reserves from raidres.fly.dev or **Use a local SR sheet** (the guild's own sheets from the Calendar tab; the rolls follow its picks), who reserved what (grey = not in the raid). Warns when the import is for another raid and lists raiders who reserved nothing; **Remind** whispers them. |
| **Calendar** | everyone | The guild's raids from Discord (raid-helper, through RaidCalendarBot): when, who leads, sign-ups per role, and your own sign-up. **Link Discord** once (confirm in the bot's DM), then pick your role and **Sign up**, or **Late** / **Maybe** / **Bench** / **Absent**. Each raid's **soft-reserve sheet**: your picks with their SR+, **Choose items** (the raid's items; click to reserve, again to take it off). Officers: open a sheet (raid, items each, SR+ step), **Lock**, Shift+click an item to hard-reserve it, **Use for this raid**, **New SR sheet** for a raid that isn't on Discord. **Resets**: raid resets for your realm and which of your characters are saved, the battleground of the day, the Darkmoon Faire, Edge of Madness, world buffs (heads heard in the capitals, shared with the guild) and your world-boss lockouts. |
| **Guild** | everyone | The guild bank. **Bank alts**: what the bank characters hold (bags, bank, gold), kept by everyone so it shows while they're offline; Find, then **Ask for it**. Tick *This character is a bank alt* on a bank character: it sends its stock whenever its bank changes. **Vault**: Turtle WoW's guild bank, read when someone opens it (an officer's copy goes to the guild). **Requests**: officers **Approve** / **Deny** / **Given** (the raider is whispered). **Boards**: what the bank sells and wants; **Whisper** the officer. **Templates** (officers): what each vault slot should hold; **Copy the vault's layout**, Shift+click a guild bank slot or an item into the boxes, tick a tab, **Restock** from your bags and open bank. The same templates can be edited inside the guild bank window: its **Templates** tab takes items dragged onto the slots (right-click a tab to turn its template on), and its **Restock** button merges stacks and never takes anything out of the bank (a slot holding another item is left alone and named in chat) (from GuildBankster by Weird Vibes, MIT, with the author's permission; off when GuildBankster itself is installed). **Crafters**: every recipe the guild knows (read when someone opens a profession window), by profession and Find, **Whisper a crafter**; item tooltips say *Crafted by*, and `?prof <item>` in guild chat gets an answer. **Attunements**: each raid per player (guild, online or the raid), found by their own BoW-EPGP (or Attunely); **Post who's missing**; officers mark one by hand. |
| **Wishlist** | everyone | Find items by name and keep a list of what you want. When one is up for bids, your bid window says so and the master looter's bid list marks you. Entering a raid tells you which of your items can drop there. Officers: right-click an item to set its GP price and priority note for the guild (shown in gold). |
| **Settings** | everyone | Your own options, for this character, in sections on a sidebar. **Windows**: sliders for the size of BoW-EPGP's windows and of the bid window and roll popup (50% to 150%), the text size and the list rows. **Bid window**: its style (**Normal**; **Compact**, without the info lines and bid list; **Slim bar**, one line with the item, your place, the five bid buttons and the countdown). **Docking**: the bid window pops up in pfUI's right or left chat panel (also with a meter like DPSMate there instead of a chat) or a spot of your own, at a size, side and style you pick; it fits inside the dock and stays clear of pfUI's info bar. **Colours**: a colour wheel and presets for the background, border and accent, and sliders for the opacity of the windows and of the popups. Also: list stripes, locking the popups in place, the bid window closing by itself, opening folded as the Slim bar, Ask before PASS and which info lines it shows. **Animations**, **Alerts** (toasts, the "You won" banner, the minimap glow), **Sounds** (the banner's sound, a sound when the bid window pops up and in its last 5 seconds) and **Share** (copy another character's settings, or export/import them as text). A live preview inside the window plays each section's settings. **Preview** buttons for the bid window, the banner and a toast; **Defaults**. |
| **Guild config** | officers | Raid tier, offspec %, minimum EP, decay %, alts, alts EP %, online-only raid EP, bid timer, announce channel, boss/on-time auto. **Save and push to guild**. **Check officers**: which online officers have the same guild settings as you, and whose are newer. |
| **Decay & Backups** | officers | Decay (shows when it last ran) and **Preview** (everyone's EP, GP and PR after it; who would fall below minimum EP), reset (Guild Master), **Inactive players** (points but no raid EP for 4/8/12 weeks: Reset or Make alt), the last 5 backups with **Restore**, **Back up now**, **Note space** (officer notes close to the 31-character limit), **As text** (copy everyone's EP/GP for Discord, or paste one back as a backup). |

The window opens on the tab you used last and remembers the Standings class
filter and sort.

Minimap icon: **hover** shows a small card: your EP, GP and PR side by side,
your place in the raid and in the guild, your PR change this week, a PR bar
(against the best PR in the guild), tonight's EP and GP (and the item), and
your last change; **click** opens the window; **Shift+Click** opens the EP/GP
Log; **right-click** is a menu, grouped under headings in the order you use it:
officers get **Raid night** (checklist, bid window, wanted tonight, pending
trades, undo my last award, addon check, your night, wrap-up), **Tabs** and
**Help** (tour, rehearse, self-check, errors, report a problem). Raiders get a
short version: their tabs, the bid window and help. `/bowepgp minimap` shows the icon again after hiding it.

## The loot window

In a master-loot raid, opening a corpse shows BoW-EPGP's loot window in place
of the game's (or pfUI's). To keep the game's or pfUI's instead, turn it off
in Settings > Loot: one tick for when someone else is the master looter, one
for when you are.

- **Master looter, EPGP raids**: each item with its GP (MS and OS), whether it
  binds, and who wants it (wishlists, and the best PR among them). **Call
  bids** and **Give** on each item (Give lists who wants it first, then the
  banker or disenchanter, then the raid). While bids run, the item shows the
  countdown and how many bids are in; once handed out, who got it.
  **Call bids on all, one by one** calls the next item once the last is
  given; **Bank / D/E the rest** gives what's left to the banker or
  disenchanter (asks first). Alt+click still calls for bids.
- **Master looter, soft-reserve raids**: who soft-reserved each item (or
  hard-reserved, or free roll), **Roll** and **Give** (with Raid roll and the
  soft-reservers first). While a roll runs, the countdown and how many have
  rolled; then the winner, with **Award**.
- **Raiders**: the price and your PR after it, items on your wishlist or
  soft-reserved by you picked out, and what's happening to each item.
- Greens, mats and coins sit on one line under the items, with **Take all**.
- Shift+click an item to link it, Ctrl+click to try it on. Escape closes it
  (and the loot).

## For raiders

- `/bowepgp show` – the Standings tab. Your own row is highlighted.
- When the master looter opens bids, a **bid window** appears: click
  **MS / FLEX / OS / TM / PASS**, or whisper the master looter one of those
  words. Each button shows what it costs. The window lists bidders by
  priority (MS, FLEX, OS, TM) and, within each, highest PR first – that is
  the order the item is awarded in. Once you bid, the buttons fold into
  "Your bid" with your place in line and a **Change** button. When bidding
  closes, the master looter gets the award box in the same window: the bids
  as a ranked board (place, name in class colour, bid, PR; the winner lit in
  gold with their PR after the GP, items won tonight, wishlist marks, the TM
  rollers), what Award will do, and **Award to Name**, **Reopen** and
  **Cancel**. Click another bidder on the board to award it to them instead
  (announced in chat; click the top bid to go back).
- Before you bid, the bid window shows **where you'd stand** for MS, FLEX
  and OS; after a bid that isn't winning, how much EP would put you past the
  one ahead.
- `/bowepgp bid` – bring the bid window back if you closed it.
- **Your night**: when you leave the raid, a small window shows your EP,
  items, PR and place among the night's raiders, before and after.
  `/bowepgp mynight` shows it again.
- `/bowepgp want <shift-click an item>` – add it to your wishlist (again to
  remove it; no item lists it). The minimap menu has **My loot** and
  **Wishlist**.
- In the bid window, `won 2` next to a bidder = items they won tonight, and
  *below min EP* = under the guild's minimum EP (they lose to everyone who
  reaches it). Under the costs: the officers' priority note, who won the item
  last and how many the guild has, what you wear in that slot (hover it for
  its tooltip), and your PR now and if you win it.
- `/bowepgp history` – every EP and GP change on your points: when, how much,
  for which boss or item, and which officer gave it. `/bowepgp history Name`
  for someone else.
- Priority: **MS** (main spec, full GP) > **FLEX** (main spec but willing to
  pass, full GP) > **OS** (off spec, reduced GP) > **TM** (transmog only, 0 GP,
  random roll).
- If a **Minimum EP** is set, bidders who reach it always win over those who
  don't, whatever their PR.

## Soft-reserve raids (instead of RollFor)

In **Zul'Gurub**, **Ruins of Ahn'Qiraj** and **Lower Karazhan** loot is
rolled for, not bid on. BoW-EPGP switches to *soft-reserve mode* there by
itself: no EPGP loot list, bids, GP prompts, trade tracking or boss-kill EP.
Lower and Upper Karazhan are both in the zone *Tower of Karazhan*: the last
boss targeted there decides (Lower Kara boss = soft-reserve, Upper Kara boss
= EPGP); before any boss, a raid of 10 or fewer counts as Lower Kara.
`/bowepgp mode sr | epgp | auto` (or the Soft-res tab) sets it by hand.
**Remove the RollFor addon**: BoW-EPGP does its job now.

- **In game** (no raidres needed): an officer opens a soft-reserve sheet on
  the **Calendar** tab; raiders pick their items there; the master looter
  clicks **Use for this raid**. Rules as on raidres: 1-3 items each, the same
  item twice for two rolls, SR+ each week a raider reserves the same item
  without getting it (it starts again once they win it), hard-reserves, and
  the sheet locks when the raid starts. The item lists come with the addon
  (`Loot/srdb.lua`, made from pfQuest's data by `scripts/make_srdb.py`).
- **Or import**: on raidres.fly.dev copy the export string, paste it in the
  **Soft-res** tab, **Import**. The tab lists who reserved what and who isn't
  in the raid.
- **Master looter**: open a corpse. The loot is listed in raid chat with who
  reserved each item, and the roll window shows **Roll** / **Raid roll** per item.
  - Reserved by as many players as there are copies (or fewer): they get it.
  - Reserved by more: only they `/roll`; SR+ is added; more reserves = more rolls.
  - Not reserved: `/roll` (MS) beats `/roll 99` (OS) beats `/roll 98` (TMOG).
  - Hard-reserved items are not rolled.
  - **+1 for main spec wins** (Soft-res > Loot Master Tools, off by default):
    an item won with an MS roll gives its winner +1 when it is given out
    (or at once, for an item rolled from your bags). Among MS rolls the
    fewest +1s wins, then the highest roll. **+1s** lists them: undo the
    last, change one, reset all. Everyone's addon keeps a copy, so if the
    master looter disconnects the next one (with BoW-EPGP) goes on from the
    same counts. Another raid zone, or six hours without a roll, starts them
    again.
  - The roll ends after the roll time ("Stopping rolls in 3, 2, 1") or when
    everyone has rolled. A tie for the last copy is rolled again by the tied
    players. Nobody rolled: **Raid roll** picks a random raider, or send it
    to the bank or the disenchanter (**Bank · Name**, **D/E · Name**).
  - **Award to Name** gives the item from the loot window.
  - With BoW-EPGP's loot window, the roll shows as a compact board next to
    it: the item, the countdown, the rolls and who hasn't rolled yet.
  - In the loot window: **Bank** on hard-reserved items, **D/E** once nobody
    rolled, a Bank / D/E part in **Give**, **Roll all, one by one** and
    **Bank / D/E the rest** (what nobody present reserved).
- **Raiders** get a roll popup for each roll: the item, a badge saying what
  the roll means for them (*You soft-reserved this · +10*, free roll, or can't
  roll), buttons for **MS** / **OS** / **TMOG** (or one **Roll** for
  soft-reservers and tied players), a countdown, and a live leaderboard: best
  roll first and lit, your row marked, the SR+ bonus split out (*88 = 78 +10*),
  and who may roll but hasn't yet. Then the winner. It needs BoW-EPGP on the raider's side; typing `/roll` still works.
- **Misspelled names**: a reservation made as "Zoe" counts for the raider
  "Zoë" when the names are close and the raider reserved nothing (matched by
  itself; a weaker likeness is only suggested). Fix one by hand on the
  Soft-res tab (*Reserved as* ... *counts for raider* ... **Match**, or
  **Unmatch**) or with `/bowepgp srmatch <reserved name> <raider>`.
- **Auto-loot** (master looter): items below the loot threshold that aren't
  bind-on-pickup or quest items, and items on the zone's list, go to you
  without asking. Reserved items never do. Hold Shift while opening a corpse
  to skip it. `/rfal add <item>`, `/rfal remove <item>`, `/rfal` to list.
- **Loot method** (raid leader): targeting a living boss turns master loot on;
  once its corpse is empty it goes back to group loot.
- Each of these can be turned off on the Soft-res tab.
- Slash commands (as in RollFor): `/rf <item> [2x] [seconds]`, `/rr <item>`
  (raid roll), `/fr` (finish now), `/cr` (cancel), `/rfal`.
- Rolled loot shows in the **Raid night** summary.

## Mains, alts and players from other guilds

Officers set these up in the **officer note**:

| Tag | On which character | Meaning |
|---|---|---|
| `{Mainname}` | the alt | This alt belongs to *Mainname*. With **Enable Alts** on, the alt bids with and earns for its main's EPGP (at the **Alts EP %**). |
| `{X:Name}` | a low-level "banker" alt in the guild | Holds the EPGP of *Name*, a main who is in another guild. |

An alt that wins on its main's points is announced as `Main(Alt)`.

Both can be set from **Standings → Alts**: type the alt and the main. If the
main is in the guild the alt gets `{Main}`; if not, the alt becomes the
banker for that main and gets `{X:Main}`.

**Change main** (same dialog, or `/bowepgp changemain <old> <new>`): when a
player makes another character their main, the new main takes over the EP and
GP, and the old main and its alts become alts of the new one. The new main
must not have points of its own. A backup is saved first; the move is two log
entries (EP and GP) that Undo takes back (the alt tags stay).

## For officers

Officers are ranks that can edit officer notes.

**Awarding**
- The window's **Points** tab: EP to the whole raid, EP/GP to one player.
  Guild config, decay and backups have their own tabs. (`/bowepgp` lists the
  slash commands, which all still work.)
- Raid-wide and boss-kill EP skip **offline** raid members by default (they are
  listed in officer chat). Turn off **Raid EP: online only** to include them.
- Award amounts are whole numbers; decimals are rounded (1.5 → 2).
- Every change is announced in officer chat as `[EPGP-AUDIT] ...`.
- **Standby**: add players who are ready to come but not in the raid (Points
  tab, or `/bowepgp standby Name`; **Add online** adds every online level 60
  main who isn't in the raid). With *Gets raid EP* on, every raid-wide
  EP award (boss kills included, on-time EP not) also goes to them; **Give EP
  to standby** pays them alone.
- **Alts** (Standings tab): type the alt and the main, **Link**; it writes
  `{Main}` into the alt's officer note. **Unlink** takes it out.

**EP/GP log and undo**
- Every EP and GP change is logged: who got it (alts and banker alts
  included), how much, for what (boss, item and spec, on time, manual) and which
  officer did it. Decay, reset, restore and import are logged too.
- The **EP/GP Log** tab (`/bowepgp log`, or Shift+Click the icon), newest
  first. Type a name in **Player** to see one player only; hover a row for the
  item or the list of players.
- **Undo** on a row takes it back (asks first; works for raid EP too, taking it
  back from everyone who got it). **Move** on an item's GP is for when the
  winner gave the item to someone else: the winner is refunded, the new owner
  is charged and the loot list is updated.
- `/bowepgp undo` – undo the newest award you made.
- Undo adds an opposite entry; nothing is deleted. If a decay ran in between,
  the full amount is still taken back (the confirmation warns you).
- The log is shared: each award is sent to the guild's addon users, and a
  client that was offline catches up on the last 14 days from an online
  officer when it logs in. Only entries from officers are accepted.

**Two officers at once, and checking the notes**
- If two officers change one player within the few seconds the roster takes
  to refresh, the second write could wipe out the first. BoW-EPGP checks
  each note it wrote once the roster catches up and puts a change that was
  written over back (once, said in officer chat).
- **Check notes** (Decay & Backups) compares everyone's officer note with the
  EP/GP log since the last decay, reset, restore or import, and lists who
  doesn't match.

**Decay, reset and backups**
- Decay asks for confirmation and warns if it already ran in the last 3 days.
- Before every decay, reset and restore, a copy of everyone's EP/GP is saved
  (the last 5 are kept). `/bowepgp backup` saves one now,
  `/bowepgp backups` lists them, `/bowepgp restore <n>` puts one back
  (asks first, and saves the current values before restoring).

**Boss and on-time EP**
- `/bowepgpboss auto | popup | now | test` – boss-kill EP from `Raid/BossAwards.lua`
  (edit that file for your amounts). `now` awards the boss you are targeting.
- `/bowepgpontime status | now | check | auto | reset | test` – on-time EP for
  raids planned in the RaidCalendar addon.

**Loot**
- Open bids (as master looter or raid leader) by posting the item link in
  raid chat or raid warning with a bid word, e.g. `[Item] MS/OS` or
  `[Item] bid`. Add `x2` for two copies (it is also detected from the open
  loot window). Lines with "roll" are ignored; "Random Roll [Item]" marks an
  item as rolled for, so it is not charged or sent to the bank.
- When the timer ends, the award window shows who gets each copy; **Award**
  master-loots it and only charges GP once the game confirms the give.
- Items nobody bids on go to the disenchanter or banker:
  `/deadd Name`, `/deremove Name`, `/delist`, `/banker Name` (`/banker clear`),
  `/nobid banker` or `/nobid de` (who gets unbid items first).
- Transmog: the TM winner gets the item first and must trade it on; pending
  trades are tracked (`/bowepgp trades`) and officers are alerted after 10 minutes.
- **Rehearse** alone, out of a raid: `/bowepgp rehearse [item]` (or the
  minimap menu). You are the master looter; a few guild members bid on their
  own and you bid in the window; then the award box (Award, Reopen, Cancel)
  and a free roll in the roll popup. Nothing is said in chat, sent to other
  addons, given or charged. `/bowepgp rehearse stop` ends it.
- Practise in a raid: `/bowepgp test [gp]`, `/bowepgp testbid ms Name`,
  `/bowepgp testend`, `/bowepgp testitem <itemId>`.
- `/bowepgp raidcheck` – who in the raid has BoW-EPGP, and which version.
- **Start of raid checklist** (Raid night tab, minimap menu, `/bowepgp
  checklist`): loot method, loot mode, soft-reserves, offline raiders,
  raiders outside the guild, standby, on-time and boss EP, pending trades and
  the addon check, in one list. At the end, the Raid night tab shows how the
  standings moved, and **Thank the raid** says the night in raid chat.
- **Item price and priority**: right-click an item on the Wishlist tab, or
  `/bowepgp item <item>` (dialog), `/bowepgp item <item> <GP or -> [note]`.
  The price replaces the price list's (it is not scaled by raid tier); `-`
  goes back to the list. Shared with the guild's addon users; a client that
  was offline gets what it missed from an online officer at login.

**Attendance**: raid nights with raid EP. Standby EP on a raid night counts as
being there. The boss log (kills, wipes, who was in the raid at each kill) is
kept by every client for 60 days.

**Guild settings** (raid tier, decay %, offspec %, minimum EP, alts, alts EP %)
are pushed to the whole guild when an officer changes them. Clients only accept
them from officers, and only if they are newer than what they already have.

## Animations

The window and dialogs fade and slide in, the gold line under the tabs slides
to the tab you pick, lists glide when you scroll, and buttons ease their
highlight. On the Standings tab a row whose EP/GP just changed glows green (PR
up) or red (PR down) while its numbers count to the new value. The bid window
slides down with a flash of the item's colour, and its border pulses red in
the last 5 seconds.

- **Toasts**: while the window is open, BoW-EPGP's messages also show for a few
  seconds in its bottom-right corner (they still go to chat).
- **You won**: when the raid announcement says you won an item, a banner with
  the item comes in at the top of the screen, in one of six styles (Classic,
  Glory, Minimal, Center stage, Blades of Wrynn (a royal blue war banner with
  the guild's lion logo, its blue flames burning), Raid warning; and if
  you like a celebration: confetti, gold coins, fireworks, stardust, snow,
  crossed blades, a blue fire burst, a lion's roar, item rain, a gem shower,
  a loot bag pop, rose petals, balloons, shooting stars, lightning, lanterns
  or a random one each time, light to heavy, in the item's colours if you
  like), with a sound
  (Settings tab: Legendary by default, Loot drop, the game's coin sounds and
  Jackpot, or your
  own `win.wav` in the addon's `Sounds` folder; `/bowepgp winsound off` mutes
  it). Click it to close it.
- **Minimap icon glow**: the icon glows while something needs you (pending
  trades for officers, a bid window you haven't answered, a new error); its
  tooltip says what. The tooltip's last change is green or red.
- The **Settings** tab turns each of these on or off for this character, sets
  the speed (slow, normal, fast), how long toasts and the banner stay, and the
  frame rate under which animations pause (15 FPS by default).
  `/bowepgp animations off` turns them all off.

## When something goes wrong

- `/bowepgp report <what happened>` (or **Report a problem** in the minimap
  menu, or **Copy report** in the Errors window) – one text with everything
  needed to fix it: versions, UI scale, your other addons, your settings, a
  fresh self-check and the errors. No names. Ctrl+C and send it.
- `/bowepgp errors` (or **Errors** in the minimap menu) – the last 20 Lua errors
  from BoW-EPGP, with where they happened, as text you can select and copy
  (Ctrl+C). Send that text instead of a screenshot. Errors are caught as they
  happen; BugSack or the game's error window still show them as usual.
- `/bowepgp selfcheck` – opens every tab and dialog of the window and the bid
  window, then reports errors, text that is cut off, and buttons that run past
  their window's edge or sit on top of each other. The result is also in the
  Errors window, to copy.

## Development

The offline tests load the real addon (and its Ace2 libraries) against a small
emulation of the WoW 1.12 API:

```sh
sudo apt-get install lua5.1   # once
sh tests/run.sh
```

GitHub Actions runs the same on every push and pull request.

To release: bump `## Version` in `BoW-EPGP.toc`, add a section to
`CHANGELOG.md`, then merge to `main`. The Release workflow sees a version
with no release yet, runs the tests, tags the commit (e.g. `v5.1`) and
publishes the zip with that version's changelog section as the notes. Pushing
a matching tag by hand still works too. Lua 5.1 is used
because it still has the Lua 5.0 functions the 1.12 client provides
(`table.getn`, `string.gfind`, ...); don't use Lua 5.1-only features such as
`#`, `%`, `select` or `string.match` in the addon.
