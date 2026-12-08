[![Join our Discord](https://img.shields.io/badge/Discord-Join%20our%20server-5865F2?logo=discord&logoColor=white)](https://discord.gg/XDMJVczNcY)
[![Tests](https://github.com/rotaruandrei93/bow-epgp/actions/workflows/tests.yml/badge.svg)](https://github.com/rotaruandrei93/bow-epgp/actions/workflows/tests.yml)

# BoW-EPGP
Blades of Wrynn (BOW) Guild Helper addon for the EPGP loot system, designed for Capycraft (WoW 1.12).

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

## For raiders

- `/bowepgp show` – standings window. Your own line is marked `(*)`.
- When the master looter opens bids, a **bid window** appears: click
  **MS / FLEX / OS / TM / PASS**, or whisper the master looter one of those
  words. The window lists bidders by priority (MS, FLEX, OS, TM) and, within
  each, highest PR first – that is the order the item is awarded in.
- `/bowepgp bid` – bring the bid window back if you closed it.
- `/bowepgp history` – every EP and GP change on your points: when, how much,
  for which boss or item, and which officer gave it. `/bowepgp history Name`
  for someone else.
- Priority: **MS** (main spec, full GP) > **FLEX** (main spec but willing to
  pass, full GP) > **OS** (off spec, reduced GP) > **TM** (transmog only, 0 GP,
  random roll).
- If a **Minimum EP** is set, bidders who reach it always win over those who
  don't, whatever their PR.

## Mains, alts and players from other guilds

Officers set these up in the **officer note**:

| Tag | On which character | Meaning |
|---|---|---|
| `{Mainname}` | the alt | This alt belongs to *Mainname*. With **Enable Alts** on, the alt bids with and earns for its main's EPGP (at the **Alts EP %**). |
| `{X:Name}` | a low-level "banker" alt in the guild | Holds the EPGP of *Name*, a main who is in another guild. |

An alt that wins on its main's points is announced as `Main(Alt)`.

## For officers

Officers are ranks that can edit officer notes.

**Awarding**
- `/bowepgp` → menu: EP/GP to a single member, EP to the whole raid, decay, settings.
- Raid-wide and boss-kill EP skip **offline** raid members by default (they are
  listed in officer chat). Turn off **Raid EP: online only** to include them.
- Award amounts are whole numbers; decimals are rounded (1.5 → 2).
- Every change is announced in officer chat as `[EPGP-AUDIT] ...`.

**EP/GP log and undo**
- Every EP and GP change is logged: who got it (alts and banker alts
  included), how much, for what (boss, item and spec, on time, manual) and which
  officer did it. Decay, reset, restore and import are logged too.
- `/bowepgp log` (or Ctrl+Shift+Click the icon) opens the log window, newest
  first. Right-click the title → **Find player...** to see one player only.
- Click a row to **Undo** it (asks first; works for raid EP too, taking it
  back from everyone who got it) or, for an item's GP, **Move GP to another
  player...** when the winner gave the item to someone else: the winner is
  refunded, the new owner is charged and the loot list is updated.
- `/bowepgp undo` – undo the newest award you made.
- Undo adds an opposite entry; nothing is deleted. If a decay ran in between,
  the full amount is still taken back (the confirmation warns you).
- The log is shared: each award is sent to the guild's addon users, and a
  client that was offline catches up on the last 14 days from an online
  officer when it logs in. Only entries from officers are accepted.

**Decay, reset and backups**
- Decay asks for confirmation and warns if it already ran in the last 3 days.
- Before every decay, reset and restore, a copy of everyone's EP/GP is saved
  (the last 5 are kept). `/bowepgp backup` saves one now,
  `/bowepgp backups` lists them, `/bowepgp restore <n>` puts one back
  (asks first, and saves the current values before restoring).

**Boss and on-time EP**
- `/bowepgpboss auto | popup | now | test` – boss-kill EP from `BossAwards.lua`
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
- Practise without a raid: `/bowepgp test [gp]`, `/bowepgp testbid ms Name`,
  `/bowepgp testend`, `/bowepgp testitem <itemId>`.

**Guild settings** (raid tier, decay %, offspec %, minimum EP, alts, alts EP %)
are pushed to the whole guild when an officer changes them. Clients only accept
them from officers, and only if they are newer than what they already have.

## Development

The offline tests load the real addon (and its Ace2 libraries) against a small
emulation of the WoW 1.12 API:

```sh
sudo apt-get install lua5.1   # once
sh tests/run.sh
```

GitHub Actions runs the same on every push and pull request.

To release: bump `## Version` in `BoW-EPGP.toc`, add a section to
`CHANGELOG.md`, then push a matching tag (e.g. `git tag v5.1 && git push
origin v5.1`). The Release workflow runs the tests and publishes the zip. Lua 5.1 is used
because it still has the Lua 5.0 functions the 1.12 client provides
(`table.getn`, `string.gfind`, ...); don't use Lua 5.1-only features such as
`#`, `%`, `select` or `string.match` in the addon.
