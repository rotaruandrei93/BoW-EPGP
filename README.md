<p align="center">
  <img src="docs/images/header.jpg" alt="BoW-EPGP: loot, raids and guild life for Blades of Wrynn" width="100%">
</p>

<p align="center">
  <a href="https://github.com/rotaruandrei93/BoW-EPGP/releases/latest"><img src="https://img.shields.io/github/v/release/rotaruandrei93/BoW-EPGP?label=Download&style=for-the-badge&color=d4a017" alt="Download the latest version"></a>
  <a href="https://discord.gg/XDMJVczNcY"><img src="https://img.shields.io/badge/Discord-Join%20us-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Join our Discord"></a>
  <img src="https://img.shields.io/badge/WoW-1.12%20Vanilla-8b5a2b?style=for-the-badge" alt="For WoW 1.12">
</p>

<h3 align="center">Fair loot. Easy raids. One window for your whole guild.</h3>

<p align="center">
BoW-EPGP is the <b>Blades of Wrynn</b> guild addon for World of Warcraft 1.12.<br>
It runs our <b>EPGP loot system</b>, shows <b>raid sign-ups from Discord</b>, handles <b>soft-reserve rolls</b>,<br>
and keeps the <b>guild bank, crafters and attunements</b> one click away. You don't need to know anything about addons to use it.
</p>

---

## ⚡ In 10 seconds

- 🗡️ **Bid on loot with one click.** A window pops up with the item, what it costs you and where you'd stand.
- 📊 **See where you stand.** Everyone's points and priority, live, with your own row always on top.
- 📅 **Sign up for raids in game.** The Discord raid sign-ups show in game. Pick your role and sign up without alt-tabbing.
- 🎲 **Soft-reserve rolls done for you.** No more RollFor. Rolls, SR+, main spec +1 and winners are handled for you.
- 🏦 **Guild bank, crafters, attunements.** Find who has an item, who can craft it, and who's attuned.
- ⏰ **Resets, world bosses and world buffs.** When things reset, what you can still kill, when heads go up.
- 🎨 **Make it yours.** Colours, sizes, animations, sounds, a "You won!" banner, a **Blizzard look** if you prefer the game's own frames, and a **new ForeverUI look** (6.2) to match that addon.

---

## 📥 Install in 3 steps

