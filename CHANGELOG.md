# Changelog

## 5.1

Everyone in the guild should update: settings sync and bid windows from 5.0
and 5.1 clients do not fully work together.

**Fixes**
- A decimal EP/GP award (e.g. 1.5) could corrupt the officer note and reset
  that player to 0 EP / base GP. Awards are now rounded to whole numbers, and
  messages show the rounded amount.
- Two changes to the same player in quick succession (two items, or an award
  right before decay) could lose the first one.
- Any guild member could push guild settings (e.g. a 0% decay factor) or open,
  close and fill other raiders' bid windows. Both now need an officer / raid lead.
- The raid winner line showed PR 0.00 for alts and players from other guilds.
- A hand-edited GP of 0 no longer breaks PR and bid sorting.
- Raid-wide EP no longer stops halfway when a raider's info hasn't loaded.
- Your main is detected from your officer note in all menus.
- On-time EP: an officer who joins the raid later and becomes master looter no
  longer gets offered the same raid's on-time EP again.
- Legguards of the Fallen Crusader had the wrong item ID in the price list
  (the Bulwark's), so they had no GP price. Duplicate price entries removed.
- Upper Karazhan (T3.5) prices now follow the raid progress setting like T3.
- Standings import crashed when a pasted name was not in the guild; it now
  reports those names, and saves a backup before importing.
- Players from other guilds ignore standings lists that look fake (unknown
  classes, impossible EP/GP) and keep their last saved list.
- On-time EP now counts raiders in the zones and dungeons around the raid
  (e.g. UBRS for a fire resistance buff before MC/BWL, BRD, Burning Steppes,
  Searing Gorge); they used to miss out.
- A long officer note no longer pushes the end of the {EP:GP} block past the
  31-character limit once EP reaches six digits.
- The "·" in the on-time EP summary showed as a broken character.

**New**
- **Soft-reserve raids built in (replaces RollFor)**: soft-reserve mode by
  zone (ZG, AQ20, Lower Kara) turns EPGP loot handling off; raidres.fly.dev
  import; roll window for the master looter; SR / SR+ / free rolls (MS > OS >
  TMOG), ties, raid roll, award from the loot window; `/rf`, `/rr`, `/fr`, `/cr`.
  Raiders get a roll popup with MS / OS / TMOG buttons, the rolls and the
  winner. Misspelled reserve names are matched to raiders (auto, or by hand:
  `/bowepgp srmatch`). Auto-loot of trash and listed items (`/rfal`), master
  loot on targeting a boss, group loot once its corpse is empty.
- Attendance on Standings: raid nights with raid EP, of the last 10 in the log.
- EP/GP Log: *Loot only* filter; raiders get **My loot** in the minimap menu.
- Bid window: `won N` next to bidders who already won items tonight, and the
  award box says so.
- **Raid night** tab: a copyable summary of a night (EP awards, loot and GP,
  who missed on-time EP).
- **Standby** list on the Points tab: gets raid EP too (optional), or EP on its own.
- **Alts** dialog: link an alt to its main without editing officer notes,
  or make a low-level guild alt hold the points of a main in another guild
  (`{X:Main}`).
- **Wishlist** tab: raiders list the items they want; the bid window and the
  master looter's bid list show it. `/bowepgp want <item>`.
- The window's dropdowns and right-click menus are drawn in its own style
  (with or without pfUI) and close when clicked again; tabs no longer stay
  lit after the mouse leaves them; the close button matches the bid window's;
  lists never run past the bottom of the window.
- The bid and roll windows' countdown is a glowing bar.
- **Raid addon check** (Raid night tab, minimap menu, `/bowepgp raidcheck`):
  who in the raid has BoW-EPGP, which version, and who has none.
- **Rehearsal** (`/bowepgp rehearse [item]`, minimap menu): an officer plays
  master looter alone, out of a raid, through a bid with fake bidders from the
  guild, the award box and the roll popup. Nothing is said in chat or charged.
- Bid window: who won the item before and when ("Last won by X, 2 weeks ago ·
  3 in the guild"), what you wear in that slot, and *below min EP* next to
  bidders under the minimum EP.
- Soft-res tab: warns when the import is for a different raid, lists raiders
  who reserved nothing, and **Remind** whispers them.
- **Decay preview** (Decay & Backups): everyone's EP, GP and PR after the next
  decay, flagging who would fall below the minimum EP.
- **Note space** (Decay & Backups): officer notes close to the 31-character limit.
- **Attendance report** (Raid night tab, in the night list): nights attended
  and who missed the last 3, ready to paste into Discord.
- Standings: click a column header to sort (by attendance too).
- Standby: **Add online** adds the online level 60 mains who aren't in the raid.
- Settings: **Check officers** shows which officers' guild settings match yours.
- The window remembers its last tab, the Standings class filter and sort.
- Soft-reserve import reads the export even with other text left in the box,
  and clicking the box selects its text so a paste replaces it.
- Redesigned bid window in the main window's style: the item with its icon,
  the costs on each bid button, a countdown bar, bidders grouped MS / FLEX /
  OS / TM with your row highlighted and your place in line, and for the
  master looter an award box naming the winner, the GP and who is next.
- The BoW-EPGP window: one window with tabs (Standings, Points, EP/GP Log,
  Loot, Settings, Decay & Backups) instead of the long minimap drop-down and
  the separate list windows. Raiders see Standings and the EP/GP Log.
- Minimap icon: click opens the window, Shift+Click the EP/GP Log, right-click
  a short menu; the tooltip shows your EP, GP, PR and place in the raid.
  `/bowepgp window`, `/bowepgp minimap`.
- EP/GP log: every EP and GP change with who got it, how much, for what and by
  which officer. `/bowepgp history [name]` for anyone, `/bowepgp log` window
  for officers, shared between officers' clients (with catch-up on login).
- Undo any EP/GP award from the log (raid EP is taken back from everyone), or
  move an item's GP to the player who really ended up with it.
  `/bowepgp undo` undoes your last award.

**Changes**
- Officers (ranks that can edit officer notes) can change and push guild
  settings, not just the Guild Master; the newest change wins.
- Minimum EP is applied when picking a winner: bidders at or above it win first.
- The bid window lists bidders by priority (MS, FLEX, OS, TM), highest PR first.
- An alt winning on its main's points is announced as `Main(Alt)`.
- Raid-wide and boss-kill EP skip offline raiders by default (option
  "Raid EP: online only").
- Decay asks for confirmation and warns if it already ran in the last 3 days.
- A backup of everyone's EP/GP is saved before every decay, reset and restore:
  `/bowepgp backup`, `/bowepgp backups`, `/bowepgp restore <n>`.

**Behind the scenes**
- Offline test suite (`sh tests/run.sh`) run by GitHub Actions on every push;
  tagged releases get a ready-to-install zip.
- BoW-EPGP.lua split into smaller files; dead and duplicated code removed
  (including the unused `reserves.lua`).
- Boss-kill EP has tests: loot hand-out, duplicates, multi-boss and hard mode.
