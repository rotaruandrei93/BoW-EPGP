-- Tiny test framework. Each tests/test_*.lua file runs in its own Lua process
-- (see tests/run.sh) with a freshly loaded addon.
local root = arg and arg[1] or "."
dofile(root .. "/tests/wow.lua")
wow.canEditOfficerNote = 1
wow.myRank = 1
wow.rankFlags[1] = { 1,1,1,1,1,1,1,1,1,1,1,1,1 }  -- Guild Master
wow.rankFlags[2] = { 1,1,1,1,1,1,1,1,1,1,1,1,0 }  -- Officer: can edit officer notes (flag 12)
wow.rankFlags[3] = { 1,1,0,0,0,0,0,0,0,0,1,0,0 }  -- Squire: can only view them
wow.rankFlags[4] = { 1,1,0,0,0,0,0,0,0,0,0,0,0 }  -- Member
-- our own frame art, unless a test asks for Turtle's (test_blizz.lua, LAYOUT_GAMEART)
sepgp_ownFrame = true
wow.loadAddon(root)
if sepgp_tour then sepgp_tour.auto = false end   -- test_tour.lua turns it on

local tests, failures = {}, 0

function test(name, fn) table.insert(tests, { name, fn }) end

local function show(v)
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end
function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", show(expected), show(actual)), 2)
  end
end
function ok(cond, what)
  if not cond then error((what or "condition") .. " was false", 2) end
end

-- A clean guild/raid for each test. `members` = { {name, rankIndex, officernote, extra}, ... }
function setup(members)
  -- animations off unless a test turns them on (test_anim.lua)
  sepgp_anim_off, sepgp_anim_prefs = true, nil
  wow.guild, wow.raid = {}, {}
  wow.delayNoteWrites, wow.pendingWrites = nil, {}
  wow.loot, wow.bagsFull, wow.given = {}, {}, {}
  wow.coin, wow.looted, wow.lootClosed = {}, {}, nil
  sepgp_de_roster, sepgp_banker = {}, nil
  sepgp_backups, sepgp_last_decay = nil, nil
  wow.raidLeader, wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID = nil, nil, nil, nil
  wow.player.name = "Officer"
  wow.myRank = 1
  wow.member("Officer", 1, "{0:10}")
  for _, m in ipairs(members or {}) do wow.member(m[1], m[2], m[3], m[4]) end
  sepgp_altspool, sepgp_altpercent, sepgp_minep = false, 1.0, 0
  sepgp_decay, sepgp_discount, sepgp_progress = 0.9, 0.25, "T3"
  sepgp_settings_ts, sepgp_main = nil, nil
  sepgp_raid_ep_online_only = nil
  if sepgp.clearPendingNotes then sepgp:clearPendingNotes() end
  sepgp:rosterChanged()
  sepgp.external_mains = nil
  wow.reset()
end

function raid(list) -- { {name, level, online, zone, rank}, ... }
  wow.raid = {}
  for _, r in ipairs(list) do
    table.insert(wow.raid, { name = r[1], level = r[2], online = r[3], zone = r[4], rank = r[5] or 0 })
  end
end

-- bids as the master looter would have collected them
function bids(ms, flex, os, tm)
  sepgp.bids_main, sepgp.bids_flex, sepgp.bids_off, sepgp.bids_tm = ms or {}, flex or {}, os or {}, tm or {}
  sepgp.tm_winner, sepgp.tm_winner2, sepgp.tm_roll_id = nil, nil, nil
end

-- loot-history record for an item, as processLoot builds it
SWORD = "|cffa335ee|Hitem:19019:0:0:0|h[Thunderfury]|h|r"
function lootData(link, price)
  local d = {}
  d[sepgp.loot_index.item] = link or SWORD
  d[sepgp.loot_index.price] = price or 50
  d[sepgp.loot_index.off_price] = math.floor((price or 50) * 0.25)
  d[sepgp.loot_index.time] = "now"
  return d
end

function note(name) local m = wow.find(name) return m and m.officernote end

-- deliver an addon message as if `sender` sent it
function addonMsg(msg, sender, channel)
  wow.fire("CHAT_MSG_ADDON", sepgp.VARS.prefix, msg, channel or "GUILD", sender)
end

function runTests()
  for _, t in ipairs(tests) do
    local okRun, err = pcall(t[2])
    if okRun then
      print("  ok   " .. t[1])
    else
      failures = failures + 1
      print("  FAIL " .. t[1] .. "\n       " .. tostring(err))
    end
  end
  if failures > 0 then os.exit(1) end
end