1. **Download** the latest `BoW-EPGP-vX.Y.Z.zip` from the **[Releases page](https://github.com/rotaruandrei93/BoW-EPGP/releases/latest)**. Pick the file named like that, *not* "Source code".
2. **Unzip** it into your `World of Warcraft/Interface/AddOns` folder.
   You should end up with `Interface/AddOns/BoW-EPGP/BoW-EPGP.toc`.
3. **Restart the game** and click the **BoW-EPGP icon** on your minimap. That's it!

> [!TIP]
> **Updating?** Delete the old `BoW-EPGP` folder first, then unzip the new one. Everyone in the guild should use the **same version**: bids and synced settings only work between matching copies.

> [!WARNING]
> Used GitHub's green **Code → Download ZIP** button instead? You'll get a folder called `BoW-EPGP-main`. Rename it to exactly `BoW-EPGP`, or the game won't load it.

---

## 🧮 How EPGP works (the 20-second version)

<p align="center">
  <img src="docs/images/how-pr-works.png" alt="EP divided by GP equals PR" width="90%">
</p>

- You **earn EP** just by raiding: boss kills, showing up on time, waiting on standby.
- You **spend GP** when you win an item.
- Your **PR** (priority) is **EP ÷ GP**. When an item drops, **the highest PR wins it**.
- So someone who raids a lot and hasn't had loot in a while gets first pick. Points slowly **decay** over time, so old points matter less than new ones.

Bid types, from first to last pick:

| Bid | Meaning | Cost |
|---|---|---|
| 🔴 **MS** | Main spec, an upgrade you'll use | Full GP |
| 🟠 **FLEX** | Main spec, but happy to let someone else have it | Full GP |
| 🟢 **OS** | Off spec | Reduced GP |
| 🔵 **TM** | Transmog only (a random roll) | 0 GP |

---

## 🗡️ Loot bidding

When the master looter puts an item up, the **bid window** pops up for everyone in the raid. It shows:
- what the item costs for each bid type;
- who won it last;
- what you're wearing in that slot;
- your PR now and after winning;
- **where you'd stand** if you bid right now.

Click a button and you're in. Everyone's bids show live, in the order the item will be handed out.

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/popup-bid.png" alt="The bid window"><br><sub><b>The bid window:</b> one click to bid, and you see your place in line.</sub></td>
    <td width="50%" align="center"><img src="docs/images/popup-won.png" alt="The You won banner"><br><br><sub><b>"You won!"</b>: a banner, with confetti if you want it, when the item is yours.</sub><br><br><img src="docs/images/popup-roll.png" alt="The soft-reserve roll popup"><br><sub><b>Soft-reserve rolls:</b> a roll button and a live leaderboard.</sub></td>
  </tr>
</table>

- 💬 Prefer chat? **Whisper** the master looter `MS`, `FLEX`, `OS`, `TM` or `PASS`. It works the same.
- 📌 Closed the window by mistake? Type `/bowepgp bid` to bring it back.
- 🌙 When you leave the raid, **"Your night"** shows the EP you earned, the items you got and your new place.

---

## 📊 Standings

Everyone's **EP, GP and PR** at a glance, highest first, with a PR bar, attendance and how your PR moved this week. Your own row is **pinned on top**. Switch between **In the raid**, **Guild** and **Alts**, filter by class, or search for a name.

<p align="center"><img src="docs/images/raid-standings.png" alt="The Standings page" width="95%"></p>

---

## 🏆 Rankings

Every raid the guild logs on **Chronicle** shows up in the game a few minutes later. It comes through the guild's bot, WrynnPost, so nobody has to upload or press anything. Open **Rankings**: the page fetches the newest raids by itself, and **Refresh** asks again.

- **Last raids:** a podium and every player's DPS or HPS, for the bosses, the bosses and trash together (the default), the trash alone, or one boss, with or without the wipes. The Tanks view has the bosses / trash choice too. **Hover a player** to see their abilities, like on Chronicle: DPS, share, hits and crits, plus their spec, when they died and to what, what hit them hardest, and the best of their class in that fight.
- **Guild · 30 days:** each player's average DPS / HPS per boss kill (HPS is effective healing: overheal left out, shields counted, as on Chronicle), with an arrow showing whether they're up or down on the 30 days before. **Click a player** to open their best fight. Pick a class to see only that class.
- **You:** your average score, raid by raid, and your best fight on each boss (click one to open it), next to the best of your class there. Beat your own best and a banner tells you.
- **Tanks** (a button next to Damage and Healing): the guild's tanks over 30 days, ranked by a **tank score** (0-100), the best 3 on a podium. A tank with only a fight or two leans toward a middling 50 until they have more. Each time someone tanks a boss, it is scored on:
  - **threat** (45): Chronicle's own rank for their damage on that boss (25; the same number as the badge on Chronicle, against everyone of their spec on the server), their lead over the raid's top damage dealer (10), and few boss swings landing on others (aggro lost, 10);
  - **damage per hit** (20): how much each boss hit that landed hurt (armour, blocks, cooldowns), so the tank holding the hardest-hitting mob isn't punished for it;
  - **raid safety** (10): few frontal hits (Cleave, Flame Breath and the like) into the raid;
  - **mitigation** (15): swings avoided or blocked, few crits taken;
  - **debuffs** (10): how much of the fight the boss had Sunder Armor at 5 stacks (half), an attack power debuff (Demoralizing Shout or Roar) and an attack speed one (Thunder Clap, Thunderfury).

  Then **deaths** shrink the whole score: dying at the pull halves it, dying just before the kill takes a tenth off, and each further death a tenth more. Main tanks and off-tanks (a tank who took well under the main tank's share of the boss's swings) are compared with their own kind on threat, damage per hit, avoidance and crits.

  Each tank's build (Deep Prot, Fury-Prot, Arms-Prot, Bear, Paladin) is read from the abilities they used, with their place among tanks of the same build. The threat is an estimate from the log (damage, each ability's bonus threat, stance, Salvation), the way threat meters work. Pick a raid to see each boss's tanks and their scores; on You, your own.
