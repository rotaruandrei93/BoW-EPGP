# Changelog

## 6.2.4

- ForeverUI look: the bid window has a title bar with a close button, as the loot window. It only hides the window: a bid you made stands, and */bowepgp bid* brings the window back.

## 6.2.3

- ForeverUI look: **all the Modern look's animations**. Windows fade and slide in, lists glide, buttons shine and flash, bars grow, the podium lives, the bid window's bronze flashes in the item's colour and pulses red in the last seconds. *Settings > Animations* is there too, to switch any of them off. The Blizzard look stays still.
- Soft-reserve raids, **master loot goes on before the boss is pulled**: the server doesn't allow changing the loot method in combat. The raid leader's addon now switches as soon as anyone in the raid targets the boss, or the leader points at it, not only when the leader targets it. Going back to group loot waits for the end of a fight too. If a boss was pulled on group loot, the leader is told.
- ForeverUI look: the bid window's dragon and the countdown's art are back with the newest ForeverUI, which no longer has the two files 6.2.2 used. They are drawn from pictures ForeverUI itself uses now, and if one is ever missing, the game's own art takes its place.
- ForeverUI look: in the bid window the item and the bidders are in two boxes of their own, dark and sunken as the loot window's list; all three have ForeverUI's bronze border.
- ForeverUI look: the loot window's "..." is a square button with an arrow, matching the close button beside it.

## 6.2.2

- ForeverUI look: the bid window is the classic roll frame again, made of ForeverUI's own art: its bronze dragon curled round the item, the item on its loot card in the item's colour with its rarity in the corner, red buttons in a bronze rim, and its cast bar as the countdown (red in the last seconds).
- ForeverUI look: the loot and roll windows have the same bronze-rimmed buttons, and every countdown bar is ForeverUI's cast bar.
- ForeverUI look: the main window's title is on the same plate as the Main Menu's, with a diamond at each corner.

## 6.2.1
- **One soft-reserve is good for one item.** When the same item drops again in a raid (from another boss, or twice from one), whoever already got theirs is out:
  - one player reserved it: the first is theirs, the second is a free roll;
  - two did: they roll for the first, and the other one gets the second. Three did: the two left roll for it;
  - reserved twice by the same player counts for two;
  - it is used up when the player receives the item, rolled for or simply given. The raid is told why they are out, and the Give menu shows *SR, got one*;
  - the list goes to every raider's addon, so another master looter goes on from it. It starts again in another raid, with another sheet, or after six hours without loot.
- **Soft-Res, choosing items**: each boss has its own heading with a line under it, in every look.
- **ForeverUI look**, from how it came out in the game:
  - the name's plate sits in the middle of the title bar, not above it;
  - the title bar no longer shows under that plate, and no dark triangles stand out at the frames' cut corners;
  - the tabs, under the window and over a list, all have the same gap between them and the same room round their names, and the names are in their middle;
  - the tabs over a list (In the Raid, Guild, Alts) stand on the list, with no gap;
  - the column heads' line and dividers are bronze, not grey.