- **Records:** the guild's top damage and healing on every boss, the fastest kill and the kill times, the wipes, the pull of the first kill and who died first most. Bosses not killed yet show their wipes. Click any of them to open that fight.
- **Consumes:** who used what in a raid (elixirs, flasks, juju, potions, food, runes, explosives), how many were taken before the pull, and what they were worth at auction-house prices. Click a player, or press **Raid wide**. Officers get **Check**: tick what everyone should have used (flask, elixir, food, protection potion) to see who went without, and give EP to the rest.
- **Chronicle Link** gives you the raid's Chronicle address to copy. Officers get **Check EP**: who was in the log but got no raid EP that night, and the other way round.

<p align="center"><img src="docs/images/raid-rankings.png" alt="Rankings: a raid, with a player's abilities" width="95%"></p>

<p align="center"><img src="docs/images/raid-tanks.png" alt="The guild's tanks" width="95%"></p>

<p align="center"><img src="docs/images/raid-records.png" alt="Records on each boss" width="95%"></p>

<p align="center"><img src="docs/images/raid-consumes.png" alt="Consumables used in a raid" width="95%"></p>

---

## 📅 Raid calendar and sign-ups

The guild's raids come straight from **Discord** (Raid-Helper, through our raid bot). You see who signed up, like on Discord: class groups, roles, specs and sign-up numbers.

- **Link Discord** once, then pick your role and press **Sign up**, or **Late**, **Maybe**, **Bench** or **Absent**.
- Your last choice is remembered for next time.
- Each raid can have a **soft-reserve sheet**: press **Soft-reserve** and choose your items on the **Soft-res** page, no website needed.

<p align="center"><img src="docs/images/raid-calendar.png" alt="The raid calendar with Discord sign-ups" width="95%"></p>

---

## ⏰ Resets, world bosses and world buffs

Everything you used to check on a website or a spreadsheet:

- raid resets for your realm, and which of your characters are saved;
- the battleground of the day;
- where the Darkmoon Faire is;
- Edge of Madness;
- world buffs: when Onyxia's or Nefarian's head can drop again, and who saw the last one;
- world bosses you can still kill this week.

<p align="center"><img src="docs/images/raid-resets.png" alt="The Resets page" width="95%"></p>

---

## 🏦 Guild bank, crafters, attunements, prices and census

**🏦 Guild bank**: one list of what the guild vault and the bank alts hold, even when they're offline, with where each item is (filter to the vault or one alt). Click an item and **Ask for it**: officers get your request and you're whispered when it's handled. The bank's **for sale / wanted** board is here too.

<p align="center"><img src="docs/images/guild-gbank.png" alt="Bank alts" width="95%"></p>

**🔨 Crafters**: every recipe the guild knows, including Turtle WoW's **Jewelcrafting** and **Survival**. Your own recipes are read and shared by themselves. Item tooltips say who can craft them, and typing `?prof <item>` in guild chat gets an answer.

<p align="center"><img src="docs/images/guild-crafters.png" alt="Crafters" width="95%"></p>

**🗝️ Attunements**: who is attuned to Onyxia, Molten Core, BWL, Naxxramas, Karazhan and more. It's filled in by itself from everyone's addon and from the boss kills you saw. Officers can **post who's missing** before a raid.

<p align="center"><img src="docs/images/guild-attunes.png" alt="Attunements" width="95%"></p>

**💰 AH Prices**: type an item's name (or Shift-click one) and the guild's bot, WrynnPost, answers with its **30-day auction-house average**, plus its cheapest and dearest day. Every price anyone in the guild looks up is listed too, newest first.

<p align="center"><img src="docs/images/guild-market.png" alt="AH Prices" width="95%"></p>

**🔭 Census**: who's online on the realm, from WrynnPost's own `/who` scans: Alliance and Horde, every class and race, and the levels. Look at everyone, one side, or level 60s only. **New Scan** asks for a fresh count (it takes a few minutes).

<p align="center"><img src="docs/images/guild-census.png" alt="Census" width="95%"></p>

---

## 🎨 Make it yours

Open **Settings** to change almost everything, with a live preview as you go:
- **Windows**: the size of every window, the text size and the height of list rows.
- **Bid window**: *Normal*, *Compact* or a one-line *Slim bar*. It can also sit docked inside your pfUI chat panel.
- **Colours**: a colour wheel and presets for the background, border and accent.
- **Animations, Alerts and Sounds**: toasts, the "You won!" banner style, confetti, a glowing minimap icon.
- **Share**: copy your setup to another character.

<p align="center"><img src="docs/images/settings-alerts.png" alt="Settings" width="95%"></p>

### 🏰 New in 6.0: the Blizzard look

Prefer the game's own windows? Open **Settings → Windows & Text → Look** and pick **Blizzard**, then click **Reload Now** (or type `/reload`). **Modern** switches back.

- Every window gets Turtle WoW's iron frame on the textured stone, with the game's red buttons, tabs, tick boxes, dropdowns, scroll bars and close buttons.
- The menus become tabs under the window, as in the auction house, and the side menus become the game's category list.
- Lists and cards are sunk into the window on darker stone, so rows are easy to read.
- The loot window looks like the game's loot window, with the skull portrait. The bid window is the game's loot roll frame with the dragon, and it lists every bid.
- Nothing moves or animates. Things appear at once, as the game's windows do; only the "You won!" banner and the light behind the Rankings winner still play.
- It uses the textures already in your game client. Nothing of Blizzard's is shipped with the addon.