## 6.2.0
- **New: a ForeverUI look**, for those who play with the [ForeverUI](https://github.com/rotaruandrei93/ForeverUI-Turtle) addon. Settings → Windows & Text → **Look** → **ForeverUI**, then **Reload Now**:
  - its bronze frame and title bar on every window, its tabs, side buttons, dropdowns, menus, tick boxes, sliders, scroll bars, close button and icon slots, on its stone and marble;
  - laid out as the Blizzard look, with the game's red buttons, which ForeverUI keeps too;
  - the pictures come from your own ForeverUI folder; none are shipped with BoW-EPGP. The choice shows only while ForeverUI is loaded. If you turn ForeverUI off later, you get the Blizzard look until it is back.
- **Blizzard look**: the name on the bid and roll windows sits in the middle of the title bar, not on its lower line.
- **Exit the game completely and start it again after this update.** `/reload` is not enough: this version has new files, and the game only finds those when it starts.
- **Easier to maintain**: the two biggest files are now 27 smaller ones, each for one part of the addon. Nothing looks or works differently.
- If part of the addon didn't load, the message at login now says to restart the game first.

## 6.1.2
- **Rankings: DPS and HPS on Bosses + Trash and Trash now match Chronicle's page** (needs the new WrynnPost). They are over the whole time of the fights won. Before, they read too high: the time was the longest any one player was in combat, and on Trash each player's own. The addon asks WrynnPost for the raids it already has again, so those are put right too.
- **A raid uploaded to Chronicle by several people**: WrynnPost now takes the log with the most boss kills, then the one made with the newest Chronicle Companion, Nampower and SuperWoW.

## 6.1.1
- **BoW-EPGP's loot window, on or off, is easier to find**: it is now the first setting on Settings → Loot, for raiders and the master looter alike. Turn it off to loot with the game's own window, or pfUI's.

## 6.1.0
- **New: main spec +1 in soft-reserve raids**, as in RollFor. Turn on **+1 for Main Spec Wins** on Soft-Res → Loot Master Tools (off by default; like the rest of that page, it works while you are the master looter):
  - whoever is given an item they won with an MS roll gets +1. On later MS rolls the fewest +1s wins, then the highest roll. Soft-reserve, OS, TMOG and raid-roll wins don't count, and soft-reserves still go first;
  - the raid is told: at the start of the roll, on the roll window and the raiders' popup (*MS +1*), and when a lower roll wins (*Alice wins with a 45, ahead of Bob's 90 (+1)*);
  - **+1s** beside the tick (and **Main Spec +1s** in the loot window's "..." menu) shows who has how many: undo the last one, change a raider's by hand, or reset everyone;
  - every raider's addon keeps a copy of the counts. If the master looter disconnects, the next one goes on from the same counts, with +1 already on; when the first comes back, they get the newer counts;
  - the counts stay through a reload or a disconnect, and start again in another raid or after six hours without a roll.
- **Qiraji Lord's Insignia and Ancient Qiraji Artifact**: the loot window treats them as one for everyone: **Take** clicks your own off the corpse, for the master looter too, and confirms the bind. They are no longer offered for bids, rolls or Give.

## 6.0.0
- **New: a Blizzard look.** Settings → Windows & Text → **Look**: **Modern** (the addon's own look, as before) or **Blizzard**, for those who prefer the classic UI:
  - an iron frame on every window, popup and menu (the drop-down menus, the minimap menu, the soft-reserve prompts, the vault template), on the stone: a silver band with cut corners and rivets where bars meet it, Turtle WoW's own metal frame, cut from its character sheet's pictures (its silver line and cut corners, its title bar, the close button's box), so the windows match the game's; our own drawing of it with sepgp_ownFrame set; the tooltip border on cards and inputs; a lone close button in a small iron frame;
  - its red panel buttons, drawn in three like the game's own (the rounded ends never stretch), with room for their text, the pressed and disabled states and the glow on hover;
  - its tick boxes, dropdown arrow and close button, and no rounded corners;
  - the game's gold for headings and the selected tab (the accent colour only applies to the Modern look), and no pfUI skin.
  - laid out like the game's own windows: the name on the dialog header at the top, the menus as tabs under the window (as the auction house), the side menu as the game's category list with the picked one on a gold bar, and page icons in action-button slots;
  - the game's scroll bars (arrows and knob), options sliders, status bars and close buttons, in every window: the bid window, the roll popup, the loot window, the "You Won" banner and the Settings preview too;
  - solid windows on the game's textured stone background (as the quest log and the options window), laid tile by tile, whatever the see-through setting;
  - no animations: things appear at once, as the game's windows do. The "You Won" banner still plays its own.
  - the Settings preview has no close button (in either look): hide or show it from Settings' "..." menu;
  - only the Settings that do something in it: no Colours, Animations or Docking sections (it keeps the game's colours and solid windows, and the bid window isn't docked in a pfUI chat panel).
  - the main window: the iron frame round it; a title band across the top, closed off by an iron bar, the guild and version on its left, who you are on its right, the close button (the game's X) in a section of its own at its end behind an iron bar; the name on a plate of its own in the middle, standing over the frame's top edge; the footer on a band of its own under an iron bar. The loot window, the bid window and the roll popup have the same title band ("..." just before the close button's section); texts and buttons near any window's edge are moved in clear of the frame; the header shows the version alone;
  - its own stone background, drawn for the addon (dark and rocky, tiled without seams), since not every client has the game's;
  - the tabs under the window sit close together from its left corner, flush under its border; the picked one doesn't light up on hover;
  - the switches (In the Raid / Guild / Alts) and the Rankings tabs (Damage, Healing, Tanks, Consumes, Records) are the game's small tabs, as the Friends list's Friends / Ignore: the picked one open, its name white (on Standings they stand on the list's column heads, as the Friends list's, your own row under the list); the side menu is one sunken box down the whole left side, the figure (Next Raid) at its foot; the side menus are the auction house's filter buttons, the picked one on the gold bar, in their sunken box (and the summary under them); list headers are the Who list's column tabs at their own size (24 high, the names centred in them, dark inside), forming the list's top: the list's box starts at their foot, the first from its left side, the last to its right edge over the scroll bar, with the yellow sort arrow, the first one covering the place numbers, the rows a little lower under them;
  - dropdowns are the game's own, with its arrow button; filters stand on the window's stone with no box round them; "..." sits in the middle of its button;
  - the loot window looks like the game's loot window: solid on the stone, the title centred in its bar, each name plate running across its row under the buttons (no empty column), Take the Rest and Call Bids on All at either side, the names without brackets, the skull portrait in a round rim over its top-left corner, each item in its slot, its name on the loot name plate, the slot lit on hover, with Give and Call Bids beside it;
  - the bid window is the game's group loot roll frame: one item, shown once the master looter calls bids on it, in the game's gold border (a size smaller than its own, so it stays sharp) with the dragon over its left side; its icon in a slot, its name (in its colour) and the costs under it centred on the icon, on a name plate across the window, then your bid and place; MS, FLEX, OS, TM and PASS as the game's buttons in a row, your bid held down (click another to change it, PASS closes it); the countdown along the bottom in the skill bar's frame, the seconds on it. The master looter's award box still opens in the full window;
  - the Rankings ability card (on hover) is the game's tooltip: dark, its grey border, the column heads over a gold rule;
  - the roll popup: the name in the game's gold, the countdown bar inside the border; the Rankings bars and the timer bars are the game's status bar, without gloss or glow; toasts are the game's tooltip;
  - lists and panels sunk into the window, as the auction house's: on a much darker stone of their own (the rows read clearly), a deeper shadow inside their top and left edges; Settings' sections, which have no panel of their own, no longer leave a dark corner and stray lines;
  - list highlights stay inside their box, and texts keep clear of the thick border;
  - menus (the dropdowns and the minimap menu) are the game's own: black in a thin grey border, 16 px rows, its hover glow;
  - the tick boxes are the game's own with their label beside them; the Census bars are the game's status bar;
  - Settings' preview always shows (hiding it left an empty box);
  - the Resets cards: grey borders, the game's status bars; the loot window's item rows on a plain dark band; the bid window's dragon clear of its buttons; the Settings side menu as big as the other pages'; the stone drawn at twice the resolution;
  - the title bar's texts (the main window's, the loot window's, the bid window's and the roll popup's) always show over its art.
  - every box laid on the window (side menus, lists, cards, the Resets cards, Settings' sections) is sunk into it, with a deep shadow inside its edges and a light rim on its bottom and right, on the same dark stone as the loot window's rows;
  - the loot window's rows in one sunken box with fine grooves between them, the names centred on their row, the skull on a solid black disc in Turtle's own ring;
  - the roll popup lists every bid (name, bid and PR, rows shaded every other one, the winner in gold), the countdown bar fixed under the buttons, the name plate in the game's three pieces;
  - the Rankings link and EP check popups are the game's dialog; the menus are nearly solid with the game's scroll knob and a groove as divider; dividers between every list column head; tab glows centred; Settings' side menu as wide and as tall as the other pages'; a little room under a list's last row and its scroll bar inside the box;
  - on Rankings, the light behind the podium's winner turns slowly (the only animation in this look besides the "You Won" banner).
- The bid window preview in Settings has made-up raiders bidding during the countdown; click a bid and you join them.

  It uses the textures already in the game client, so nothing of Blizzard's is shipped with the addon. The look applies after a reload: click **Reload Now** under it, or type `/reload`.
- **Raid Night → After is now an overview instead of plain text:**
  - Four tiles at the top: bosses killed (and wipes), EP per raider, loot and GP, and players (who left early or missed on-time EP).
  - The bosses in order, each with its wipes as red marks, Killed or Not Killed, and who left early.
  - The EP awards, with undone ones greyed out.
  - The loot with item icons, who got it, the spec and the GP. Hover a row for the item; Shift-click puts it in chat.
  - On the latest night, the standings after tonight, in two columns: PR, how far each player moved, EP and GP.
  - The text for Discord is still one click away: the **Overview / Text** switch on the bar. The attendance and loot reports stay as text.
- Rounded corners on every button, card, box, input and menu, as in the mockups. The corners use the addon's own textures and follow the theme and accent colours. The outline is always one screen pixel wide, so it stays visible on a scaled-down UI.
- Settings → Colours: each preset sits on a light plate, and a dark preset fades from its true colour at the bottom to a brighter version of the same hue at the top, so the dark background colours are easy to tell apart. Black stays black. The one picked sits on the accent colour. The swatches on Background, Border and Accent have a light rim too.
- The minimap menu takes the accent colour too: its border, headings, the highlighted row and the arrows.
- The minimap menu by the right edge of the screen opens its submenus to the left. Its rows now mirror that: the arrows are on the left, pointing where the submenu opens, and the icons are on the right.
- The sliding fill in every view switch is full height again. The rounded edge had been drawn over the top and bottom of it, which made it look thin. Icon holders and the Calendar tiles' glow were affected the same way and are fixed too.
- Settings pages: the stray corner by the page icon and the short line on the right are gone. They were the rounded corners of a section that has no box of its own.
- More parts take the accent colour:
  - the dividers inside the view switches;
  - every page's title;
  - the Rankings tabs, their sliding line, the Wipes tick and the Refresh arrow;
  - "Guild Vault" in the guild bank;
  - the PR bars and the weekly trend on Standings;
  - the ticks and headings in dropdown menus;
  - your row on a soft-reserve sheet;
  - the zone's resistance column on Raid Prep.
- Page heads: the view switch sits closer to the title. Find, "...", Search and Thank the Raid sit on the same line as the switch, on every page.
- Loot window: the icons of small rows (Lava Core, Elemental Fire, coins) are a size smaller, so rows that follow each other no longer touch.
- The ticks take the accent colour from Settings → Look, as buttons and headings do, and change with it at once. This covers the boxes, Group by Class and the ticks in menus.
- Rankings fixes:
  - The gold line under Damage / Healing / Tanks / Consumes / Records always ends under the tab you picked. It could stop between two tabs before.
  - On Guild · 30 Days, the tile headings no longer run into the numbers: "Average DPS", "Best Fight", "Boss Kills".
  - On Consumes for Guild or You, the empty bar is gone. The two lists move up and use the room.
- Rankings → Tanks gets what Damage and Healing got in 5.8.30:
  - The same fight menu: Bosses + Trash, Bosses, Trash, then each boss, and the bosses wiped on but never killed. Picking a boss shows only its tanks.
  - The **Wipes** tick: each wipe's tanking counts too, scored against wipes on the same boss (boss kills' scores stay as they were). In the list, each wipe sits under its boss ("Wipe 2 · 1:00").
  - The **pull picker** on a boss: All Pulls, the Kill, or one wipe on its own.
  - Clicking a wipe's row opens Damage on that wipe.
- Wipes stay off the 30-day guild tank board, which is boss kills only.
- A boss opened from elsewhere stays picked when you switch to Tanks.
- A tidier Rankings page:
  - Top row: Last Raids / Guild · 30 Days / You on the left as one joined control; Damage, Healing, Tanks, Consumes and Records on the right as underlined tabs.
  - Under it, a bar with what you're looking at as a path: **Raid > Fight > Pull**, each picker as wide as its text, then **Wipes**, now a box like the pickers.
  - The class picker sits at the bar's right end (beside the views on Guild · 30 Days).
  - Chronicle Link, Check EP and Consumes Check moved into a **"..."** menu at the bar's right end.
  - Refresh is now a small arrow after "updated ... ago" at the bottom; hover it for its name.
  - No more overlapping with a bigger Text Size or a wider font (pfUI and the like): the tabs close up and get smaller when they need the room, the bar's pickers cut their text short rather than run off, and the class picker no longer covers the Damage tab.
- **Guild → Guild bank**: Bank alts and Vault are now one page. Each item is listed once with its total and a **Where** column ("Guild vault 40, Bankyalt 60"). The menu at the bottom shows everything, only the vault, or one bank alt. **Ask for it** goes to the place you picked, or else to the one holding the most (the vault: the officers). The gold card adds the vault's gold to the bank alts'.
- **A new look, the same on every page.** Each page now starts with a head: its icon, its name and a grey line saying what's there, with **Find** and a **"..."** menu on the right. Under it, a bar with the page's filters; at the bottom, a strip with what you can do, the main button in gold on the right.
  - Views of one page are one joined switch on the head (Standings: Raid / Guild / Alts; Guild bank: Items / Requests / Boards / Templates; Raid Night: Before / After; Guild Config: Settings / Decay).
  - Less used buttons moved into "...". Ones that can't be undone are red there and ask "Sure? Click again" first.
  - EP/GP Log: click a row, then Undo or Move to Another Player in the strip.
  - **Settings**: the sections are a side menu now, in groups (Look, Raid Night, Pages, Other). Back to Defaults is in "...".
  - **Soft-Res**: Sheet / Loot Master Tools is one switch. Loot Master Tools is three cards (How Loot Goes Out, Automatic, Import) plus Names That Didn't Match. What each tick does hasn't changed.
- **The loot window shows everything.** Every item in the corpse has its own row, greens, mats and coins included (no more "below the bid line"):
  - Blues and up: **Give** and **Call Bids**.
  - Greens, mats and coins: **Take** (and Give to someone).
  - **Take the Rest (N)** and **Call Bids on All, One by One** sit at the bottom.
  - "..." has Bank / D/E the Rest, Set the Disenchanter, Set the Bank, Soft-Reserves and Loot Settings.
  - The shortcuts (Alt+click, Shift+click, Ctrl+click) are on each item's tooltip.
- The **bid window's** buttons and the **roll popup's** are one joined switch; your bid fills in its colour.
- The roll board under the loot window: your own roll is one switch, then Cancel and a gold Finish Now.
- Soft-reserve prompts: the plain answer first, the gold one last.
- **Animations** (off with Settings > Animations, as before):
  - Rows come in one after another.
  - Switches slide to the one you pick.
  - Gold buttons shine when they become usable.
  - "..." menus drop open.
  - The loot window's rows slide in; an item handed out washes green and greys.
  - Prompts drop in from the top.
- Needs WrynnPost 5.8.31 for the wipes' tanks. Raids from an older WrynnPost are asked for again.
- **Rankings**: Last Raids / Guild · 30 Days / You is the same sliding switch as on Standings, and the gold line under Damage / Healing / Tanks / Consumes / Records slides to the tab you pick.
- Raid Night (Before / After), Guild Config (Settings / Decay & Backups) and Soft-Res (Sheet / Loot Master Tools): the switch's gold now slides to the view you pick, as on the other pages.
- Every tick box has the new look, the one from Rankings' Wipes: a small amber square with a gold tick that pops in. The ones on a page's bar or head (Standings' Group by Class, Census' Level 60 Only) sit in a box like the pickers. Menus' ticks match.
- A long menu (Rankings' raid list, say) is one column that scrolls with the mouse wheel, a thin bar on its right showing where you are, and it opens on the entry picked, instead of two columns side by side.
- Page animations are quicker (a page is whole in about half a second), and switching views on one page no longer fades the whole page.
- **Settings**: the second column starts a little further left, so the menus with their buttons (Share: Copy) and the sliders with their values (Docking: "100% of its width") end inside the card.
- **Resets → Edge of Madness** (Eversong Wilds): each boss stays 12 days (four Zul'Gurub resets), in the order Gri'lek > Wushoolay > Hazza'rah > Renataki. The old 14-day count said Renataki while Gri'lek was up. This follows the timings in prodigeomix's TurtleCalendar. Other realms keep 14 days.
  - Target or mouse over one of the four in Zul'Gurub and the card corrects itself (SEEN), and your guild's BoW-EPGP corrects too.
  - Officers: click the card to say which boss is up now (SET).

- Calendar → Resets: a raid's countdown ("13h 20m") now fits beside its lockout tag instead of being cut off.
- More of the window follows the accent colour: the Resets headings, countdowns and raid bars; the column headings and sort arrows on every list; the headings on the Rankings, AH Prices, Census, Calendar, Raid Night and award-box cards.
- Loot window: every item's icon is the same, larger size now, so the icons line up in one column; the short rows (reagents, coins) are a little taller to fit it.
- Bid window: the MS, FLEX, OS, TM and PASS buttons are fully in their colours again: a coloured edge and a fill tinted with the colour. Your bid fills in deeper, with a brighter edge. A small gap now separates the buttons, so each rounded edge shows whole.

- The addon's files are sorted into folders (Core, Loot, Raid, Guild, UI and Skins) instead of 70 files side by side. **When updating, delete the old `BoW-EPGP` folder first**: copying over it leaves the old loose files behind. They don't load, but they clutter the folder.

- Raid Night (Before / After) and Guild Config (Settings / Decay & Backups): the switch's fill always slides to the view picked now. It used to jump there when the mouse left the button mid-slide or the page refreshed, and on the first visit to a view in a session.

- Standings: your pinned row reaches the right edge of the list now, instead of stopping short of it.

- Calendar: Late, Maybe, Bench and Absent work again. They were refused by Raid-Helper with "Invalid Spec Name", because they went without a spec. A role remembered from another kind of raid, one this raid doesn't offer, now asks you to pick your role again instead of failing on Discord's side.
- The accent colour now also covers the dropdown arrows, the loot window's Give arrow, the Calendar's "more below" arrow, the toasts' stripe and edge, the raid name under Next Raid in the side menu, the raid's title on the Calendar, and the hover colour of every button and tab (it lightens toward the accent instead of a fixed brown), the edge and dividers of the "..." and other pop-up menus, and the Settings preview's title and button.
- Fixes: the minimap tooltip's PR bar showed "|r" codes; opening Settings no longer makes the window taller; the Calendar's "You" column had room for one letter.

## 5.8.30
- Rankings → Last Raids: the fight menu starts with **Bosses + Trash**, then Bosses and Trash, then the bosses.
- **Wipes** is now a tick beside the fight menu, not in it. It shows how many wipes the fight on screen had: the boss's own on a boss, the raid's on Bosses and Bosses + Trash. It doesn't show on Trash.
- Bosses you wiped on but never killed (C'Thun, say) are in the fight menu now, marked "(not killed)". Picking one shows what everyone did over those wipes.
- A new **pull picker** beside the tick, on a boss with wipes: All Pulls, the Kill, or one wipe on its own ("Wipe 2 · 1:00"). On a boss never killed: All Wipes or one wipe. Hovering a player shows their abilities for that pull.
- The time in combat moved to the top right of the list.
- Needs WrynnPost 5.8.30 for one wipe on its own and each wipe's time. Raids from an older WrynnPost are asked for again.

## 5.8.29
- Rankings → Last Raids: an **Include Wipes** tick at the bottom of the fight menu, as on Chronicle (Damage and Healing).
  - With it on, a boss's number is everything a player did on the kill and the wipes, over the time of both. On Bosses, that includes bosses wiped on but never killed.
  - The menu shows how many wipes the raid had. Your choice is kept.
  - The kills' numbers are Chronicle's own; the wipes' come from the log (Chronicle ranks kills only). Scores stay the kills'.
  - Hovering a player shows their abilities with the wipes too.
- The fight menu has dividers: one between Bosses / Bosses + Trash / Trash and the bosses, one before Include Wipes.
- "All Bosses" is now "Bosses". The page opens on **Bosses + Trash** (just Bosses for a raid with no trash data) and keeps your choice as you change raids.
- Needs WrynnPost 5.8.29 for the wipes. Raids from an older WrynnPost are asked for again; until then the tick doesn't show.

## 5.8.28
- Tanks on Trash: only the raid's boss tanks count. Trash often turns on a damage dealer or a healer for long enough to look like tanking, so a DPS warrior could top the Bosses + Trash podium. This works on raids you already have, with no new WrynnPost needed. WrynnPost 5.8.28 also leaves them out of its trash numbers (aggro lost, the others' top threat).

## 5.8.27
- Rankings → Tanks: the same choice, **All Bosses**, **Bosses + Trash** or **Trash**, next to the raid.
  - Trash is all the raid's trash fights together, as one fight: each tank's swings taken, avoided, threat and damage a second.
  - Its tank score is measured against other raids' trash only.
  - Boss scores and the guild's 30-day tank board stay bosses only, as before.
- Damage and Healing: hovering a player on Bosses + Trash or Trash shows their abilities too. Each ability's share comes from the log, and its per-second number is scaled to match the meter (Chronicle counts each player's own time in trash).
- On Damage and Healing, Trash and Bosses + Trash now show a top tank too.
- Needs WrynnPost 5.8.27. Raids from an older WrynnPost are asked for again.

## 5.8.26
- Rankings → Last Raids: the fight menu has **All Bosses** (what Whole Raid was), **Bosses + Trash** and **Trash**, above the bosses. Damage and Healing both follow it.
  - Trash is each player's damage or healing over their own time in trash, as Chronicle counts it.
  - Bosses + Trash is everything they did over the bosses' time and the trash's together.
  - Trash has no scores (Chronicle scores bosses only) and no tanks; hovering a player shows details on the bosses and single bosses only.
- The trash comes from WrynnPost 5.8.26. Raids from an older WrynnPost are asked for again, and until then the menu shows only All Bosses and the bosses.

## 5.8.25
- Consumes: icons for Turtle WoW's own consumables too: Concoction of the Dreamwater, Arcane Giant and Emerald Mongoose, Blackroot Brew, Elixir of Greater Nature Power and Potion of Quickness. Every item WrynnPost reports now has an icon.
- Consumes: Elixir of Rapid Growth is counted (with WrynnPost 5.8.25); the Rapid Deterioration after it is not. Raids WrynnPost read before are asked for once more when you look at them.

## 5.8.24
- Consumes: every row has its own icon. The Greater Protection Potions had none (their names weren't in the icon list), and potions your game hasn't seen yet, like Healing Potion and Limited Invulnerability Potion, got a plain red potion. Icons now come from the game when it knows the item, and from a list by name when it doesn't.

## 5.8.23
- Consumes: protection potions show up (with WrynnPost 5.8.23). Greater Nature, Shadow, Fire, Frost, Arcane and Holy Protection Potions were never counted: Chronicle's log names their buffs with a space after ("Nature Protection "), so the bot never matched them. It now reads them by their spell, and a priest's Shadow Protection buff is no longer taken for a potion.
- A raid's consumables kept from an older WrynnPost are asked for once more when you look at them, so last raids get the potions too.

## 5.8.22
- Officer > Raid Prep: Undo C'Thun. Everyone goes back to the group they were in before C'Thun Groups (players who joined since stay where they are), and the 8 C'Thun marks come off (a mark someone changed since is left alone). Raid leader or assistant.

## 5.8.21
- Rankings, Whole Raid: worked out as Chronicle does: a player's damage (or healing) on all the bosses over all the bosses' time. A boss they missed or did nothing on counts as nothing; before, it was left out of their average, so someone out for the longest fight came out on top.
- Who counts as a healer is decided over the whole raid, not boss by boss: a feral who healed a little more than they hit on one boss no longer drops off that boss's damage (or out of the raid's average).

## 5.8.20
- Officer > Raid Prep: a C'Thun Groups button next to Sort Groups. It sorts the raid so every group is alike, for one group per spot around C'Thun: healers first, then tanks, melee and ranged, each spread evenly over all the groups. All 8 spots are used however many came: a short raid gets groups of 1 or 2. Roles come from the sign-ups, else the class (like Sort Groups). Raid leader or assistant.
- C'Thun Groups also marks each group's biggest DPS (Chronicle's 30-day damage board; tanks and healers never) with the group's mark from the usual C'Thun map: 1 Skull, 2 Cross, 3 Square, 4 Moon, 5 Triangle, 6 Diamond, 7 Circle, 8 Star. With no DPS known for a group, one of its damage dealers is marked (melee first); a group of only a healer marks the healer, so every spot has its mark. Chat says who got which mark.
- Loot window for raiders (someone else master-loots): Take all takes what the game lets a raider take: coins, anything under the loot threshold (bind-on-pickup whites included, confirmed for you) and quest items (one for everyone). It no longer tries the master looter's greens.
- Take all writes what it did with each slot to the debug log, so the problem report shows why a corpse wouldn't loot.
- A raider's quest items are listed with Take all, not as items to bid on.
- Raiders can click an item in the loot window to take it, as on the game's window.
- When the game's window does open (something it wouldn't hand over), a looted item's icon goes from it. With pfUI or another loot addon the game's window got no loot updates of its own and kept showing what you had looted.

## 5.8.19
- Soft-reserve sheets only speak up in their own raid. Inside a raid (Molten Core, say), another raid's sheet (Zul'Gurub) no longer shows the "you haven't soft-reserved" reminder, asks to let late joiners pick, goes over raid chat or locks on the first pull. Outside any raid, a sheet counts from 3 hours after its raid started (was 12) to 12 hours before.

## 5.8.18
- The Undo / Trade to bar at the top of the screen is gone, with its setting and the "Undo the last give" menu entry. A give is put right on the History page: Undo or Move on its GP charge.
- History > Undo on an item's GP charge now also takes the item off the loot history (Move already moved it to the new player).

## 5.8.17
- Undo / Trade to are no longer in the loot window: the given row just says who got it, greyed, as before. After each give, the small bar at the top of the screen offers Undo / Trade to for 2 minutes, with the loot window open or closed. The game's 10-minute trade window is tracked as before.
- The Last Give strip at the bottom of the loot window is gone.
- The bid countdown bars on the rows move smoothly, every frame (they went in steps).

## 5.8.16
- Settings > Preview loot window shows Undo / Trade to on the given sample and the Last Give strip at the bottom (its buttons do nothing, like the rest of the preview).
- Fix: Settings > Preview loot window threw "lootwindow.lua:907: bad argument #1 to 'getn'" (over and over while it was open) when a banker or disenchanter was set.

## 5.8.15
- Loot window (master looter): an item given in the last 2 minutes keeps **Undo** and **Trade to** on its row, with the time left and a shrinking green bar; each give its own, not only the last. The last give also sits at the bottom of the window (as the soft-reserve roll board docks under it); the bar at the top of the screen shows only once the loot window is closed.
- **Move to...** is now **Trade to**: the GP and the loot record go to the right player, and the one who got the item trades it over.
- No more whispers on Undo or Trade to: the raid message says who should trade the item to whom.
- Fix: the loot window threw "lootwindow.lua:667: attempt to perform arithmetic on local 'total'" over and over while bids ran on an item. Its row now shows the countdown and the bar again.
- Fix: Records' "First to die most" shows the player in their class colour (the class was never read).

## 5.8.14
- Lists reach the bottom of their box: the rows share the little space left under the last one (a pixel or two taller each), so no empty band is left at the bottom (Vault, Bank Alts and the other lists).
- Rankings: switching view (Last Raids, Guild, You, Tanks, Records, Consumes) fades its cards in. Records: the rows fade in one after another and their kill times rise. You · Tanks: your tank score counts up and the lines fade in.

## 5.8.13
- Tank score, reworked: deaths now shrink the whole score by how long the tank lived (dying at the pull halves it, just before the kill takes a tenth off) instead of costing at most 10 points; main tanks and off-tanks are compared with their own kind on threat, damage per hit, avoidance and crits; Chronicle's damage rank counts 25 (was 35), the lead over the raid and aggro lost 10 each (were 5).
- Tank score: a new **Debuffs** part (10): how much of the fight the boss had Sunder Armor at 5 stacks, an attack power debuff (Demoralizing Shout or Roar) and an attack speed one (Thunder Clap, Thunderfury). Hover a tanking to see them, along with Main tank or Off-tank and when they first died.
- Needs WrynnPost 5.8.13 for the debuffs and the right death times (older raids are asked for again). WrynnPost 5.8.13 also fixes death times, which were read from the wrong field and came out too early.

## 5.8.12
- Lists fill their box: on a taller window (Bank Alts, the Vault and the other lists) the rows ran out before the bottom and left an empty band; they now go all the way down.
- Census: the race bar is one colour for each side, with a thin gap between races (no more lighter and darker pieces); each piece shows the race and its share where they fit, the share where only that fits, and only the portrait when it's tiny.

## 5.8.11
- Fix: 5.8.10's page entrance could move parts of a page out of place (list headings, the sign-up buttons, the Wishlist search box, the Bank Alts controls, the Soft-Res buttons). It now only fades things in, one after another, and never moves anything.

## 5.8.10
- Animations on the Raid pages too (Standings, EP/GP Log, Wishlist, Calendar, Soft-Res, Resets): cards fade in from the top down and rows slide in one after another; on Rankings, whose bars already grow in, the cards fade in.
- Click the Next Raid box under the menu to open that raid in the Calendar (its sign-ups, groups and soft-reserves). Under the Guild menu, the gold box opens Bank Alts.
- Rankings, Guild · 30 Days, Tanks: laid out like Damage and Healing: the tank board (average tank score, threat a second) on the left; beside it the guild's average score, the best single fight, boss kills tanked, the best tank of each class and each boss's best tanking (click to open the fight).
- Rankings: the Top Damage / Healer / Tank cards put the title, the name and the number on lines of their own, so a name is never cut short.
- Animations on the Guild pages (Bank Alts, Vault, Requests, Boards, Crafters, Attunements, AH Prices, Census): cards and tiles fade in from the top down and their rows slide in one after another. Census bars grow out, its level columns rise and its numbers count up (on the way in, on a new view, and when a census first arrives); an AH price counts up to itself. They follow the animation settings (speed, off).
- Census: each race shows its portrait (from the game's own character-create art), and the bar under the tiles is split by race, Alliance's from the left and Horde's from the right, with each race's portrait and share; hover a piece for its count.
- The window comes to the front when it opens or is clicked, so another addon's bar on the same layer (Outfitter's, say) no longer draws over it.
- Census: a class or race played on one side only (Shaman, say) starts its bar at the left edge, with no gap.
- Census: Paladins count as Alliance only and Shamans as Horde only; a stray /who answer pairing them with the other side's race is left out of every count.

## 5.8.9
- AH Prices: the search box finishes the name as you type ("flask of t" shows "he Titans" in grey); Tab or Enter takes it. It knows common consumables and materials, the GP list, items you've seen and past searches.
- AH Prices: the "pick one of the items below" text no longer overlaps the matches list.
- Rankings: the Top Healer / Top Damage / Top Tank cards keep their title on one line; the number sits beside the name.
- Census: the bottom line starts with a capital, and the waiting text is readable and centred while a scan runs.

## 5.8.8

- **New: AH Prices (Guild menu).** Type an item's name, or Shift-click one, and WrynnPost answers with its 30-day auction-house average, its lowest and highest day, and how many days it sold. A name that matches several items lists them; click one to price it. Every price anyone in the guild looks up is kept and listed, newest first. This is the bot's price check (`#pc#`), asked from the addon.
- **New: Census (Guild menu).** Who's online on the realm, from WrynnPost's own `/who` scans: players online, Alliance and Horde, each class (split by side), each race, and the levels from 1-9 up to 60. Show everyone, Alliance or Horde, and level 60s only. **Refresh** fetches the bot's last census; **New Scan** starts a fresh one (a few minutes; the page checks back by itself). This is the bot's `?census`.
- **Needs the new WrynnPost jar.** An older bot doesn't answer, and the pages say so.
- **No more raid summary on Discord (WrynnPost update).** The bot no longer posts after a raid. Rankings in the game has everything it had. `chronicle.discord_summary` and `chronicle.discord_channel` in the bot's config are ignored now and can be deleted.

## 5.8.7

- **Settings sections really have their grey background now.** 5.8.6's fix didn't take in the game: each section drew its background as a small square in its top corner, and the rest stayed black. The grey is now one panel behind the sections, placed by its corners like Raid Night's box (which always drew right), reaching down to the Preview buttons.
- **Rankings, Guild · 30 Days: Damage and Healing are separate.** Only the button you pick is lit, and it shows that one board. Beside it is a card for the same kind: the guild's average DPS (or HPS), the best single fight, boss kills over the 30 days, the best player of each class, and each boss's best fight (newest raids first; scroll with the wheel; click one to open that fight). The class filter applies to that card too.
- **Rankings, Tanks view: top damage and top healer under the podium.** The empty space under the tank podium now shows the raid's top damage and top healer (on Guild, the 30-day boards' first).
- **Rankings, Damage and Healing: the top tank too.** The card under the podium is now split in two: the top healer (or top damage) and the top tank, by tank score. On a boss, it's that boss's best tank.

## 5.8.6

- **Only players who were tanking show as tanks.** A rogue (Knewal on Thekal) could show as a tank, even top a raid's tank podium: since 5.8.4 anyone who took a quarter of one enemy's melee counted as holding it, and the Zealots on Thekal and Mandokir's raptor hit whoever is near. WrynnPost 5.8.6 counts only a warrior in Defensive Stance or using a tank's abilities (Revenge, Shield Slam, Shield Bash, Taunt, Mocking Blow, Shield Block, Shield Wall, Last Stand: fury-prot tanks included), a druid in bear form (or using Maul, Swipe, Growl) and a paladin with Righteous Fury or Holy Shield. Rogues, cats and casters never count.
- **Tank swaps count.** On a boss where the tanks swap (Ossirian, Kurinnaxx), the tank who took it for a short while was missed when they took less than a quarter of its hits. A raid's tank now counts on a boss with 15% of its melee and 8 hits or more: Ironshield on Ossirian, 12 of its 72 hits.
- **Buru shows who tanked his hatchlings, not who he chased.** Buru fixes on a random player, so whoever he chased showed as his tank (Morywa). His own melee no longer makes a tank; holding his Hive'Zara Hatchlings does.
- **A druid who fought a boss in cat form isn't its tank**, even when the boss hit them during a swap (Azoran on Kurinnaxx). A druid counts on a boss when they used Maul, Swipe, Growl or another bear ability there, or no cat abilities.
- A tank the log has no boss hits on can't be shown: on the 10 Dec AQ20 log Kurinnaxx hit only Rimorol (and a cat), none of his swings on Ironshield are in it. Logs often miss what happens out of the logger's range.
- **Every raid's meters checked against its log.** All 29 of the guild's raids since 20 Nov were read event by event and compared with the numbers on the meters:
  - **Damage and healing on the meters match the logs, and healing is effective healing** (overheal left out, shields counted, as Chronicle shows it). Nothing to change there.
  - **The ability breakdown in the tooltip now adds up to the meter.** WrynnPost built it from the log itself, and it counted heals that landed on enemies: on Ebonroc, Shadow of Ebonroc made a tank "heal" the boss for 400,000; Blood Siphon on Hakkar and heals on Andorov counted too. Only heals on the raid and its pets count now, as on Chronicle. On bosses where Chronicle counts only the damage on the boss itself (Razorgore, Broodlord, Incindis), the breakdown counts the same, so it no longer shows two or three times the meter's damage. Damage on the raid's own pets no longer counts, and a priest's shields show as an "Absorbed" line (the healing on the meter counts them). Where the log still reads a little differently from Chronicle on one boss, the card shows each ability's share of the meter's number.
  - **A tank's damage stays off the guild's damage board on a boss they tanked.** Chronicle reads a fury-prot tank as Fury, so their tanking counted as damage dealing on the 30-day board. A player's spec is now read boss by boss, so a tank who goes arms or fury for a fight counts there and only there.
  - **A healer with little healing is still a healer.** Healers below 30 healing a second (one who died early) were dropped from the healing list and showed on the damage list with 1 DPS.
  - **One raid uploaded by two people is counted once.** WrynnPost already picked one copy, but could pick the other later, and the addon kept both: the boards counted that raid twice. The addon keeps one copy of a raid, and WrynnPost matches copies by start time more reliably.
- **Settings sections have their grey background**, like Raid Night's. The section showed only its border on a black background, and a small square in its corner.
- The addon asks WrynnPost for the raids it already has again, to get the corrected tanks and meters. Start WrynnPost 5.8.6 first; until then the footer says WrynnPost is an older version.

## 5.8.5

- **The tank score follows Chronicle.** A tank Chronicle ranked first on most bosses could score badly here, for two reasons. Tanking a boss alone gave exactly 50, since there was no one to compare with: a 96 on Chronicle scored 50. With two tanks on a boss, whoever was behind got the bottom of each part however close it was: 20 against 80 on a fight where the "worse" tank did more damage. Now:
  - **Chronicle's rank is most of the threat part** (35 of 100): the same number as the badge on Chronicle, their damage against everyone of their spec on the server who killed that boss. Lead over the raid and aggro lost make up the other 10.
  - **The rest is scored by the size of the gap**, so a little worse is a little lower, not the bottom.
  - **Alone on a boss, a tank is compared with every tanking of the 30 days** for what doesn't depend on the boss: swings avoided or blocked, crits taken, cleaves and aggro lost a minute. Damage per hit is only compared on the same boss.
  - **Deaths count for themselves:** none is the whole 10, one is a third of it.
  - The tooltip gives Chronicle's rank. New weights: threat 45, damage per hit 20, raid safety 10, mitigation 15, deaths 10.
- **Rankings uses the taller window.** Its cards kept the old height and left an empty band above the footer. They now reach the footer, and the lists show four or five more rows before they scroll: damage and healing, the tanks' table and the players under the tank podium, Records, Consumes, You.
- **The footer's WrynnPost note is on its own line**, so it's no longer cut off with "...".
- **More room between the tanks' DTPS column and the scroll bar.**
- **Settings sections get their grey card background back.** In the game each section's card could end up a small square in its corner, so the section showed the game through it. Each section is now its own card, with its own size.

## 5.8.4

- **Every tank is found, boss copies and guards included.** WrynnPost picked a boss's tanks from the boss's melee pooled together, so tanks on its copies or adds were missed: on Skeram only one tank of four showed, and Sartura showed none. WrynnPost 5.8.4 looks at each enemy separately. Whoever held one of the boss's copies, Sartura's guards, any of the bugs, or Majordomo's, Lucifron's or Gehennas' adds counts as one of its tanks. Adds that hit whoever is near, like Ouro's scarabs, don't. Logs often miss melee out of the logger's range, so someone who clearly tanked elsewhere in the raid counts even with only a few hits logged on a boss.
- **The tank's build per boss.** A tank who swaps between fury-prot and deep prot during a raid gets the build they used on each boss.
- **A smaller window: narrower and taller.** It took most of a 1920-wide screen. It's now 942 wide (from 1202) and 600 tall (from 500), so lists show more rows. Settings' sections are picked from two rows of buttons across the top instead of a column on the left, so each section keeps its width beside the preview.
- **Every Settings section has a preview.** Sounds (when each one plays), Loot (giving an item out, the roll window, Undo), Calendar (a soft-reserve sheet and its reminder), Share (copying settings, the text to share) and Raid Tools (inviting sign-ups and the whispers) were an empty space.
- **Settings > Rankings has a preview and a clear status.** The page was one paragraph and an empty space. It now gives the live threat's status on its own line (shared, not shared, or not checked yet) and plays a preview: a boss fight's threat meter, an off-tank taking the boss for a moment, the kill sent to the guild, and the tank's tooltip that comes of it.
- The addon asks WrynnPost for the raids it already has again, to get the new tanks. Start WrynnPost 5.8.4 first; until then the footer says WrynnPost is an older version.

## 5.8.3

- **A fairer tank score.** A tank who tanked one boss could top a raid's podium over tanks with more threat and more fights. Three changes:
  - **Damage per hit instead of damage a second.** Damage taken a second rewarded whoever was hit less, not whoever tanked better: an off-tank on a lighter add, or the second tank while the main tank held the boss, looked better than the tank doing the hard job. The score now uses how much each boss hit that landed hurt, which reflects armour, blocks and cooldowns. Tooltips show both.
  - **Few fights count for less.** A tank's average on the podium and the 30-day board leans toward a middling 50 as if they had two more middling fights, so one good fight can't beat a steady record over many. The tooltip gives the plain average too.
  - **Threat weighs more:** 35 instead of 30, and damage taken 25 instead of 30.
- **The Rankings footer says when WrynnPost has no raids yet.** After a restart, WrynnPost answers before it has read Chronicle. The footer now says "WrynnPost has no raids yet: it may still be reading Chronicle" instead of saying nothing.

## 5.8.2

- **Guild · 30 Days · Tanks covers the 30 days.** The right card showed one raid, the one in the raid picker. It now lists every boss tanked in the last 30 days, each with its best 3 tankings: tank, score, avoided, TPS and DTPS. The tooltip names the raid and date, and a click opens the fight. The raid picker is hidden on this view, and the class filter applies.
- **The Rankings footer says when WrynnPost didn't answer.** WrynnPost only sent the raids you were missing, so a Refresh with nothing new looked the same as a bot that's offline. WrynnPost 5.8.2 always answers. If nothing comes back 20 seconds after you ask, the footer says "WrynnPost didn't answer: is it online?". If raids arrive in an older format, it says WrynnPost is an older version and needs updating for threat and builds.
- **A wider window, the same size on every page.** The window is about 260 wider everywhere, so every page has more room: Rankings' bars and tables, Standings' columns, the calendar's sign-ups, the bank lists. The Settings preview now sits inside the window, on the right of the sections, instead of hanging outside its edge. The window no longer changes size when you open Settings. On a small screen, Settings > Windows can scale it down.
- **Rankings: lists no longer come up empty after you pick another raid.** A list scrolled down a long raid kept its place, so a shorter raid showed nothing (Last Raids · Tanks on a 9-boss raid, for example). The tanks' table, Records and Consumes now go back to the top for each raid, and never scroll past their end.

## 5.8.1

- **Last Raids · Tanks: the podium is that raid's tanks.** It showed the guild's 30-day board whatever raid was picked. It now ranks the tanks of the picked raid by their average tank score on its bosses (one boss is enough to be on it), with the raid's short name in the title. Guild · 30 Days keeps the 30-day board.
- **You · Records shows your records.** It showed the guild's. It now covers only the raids you were in. For each boss it gives your best damage and healing, with your place in that fight ("1008 DPS 1st"), and the fastest kill and kill times you were there for. Last Raids and Guild keep the guild's records.
- **The ability card's bars stay inside it.** Each bar was measured against the top ability, so "Other", when bigger than that, ran past the card's edge. The biggest row now sets the full width.

## 5.8.0

**A tank score.** Tanks were ranked only by the share of boss swings they avoided, which mostly measures gear and class (a bear can't parry or block). They are now ranked by a tank score from 0 to 100. Each time someone tanks a boss, they are compared with everyone who tanked that boss in the last 30 days, so a hard boss doesn't count against anyone:

- **Threat (30):** estimated threat a second (18), its lead over the raid's top damage dealer on that boss (6), and few boss swings landing on players who aren't its tanks, i.e. aggro lost (6). The log has no threat, so WrynnPost estimates it the way threat meters do: the damage done, each ability's bonus threat (Sunder Armor, Revenge, Shield Slam, Heroic Strike, Cleave...), the stance or form, Righteous Fury, and Blessing of Salvation on the others.
- **Damage taken a second (30).**
- **Raid safety (20):** few frontal attacks (Cleave, Flame Breath, Wing Buffet, Shadow Flame, Chromaggus's breaths...) hitting players who aren't its tanks: a sign the boss wasn't turned away from the raid. Some of those are the melee's own fault, so it counts for less than damage taken.
- **Mitigation (10):** swings avoided or blocked (7), few crits taken (3).
- **Deaths (10).**

Also:

- **Each tank's build:** Deep Prot, Fury-Prot, Arms-Prot, Bear or Paladin, read from the abilities they used. The board's tooltip gives their place among tanks of the same build, so a fury-prot tank, who trades damage taken for threat, can be compared with other fury-prot tanks.
- **The Tanks page:** the podium shows each tank's threat a second with the score on its step. The raid's table has Score, Avoided, TPS (threat a second) and DTPS. Each tooltip breaks the score into its parts ("Threat 22/30 · Damage taken 18/30 · ...") and gives the boss's aggro lost and cleaves into the raid. On You: your score, your place overall and among your build, your threat, avoided or blocked, damage taken, kills tanked, deaths and your best fight.
- **Live threat, where the server shares it.** Turtle WoW's server answers threat requests (TWThreat by Xerron/MarcelineVQ reads them this way). During a boss fight, while you target the boss, the addon asks too, or just listens when TWThreat is installed. If nothing answers after a few tries, it stops asking. Each kill it records goes to the guild, and for that boss the tank score uses the real lead over the others' threat and the real aggro lost.
- **Needs WrynnPost 5.8.0.** Raids it sends are marked with the new format, and the addon asks again for older ones, so the raids you already have get the new numbers. With an older bot, the parts it doesn't send count as middling.

## 5.7.3

- **Tanks: a podium.** The 30-day board shows its best 3 tanks on a podium, like Damage and Healing, with the share of swings they avoided. The rest are listed under it.
- **You · Tanks shows only you.** The left card was the guild's board. It now gives your own 30 days: the share of boss swings you avoided, your place among the tanks, boss kills tanked, blocks, crits taken, damage taken, deaths and your best fight.
- **Tanks come in for raids WrynnPost read too early.** The addon kept those raids without their tanks, and WrynnPost had no reason to send them again. Now the addon asks again for any raid with no tanks on any boss, so it gets them once WrynnPost has read the whole log. This needs WrynnPost 5.7.2 or later.
- **Short raid names where room is tight:** "AQ20 · Fri 04 Dec" instead of "Ruins of Ahn'Qiraj · …" in You · Consumes and You · Tanks. Hovering still gives the whole name.
- **Settings use the whole page.** The preview took 270 px of the window, so drop-downs, sliders and the Copy button ran past the card's edge, and pages without a preview had an empty strip on the right. The cards now use the window's whole width, and the preview opens beside the window (on its left when there's no room on the right).
- **Settings > Animations lined up:** "Everywhere" and "In Raids" are two columns under their headings, on the same lines.
- **Rankings: the class filter no longer covers the Guild · 30 Days tab.**
- **No more Discord posts for old raids (WrynnPost update).** The bot posted a summary for any raid it saw for the first time, so a raid it failed to read before, or a second upload of the same raid, was posted again. It now posts only raids that started in the last 24 hours and were never posted before.
- **Rankings: the scroll bar reaches the bottom.** At the end of a list (Records, say) the thumb stopped short of the bottom of its track. The game gave the bar's height a little short, so the bar now measures it from its edges on the screen.
- **Rankings: the scroll bar has its own room.** It sat on top of the last column ("144 Pre", "Used"); the rows now stop short of it.
- **Rankings: Damage, Healing, Tanks, Consumes and Records are the same width**, so the row of buttons looks even. Before, each button was as wide as its own label.

## 5.7.2

- **Rankings: three tabs and five buttons.** The tabs are Last Raids, Guild · 30 Days and You. Damage, Healing, Tanks, Consumes and Records are buttons on the top right, and they work on every tab:
  - **Tanks on You:** every boss you tanked in the last 30 days, raid by raid. Click one to open the fight.
  - **Consumes on Guild:** everyone's consumables over the last 30 days' raids, added up. **Raid Wide** adds up every item.
  - **Consumes on You:** your consumables raid by raid. Click a raid to see its items, or see every raid together.
  - **Records** is a button now, not a tab.
- **Rankings: a scroll bar on every long list** (Damage, Players, Consumables, Tanks, Records). Drag it, click above or below it to page, or use the mouse wheel as before. It only shows when the list runs over.
- **The abilities card opens by the mouse.** Hovering a player on Last Raids opens their card just right of the pointer, and it follows the pointer along the row. It only goes to the pointer's left when there is no room on the right. Before, it opened beside the whole row, far from the pointer.
- **Rankings: a long fight time no longer runs under Check EP** ("17:52 in Combat"): the boss picker is a little narrower.
- **Abilities and consumables for older raids.** The addon kept the details of only the 8 newest raids, and it threw away an older raid's details as soon as they came in. So hovering a player in an older raid said "Getting…" for ever. It now keeps the details of 14 raids and drops the ones that came in longest ago.
- **Tanks for raids WrynnPost read too early (WrynnPost update).** When Chronicle hadn't finished a raid's log yet, or the log download timed out, the bot kept that raid without its tanks, deaths and wipes, and never read it again. That's why the Tanks card said "No tanks found in this raid" for a new raid while the 30-day board had tanks. The bot now reads such raids again on each update and sends them again when they're complete; it also waits longer for big logs. Until then the card says the tanks are still coming.
- **One window size.** The window no longer changes width from page to page: it is as wide as the widest page, and Settings' preview fits inside it. A height you dragged it to is kept between pages and after a reload.
- **The same look for every table.** Lists such as Standings, the EP/GP log, and Loot now sit on a dark card with a border, like the Rankings and Settings cards, and their column titles are in Title Case like the cards' ("Last Item", not "LAST ITEM").
- **Title Case after a dot or a colon.** "Records · The Guild's Best on Each Boss": a small word right after "·", ":" or "(" now starts with a capital too.
- **Settings:** the preview buttons sit under a "Preview:" label.

## 5.7.1

- **Rankings: tanks, wipes and deaths show for the raids you already had.** Raids saved before 5.7.0 didn't have them, and the addon never asked for those raids again. So the Tanks tab said "this raid came before it read them", and Records showed no wipes. The addon now asks the bot again for those raids and replaces them by itself, with no "new raid" banner. This needs the updated WrynnPost (its raids are marked with the new format).
- **Rankings: Records no longer stutters or freezes the game.** Each scroll step worked the whole page out again, from every boss of every raid kept, and with a dozen raids that could freeze the game for seconds. The lists and boards are now worked out once and kept until a raid comes in. Working out who the healers are on a boss is also much quicker. In a test with 12 raids, a Records repaint went from about 0.4 s to almost nothing, and the first one takes about 0.06 s. The other tabs are quicker too.
- **Rankings: Tanks is a button now, next to Damage and Healing.** On Last raids and Guild · 30 days it shows the tanks' boards; it is no longer a tab of its own.
- **Consumes: every item shows, with its whole name.** Raid wide only showed the first 14 items (so a Flask of the Titans used once was missing): the list now scrolls with the mouse wheel. The names have more room, so "Flask of Supreme Power" and "Elixir of Superior Defense" show in full.
- **"Link" is now "Chronicle Link"**, so it says where it goes.
- **Details come much faster (WrynnPost update).** The bot kept the event logs of only 4 raids, and those were the oldest, so asking about a recent raid made it read that raid's whole log from Chronicle again, one request at a time. It also answered behind its 20-minute refresh. It now keeps every raid it has, answers asks on their own thread, downloads a log's parts together, and looks prices up together. A raid's abilities and consumables now come in seconds instead of a minute or more.
- **Every label in Title Case.** Buttons, tabs, headings, menus, column titles, card titles and the short labels across the addon now start each word with a capital ("Boss Swings Avoided", "Raid Wide", "Call Bids"). Small joining words stay small inside a label, so names read right ("Temple of Ahn'Qiraj", "Flask of the Titans"). Sentences, such as hints and messages, stay as they are, and so do units after a number ("2 h ago", "8 s").
- **Bid and roll windows open without a hitch.** When one opened or changed size, it reset its text sizes by going through every text of the whole addon, which took about 50 ms in a big guild: a visible stutter. It now goes through its own texts only, which takes almost nothing.
- **Rankings boards are cheaper.** Each boss's numbers are read once, not once per board, and the worked-out boards are kept for an hour (or until a raid comes in). The first look at Guild, You or Records takes about half as long as before.

## 5.7.0

**Rankings, a lot more of it.** The new parts need the updated WrynnPost (see the bot zip). The rest works as before without it.

- **Hover a player for their abilities.** On Last raids, hovering a player shows a card like Chronicle's: each ability's DPS (or HPS), its share, hits and crit %, and the total. It works for one boss or the whole raid. The card also gives their spec ("Fury Warrior"), how often they died, and whether that fight was their personal best. The details are fetched from the bot while you look at the raid, so hovering is quick.
- **Consumes, a new tab.** For each raid: every player with how many consumables they used. Click one to see theirs: elixirs, flasks, juju, Zanza, food, potions, healthstones, runes, sappers and grenades. Each item shows how many times it was used and how many of those were before a pull. **Raid wide** adds up the whole raid, with who used each item.
- **Records, a new tab.** For each boss, the guild's most damage and most healing, the fastest kill and the last 8 kill times, with the fastest in gold. Click any of them to open that fight.
- **Click through to the fight.** Clicking a player on the Guild · 30 days board opens their best fight there. Clicking a boss under "Your best per boss" opens that fight too.
- **Trend arrows** on the 30-day board: up (green) or down (red) against the 30 days before. The tooltip gives the old number and their deaths.
- **Tanks are off the damage board.** Players Chronicle reads as Protection don't count there any more.
- **Personal bests.** Each player's best on each boss is kept, even after the raid itself is dropped. If you beat yours without making the top 3, you get a "Personal best" banner showing the old number.
- **Link:** a box with the raid's Chronicle address, ready to copy (Ctrl+C).
- **Check EP (officers):** who was in the raid's log without getting raid EP that night, and who got raid EP without being in the log. Standby and late joiners show there too, and only guild members count.
- **Tanks, a new tab.** A 30-day board of the guild's tanks, ranked by the share of the bosses' melee swings they avoided (miss, dodge or parry). Each tank also shows blocks, crits taken, damage taken per second and deaths. Pick a raid to see who tanked each boss, off-tanks included; click one to open the fight. A tank is whoever took at least a quarter of a boss's swings. That comes from the log, not the spec, so bears and off-tanks count too.
- **Deaths in detail.** The hover card says when a player died and what killed them ("Died at 0:40 to Shadow Shock"), and whether they were the first to die.
- **Damage taken.** The hover card lists the three abilities that hit the player hardest.
- **You against your class.** The card shows the best player of your class in that fight and the gap. Under "Your best per boss" (You), each boss shows the best of your class over 30 days.
- **Wipes and progression in Records.** Each boss shows its wipes, and the tooltip gives the pull of the first kill and who died first most often. Bosses wiped on but not killed yet show at the bottom as "not yet".
- **Class filter** on the Guild · 30 days and Tanks boards.
- **Consumes check (officers).** In Consumes, **Check** lists who went without what you ask for: a flask, an elixir (juju, Zanza and the like count), food, a protection potion. Tick what's needed for the night. Guild members who had all of it can get EP from there; it takes two clicks and goes to the EP log.
- **README:** a Rankings section with screenshots.

**WrynnPost** now also reads Chronicle's public raid event streams: damage, healing, buffs, mana gains and deaths. From these it works out each player's abilities, consumables, damage taken, deaths with their killing blow, and the tanks' numbers. It also counts the wipes on each boss from the log. After each new raid it posts a summary on Discord: each boss with its time, wipes, top DPS, top healers and first death, the bosses not killed yet, the consumables used most and any records broken. The summary goes to the Discord channel that guild chat is bridged to (#guild-chat in the bot's config), or to the channel named in `chronicle.discord_channel`; set `chronicle.discord_summary = false` to turn it off.

- **Consumables in gold.** WrynnPost looks up each consumable's price the same way its `?pc` price check does: the auction house's 30-day average, from wowauctions.net. Consumes then shows what each player's consumables were worth, each item's price and total, and the raid's total under **Raid wide**. The Discord summary gives the raid's total too. Items with no auction price (food buffs, healthstones, Turtle concoctions) are left out of the totals.

## 5.6.16

- **Rankings: the hover highlight goes across the whole row.** It used to stop short of the card's edges. It now reaches from edge to edge, behind the place, name, bar, numbers and score, and is a touch brighter.

## 5.6.15

- **Soft-res: the reserved list shows as many cards as fit again.** In 5.6.14 it showed only one card at a time. The list now fills the card down to its bottom edge.
- **Rankings: a livelier podium, calmer bars.**
  - The white streak that ran along the bars is gone. The top 3 bars now have a soft glow at their tip, in the player's class colour, that slowly breathes.
  - The podium keeps moving once it's built: gold light rays turn slowly behind the winner, and each player has a soft glow in their place's colour. Sparks drift up off the steps (more off the gold one), a metallic shine glides across each step now and then, and the winner's icon gently floats.
  - All of it follows Settings > Animations and stops when the window is closed.
- **Rankings: everyone's numbers are under their own name.** WrynnPost was mixing up who did what, so a pug hunter showed as the top healer with the real healer's numbers. This needs the updated WrynnPost: the bot now numbers players correctly and marks its raids as fixed. The addon then asks again for raids sent the old way and replaces them by itself. No "new raid" banner shows for these.
- **Rankings: the Guild · 30 days board ranks by DPS and HPS.** Each player's place now comes from their average DPS (or HPS) per boss kill over the last 30 days. The number shown is that average, for example "965 DPS", where it used to be the kill count. The average score is still shown beside it, and the tooltip gives the number of kills and the best fight. Kills without a Chronicle score count too.
- **Rankings: a Refresh button, and data without having to ask.** The "Ask the bot" button is now a **Refresh** button with a refresh arrow, at the top right. The arrow turns until the new raids arrive. The page asks the guild's bot by itself when you open it: straight away when it's empty, then at most every 5 minutes. If the bot hasn't been seen yet, the page looks for it and asks as soon as it answers.

## 5.6.14

- **Rankings look livelier.**
  - Bars are in each player's class colour, with a gloss and a bright tip. The score keeps its Chronicle colour next to the bar. Your own best-per-boss bars are in your class colour.
  - Rows cascade in one after another, their bars grow and the DPS / HPS, kills and scores count up.
  - The podium builds itself: third place's step rises first, the winner's last, and each player drops onto their step. The winner's icon has a gold glow that breathes.
  - Every few seconds a shine sweeps across the top 3 bars.
  - On **You**, your big average score counts up through the score colours and the raid-by-raid columns rise left to right.
  - It all follows Settings > Animations (the shine follows "Timer bars pulse and shine"), and stops when the window is closed.
- **Preview loot window** (Settings, next to the other previews): BoW-EPGP's master loot window with sample boss loot, as you'd see it running a raid. Its buttons hand nothing out, and real loot takes its place if you open a corpse.
- **Soft-res: the reserved list scrolls properly.** It starts at the top, moves a card at a time, stops at the last card, and cards no longer show over the buttons above it while scrolling. Its scroll bar matches the list's real length.
- **Calendar:** with a long sign-up list, the "Open a soft-reserve sheet" button no longer falls out of the card at the bottom: the sign-ups shorten to "+N more · Show all" instead.
- **Guild > Vault** says "Blades of Wrynn's guild bank" (your guild's name), not "Turtle WoW's guild bank".
- **Give to** (no "...") on the loot buttons and in Settings > Loot.

## 5.6.13

- **Rankings (Raid > Rankings).** Your guild's raids from Chronicle (capy.chronicleclassic.com), inside the addon, with nothing to type or install. The guild's bot, WrynnPost, reads each new logged raid from Chronicle's public site and sends it to everyone's addon a few minutes after it's uploaded.
  - **Last raids:** a gold, silver and bronze podium and a bar for every player, coloured by their Chronicle score (grey, green, blue, purple, orange, pink, gold). Pick a raid and one boss or the whole raid, and damage or healing. The top healer (or top damage) is shown under the podium.
  - **Guild · 30 days:** the best average scores of the last 30 days, damage and healing side by side (3 ranked boss kills to be on it).
  - **You:** your average score in big numbers, your place in the guild, your best fight, a column for every raid so you see if you're improving, and your best on each boss.
  - **A banner when you make a boss's top 3** in a new raid ("Top damage on Nefarian", in gold, silver or bronze). Turn it off in Settings > Alerts.
  - It needs the updated WrynnPost on the guild's side. **Ask the bot** fetches what you missed while offline; that also happens by itself at login.

## 5.6.12

- **Hearing about updates.** When someone logs in on an older BoW-EPGP, one guildmate on a newer version answers, so they get the "New version available" line right away. Before, they only heard if someone newer logged in after them.
- **Fewer guild bank whispers.** When an officer answers a request, players who have BoW-EPGP are told by the addon, with one chat line, not a whisper. Only players without it are whispered, and only while they're online. The whisper no longer shows in the officer's chat. Your own requests now get that chat line when they're answered while you're online, too.
- Guild pages: "1 request waiting" / "2 requests waiting" (was "request(s)"), and request statuses start with a capital letter (Pending, Approved, Denied, Done, Cancelled).

## 5.6.11

- **Cancel a guild bank request.** On Guild > Requests, click one of your own requests that's still waiting and press **Cancel request**. Officers see it as cancelled and can't answer it any more. The cancel reaches officers who were offline when you made it, too.
- **Old requests no officer answered go after 60 days.** Before, they stayed forever and kept the officers' Requests count up. If one of yours goes, you get one chat line saying so.
- **Versions in the guild (officers).** A list of who in the guild runs which BoW-EPGP version, and when each was last seen. Older versions are in yellow at the top, so you know who to remind. **Ask the guild** asks everyone online right now. Open it from the right-click menu (Help & tools > Versions in the guild) or from the Raid addon check's **Whole guild** button.
- **Crafters.** A character an officer removed from Crafters no longer comes back from a guildmate's older copy. It comes back only with a recipe list read after the removal.
- Tidying: the addon no longer keeps its notes about deleted soft-reserve sheets and taken-down board entries forever.

## 5.6.10

Shared data that changed while someone was offline now reaches them when they log in. It all happens in the background.

- **Guild bank requests.** A request made while no officer was online now reaches the officers when they log in. An answer (approved, denied, done) given while the requester or another officer was offline reaches them too. Before, those requests stayed "pending" for them forever. If one of your own requests was answered while you were away, you get one chat line saying so.
- **Guild bank boards.** A board entry posted while you were offline shows up even if its poster isn't online. An entry taken down while you were offline goes away. Before, it stayed on your board for good.
- **Bank alts.** A bank alt an officer forgot no longer comes back from a guildmate's old copy. It comes back only when the alt itself sends its bank again.
- **EP/GP history.** At login, the addon now also asks for entries it missed that are older than its newest one. Before, it only asked for newer ones, so an entry made while you were away could be skipped for good once a later one reached you.
- **Soft-reserve sheets.** A sheet deleted while you were offline now leaves your list when you log in, if an officer or its opener is online.
- Checked and already fine: EP/GP (it lives in the officer notes), attunements, crafters, the raid calendar, lockouts and world bosses, and on-time EP.

## 5.6.9

- **Soft-reserves work while the sheet's opener is offline.** Before, picks made while the opener was offline never reached their copy of the sheet, which is the one the rolls use. Now, when the opener (or an officer) logs in, one guildmate's addon sends them its copy of the picks, and the newest pick for each player wins. It all happens in the background; nobody sees anything.
- **Reserving points to the addon.** The raid-chat Announce line no longer offers whispers. It says to reserve in BoW-EPGP's Soft-res page and gives the download link. The whispers to raiders without the addon (when a sheet is open, or when a late joiner is let in) lead with the link too. "Can't install it now? Whisper me `!sr <item>`" comes last, as a fallback.
- Players without BoW-EPGP who whisper `!sr` to a guildmate are passed on to the opener the same way, kept until the opener is online. The guildmate never sees these whispers.

## 5.6.8

- **"You haven't soft-reserved yet."** In a raid whose soft-reserve sheet is open, raiders with nothing reserved get a small bar at the top of the screen. **Choose items** opens the sheet with the item list ready; **Later** hides it for that sheet. It goes away once you reserve or the sheet locks. You can turn it off in Settings > Calendar and soft-reserves.
- **Late joiners in one click.** When someone joins the raid after the sheet locked and has nothing reserved, the sheet's opener (or an officer running it) is asked: **Let them pick (15 min)** or **No**.
  - Yes lets that one player reserve for 15 minutes, in BoW-EPGP or by whispering `!sr`. They're whispered how. The sheet stays locked for everyone else.
  - On their Soft-res page the sheet says "locked, but you can still pick".
  - You can turn the question off in Settings > Calendar and soft-reserves.
- **Less clutter for raiders.**
  - Settings > Loot is titled "Loot: when you give items out (master looter)", so raiders know they can skip it. Everyone still sees it, so you can set it up before you loot a raid.
  - Settings > Calendar is now "Calendar and soft-reserves", split into your own options and options for sheets you open.
  - The Soft-res page's **Loot master tools** button is shown to everyone again, so whoever will master loot can set up and import reserves before the raid.
  - Standings: Export is for officers only, like Import.
  - Guild menu: the Requests count and the line under the menu count only your own requests (officers still see all). The Boards count now matches what the Boards page lists.

## 5.6.7

- **Late joiners and locked soft-reserves.**
  - A sheet unlocked by hand (the **Unlock** button on the Soft-res page) stays unlocked. Before, the next boss pull locked it again.
  - Someone who whispers `!sr` while the sheet is locked is now told it's locked and who to ask. Before, they got no answer.

## 5.6.6

- **Version check with a nudge.** When people join the raid, the raid leader's addon (or the master looter's, if the leader has none) checks everyone's BoW-EPGP version quietly. Anyone on an old version gets one whisper with the new version number and the download link. If a soft-reserve sheet is open, people without the addon are whispered how to reserve with `!sr`. Turn it off in Settings > Loot.
- **Pug-ready soft-reserves.**
  - Sheets now go over the raid channel too, so players outside the guild who have the addon get them. A pug who joins asks for the sheet once.
  - New **Announce** button on the sheet: posts the reserve rules, the lock time and the `!sr` whisper help to raid chat.
  - The sheet in use locks on the first boss pull, and the raid is told (you can turn this off in Settings > Calendar).
  - Whisper commands (`!sr <item>`, `!sr`, `!sr clear`, `!sr help`) can be turned off in Settings > Calendar.
- **One place for soft-reserves: the Soft-res page.** Raiders no longer have to look for reserving in the Calendar.
  - The Soft-res page lists the raids' soft-reserve sheets. Pick one, press **Choose items**, and see who reserved what. New sheets are opened here too.
  - The Calendar is for sign-ups. Each raid shows your reserves in one line and a **Soft-reserve** button that takes you to its sheet with the item list open. A raid without a sheet has an **Open a soft-reserve sheet** button instead.
  - The loot master's tools (loot mode, the raidres.fly.dev import, the sheet in use, name matching) are behind a **Loot master tools** button on the same page. Only officers, the raid leader and assistants, the master looter and a sheet's opener see it.
  - The raid-chat announcement points to the Soft-res page.
- **Fairness at loot time.** On the award board, bidders with no recent wins show their attendance. Hover over a bidder to see attendance, their last item and when, items in the last 30 days, and what they wear in that slot (sent with their bid).
- **Undo a give.** After an item is given out, a bar shows for 2 minutes:
  - **Undo** refunds the GP, removes the loot record and asks the player to trade the item back.
  - **Move to...** moves the item and its GP to the right player and asks the holder to trade it on.
  - `/bowepgp undogive` does the same. Turn the bar off in Settings > Loot.

## 5.6.5

- **Soft-reserve for someone else** (players without BoW-EPGP, pugs). A sheet's opener and officers:
  - **Reserve for** in Choose items: type the player's name, then click their items (empty is you). It works on a locked sheet too, and the guild gets it like any pick.
  - **By whisper**: the player whispers you `!sr <item link or name>` and it goes on your sheet for the next raid (the one in use for the rolls first); they get a whisper back with what they have. `!sr` alone tells them what they have and how; `!sr clear` takes theirs off. Part of a name works if only one item matches. On by default: Settings > Calendar.
  - **Reservations**: right-click a player to take that pick off (anyone's for the opener and officers; your own for you).
- **Soft-reserve sheets for everyone, not only officers** (SR is for the small raids and pugs). Any guild member opens a sheet (New SR sheet, or for a Discord raid), and its opener has every tool on it whatever their rank: rules, Lock, hard-reserves (Shift+click in Choose items), Use for this raid, Delete, and Invite sign-ups / Sort groups for its raid. Officers keep them on every sheet. Nobody else can change, lock or delete someone's sheet: other players' BoW-EPGP ignores it. With no officer and not its opener online, someone who has the sheet passes it on to a player who logs in (a few seconds later, if nobody did); an officer's sheet only comes from an officer. Players on an older version still only take officers' sheets until they update.
- Hard-reserves now reach the other players: a sheet's hard-reserved items were sent empty, so only the officer who set them saw them.
- **Calendar: Reservations redrawn.** A card per item: its icon, its name in its rarity colour, its boss and how many reserved it (in orange when more than one did). The players who reserved it sit side by side on it as chips (spec icon, name in class colour, SR+, "x2" for a double reserve), onto a second line only when the first is full, in place of a line per player stacked under the item. The cards fade and slide in one after another when the list opens, light up under the mouse (the item's tooltip; a chip's shows the player's spec and SR+), and the list scrolls smoothly with a slim position bar.
- **Award to the winner is back, as a choice** (Settings > Loot > Giving out an item). Give to... (pick who, from a menu) stays the default. With Award, the button reads "Award to Name" and one click gives the item to the winner (EPGP: the top bid, who pays their bid; soft-reserve: the roll's winner, or their TMOG roller first); right-click it for the Give to menu. The loot window's row says Award after a roll. Either way nothing is given until you click.
- Settings: three new sections for what came in lately, all on by default.
  - **Loot**: BoW-EPGP's loot window (moved here from Bid window); the roll window sitting under the loot window as one; your own roll buttons in the roll window, without a roll popup for you; who D/E and Bank are, under the loot window.
  - **Calendar**: a raid's card listing what is reserved and by whom; item, class and spec icons in soft-reserve lists; looking up items the game hasn't seen yet.
  - **Raid tools** (officers only): Invite sign-ups whispering Late and Maybe when there's room; inviting offline sign-ups when they log in.
- The disenchanter and the banker are only used while they are in your group. Before, a disenchanter set on an earlier night (or on this character long ago) stayed the D/E target in the Give menus, Bank / D/E the rest, "nobody bid" and transmog-then-D/E, even when they weren't in the raid. Now someone who's there is used, or nobody.
- The loot window's footer (master looter) shows who D/E and Bank are, and marks one who is set but not in the group. Right-click a player to set them (Set Disenchanter / Set Banker), as before.
- Bid window: texts are no longer cut off when it takes the docked size (the title read "BoW-", the buttons "FLE", "O", "G", "withdra", names "Sejeun", and the close button showed no X). As the Loot roll window got in 5.6.2: its texts are set again once it's drawn at its new size, and the title, the X and the buttons have fixed widths.

## 5.6.4

- Calendar > Choose items: typing in the Find box no longer moves your character or opens the spellbook (W, A, S, D, P...). The list redrew on each letter and the box lost its focus, so the keys after the first went to the game.

## 5.6.3

**Give to, in place of Award**
- Nothing is handed out on its own any more: once the bids (EPGP) or the roll (soft-reserve) end, **Give to...** opens a menu and you pick who gets the item.
- EPGP: the bidders come first, top bid first, each with their spec and what they'd pay. A bidder you pick pays their own bid (the MS / FLEX price, or the OS price). Anyone else (a transmog roller, the bank, a disenchanter, anyone in the raid) gets it for 0 GP. With several copies you give them one at a time; the box stays until the last.
- Soft-reserve: the winners come first (the TMOG roller before the winner they trade it to), then everyone who rolled with their roll, then the soft-reservers, the bank / D/E and the raid. The loot window's row shows Give after a roll, and the roll part has Give to.

**What is reserved, by whom (Calendar)**
- A soft-reserve sheet's card lists every reservation: the item's icon and name in its rarity colour, then each raider who reserved it, with their spec icon (or class icon), their name in their class colour, their spec and their SR+.
- On a sheet with no Discord raid it fills the card under the sheet. On a Discord raid's card the sign-ups take the room, so a **Reservations (N)** button opens it over the card (Done goes back).
- The class comes from the guild roster; the spec from the raider's Discord sign-up (this raid's, else another raid's).
- Your own picks on the card show their icons too, in a frame of their rarity colour (an empty frame for a pick still to make).

**Soft-reserve picker (Calendar > Choose items)**
- A **Find** box: type part of an item's name, or its boss's.
- Each item shows its icon, and its name in its rarity colour (blue, purple, orange). Items the game hasn't seen yet are looked up and fill in a moment later.

## 5.6.2

**One window for the master looter**
- The roll window now sits under the loot window, just as wide, as one window: the running roll, the rolls coming in, Finish now / Cancel, then Award. Dragging it moves the loot window.
- The roll part only shows while there's a roll or its result: a result goes once its item is given (from its row too).
- Your own MS / OS / TMOG buttons are in it ("Your roll"), so the big Loot roll popup no longer opens for you. Close the loot mid-roll and the roll stands on its own again.
- Raiders' Loot roll popup is no bigger than the popup size (Settings > Windows), even when the bid window is docked large.

**Loot window**
- The game's own loot window no longer throws errors (LootFrame.lua:166 and :210) when it opens for what Take all left on the corpse.
- The countdown bar under an item being rolled on moves smoothly: it moved only 5 times a second, in jumps.
- Roll, Give, Award and the buttons at the bottom work on the first click. The window, redrawn 5 times a second, hid and showed them again each time, and a click caught in between was lost.

**Loot roll window**
- Texts are no longer cut off when the roll window takes the docked bid window's size: the title read "BoW-", the buttons "O" and "TMO", and the close button showed no X. The window now sets its texts again once it's drawn at its new size, and the title, the X and the buttons have room to spare.

## 5.6.1

**Calendar**
- The lines under the class names no longer shake while the sign-up list opens or closes with Show all.

## 5.6.0

**Officers: invite from sign-ups**
- The Calendar has **Invite sign-ups** on each raid (officers only). Everyone signed up In who is online gets an invite. The group turns into a raid by itself once the first person joins.
- Anyone signed up but offline gets an invite when they log in. The game can't deliver whispers to offline players, so the addon waits for them instead.
- If the raid has room, online Late and Maybe sign-ups get a whisper: "There's room in Molten Core tonight. Whisper me inv to join." Anyone on the list who whispers inv is invited. Bench and Absent are skipped.
- Sign-up names like "Bob / Ironshield" or "Ironshield (prot)" are matched to the guild member. Names that match no one are listed in chat.
- **Sort groups** puts tanks in group 1 and spreads the healers over the groups, then fills in melee and ranged. Roles come from the sign-ups, or from the class.

**Officers: consumables check**
- A new **Raid prep** page (Officer menu, and "Consumables check" in the minimap menu). Click **Check raid** before a pull to see each raider's flask, elixirs, food, and Fire, Nature, Frost and Shadow resistance.
- Raiders with BoW-EPGP send their own buffs and resistances. For anyone without it, buffs are read from your side and resistances show "?".
- Type what the boss needs (such as Fire 150 in Molten Core) and anyone below it shows orange.
- **Tell the raid** lists who has no flask or elixir, and who has no food buff, in raid chat.
- **EP for coming prepared**: type an amount and click Give to reward everyone with a flask or elixir and food. It's off until you type a number. World buffs aren't counted, since they don't work in raids on Turtle WoW.

**A tour for everyone**
- The tour now shows new members around, not just officers. It has 8 short steps: your place in Standings, the loot bid window (a sample pops up so you can see it), raid sign-ups in the Calendar, your wishlist, the guild pages, settings and the minimap icon. Officers get one extra step for their tools.
- Each step points at the right spot with an arrow and a gold glow, and has a progress bar, Back, Next and Skip tour.
- New characters get the tour the first time they open the window. Everyone else sees a one-time note saying where to find it (right-click the minimap icon, then Tour).

## 5.5.9

**Calendar**
- The sign-up list no longer says "+5 more" when the card has room for
  everyone: it measures only your sign-up and the soft-reserves under it,
  and leaves less spare room.

## 5.5.8

**Calendar**
- **No more scrolling the sign-ups**: the list takes all the room the card
  has left, so a normal raid shows everyone at once. When a big raid
  doesn't fit, it stops at a whole line (never half a name) and
  "+7 more · Show all" appears next to the summary; that opens the whole
  list over your sign-up and the soft-reserves, and "Show less" brings
  them back.
- The raid list's dates line up: day names start in the same place, and
  the day numbers and times end in the same place.

## 5.5.7

**Calendar**
- **The sign-ups look like raid-helper's post on Discord**: a block per
  class or role with its icon and count ("Druid (2)"), its players under
  it with their sign-up number, spec icon and class colour (you
  highlighted), and Late / Maybe / Bench / Absent underneath. Above them:
  "10/40 signed · Tanks 1 · Healers 3 · Ranged 1 · Melee 5". The players
  fade in one after another when you pick a raid or someone signs up. A
  big raid scrolls with the mouse wheel (an arrow shows there's more).
- The role picker fits the screen: a long list is laid out in columns,
  each class heading in its class colour ("Protection" rather than
  "Protection1"). Any long menu in BoW-EPGP does the same.
- **Your sign-up is remembered**: the picker starts on what you signed up
  as, else what you used for that kind of raid, else your last choice.
- The raid list's date column is wide enough for its dates.

**Guild pages**
- **Item names and icons arrive much faster** (about 40 a second instead
  of 4) **and are kept between sessions**, so they show at once next time
  you log in.
- Crafters: **Jewelcrafting, Survival** and any other Turtle WoW
  profession are listed (also before anyone has sent theirs) and read by
  themselves; **Turtle's own recipes** that come without a link are kept
  by their name.
- Crafters: the number of recipes no longer drops while you browse a
  profession window with a category folded or a filter on (only a full
  list can take recipes away).

**Look**
- Resets: the tooltips show at the mouse (another addon could move them
  to the screen's corner).
- Settings > Alerts: the drop-downs line up in one column with room
  between the rows.
- "You: name · Officer" at the top uses the room there is and gets
  smaller instead of running past the window's edge.

## 5.5.6

**Guild pages**
- Items your game hasn't seen yet no longer stay as "[item 11370]" with a
  red "?" (the Vault, Bank alts and Crafters lists): BoW-EPGP asks the
  server for them in the background, a few a second, and the list fills in
  their names and icons as they arrive.
- **Ask for items from the Vault**, as on Bank alts: click an item, a
  quantity and a note, **Ask for it**. The request goes to the officers
  (Requests, "from Guild vault").
- On the Vault, the side card shows the **guild vault's gold** (read when
  someone opens the guild bank) instead of the bank alts'.
- "This is a bank alt" is only offered to officers. (A character already
  ticked still sees it, to untick it.)
- Attunements: the filters, Post who's missing, Ask everyone and the
  marking buttons are for officers only.
- **Crafters read your recipes by themselves**: no need to open each
  profession and press "Send my recipes". At login, a profession that was
  never read, went up in rank, or just learned a recipe from a book is
  opened out of sight for a moment, read and closed (never in combat,
  while casting, shapeshifted, on a flight or with a game window open).
- **Attunements fill in by themselves** too: your raid lockouts are asked
  for at login, and the boss kills your client saw count: everyone in the
  raid group at a Blackwing Lair kill is attuned to it, also those without
  the addon ("Boss kills" in Seen). A raid nobody knows about shows "?",
  and is no longer counted as "not attuned".

**Look**
- The colour wheel in Settings is drawn smooth: the game's own wheel (low
  resolution, jagged and banded) stays underneath for the clicks, unseen.
  (A new picture file: restart the game, not just /reload, after updating.)
- The bid window docked in a chat panel fills the whole panel, not only
  its width.
- Capital letters: "Officer" / "Raider" at the top, "Everyone" in the log,
  "You" / "No data" / "10 days ago" on Attunements.
- Lists: the last column uses the rest of the row, and a text too long for
  its column (smaller screens) is written a little smaller to fit, instead
  of being cut off with "...". The hints at the bottom of the Guild pages
  use the full width.
- Real arrows on the drop-down buttons and on the sorted column, instead
  of the letters "v" and "^" (a new picture file: restart the game).

- Every page checked for alignment: the Log's Undo buttons stay in one
  column (with or without Move beside them); the Calendar's soft-reserve
  block lines up under the sign-up instead of running off the panel's
  right edge when you aren't linked to Discord; Settings labels share one
  margin, its two Bid window drop-downs are the same width and the hints
  under the sliders use the whole row; the Boards hint no longer leaves a
  gap where the hidden Take down button is.

**Fixes**
- Resets: the "World bosses" heading showed "|CFF8A8A8A(A 7-DAY LOCKOUT
  EACH)|R" (its colour code turned into capitals).
- "Preview bid window" said "A bid is open" with no bid open (a looted
  item's price was taken for a bid).
- The Calendar kept showing a raid that was over when it was the one
  picked; it moves on to the next one.

## 5.5.5

**Fixes**
- On some game clients BoW-EPGP's main window, minimap menu and tooltip
  didn't load at all ("ui.lua: too many upvalues (limit=32)"): the client's
  Lua lets a function use at most 32 outside local variables, and the
  Settings page went past it (the Calendar and Guild pages did too). They
  are split into smaller functions, and the tests now fail on any function
  over the limit.

## 5.5.4

**The guild bank's Templates tab, in BoW-EPGP's style**
- Each template slot has a coloured border for how it stands in the bank:
  **green** full, **gold** short (with how many are there in the corner),
  **red** holds another item, **grey** empty. Dimmer while the tab's
  template is off.
- A card beside the guild bank: the tab's name, an **ON / OFF** switch for
  its template, a stock bar (how much of the template is in the bank, and
  it grows in), the number of full / short / other-item / empty slots, and
  **Restock**, **Copy this tab** and **Clear** (Shift+click) buttons. It
  fades and slides in with the Templates tab.
- A slot's tooltip adds what the bank holds there against the template.

**Fixes**
- The raiders' roll window follows the bid window: with the bid window
  docked, it opens in the same place at the same size, no wider than the
  dock, instead of full size in the middle of the screen. Its texts are
  measured again at its new size, so the title, the MS / OS / TMOG buttons
  and the X are no longer cut off ("BoW-", "TMO", an empty X).
- The colour wheel in Settings has a smooth edge: the game draws the wheel
  at a low resolution, so a mask in the card's colour and a thin ring cover
  its jagged rim.
- With ShaguTweaks' "Hide Errors" on (it makes Lua's error() do nothing),
  the raid calendar's reader could half-read bad data from the Discord bot
  or loop on it. It keeps the real error() now.
- "Report a problem" stopped with "bad argument #2 to tonumber" instead of
  opening the report (the game's memory count comes back as two numbers).
- The "You: name · officer" line at the top of the window has a fixed box,
  so the self-check no longer flags it as past the window's edge.

## 5.5.3

**Vault templates**
- **GuildBankster built in** (by Weird Vibes, MIT, with the author's
  permission): the guild bank window gets a **Templates** tab. Drag items
  from your bags onto the slot grid; left-click a template slot to pick it
  up and place it elsewhere, right-click to clear it; right-click a bank tab
  to turn its template on (green) or off. Its **Restock** button fills the
  active tabs from your bags and bank, merging partial stacks first. Unlike
  GuildBankster it never withdraws: a slot holding another item than its
  template is left alone and named in chat. The guild bank also
  opens from the in-range bankers (Koma, Chesmu, Randolph Montague, the
  Darnassus tellers, the caravan kodo and mule).
- It uses BoW-EPGP's templates: the Templates page and the guild bank
  window show and change the same ones, and the page's **Restock** uses the
  same restock while the guild bank is open. Templates you made in
  GuildBankster come over once. If GuildBankster itself is still installed,
  BoW-EPGP leaves the guild bank window to it.
- (Test build fix) Opening the Templates tab threw an error: Turtle's bank
  tabs have no pressed texture to grey out. Only the textures a tab has are
  tinted now.
- Restock in the guild bank window said "restock finished" and did nothing
  when no template was on. It now says how to turn one on (right-click a
  bank tab in the Templates tab), or that the ones on are already full, and
  it goes back to the tab you were on instead of the first one.
- (Test build fix) Restock took items that didn't match the template out of
  the guild bank into your bags (GuildBankster's way of making room). It no
  longer withdraws anything.
- **Shift+click a guild bank slot** while Templates is open: it fills the
  Item, Slot and Count boxes (an empty slot fills just its number) and
  switches to that tab. Without Templates open, the guild bank's own
  Shift+click works as before.
- Shift+click on a bag item or a chat link no longer needs the cursor in the
  Item box first: it goes to the item box of the page you're on.
- **Copy the vault's layout** counted slots emptied by a withdrawal (Turtle
  keeps them as item 0) as items, and the Templates list could stay empty
  after a copy. Emptied slots are now empty, and a slot saved without an
  item is dropped instead of breaking the list. Copy again to refresh an
  old template.

**Fixes**
- If part of BoW-EPGP fails to load (a broken or mixed-up install, or an
  error from another addon), it now says which part in chat at login and
  how to fix it. Before, the minimap icon just showed the library's stock
  menu (Profile, Enabled, Debugging, About) and an empty tooltip, and
  clicking it did nothing.

## 5.5.2

**Fixes**
- Resets: on the This week cards (battleground, Darkmoon Faire, Edge of
  Madness) the bar ran through the bottom line of text. The cards are a
  little taller and the bar sits under the text.
- Resets: a card's tooltip now opens under the card, lined up with it, so it
  no longer runs off the right of the screen (Timbermaw, ZG) or lands on
  top of the cards beside it; it doesn't repeat the raid's name either.
- Resets: a hovered card lost its gold highlight after a second (the
  once-a-second countdown refresh repainted its border). It now stays lit
  until the mouse leaves.
- The card under the Raid menu called a raid that had already started the
  "Next raid" (with only its start time). It now says **Raid now · started
  55m ago** while a raid is on, and **Next raid · in 2d 4h · Fri 21:00**
  before one. Times are your computer's clock; hover the card for the full
  date and the server time.

## 5.5.1

**Menus**
- EPGP moved into **Raid**: Standings, EP/GP Log and Wishlist sit with the
  Calendar, Soft-res and Resets, so the window has four menus (Raid, Guild,
  Officer, Settings).
- **The minimap right-click menu** is our own now: a header with the addon's
  icon, an icon on every line, gold headings with a rule, a gold hover
  stripe, a count on Pending trades, and a quick fade in. Submenus open on
  the side with room (to the left when the button is on the right of the
  screen) and their arrow points that way. Its **Pages** section has one
  submenu per window menu (Raid, Guild, Officer) with every page.

**Resets: a board of cards** (Raid > Resets)
- **Raid resets**: a card per reset group with its icon, a live countdown,
  the date, a bar of how much of the lockout is gone, and SAVED (red) or
  FREE (green); hover for which of your characters are saved.
- **This week**: the battleground of the day (and tomorrow's), the Darkmoon
  Faire (OPEN / CLOSED, when it moves) and Edge of Madness, each with a bar
  to the next change.
- **World buffs**: your capital's Onyxia and Nefarian heads; one that can
  drop now breathes green, one that's up counts down to the next.
- **World bosses**: a card each with its icon; locked ones are red and greyed
  with the time left.
- The cards fade in one after another, the bars grow in, the countdowns tick
  every second.

**Fixes**
- **Take all** under master loot did nothing on some corpses. It now reads
  the corpse at the moment you click (not the list from when it opened),
  loots from the last slot up, and says what it did. If the game still keeps
  anything (coins or items it won't hand to an addon), the game's own loot
  window opens a second later so you can click them off by hand.
- The master looter's award box docked in a chat panel was still small: its
  header took half its height. Docked, the header is now one row (a small
  icon, the item's name, the close button) and the bidding info lines step
  aside, so the box is about a third shorter and shows that much bigger in
  the same panel. Undocked it looks as before.

## 5.5

**Award box** (master looter, when bidding closes)
- The bids as a **ranked board**: place, name in class colour, bid, PR; the
  winner lit in gold with their **PR after** the GP; items won tonight,
  wishlist marks and the TM rollers.
- One big **Award to Name** button, with Reopen and Cancel. **Click another
  bidder** to award it to them instead (announced in chat). The bid list
  below steps aside while the box is up.

**Roll popup** (raiders, soft-reserve raids)
- A badge with what the roll means for you: *You soft-reserved this · +10*,
  free roll, or can't roll.
- A **live leaderboard**: best roll first and lit, your row marked, the SR+
  bonus split out, and who may roll but hasn't yet.

**Soft-reserve: bank and disenchant**
- The loot window: **Bank** on hard-reserved items, **D/E** once nobody
  rolled, Bank / D/E in **Give**, **Roll all, one by one** and **Bank / D/E
  the rest**.
- A compact **roll board** next to the loot window. Nobody rolled: **Raid
  roll**, **Bank · Name** or **D/E · Name**.

**Standings**
- **In the raid / Guild / Alts** views on one line with Group by class, the
  class filter and Find. Alts lists each alt with its main's points.
- **Your row pinned** above the list (click it to scroll to you).
- Each row's place, a **PR bar**, and **Week**: the PR change over 7 days.
- Players below minimum EP are greyed with a note, in place.

**Loot tab**
- Grouped **by night**, with the weekday, the zone, items and GP.
- Item icons, coloured **bid tags** (MS, FLEX, OS, TM, D/E), GP in gold,
  *to trade* on pending trades.
- A **totals strip**, **Find** (player or item) and a bid filter.

**Minimap**
- The tooltip is a **card**: EP, GP and PR side by side, your place in the
  raid and the guild, the week's change, a PR bar and tonight's EP / GP.
- The menu is **grouped under headings**: Raid night, Tabs, Help.

**Calendar tab** (new): raid sign-ups from Discord, soft-reserves in game
- The guild's raids from **raid-helper** (Discord), through the same
  RaidCalendarBot the RaidCalendar addon uses: date, leader, who signed up
  per role. **Link your Discord** once (the bot asks you to confirm in a DM),
  then **sign up** with your role and spec, or as Late / Maybe / Bench /
  Absent. Your role is remembered per raid type.
- **Soft-reserves picked in game** instead of on raidres: an officer opens a
  sheet for a raid (items each 1-3, SR+ per week, hard-reserves with
  Shift+click, locks when the raid starts); raiders pick from the raid's item
  list. SR+ grows each week a raider reserves the same item without getting
  it. **Use for this raid** puts the picks where the raidres import went, so
  rolls work the same. The raidres import still works.
- The RaidCalendar addon's Discord link and roles are taken over once.

**Guild tab** (new): the guild bank
- **Bank alts**: tick *This character is a bank alt* on the bank character;
  its bags, bank and gold go to the guild whenever its bank changes.
  Everyone keeps a copy, so the list is there while the alt is offline (a
  member passes it on when asked, marked with its real age). Find an item,
  see which alt holds how many, and **Ask for it** (with a note).
- **Requests**: officers **Approve**, **Deny** or mark **Given**; the raider
  gets a whisper.
- **Boards**: what the bank sells and what it wants (with a reward), posted
  by officers; **Whisper** the officer about one.
- **Vault** (Turtle WoW's guild bank): opening it at a banker reads it, and
  an officer's copy goes to the guild, so everyone can look without a
  banker.
- **Templates** (officers): what each vault slot should hold and how many;
  **Copy the vault's layout**, set slots by Shift+clicking items, tick the
  tabs to restock, then **Restock** deposits from your bags (and bank, when
  open), one item at a time, and tells you what was short.
- GuildBankViewer's and GuildBankster's saved data come over once.

**Guild tab: Crafters** (instead of Profesjonell)
- Opening a profession window reads its recipes; each character's list goes
  round the guild and everyone keeps it, so offline crafters show too.
- **Item tooltips** say who can make the item (*Crafted by*), and on a
  pattern or recipe who already knows it.
- The **Crafters** view: every recipe with who knows it, by profession and
  Find; **Whisper a crafter** (someone online first).
- `?prof <item>` in guild chat: one answer from someone with BoW-EPGP.
- Officers: forget a player, purge characters who left the guild.
- Profesjonell's saved recipes come over once.

**Guild tab: Attunements** (instead of Attunely)
- Your attunements are found by themselves: the item (bags, bank, gear),
  the quest (turned in, or in the server's, pfQuest's or Questie's list),
  being inside the raid or saved to it. They go to the guild.
- The **Attunements** view: guild, online or the raid, one column per raid
  (Onyxia, MC, BWL, ES, Naxx, the Kara key and scepter); **Post who's
  missing** a raid in raid / party / guild chat; **Ask everyone**.
- Officers mark a raid done or not for a player; that player's addon checks
  it came from an officer.
- Speaks Attunely's messages, so players with either addon see each other.
  Attunely's saved data comes over once.

**The window: five menus, each with a side menu**
- Instead of twelve tabs, five menus at the top, each with its icon:
  **EPGP** (Standings, EP/GP Log, Wishlist), **Raid** (Calendar, Soft-res,
  Resets), **Guild** (Bank alts, Vault, Requests, Boards, Crafters,
  Attunements), **Officer**, for officers only (Points, Loot, Raid night,
  Vault templates, Guild config, Decay & Backups) and **Settings**.
- Each menu's pages are a side menu on the left, like Settings: an icon, a
  count where there's one (raids coming, bank alts, requests waiting, posts,
  crafters), a stripe on the chosen one and its icon pops. Under it a few
  figures: the next raid (Raid), the bank alts' gold and requests waiting
  (Guild). A menu opens on the page last open in it.
- The window widens by the side menu; the pages keep their size.

**Fixes**
- Master loot: **Take all** took nothing at or above the loot threshold
  (greens, by default: Blood of Heroes in the open world, say). Those go to
  you as a master-loot assignment now; a bind-on-pickup one is confirmed.
- The master looter's award box docked in a chat panel came out unreadably
  small (it shrank to fit the panel's short height). Docked, it is now made
  short instead: as wide as the panel, Bank / Disenchant and Award / Reopen /
  Cancel on one row, no hint lines, at most 4 bidders on the board (then
  "+N more"). It still fits inside the panel, at a bigger size.

**Guild pages**
- Each view has a header (its icon, title and a line about it); item lists
  show each item's icon, Crafters a profession icon for recipes that make no
  item; Attunements names in class colours.
- The bottom buttons no longer touch (Whisper on Boards sat on the row above).
- Crafters: a recipe saved twice by Profesjonell (the item and its spell) is
  one row; recipes it saved without a profession get one from their name
  where it tells (Enchant ..., ... Potion, ... Scope), Other last.

**Soft-res tab: Local SR**
- **Use a local SR sheet** next to Import: pick one of the guild's SR sheets
  (Calendar tab) and the rolls use it instead of a raidres export. It
  follows the sheet: a pick made later is in the rolls too, and names
  matched by hand stay matched. **New sheet** opens the Calendar tab.

**Calendar tab: Resets** (TurtleCalendar's features; MIT, credited)
- **Raids** / **Resets** at the top of the Calendar tab.
- Raid resets for your realm (40-man raids, Onyxia, Lower Karazhan, ZG and
  AQ20, Timbermaw Hold), when and in how long, and which of your characters
  are saved (read from the raid info whenever you log in or it changes).
- The battleground of the day and tomorrow's, the Darkmoon Faire (where,
  closed on Wednesdays, when it moves), Edge of Madness's boss in ZG.
- World buffs: a head going up in Stormwind or Orgrimmar is heard and told to
  the guild; the list says when the next one can drop.
- World bosses: a kill near you starts your 7-day lockout and is told to your
  group and the guild; a kill by your raid locks you too.

## 5.4

**A loot window of its own**
In master-loot raids, opening a corpse shows BoW-EPGP's loot window instead
of the game's (or pfUI's). Off in Settings > Bid window.
- **Master looter, EPGP**: each item's GP, bind and who wants it
  (wishlists, top PR); **Call bids** and **Give** per item (Give: who wants
  it, then bank / D/E, then the raid); the countdown and bids while bidding;
  who got it after. **Call bids on all, one by one** and **Bank / D/E the
  rest**. Alt+click still calls for bids.
- **Master looter, soft-reserve raids**: who reserved each item (or HR, or
  free roll); **Roll** and **Give** (Raid roll, soft-reservers first); the
  roll's countdown, then the winner with **Award**.
- **Raiders**: the price and your PR after it; your wishlist and
  soft-reserves picked out; what's happening to each item.
- Greens, mats and coins on one line, with **Take all**.

## 5.3.3

- **Docking: Lock it to the dock** (on by default). Docked in pfUI's right
  or left chat panel, the bid window stays in the dock and can't be
  dragged. Untick it to drag it from there (where you moved it is kept).
- **My own spot** is gone from *Dock the bid window*. If you had it, the bid
  window floats: drag it where you want it.

## 5.3.2

- **Docking**: the bid window can be dragged while docked. It keeps how far
  you moved it from its dock (each dock its own); *Put the bid window and
  roll popup back in place* (Windows) puts it back in the dock. *Lock the
  bid window and roll popup in place* still stops it moving.
- *Set my spot...* and *Show where it docks* are gone. *My own spot* starts
  in the bottom right corner (or the spot you set before): drag the window
  to move it.
- **Bid window scaled up** (Windows > Bid window and roll popup, e.g. 150%):
  the countdown bar ran out of the window; now it stays inside (the roll
  popup's too). The bid buttons' labels were cut off ("FLE" for FLEX, "PAS")
  after a scale change; they're set again at the new scale.

## 5.3.1

- **Alt+middle-click opens bids again** from bags made by other add-ons
  (pfUI and others built on the game's item buttons). Since 5.2 only the
  game's own bag buttons took the middle click. Bagshui is still left alone.
- **Loot add-ons**: Alt+click on a loot slot that doesn't keep the item's
  quality (pfUI's loot window) now asks the game for it, so the bid call
  still goes out.

## 5.3

**Points that can't get lost**
- **Two officers at the same moment**: each officer's game reads points from
  its copy of the guild roster, which lags a few seconds. When two officers
  changed one player in those seconds, the second write could wipe out the
  first. Now, after writing a note, BoW-EPGP looks at it again once the
  roster has caught up: if another officer's change (seen on the shared log)
  wrote over yours, yours is put back, once, and officer chat is told. If the
  note shows something nobody logged, nothing is changed and you are told to
  check the log.
- **Check notes** (Decay & Backups): everyone's officer note against the
  EP/GP log since a starting point (saved after each decay, reset, restore or
  import). Lists who doesn't match: changed by hand, or an award missing.
  *Start again from now* sets a new starting point.

**Raid nights**
- **Start of raid checklist** (Raid night tab, minimap menu > Raid,
  `/bowepgp checklist`): loot method, loot mode, soft-reserves and who
  reserved nothing, offline raiders, raiders outside the guild, standby,
  on-time and boss EP, pending trades and who lacks the addon, in one list.
- **End of raid wrap-up**: the latest night on the Raid night tab also lists
  how the standings moved (PR and place before and after, EP and GP).
  **Thank the raid** says the night in one line in raid chat (asks first).
- **Your night**: when you leave the raid, a small window shows what the night
  did for you: EP, items won, your PR and place among the night's raiders
  before and after, your attendance. Once a night; Settings > Alerts turns it
  off; `/bowepgp mynight` or the minimap menu shows it again.
- **Where you'd stand** in the bid window: before you bid, your place for
  MS, FLEX and OS (green if you'd win); after a bid that isn't winning, how
  much EP would put you past the one ahead, and whether another bid would
  place you higher. Settings > Bid window can hide it.
- **PR over time**: type one player in the EP/GP Log's Player box for a bar a
  week of their PR over the last 8 weeks (hover for the numbers).

**Getting started**
- **A tour** of the window for new characters the first time they open it:
  EP, GP and PR, the bid window, the main tabs, the minimap icon. "Tour" in
  the minimap menu shows it again.
- **Every Settings list previews the option under the mouse** (banner style,
  bid window style, docking...) in the preview, before you pick it.

**"You won" banner**
- **Blades of Wrynn banner**: the blue flames of the lion logo burn: they
  flicker, small tongues of fire lick upwards and blue embers rise off the
  logo.
- **More celebrations** with the "You won" banner (Settings > Alerts >
  Celebration). The preview plays the one picked:
  - Confetti, Gold coins (thrown from the corners, spinning), Fireworks
    (rockets that burst into sparks), Stardust, Snow.
  - **Crossed blades**: two swords swing in and cross behind the banner with
    a clash of sparks (on the Blades of Wrynn banner, big, behind the lion
    like a crest).
  - **Blue fire burst**: a wall of blue flame licks up the banner, then blue
    embers fall.
  - **Lion's roar**: gold shockwaves rush out and the banner shakes.
  - **Item rain**: the icon of the item you won rains down, turning over.
  - **Gem shower**: cut gems in the item's colour (purple for epic, blue for
    rare...), tumbling.
  - **Loot bag pop**: a sack pops up, shakes, and bursts into coins and gems.
  - **Rose petals**, **Balloons**, **Shooting stars** (with glittering
    trails), **Lightning** (bolts striking the banner) and **Lanterns**.
  - **Random**: a different one each time you win.
- **Amount** (Light, Normal, Heavy) and **In the item's colours** (confetti,
  fireworks, stardust, balloons, petals and shooting stars take the item's
  quality colour), next to the celebration.
- The celebration list is grouped (Party, Sky, Guild, Loot, Surprise) in two
  columns, and the preview plays the one under the mouse straight away.
- A banner never has more than 260 particles at once (Heavy amounts, many
  shooting stars), so a big celebration doesn't cost frame rate.
- New textures: restart the game (not just /reload) after updating.

## 5.2

**New: Settings with a sidebar** (for this character)
- The Settings tab is now split into sections on a sidebar: Windows, Bid
  window, Docking, Colours, Animations, Alerts, Sounds and Share. It remembers
  the last one.
- **Colours**: a colour wheel (and presets) for the background, the border
  and the accent of every BoW-EPGP window, the bid window and the roll popup.
  The panels inside the windows take the background colour too.
  - Background presets: Dark, Black, Slate blue, Warm brown, Forest green,
    Wine red. Border: Grey, Gold, Blue, Red, your class colour, none. Accent:
    Gold, Blue, Green, Purple, Red, Silver, your class colour.
  - With pfUI, **Default** keeps pfUI's own colours; any other colour is used
    over them.
- **Opacity** of BoW-EPGP's windows, and on its own of the bid window and roll
  popup: sliders, 20% to 100%.
- **Sliders** for the sizes: windows and popups 50% to 150%, text 80% to
  140%, list rows 14 to 28 px. The windows' size applies when you let go of
  the slider; the popups' size and the opacity change as you drag. The
  sliders are flat, in the accent colour, and stay inside their row.
- Text size back at exactly 100% now applies (it stayed at the size before).
- Changing the text size no longer cuts labels off, and a description that
  wraps onto more lines pushes the settings under it down instead of
  running into them. At a big text size the window grows taller for the
  section, so nothing runs over the buttons under it (back when you leave
  Settings).
- Dropdown lists open above the bid window and the roll popup (they were
  hidden behind them).
- **Sounds**: a sound when the bid window pops up (off by default; any of the
  win sounds).

**New: "You won" banner styles** (Settings > Alerts)
- **Classic**: the dark box, its gold border turning the item's colour, with
  a light sweeping across it and a ring off the icon. It slides down.
- **Glory**: no box. A dark band fading out at both ends, lines in the item's
  colour above and below, light rays turning behind the icon, a ring and
  sparks off it, twinkling stars, a big "YOU WON!". It pops in.
- **Minimal**: one slim line ("You won [item] MS · 50 GP"), the item's colour
  drawn in under it. It fades in.
- **Center stage**: a band across the whole screen, a big icon in turning
  light rays, a big "YOU WON!", stars. It zooms in; confetti rains from the
  top of the screen.
- **Blades of Wrynn**: a royal blue war banner across the screen, with a
  gold trim, forked tails and gold tassels, rippling in the wind. The
  guild's lion logo rises out of it, with gold light turning behind it.
  "YOU WON!" in gold next to the item, both centred on the banner. Gold dust
  drifts over it. It drops in from the top.
- **Raid warning**: big outlined text like a raid warning ("You won
  [item]!"), no box. It pops in.
- **Confetti**: with any style. Paper strips, discs, curls and stars shot up
  from the banner's corners, turning over as they flutter down.
- New textures for these (the addon's `Textures` folder). **Restart the game
  after updating** (a /reload doesn't find new files).
- The Alerts preview plays a small real banner in the chosen style, again as
  soon as you change it; **Try it** shows it on the screen. The rays, sparks,
  stars and confetti follow the animation settings (none with animations
  off).

**New: live previews in Settings**
- A preview panel inside the window, on the right of the Settings page (the
  window widens for it), plays a short animated loop for the section you are
  in, built from your current choices. It follows your
  animation settings, so with an animation off that part jumps.
  - **Bid window**: a whole bid. It pops up (folded, with a sound?), PASS
    asks "Sure?", you bid MS, the last seconds pulse, and it closes by itself
    or not.
  - **Colours**: a window and a popup in your colours and opacity, over a
    moving game world.
  - **Windows and text**: list rows (height, stripes, text size), and
    dragging a popup, which doesn't move when locked.
  - **Animations**: a window opening, tabs, hover and press, the timer bar,
    a changed row glowing, at your speed.
  - **Docking**: the bid window popping up in its dock, at its size and side.
  - **Alerts**: a toast, the "You won" banner and the minimap glow.
- The window widens first, then the preview fades in.
- Close it with X (the window narrows again); **Show preview** brings it
  back.

**New: Report a problem**
- One text with everything needed to fix a problem:
  - what happened (you type it);
  - the BoW-EPGP version, game client and language;
  - the UI scale and screen;
  - frame rate and memory;
  - officer or raider, raid and loot method;
  - pfUI and its skin errors, and your other loaded addons;
  - your settings;
  - a fresh self-check, the errors, and the end of the debug log.
- No names in it.
- Open it with **Copy report** in the Errors window, **Report a problem** in
  the minimap menu, or `/bowepgp report <what happened>`. It comes up
  selected, ready for Ctrl+C.

**More options:**
- **Text size** for every BoW-EPGP window, separate from the window size,
  and the **accent colour** for buttons, tabs and headings (see Sliders and
  Colours above).
- **Stripes**: every other list row a little lighter.
- **Lock** the bid window and roll popup in place. Both now remember where
  you dragged them between sessions; one button puts both back.
- **Close by itself**: the bid window can close 5 s after you bid, or 5 s
  after bidding closes. Not for the master looter's award box.
- **Fold / unfold**: a new **-** / **+** button folds the bid window into the
  Slim bar and back, for that item. **Open as the Slim bar** starts every bid
  folded.
- **Sound in the last 5 seconds** if you haven't bid yet. Two more sounds to
  pick from: Raid warning and Ready check.
- **Ask before PASS**: the first click turns PASS into "Sure?" for 3 seconds.
- **Show in the bid window**: turn off any of the priority note, who had it
  before, what you wear, your PR if you win, and "on your wishlist".
- **Share**: copy another of your characters' settings, or export them as
  text and import someone else's.

**Window options:**
- Size of BoW-EPGP's windows (the main window, the roll window, the other
  windows), from 50% to 150%.
- Size of the bid window and the raiders' roll popup, on its own.
- Bid window style:
  - **Normal**: as before.
  - **Compact**: the item, the costs and the bid buttons, then your bid. No
    info lines or bid list.
  - **Slim bar**: one bar with the item, your bid and place, the five bid
    buttons with their cost, and the countdown. Click another button to change
    your bid. The master looter still gets the full window for the award box.
- **Docking** (its own section): the bid window pops up in a dock and can't
  be dragged there.
  - **pfUI: right or left chat panel**. It docks even when the panel has no
    chat in it (a meter like DPSMate sitting there instead, or the panel
    hidden), and with no chat panel at all, above pfUI's info bar on that
    side. It stays clear of the info bar under the panel and is never taller
    than the panel: it shrinks to fit, and Normal and Compact then stretch
    to fill the dock's width (wider bid buttons, more room for the text).
  - **Style in the dock**: Compact (the default, it fits a dock best), Slim
    bar, or as outside the dock.
  - **My own spot**, with any UI: **Set my spot...** shows a box to drag and
    size; **Done** keeps it.
  - **Size in the dock**: 40% to 100% of the dock's width; **Sits at its**
    bottom or top. **Show where it docks** outlines the dock for a few
    seconds.
- The bid window now remembers where you dragged it. **Put the bid window back
  in place** moves it back to the top.
- `/bowepgp selfcheck` also checks the Compact and Slim styles.

**Fixes**
- Text that wraps no longer overlaps the line below it at small UI scales
  (e.g. 0.64), where the game reports text heights too small. The height is now
  worked out from the text's length and the window's width as well. This covers
  the bid window, the raiders' roll popup, the master looter's roll window and
  the award box.
- `/bowepgp selfcheck` now also checks the bid window after a bid, the roll
  popup and the roll window.

## 5.1.2

**Fixes**
- Bid window: a line that wraps (e.g. "PR ... if you win: MS/FLEX ... · OS
  ...") no longer runs into the "Your bid" box below it, and the "Your bid" box
  grows when its status needs two lines. The PR line and "Waiting for the
  master looter" are also shorter, so they usually fit on one line.
- Loot rolls (soft-reserve raids): when an item is won with MS, OS or SR and
  someone else rolled TMOG, the best TMOG roller now gets it first for the
  appearance and trades it to the winner, as in EPGP raids. It's announced in
  raid chat, Award gives it to that player ("Award to X (TMOG)"), and the
  raiders' roll popup shows who gets it first. With several copies, TMOG
  rollers are matched to the winners in order.
- Standings (and the other lists in the window) showed only about 14 of
  their 18 rows, with empty space under them, on clients that report a
  list's height scaled down. The rows now fill the list area.
- Bid window: solid background with pfUI (pfUI's panel transparency let the
  game world show through behind the text).

## 5.1.1

**Fixes**
- Right-clicking the minimap icon could freeze the game and then close it
  (seen with pfUI and Bagshui). The pfUI menu skin searched every frame in the
  game, including the thousands other addons make, and the search had no end
  if the game ever listed a frame twice. It now only looks at the menu's own
  frames, and can no longer restart itself while running.
- Master looters hovering a bind-on-equip item in their bags no longer change
  how a bag addon's (e.g. Bagshui's) item buttons react to clicks; only the
  game's own bag buttons are set up for Alt-click bidding.
- Importing soft-reserves no longer fills chat with "ERROR: JSON: trailing
  characters at ..." lines when an error-catching addon is installed. The
  import worked all along; those were the importer's own discarded attempts.
- Pasting a soft-reserve export into a box that still held text (without
  clearing it first) could fail with "That isn't a whole raidres export", or
  even import the older text instead. The newest export in the box is now
  found wherever the paste landed, and after a failed import the box's text is
  selected, so the next paste replaces it.
- The loot roll popup's item icon always had a purple (epic) border; it now
  shows the item's own quality colour.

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
- The "·" in the on-time EP summary showed as a broken character. The tests
  now check that every file is valid UTF-8.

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
- **Item price and priority note** (officers: right-click an item on the
  Wishlist tab, or `/bowepgp item <item>`): a GP price that replaces the price
  list's, and a note like "Prio: tanks" shown in the bid window. Shared with
  the guild; clients only take them from officers.
- **Change main** (Standings → Alts, or `/bowepgp changemain <old> <new>`):
  the new main takes over the EP and GP, the old main and its alts become
  alts of the new one. Logged, so it can be undone.
- **Loot report** (Raid night list, 4 or 8 weeks): items, GP and nights per
  player, and dry spells (came to half the nights or more, won nothing).
- **Inactive players** (Decay & Backups): points but no raid EP for 4, 8 or 12
  weeks; **Reset** (0 EP / base GP, logged, backup first) or **Make alt**.
- **Backup as text** (Decay & Backups): copy everyone's EP/GP into Discord,
  paste it back later as a backup to restore.
- **Wanted tonight** (Raid night tab): on entering a raid, raiders' clients
  share which of their wishlist items drop there; officers see each item and
  who wants it. Raiders are told what from their wishlist can drop.
- **Boss log**: kill times and wipes per boss, and who left early, at the top
  of the Raid night summary.
- Standby EP on a raid night counts as attending it.
- Bid window: your PR now and if you win (MS / FLEX and OS).
- Soft-reserve import reads the export even with other text left in the box,
  and clicking the box selects its text so a paste replaces it.
- Redesigned bid window in the main window's style: the item with its icon,
  the costs on each bid button, a countdown bar, bidders grouped MS / FLEX /
  OS / TM with your row highlighted and your place in line, and for the
  master looter an award box naming the winner, the GP and who is next.
- The BoW-EPGP window: one window with tabs (Standings, Points, EP/GP Log,
  Loot, Guild config, Decay & Backups) instead of the long minimap drop-down and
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

**Animations**
- The window and dialogs fade and slide in and out; the tab underline slides;
  lists and text boxes glide when scrolled; buttons and list rows ease their
  hover colour, and buttons sink when pressed.
- Standings: a changed row glows green or red and counts to its new EP/GP.
- Bid and roll windows slide in; the bid window flashes the item's quality
  colour and its border pulses red in the last 5 seconds.
- Toasts for BoW-EPGP messages while the window is open, a "You won" banner
  with a sound (`/bowepgp winsound`), and a glowing minimap icon when
  something needs you.
- A **Settings** tab for everyone with all of these options, per character:
  each kind of animation, speed, the frame rate they pause under, toast and
  banner times, sound, minimap glow, previews and defaults. The officers' tab
  is now **Guild config**. `/bowepgp animations on | off` too. New
  per-character saved variables `sepgp_anim_off`, `sepgp_anim_prefs`.

**Finding problems**
- `/bowepgp errors`: the last 20 BoW-EPGP Lua errors with where they happened,
  in a window to copy them from (newly saved variable `sepgp_errors`).
- `/bowepgp selfcheck`: opens every tab and dialog and reports errors, cut-off
  text, and buttons past the window's edge or overlapping.
- Minimap menu: officers get **Tabs**, **Raid** and **Tools** submenus;
  raiders a short list.
- The minimap menu showed **Close** twice.
- **Inactive players** did not open (an error in the game's Lua 5.0 the
  tests missed; the tests now behave like Lua 5.0 there).
- Self-check fixes from the first in-game runs: pfUI's border and shadow
  (also the shadow inside the border) are no longer reported as running past
  the window's edge, and a real one now says which edge and by how much; the Alts note wraps
  inside its dialog; the bid window's icon no longer counts as a button under
  the item's hover area.
- The "You won" banner showed behind the window; a dropdown's text moved to
  the middle after it was clicked.
- Alts dialog wider (names with "(other guild)" no longer cut off), with the
  red X like the other dialogs. One failing animation can no longer freeze
  the others half-way (a window could stay see-through); the self-check now
  also reports cut-off one-line text.
- The copy / paste window (Export, Import): the text ran under the scroll bar
  and was cut off on the right, and the Import button hung below the window.
  It is larger now, the text fits beside the scroll bar, the button sits
  inside, and the self-check looks at it too.
- "You won" sound to choose from in Settings (picking one plays it, **Play**
  plays it again): Legendary (default) and Loot drop, made for BoW-EPGP (in
  `Sounds\`), the game's Loot coins, Jackpot (coin sounds one after another), Coin purse, Coins counted, Money window, or your own
  `Sounds\win.wav`. `/bowepgp winsound <name>` too.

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