**Playing with [ForeverUI](https://github.com/rotaruandrei93/ForeverUI-Turtle)?** (6.2) Pick **ForeverUI** in the same place: the same layout in ForeverUI's bronze frames, tabs, dropdowns and scroll bars. The pictures come from your ForeverUI folder, so the choice only shows while that addon is loaded.

<p align="center"><img src="docs/images/blizzard-standings.png" alt="Standings in the Blizzard look" width="95%"></p>
<p align="center">
  <img src="docs/images/blizzard-loot.png" alt="The loot window in the Blizzard look" width="52%">
  <img src="docs/images/blizzard-bid.png" alt="The bid window in the Blizzard look" width="40%">
</p>

---

<details>
<summary><h2>🛡️ For officers (click to open)</h2></summary>

Officers get an extra **Officer** menu:

- **Points**: give EP to the whole raid (boss presets for the zone you're in) or to one player, run boss-kill and on-time EP, and keep the **standby** list.
- **Loot**: every item handed out, by night, with who got it, their bid and the GP charged.
- **Raid night**: a summary of the night (bosses, wipes, EP, loot, who left early) to paste into Discord. It also has attendance and loot reports, and an **addon check** that shows who's missing the addon.
- **EP/GP Log**: every change, with **Undo** and **Move**.
- **Guild config**, **Decay & Backups**, and **Vault templates** with one-click **Restock** for the guild bank.
- A **loot window** for the master looter: GP prices, who wants each item, **Call bids**, **Give**, and *Bank / D/E the rest*.
- Practise without a raid: `/bowepgp rehearse` runs a pretend loot night that only you can see.

<p align="center"><img src="docs/images/officer-points.png" alt="The Points page" width="95%"></p>
<p align="center"><img src="docs/images/raid-log.png" alt="The EP/GP log" width="95%"></p>

</details>

---

## ⌨️ Handy commands

| Type this | What it does |
|---|---|
| `/bowepgp` | Lists every command |
| `/bowepgp window` | Opens the main window (or just click the minimap icon) |
| `/bowepgp bid` | Brings the bid window back |
| `/bowepgp history` | Every EP and GP change on your points, and who gave it |
| `/bowepgp want <shift-click an item>` | Adds an item to your wishlist, so you're told when it drops |
| `/bowepgp mynight` | Your night: EP, items and PR |
| `/bowepgp report <what happened>` | Something broke? Saves a report to send us |

**Minimap icon:** *hover* to see your EP, GP, PR and place; *click* to open the window; *right-click* for a quick menu.

---

## ❓ Questions

<details>
<summary><b>The addon doesn't show up in the game.</b></summary>

Check that the folder is called exactly `BoW-EPGP` and that `BoW-EPGP.toc` sits directly inside it: `Interface/AddOns/BoW-EPGP/BoW-EPGP.toc`. Then restart the game, since `/reload` isn't enough for a new addon. On the character screen, check **AddOns** to make sure it's turned on.
</details>

<details>
<summary><b>I don't see my points.</b></summary>

Points are kept in the guild's officer notes. Your guild rank needs permission to *view officer notes*. Ask an officer.
</details>

<details>
<summary><b>The bid window didn't pop up.</b></summary>

Type `/bowepgp bid`. Also check that you have the same version as the master looter: an officer can run the addon check on the Raid night page.
</details>

<details>
<summary><b>How do I link my Discord?</b></summary>

Open **Raid → Calendar** and click **Link Discord**. The raid bot sends you a message on Discord: confirm it, and you're done.
</details>

<details>
<summary><b>I found a bug or have an idea.</b></summary>

Type `/bowepgp report <what happened>` in game, or tell us on our <a href="https://discord.gg/XDMJVczNcY">Discord</a>.
</details>

---

## 📚 More

- 📖 **[The full guide](docs/GUIDE.md)**: every page, button and command in detail.
- 📝 **[What's new](CHANGELOG.md)**: the changes in each version.
- 💬 **[Discord](https://discord.gg/XDMJVczNcY)**: questions, ideas and raid talk.

### 🗂️ What's in the folder

| Folder | What it holds |
| --- | --- |
| `Core` | EP/GP, standings, logs, backups, alts, standby, settings checks and the error log |
| `Loot` | Bids, the bid and loot windows, giving loot, rolls, soft-reserves and trades |
| `Raid` | Boss kills and their EP, on-time EP, the raid calendar, invites, prep and the night's summary |
| `Guild` | The guild bank, crafters, attunements, resets and world buffs, and the rankings, prices and census data |
| `UI` | The main window and its pages, the shared parts, animations and alerts |
| `Skins` | The pfUI look |
| `Libs`, `Textures`, `Sounds` | Libraries, pictures and sounds |

## ❤️ Credits

BoW-EPGP grew out of the original EPGP addon by **Roadblock**, with thanks to **shooty** and **Qcat** (Chinese). It was rebuilt for the **Blades of Wrynn** guild.
It also includes code and data from these MIT-licensed projects:
- **GuildBankster** by Weird Vibes (with the author's permission);
- **TurtleCalendar** by sica42, and prodigeomix's fork (reset days, the Edge of Madness rotation);
- **pfQuest** by Shagu (raid item lists);
- **GuildBankViewer** and **Attunely**.

Ideas came from RollFor, raidres.fly.dev and Profesjonell.

<p align="center"><sub>The pictures above are drawn from the addon's real layout with sample data. The game's own icons are shown as simple stand-ins.</sub></p>
