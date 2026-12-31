-- Soft-reserve raids: loot mode by zone, the raidres import, and rolling
-- (free rolls, soft-reserve rolls with SR+, ties, raid roll, awarding).
dofile((arg[1] or ".") .. "/tests/lib.lua")

local SR, R, UI = sepgp_softresMod, sepgp_rollsMod, sepgp_ui
local ITEM = "|cffa335ee|Hitem:19876:0:0:0|h[Soul Corrupter's Necklace]|h|r"
local OTHER = "|cff0070dd|Hitem:19920:0:0:0|h[Primalist's Band]|h|r"

-- base64 encoder (the export is base64 of JSON)
local B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64(s)
  local out = {}
  for i = 1, string.len(s), 3 do
    local a, b, c = string.byte(s, i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local c1, c2, c3, c4 = math.floor(n / 262144), math.mod(math.floor(n / 4096), 64), math.mod(math.floor(n / 64), 64), math.mod(n, 64)
    table.insert(out, string.sub(B, c1 + 1, c1 + 1) .. string.sub(B, c2 + 1, c2 + 1)
      .. (b and string.sub(B, c3 + 1, c3 + 1) or "=") .. (c and string.sub(B, c4 + 1, c4 + 1) or "="))
  end
  return table.concat(out)
end

local EXPORT = b64('{"metadata":{"id":"ZG1234","instance":1,"instances":["Zul\'Gurub"],"origin":"raidres"},'
  .. '"softreserves":[{"name":"Alice","items":[{"id":19876,"quality":4,"sr_plus":10}]},'
  .. '{"name":"bob","items":[{"id":19876,"quality":4},{"id":19920,"quality":3}]},'
  .. '{"name":"Zo\\u00eb","items":[{"id":19876,"quality":4}]}],'
  .. '"hardreserves":[{"id":19802,"quality":4}]}')

local function zg()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 }, { "Carl", 60, 1 } })
  wow.zone = "Zul'Gurub"
  sepgp_anim:SetPref("lootWindow", false)  -- (the roll window, not BoW-EPGP's loot window)
  wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = "master", 0, 1
  sepgp_plusones, SR.pend, SR.ahead = nil, {}, {}
  sepgp_lootmode, sepgp_softres, sepgp_roll_seconds, sepgp_roll_announce = nil, nil, nil, nil
  R.cur, R.result, R.awardIndex, R.announced, R.history = nil, nil, nil, {}, {}
  R.timer:Hide()
  sepgp_autoloot, sepgp_auto_master, sepgp_auto_group, sepgp_roll_popup = nil, nil, nil, nil
  wow.loot, wow.given, wow.rolled = {}, {}, {}
  wow.reset()
end
local function done() wow.zone, wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = nil, nil, nil, nil end
local function click(b) this = b b.__scripts.OnClick() end
local function lastSaid() return wow.chat[table.getn(wow.chat)] and wow.chat[table.getn(wow.chat)][2] end

test("loot mode: soft-reserve in ZG/AQ20/Lower Kara, EPGP elsewhere, can be forced", function()
  zg()
  ok(sepgp:IsSoftResMode(), "ZG")
  wow.zone = "Ruins of Ahn'Qiraj" ok(sepgp:IsSoftResMode(), "AQ20")
  -- Lower and Upper Kara share the zone "Tower of Karazhan"
  wow.zone = "Tower of Karazhan"
  ok(sepgp:IsSoftResMode(), "a raid of 10 or fewer: Lower Kara")
  for i = 1, 8 do table.insert(wow.raid, { name = "Extra" .. i, level = 60 }) end
  ok(not sepgp:IsSoftResMode(), "a bigger raid: Upper Kara")
  wow.target = { name = "Moroes" } wow.fire("PLAYER_TARGET_CHANGED")
  ok(sepgp:IsSoftResMode(), "a Lower Kara boss targeted")
  eq(SR:ModeText(), "Soft-reserve (auto, Lower Kara)")
  wow.target = { name = "Keeper Gnarlmoon" } wow.fire("PLAYER_TARGET_CHANGED")
  ok(not sepgp:IsSoftResMode(), "an Upper Kara boss targeted")
  wow.target = { name = "Moroes" }
  wow.zone = "Zul'Gurub" wow.fire("ZONE_CHANGED_NEW_AREA")
  eq(SR.karaSeen, nil, "forgotten on leaving")
  wow.zone = "Tower of Karazhan"
  ok(not sepgp:IsSoftResMode(), "by raid size again")
  wow.fire("PLAYER_TARGET_CHANGED")
  ok(sepgp:IsSoftResMode(), "Moroes: Lower")
  wow.zone = "Zul'Gurub" wow.fire("ZONE_CHANGED_NEW_AREA")
  zg()
  wow.zone = "Molten Core" ok(not sepgp:IsSoftResMode(), "MC")
  SR:SetMode("sr") ok(sepgp:IsSoftResMode(), "forced on")
  wow.zone = "Zul'Gurub"
  SR:SetMode("epgp") ok(not sepgp:IsSoftResMode(), "forced off")
  SR:SetMode("auto") ok(sepgp:IsSoftResMode(), "back to auto")
  done()
end)

test("in soft-reserve mode EPGP stays out of the loot: no bids, no GP prompt", function()
  zg()
  wow.loot = { ITEM }
  sepgp._runningBid = nil
  sepgp:onLootOpened()
  sepgp:captureLootCall("Roll for " .. ITEM .. ": /roll (MS) or /roll 99 (OS)", "Officer")
  ok(not sepgp._runningBid, "no EPGP bid started")
  ok(not wow.said("^%[EPGP%]"), "no EPGP loot messages")
  wow.lastPopup = nil
  sepgp:captureLoot("Alice receives loot: " .. ITEM .. ".")
  eq(wow.lastPopup, nil, "no GP prompt")
  done()
end)

test("import a raidres export: soft-reserves, SR+, hard-reserves, accents", function()
  zg()
  ok(SR:Import(EXPORT))
  local sr = SR:For(ITEM)
  eq(table.getn(sr), 3)
  eq(sr[1].name, "Alice") eq(sr[1].plus, 10)
  eq(sr[2].name, "Bob", "name capitalised")
  eq(sr[3].name, "Zo\195\171", "\\u00eb read as UTF-8")
  ok(SR:IsHardReserved("item:19802:0:0:0"), "hard-reserve")
  eq(table.getn(SR:PresentFor(ITEM)), 2, "Zoe is not in the raid")
  eq(table.concat(SR:Absent(), ","), "Zo\195\171")
  local okBad, why = SR:Import("not an export!")
  ok(not okBad and why, "bad text refused: " .. tostring(why))
  eq(table.getn(SR:For(ITEM)), 3, "old data kept after a failed import")
  -- text left in the box before the paste
  ok(SR:Import("leftover " .. EXPORT), "leftover text in front")
  ok(SR:Import(b64('{"metadata":{"id":"OLD"},"softreserves":[]}') .. EXPORT), "an old export in front")
  eq(SR:Info().raid, "ZG1234", "the newest paste is read")
  -- pasted with the cursor inside an old export / failed paste, or behind it
  local old = b64('{"metadata":{"id":"OLD"},"softreserves":[{"name":"x","items":[{"id":1}]}]}')
  local cut = math.floor(string.len(old) / 2) + 1
  -- the same export padded with spaces until its base64 has no "=" at the end
  local json = '{"metadata":{"id":"ZG1234"},"softreserves":[{"name":"Alice","items":[{"id":19876}]}]}'
  while math.mod(string.len(json), 3) ~= 0 do json = json .. " " end
  local plain = b64(json)
  ok(not string.find(plain, "="), "no padding")
  for _, pasted in ipairs({
    string.sub(old, 1, cut) .. plain .. string.sub(old, cut + 1),
    plain .. "leftover text",
    plain .. string.sub(old, 1, 30),
    string.sub(old, 1, cut) .. EXPORT .. string.sub(old, cut + 1),
    EXPORT .. "leftover text",
    EXPORT .. string.sub(old, 1, 30),   -- a failed (cut-off) paste behind it
    "That isn't" .. string.sub(EXPORT, 1, 20) .. EXPORT .. string.sub(EXPORT, 30),
  }) do
    SR:Clear()
    ok(SR:Import(pasted), "import: " .. string.sub(pasted, 1, 30))
    eq(SR:Info().raid, "ZG1234", "the new export is read")
  end
  ok(not SR:Import(string.sub(EXPORT, 1, 40)), "a cut-off export is refused")
  done()
end)

test("soft-reserve import never raises an error, even for the cuts it throws away", function()
  zg()
  -- some error-catching addons print every error() call, caught or not
  local raised = {}
  local realError = error
  error = function(m, l) table.insert(raised, tostring(m)) return realError(m, l) end
  local okImport = SR:Import(b64('{"metadata":{"id":"OLD"},"softreserves":[]}') .. "junk" .. EXPORT)
  local okBad = SR:Import("not an export!")
  error = realError
  ok(okImport, "imported")
  ok(not okBad, "bad text refused")
  eq(table.getn(raised), 0, "error() calls (" .. table.concat(raised, " / ") .. ")")
  local v, why = SR.decodeJSON('{"a":[1,2,{"b":"c"}]} x')
  ok(v == nil and string.find(why, "trailing characters"), "still reports why: " .. tostring(why))
  eq(SR.decodeJSON('{"a":[1,2,{"b":"\\u00eb"}]}').a[3].b, "\195\171")
  done()
end)

test("free roll: MS beats OS beats TMOG; rolls from outside the raid don't count", function()
  zg()
  R:Start(ITEM)
  ok(string.find(lastSaid(), "^Roll for .*Soul Corrupter.*/roll %(MS%) or /roll 99 %(OS%) or /roll 98 %(TMOG%)"), lastSaid())
  eq(wow.chat[table.getn(wow.chat)][1], "RAID_WARNING")
  wow.roll("Carl", 95, 1, 99)
  wow.roll("Bob", 40, 1, 100)
  wow.roll("Stranger", 100, 1, 100)
  wow.roll("Alice", 99, 1, 98)
  wow.roll("Bob", 80, 1, 100)   -- second MS roll: not counted
  R:FinishNow()
  ok(wow.said("^Bob wins .*Soul Corrupter.* with a 40%.$"), "MS wins over a higher OS roll")
  eq(R.result.winners[1].name, "Bob")
  done()
end)

-- the Give to menu a button opens: its entries
function giveMenu(b)
  local items
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, list) items = list end
  b.__scripts.OnClick()
  sepgp_ui.OpenMenu = was
  return items or {}
end
function menuText(items)
  local t = {}
  for _, it in ipairs(items) do table.insert(t, it.text) end
  return table.concat(t, "\n")
end
function pickIn(items, name)
  for _, it in ipairs(items) do
    if it.func and string.find(it.text, name, 1, true) == 1 then this = nil it.func() return end
  end
  error("no " .. name .. " in:\n" .. menuText(items))
end

test("transmog first: the best TMOG roller gets the item, then trades it to the winner", function()
  zg()
  wow.loot = { ITEM }
  R:OnLootOpened()
  R:Start(ITEM)
  wow.roll("Bob", 91, 1, 100)     -- MS: wins
  wow.roll("Alice", 79, 1, 98)    -- TMOG
  wow.roll("Carl", 75, 1, 98)     -- TMOG, lower
  R:FinishNow()
  local w = R.result.winners[1]
  eq(w.name, "Bob") eq(w.tm, "Alice", "TMOG first") eq(w.tmRoll, 79)
  ok(wow.said("^Alice %(TMOG 79%) gets it first for the appearance, then trades it to Bob%.$"), "announced")
  -- master looter's window: Give to, the TMOG roller first, then the winner
  R:Refresh()
  local f = R.frame
  eq(f.award.label:GetText(), "Give to")
  eq(table.getn(wow.given), 0, "nothing given on its own")
  local items = giveMenu(f.award)
  local t = menuText(items)
  ok(string.find(t, "^Won the roll\nAlice.-TMOG first, trades to Bob.-\nBob.-MS 91 · won.-\nRolled\nCarl.-TMOG 75"), t)
  pickIn(items, "Alice")
  eq(wow.given[1][1], "Alice", "given to the TMOG roller")
  ok(not R.result, "its only copy given: done")
  ok(wow.said("^Alice: transmog .*Soul Corrupter.*, then trade it to Bob%.$"), "trade reminder")
  -- raiders' popup: winner and who gets it first
  local sent
  for _, m in ipairs(wow.addon) do if string.find(m[2], "^ROLL;W;") then sent = m[2] end end
  ok(sent and string.find(sent, "Bob:91:MS:Alice$"), tostring(sent))
  done()
end)

test("transmog first: nobody else rolled TMOG, or the TMOG roll won, or several copies", function()
  zg()
  R:Start(ITEM)
  wow.roll("Bob", 91, 1, 100)
  wow.roll("Carl", 40, 1, 99)
  R:FinishNow()
  eq(R.result.winners[1].tm, nil, "no TMOG roll: straight to the winner")
  R.result = nil
  R:Start(ITEM)
  wow.roll("Alice", 79, 1, 98)
  wow.roll("Carl", 75, 1, 98)
  R:FinishNow()
  eq(R.result.winners[1].name, "Alice") eq(R.result.winners[1].tm, nil, "a TMOG win has nobody in front")
  R.result = nil
  R:Start(ITEM, 2)
  wow.roll("Bob", 91, 1, 100)
  wow.roll("Carl", 50, 1, 99)
  wow.roll("Alice", 79, 1, 98)
  R:FinishNow()
  eq(R.result.winners[1].name, "Bob") eq(R.result.winners[1].tm, "Alice")
  eq(R.result.winners[2].name, "Carl") eq(R.result.winners[2].tm, nil, "only one TMOG roller")
  done()
end)

test("soft-reserve roll: only reservers, SR+ added, ends when all rolled", function()
  zg()
  SR:Import(EXPORT)
  R:Start(ITEM)
  ok(string.find(lastSaid(), "^Roll for .*: SR by Alice %(%+10%), Bob$"), lastSaid())
  wow.roll("Carl", 100, 1, 100)        -- didn't reserve
  wow.roll("Bob", 70, 1, 99)           -- SR rolls are /roll
  wow.roll("Alice", 55, 1, 100)
  ok(R.cur and R.cur.rolling, "still waiting for Bob")
  wow.roll("Bob", 62, 1, 100)
  ok(wow.said("^Alice wins .* with a 55%+10=65 %(SR%)%.$"), "SR+ counted")
  done()
end)

test("one reserver in the raid gets it straight away; hard-reserved isn't rolled", function()
  zg()
  SR:Import(EXPORT)
  R:Start(OTHER)
  ok(wow.said("^Bob soft%-ressed .*Primalist"), "Bob gets it")
  eq(R.result.winners[1].name, "Bob")
  R:Start("|cffa335ee|Hitem:19802:0:0:0|h[Heart of Hakkar]|h|r")
  ok(wow.said("is hard%-reserved%.$"), "hard-reserved")
  eq(R.cur, nil)
  done()
end)

test("a tie is rolled again by the tied players only", function()
  zg()
  R:Start(ITEM)
  wow.roll("Alice", 77) wow.roll("Bob", 77) wow.roll("Carl", 20)
  R:FinishNow()
  ok(string.find(lastSaid(), "^Alice and Bob tied with a 77%. Alice and Bob /roll for .* now%.$"), lastSaid())
  wow.roll("Carl", 100)   -- not in the tie
  wow.roll("Bob", 12)
  wow.roll("Alice", 90)
  ok(wow.said("^Alice wins .* with a 90%.$"), "tie winner")
  done()
end)

test("the timer counts down in raid chat and ends the roll", function()
  zg()
  sepgp_roll_seconds = 5
  R:Start(ITEM)
  wow.roll("Carl", 50)
  wow.advance(3)
  ok(wow.said("^Stopping rolls in 3$"), "3")
  wow.advance(3)
  ok(wow.said("^1$"), "1")
  ok(wow.said("^Carl wins "), "finished by the timer")
  done()
end)

test("no rolls: raid roll picks a random raider", function()
  zg()
  R:Start(ITEM)
  R:FinishNow()
  ok(wow.said("^No one rolled for "), "no rolls")
  ok(R.result.none, "offers a raid roll")
  R:RaidRoll(ITEM)
  ok(wow.said("^Raid rolling .*%.%.%.$"), "announced")
  ok(wow.said("%[1%]:Alice, %[2%]:Bob, %[3%]:Carl, %[4%]:Officer"), "numbered list")
  eq(wow.rolled[1][2], 4, "/roll 1-4")
  wow.roll("Officer", 3, 1, 4)
  ok(wow.said("^Carl wins .* %(raid%-roll%)%.$"), "Carl")
  done()
end)

test("master looter: opening the loot lists it with soft-reserves; Award gives it", function()
  zg()
  SR:Import(EXPORT)
  wow.loot = { ITEM, OTHER }
  R:OnLootOpened()
  ok(wow.said("^1%. .*Soul Corrupter.* %(SR by Alice %(%+10%), Bob, Zo"), "item 1 with its reservers")
  ok(wow.said("^2%. .*Primalist.* %(SR by Bob%)"), "item 2")
  local f = R.frame
  ok(f and f:IsShown(), "roll window open")
  ok(string.find(f.items[1].who:GetText(), "Alice"), "reservers on the row")
  wow.reset()
  R:OnLootOpened()
  ok(not wow.said("^1%. "), "not listed again for the same loot")
  click = function(b) this = b b.__scripts.OnClick() end
  click(f.items[2].roll)                    -- Primalist's Band: Bob only
  eq(R.result.winners[1].name, "Bob")
  eq(f.award.label:GetText(), "Give to")
  pickIn(giveMenu(f.award), "Bob")
  eq(wow.given[1][1], "Bob", "given by master loot")
  ok(string.find(wow.given[1][2], "Primalist"), "the right item")
  -- and the Raid night summary lists it
  local lines = table.concat(sepgp_insights:Summary(sepgp_insights:NightKey(time())), "\n")
  ok(string.find(lines, "Rolled loot %(1%):\n  %d%d:%d%d  %[Primalist's Band%]  Bob %(SR%)"), lines)
  done()
end)

test("Settings > Loot > Award to the winner: one click gives it to the winner; right-click is the Give to menu", function()
  zg()
  sepgp_anim:SetPref("awardMode", "award")
  SR:Import(EXPORT)
  wow.loot = { ITEM, OTHER }
  R:OnLootOpened()
  local f = R.frame
  click = function(b, btn) this = b arg1 = btn b.__scripts.OnClick() arg1 = nil end
  click(f.items[2].roll)                    -- Primalist's Band: Bob only
  eq(R.result.winners[1].name, "Bob")
  eq(table.getn(wow.given), 0, "nothing given on its own")
  eq(f.award.label:GetText(), "Award to Bob")
  local menu
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, items) menu = items end
  click(f.award, "RightButton")
  sepgp_ui.OpenMenu = was
  ok(menu and table.getn(menu) > 0, "right-click: the menu")
  eq(table.getn(wow.given), 0, "the menu gives nothing yet")
  click(f.award)
  eq(wow.given[1][1], "Bob", "one click: given to the winner")
  sepgp_anim:SetPref("awardMode", "give")
  done()
end)

test("/rf reads the item, copies and seconds", function()
  local link, count, secs = R.parseArgs(ITEM .. " 2x 15")
  eq(link, ITEM) eq(count, 2) eq(secs, 15)
  link, count, secs = R.parseArgs(ITEM .. " 12")
  eq(count, 1) eq(secs, 12)
  eq(R.parseArgs("nothing"), nil)
end)

test("two copies: the top two rolls win", function()
  zg()
  R:Start(ITEM, 2)
  ok(string.find(lastSaid(), "^Roll for 2x.*2 top rolls win%.$"), lastSaid())
  wow.roll("Alice", 30) wow.roll("Bob", 60) wow.roll("Carl", 45, 1, 99)
  R:FinishNow()
  eq(R.result.winners[1].name, "Bob")
  eq(R.result.winners[2].name, "Alice")
  done()
end)

---------------------------------------------------------------------------
-- Name matching, auto-loot, loot-method switching, the raiders' roll popup
---------------------------------------------------------------------------
local A, P = sepgp_autolootMod, sepgp_rollPopup

test("names: Levenshtein and similarity", function()
  eq(SR.levenshtein("kitten", "sitting"), 3)
  eq(SR.levenshtein("Bob", "bobb"), 1, "capitals don't count")
  eq(SR.levenshtein("", "abc"), 3)
  eq(SR.levenshtein("flaw", "lawn"), 2)
  ok(SR.similarity("Bob", "Bobb") > 0.8, "close")
  ok(SR.similarity("Carl", "Zo\195\171") < 0.4, "nothing alike")
  eq(SR.similarity("Alice", "alice"), 1)
end)

test("a misspelled soft-reserve is matched to the raider; by hand too", function()
  zg()
  table.insert(wow.raid, { name = "Zoe", level = 60, rank = 0 })
  SR:Import(EXPORT)
  local sr = SR:For(ITEM)
  eq(sr[3] and sr[3].name, "Zoe", "Zo\195\171's reserve counts for Zoe")
  eq(sr[3].reserved, "Zo\195\171")
  eq(table.getn(SR:PresentFor(ITEM)), 3)
  eq(table.getn(SR:Absent()), 0, "nobody missing")
  local m = SR:MatchText()
  ok(string.find(m, "Zoe as Zo\195\171 %(auto%)"), m)
  -- the roll lets Zoe roll on it
  R:Start(ITEM)
  ok(string.find(lastSaid(), "SR by Alice %(%+10%), Bob, Zoe$"), lastSaid())
  wow.roll("Zoe", 99)
  eq(R.cur.rolls[1] and R.cur.rolls[1].name, "Zoe", "counted")
  R:Cancel()
  -- undo it; it isn't made again
  SR:Unmatch("Zo\195\171")
  eq(table.getn(SR:PresentFor(ITEM)), 2)
  eq(SR:Absent()[1], "Zo\195\171")
  -- by hand
  ok(SR:Match("zo\195\171", "zoe"))
  eq(table.getn(SR:PresentFor(ITEM)), 3, "matched by hand")
  ok(string.find(SR:MatchText(), "^Zoe as Zo\195\171$"), SR:MatchText())
  local okBad = SR:Match("Nobody", "Carl")
  ok(not okBad, "only names that reserved something")
  -- a new import keeps the match
  SR:Import(EXPORT)
  eq(table.getn(SR:PresentFor(ITEM)), 3, "kept after a re-import")
  done()
end)

test("a weak likeness is only suggested", function()
  zg()
  table.insert(wow.raid, { name = "Zoeh", level = 60, rank = 0 })
  SR:Import(EXPORT)
  eq(SR.similarity("Zoeh", "Zo\195\171"), 0.5)
  local _, maybe = SR:MatchText()
  ok(not SR:Matches()["Zo\195\171"], "not matched")
  eq(maybe, "Zoeh as Zo\195\171?")
  eq(SR:Absent()[1], "Zo\195\171", "still missing")
  done()
end)

local TRASH = "|cff9d9d9d|Hitem:12345:0:0:0|h[Broken Tooth]|h|r"
local QUEST = "|cffffffff|Hitem:19802:0:0:0|h[Heart of Hakkar]|h|r"
local LISTED = "|cff1eff00|Hitem:19708:0:0:0|h[Blue Hakkari Bijou]|h|r"
local GREEN = "|cff1eff00|Hitem:19920:0:0:0|h[Primalist's Band]|h|r"

local function corpse()
  wow.loot = { TRASH, QUEST, LISTED, ITEM, GREEN }
  wow.lootQuality = { 0, 1, 2, 4, 1 }
  local real = A.bindText
  A.bindText = function(slot) if slot == 2 then return "QUEST" end end
  return function() A.bindText = real wow.lootQuality = {} end
end

test("auto-loot: trash and listed items go to the master looter, reserved and quest items don't", function()
  zg()
  sepgp_autoloot_items = nil
  SR:Import(EXPORT)          -- GREEN (19920) is soft-reserved by Bob
  A:Command("add " .. LISTED)
  ok(A:OnList(LISTED), "on Zul'Gurub's list")
  ok(not A:OnList(LISTED, "Molten Core"), "per zone")
  local undo = corpse()
  R:OnLootOpened()
  local got = {}
  for _, g in ipairs(wow.given) do got[g[2]] = g[1] end
  eq(got[TRASH], "Officer", "grey trash")
  eq(got[LISTED], "Officer", "on the list")
  eq(got[QUEST], nil, "quest item")
  eq(got[ITEM], nil, "epic")
  eq(got[GREEN], nil, "soft-reserved")
  ok(not wow.said("Bijou", "RAID") and not wow.said("Bijou", "RAID_WARNING"), "not listed in raid chat")
  ok(wow.said("Auto%-looted .*Broken Tooth"), "told the looter")
  -- Shift skips it; off skips it
  wow.reset() wow.given = {} R.announced = {}
  undo() undo = corpse()
  wow.shift = true
  R:OnLootOpened()
  wow.shift = nil
  eq(table.getn(wow.given), 0, "Shift held")
  sepgp_autoloot = false
  R:OnLootOpened()
  eq(table.getn(wow.given), 0, "turned off")
  sepgp_autoloot = nil
  -- not in EPGP raids
  wow.zone = "Molten Core"
  R:OnLootOpened()
  eq(table.getn(wow.given), 0, "EPGP mode")
  wow.zone = "Zul'Gurub"
  A:Command("remove " .. LISTED)
  ok(not A:OnList(LISTED), "removed")
  undo()
  done()
end)

test("master loot when the leader targets a boss, group loot once it is looted", function()
  zg()
  wow.lootMethod, wow.lootMasterPartyID = "group", nil
  wow.target = { name = "Hakkar" }
  wow.fire("PLAYER_TARGET_CHANGED", 1)       -- set by the game: ignored
  eq(wow.lootMethod, "group")
  wow.fire("PLAYER_TARGET_CHANGED")
  eq(wow.lootMethod, "master", "master loot")
  eq(wow.lootSetTo[2], "Officer", "the leader loots")
  -- not for trash, a dead boss, or in EPGP raids
  wow.lootMethod = "group"
  wow.target = { name = "Gurubashi Berserker" } wow.fire("PLAYER_TARGET_CHANGED")
  wow.target = { name = "Hakkar", dead = 1 } wow.fire("PLAYER_TARGET_CHANGED")
  wow.zone = "Molten Core"
  wow.target = { name = "Hakkar" } wow.fire("PLAYER_TARGET_CHANGED")
  eq(wow.lootMethod, "group", "left alone")
  wow.zone = "Zul'Gurub"
  sepgp_auto_master = false
  wow.fire("PLAYER_TARGET_CHANGED")
  eq(wow.lootMethod, "group", "turned off")
  sepgp_auto_master = nil
  -- the boss dies; its corpse is looted
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.target = { name = "Hakkar", dead = 1 }
  wow.loot = { ITEM, OTHER }
  wow.fire("LOOT_OPENED")
  R:Award("Alice", ITEM)
  wow.fire("LOOT_SLOT_CLEARED", 1)
  eq(wow.lootMethod, "master", "one item still on the corpse")
  R:Award("Bob", OTHER)
  wow.fire("LOOT_SLOT_CLEARED", 2)
  eq(wow.lootMethod, "group", "group loot")
  ok(wow.said("Hakkar looted: group loot on"), "said so")
  -- a trash corpse doesn't switch it
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.target = { name = "Gurubashi Berserker", dead = 1 }
  wow.loot = { OTHER }
  wow.fire("LOOT_OPENED")
  wow.fire("LOOT_SLOT_CLEARED", 1)
  eq(wow.lootMethod, "master", "trash")
  done()
end)

-- the server refuses to change the loot method in combat
test("master loot goes on before the pull, and nothing is changed in combat", function()
  zg()
  local set = SetLootMethod
  SetLootMethod = function(m, w) ok(not wow.combat.player, "not in combat") set(m, w) end
  local okT, err = pcall(function()
    A.seen, A.fought, A.toldFight, A.groupDue = nil, nil, nil, nil
    wow.target = nil
    -- the tank targets the boss
    wow.lootMethod = "group"
    wow.units = { raid2target = { name = "Hakkar" } }
    A:Watch()
    eq(wow.lootMethod, "master", "a raider's target")
    -- put back by hand: left alone until the leader targets the boss
    wow.lootMethod = "group"
    A:Watch()
    eq(wow.lootMethod, "group", "once")
    -- the leader points at another one
    wow.units = { mouseover = { name = "Moam" } }
    wow.fire("UPDATE_MOUSEOVER_UNIT")
    eq(wow.lootMethod, "master", "pointed at")
    -- in the fight: not touched, said once; after a wipe it goes on
    wow.lootMethod = "group"
    wow.combat.player = true
    wow.units = { raid2target = { name = "Hakkar" } }
    wow.target = { name = "Hakkar" }
    wow.chat = {}
    A:Watch() wow.fire("PLAYER_TARGET_CHANGED") wow.fire("PLAYER_TARGET_CHANGED")
    eq(wow.lootMethod, "group")
    ok(wow.said("in combat"), "says why")
    wow.combat.player = nil
    A:Watch()
    eq(wow.lootMethod, "master", "after the fight")
    -- the corpse emptied during the next trash: group loot after it
    wow.units, wow.target = {}, { name = "Hakkar", dead = 1 }
    wow.loot = { ITEM }
    A:OnLootOpened()
    wow.combat.player = true
    A:OnSlotCleared()
    A:Watch()
    eq(wow.lootMethod, "master", "waits")
    wow.combat.player = nil
    A:Watch()
    eq(wow.lootMethod, "group", "then group loot")
    -- not the leader, or a dead boss
    wow.units = { raid2target = { name = "Moam", dead = 1 } }
    A:Watch()
    wow.units, wow.raidLeader = { raid2target = { name = "Moam" } }, nil
    A:Watch()
    eq(wow.lootMethod, "group")
  end)
  SetLootMethod = set
  wow.units, wow.combat.player, wow.target, A.groupDue = {}, nil, nil, nil
  done()
  if not okT then error(err, 0) end
end)

test("the master looter tells the raid's addons about the roll", function()
  zg()
  R:Start(ITEM)
  local function sent(pat)
    for _, m in ipairs(wow.addon) do if m[3] == "RAID" and string.find(m[2], pat) then return m[2] end end
  end
  ok(sent("^ROLL;S;NORMAL;8;1;%-;.*Soul Corrupter.*;%-$"), "start")
  ok(R.frame:IsShown() and R.frame.mine[1]:IsShown(), "your roll buttons in the roll window")
  eq(R.frame.mine[3].label:GetText(), "TMOG")
  this = R.frame.mine[1] R.frame.mine[1].__scripts.OnClick()
  ok(not R.frame.mine[1].enabledState, "MS rolled once")
  wow.roll("Bob", 40)
  ok(sent("^ROLL;R;Bob;40;MS;40$"), "a roll that counts")
  wow.roll("Stranger", 99)
  R:FinishNow()
  ok(sent("^ROLL;W;NORMAL;.*Soul Corrupter.*;Bob:40:MS$"), "the winner")
  -- the master looter gets no popup: his roll buttons are in the roll window
  ok(not (P.frame and P.frame:IsShown()), "no popup for the master looter")
  ok(P.result and P.result.winners, "the popup's state followed along")
  -- SR roll: who may roll, with SR+ and rolls
  SR:Import(EXPORT)
  R:Start(ITEM)
  ok(sent("^ROLL;S;SR;8;1;%-;.*;Alice:10:1,Bob:0:1$"), "SR start")
  R:Cancel()
  ok(sent("^ROLL;C$"), "canceled")
  done()
end)

test("roll popup: icon border in the item's quality colour", function()
  zg()
  table.insert(wow.raid, { name = "Lead", level = 60, rank = 2 })
  local border
  local function start(link)
    addonMsg("ROLL;S;NORMAL;8;1;-;" .. link .. ";-", "Lead", "RAID")
    P.frame.iconFrame.SetBackdropBorderColor = function(_, r, g, b) border = { r, g, b } end
    P:Refresh()
    return string.format("%.2f %.2f %.2f", border[1], border[2], border[3])
  end
  -- not in the item cache: the link's colour (rare = blue 0070dd)
  local RARE = "|cff0070dd|Hitem:19900:0:0:0|h[Tuning Fork]|h|r"
  eq(start(RARE), "0.00 0.44 0.87", "rare from the link")
  eq(start(ITEM), "0.64 0.21 0.93", "epic from the link")
  -- cached: the client's quality colour
  wow.items[19900] = { "Tuning Fork", RARE, 3 }
  ITEM_QUALITY_COLORS[3] = { r = 0, g = 0.44, b = 0.87 }
  eq(start(RARE), "0.00 0.44 0.87", "rare from the cache")
  wow.items[19900] = nil
  ITEM_QUALITY_COLORS[3] = { r = 1, g = 1, b = 1 }
  done()
end)

-- a leaderboard row as one line of text
local function rowText(f, i)
  local r = f.rows[i]
  if not r:IsShown() then return "" end
  return (r.num:GetText() or "") .. " " .. (r.name:GetText() or "") .. " " .. (r.roll:GetText() or "") .. " " .. (r.kind:GetText() or "")
end

test("raider popup: free roll buttons, live rolls, the winner", function()
  zg()
  table.insert(wow.raid, { name = "Lead", level = 60, rank = 2 })
  local S = "ROLL;S;NORMAL;8;1;-;" .. ITEM .. ";-"
  addonMsg(S, "Carl", "RAID")                 -- not the leader / looter
  ok(not (P.cur and P.cur.from == "Carl"), "ignored from a plain raider")
  addonMsg(S, "Lead", "RAID")
  local f = P.frame
  ok(f:IsShown(), "shown")
  ok(string.find(f.itemName:GetText(), "Soul Corrupter"), "item")
  ok(string.find(f.itemSub:GetText(), "^Free Roll"), f.itemSub:GetText())
  ok(f.sub.sepgpTruncates and f.itemSub.sepgpTruncates, "header and badge texts truncate, never run under the X")
  eq(f.buttons[1].label:GetText(), "MS") eq(f.buttons[2].label:GetText(), "OS") eq(f.buttons[3].label:GetText(), "TMOG")
  click(f.buttons[2])
  eq(wow.rolled[1][2], 99, "/roll 99")
  eq(f.buttons[2].enabledState, false, "one OS roll")
  addonMsg("ROLL;R;Alice;55;MS;55", "Lead", "RAID")
  addonMsg("ROLL;R;Officer;80;OS;80", "Lead", "RAID")
  ok(string.find(rowText(f, 1), "Alice.*55.*MS"), rowText(f, 1))
  ok(string.find(rowText(f, 2), "You.*80.*OS"), "MS first, and you are You: " .. rowText(f, 2))
  ok(f.rows[1].edge:IsShown(), "the leader is lit")
  ok(string.find(f.boardHead:GetText(), "FREE ROLL · 2 ROLLED"), f.boardHead:GetText())
  wow.advance(3)
  ok(string.find(f.timerText:GetText(), "^5 s$"), f.timerText:GetText())
  addonMsg("ROLL;W;NORMAL;" .. ITEM .. ";Alice:55:MS", "Lead", "RAID")
  eq(f.result:GetText(), "Alice Wins with 55")
  eq(f.buttons[1]:IsShown(), false, "no buttons after")
  wow.advance(11)
  ok(not f:IsShown(), "closes by itself")
  -- transmog first: the popup says who gets it before the winner
  addonMsg(S, "Lead", "RAID")
  addonMsg("ROLL;W;NORMAL;" .. ITEM .. ";Alice:91:MS:Bob", "Lead", "RAID")
  eq(f.result:GetText(), "Alice wins with 91\n|cffa8a8a8Bob gets it first (TMOG), then trades it to Alice|r")
  addonMsg(S, "Lead", "RAID")
  addonMsg("ROLL;W;NORMAL;" .. ITEM .. ";Alice:91:MS:Officer", "Lead", "RAID")
  ok(string.find(f.result:GetText(), "You get it first %(TMOG%), then trade it to Alice"), f.result:GetText())
  wow.advance(11)
  -- turned off
  sepgp_roll_popup = false
  addonMsg(S, "Lead", "RAID")
  ok(not f:IsShown(), "off")
  sepgp_roll_popup = nil
  done()
end)

test("raider popup: soft-reserve rolls and ties", function()
  zg()
  table.insert(wow.raid, { name = "Lead", level = 60, rank = 2 })
  addonMsg("ROLL;S;SR;8;1;-;" .. ITEM .. ";Alice:10:1,Bob:0:1", "Lead", "RAID")
  local f = P.frame
  eq(f.buttons[1]:IsShown(), false, "Officer didn't reserve it")
  ok(string.find(f.note:GetText(), "Only soft%-reservers"), f.note:GetText())
  ok(string.find(f.itemSub:GetText(), "Alice and Bob"), f.itemSub:GetText())
  addonMsg("ROLL;S;SR;8;1;-;" .. ITEM .. ";Alice:10:1,Officer:5:2", "Lead", "RAID")
  ok(string.find(f.itemSub:GetText(), "You Soft%-Reserved This · %+5 · 2 Rolls"), f.itemSub:GetText())
  ok(string.find(f.boardHead:GetText(), "SOFT%-RESERVE ROLL · 2 CAN ROLL"), f.boardHead:GetText())
  ok(string.find(rowText(f, 1), "Alice.*Not Rolled"), "Who Hasn't Rolled: " .. rowText(f, 1))
  ok(string.find(rowText(f, 2), "You.*Not Rolled"), rowText(f, 2))
  eq(f.buttons[1].label:GetText(), "Roll (SR)")
  click(f.buttons[1])
  eq(wow.rolled[1][2], 100)
  eq(f.buttons[1].enabledState, true, "two reserves: two rolls")
  addonMsg("ROLL;R;Officer;47;SR;42", "Lead", "RAID")
  ok(string.find(rowText(f, 1), "You.*47.*42 %+5"), "the SR+ split out: " .. rowText(f, 1))
  ok(string.find(rowText(f, 2), "Alice.*Not Rolled"), rowText(f, 2))
  click(f.buttons[1])
  eq(f.buttons[1].enabledState, false, "last roll used")
  -- a tie on OS
  addonMsg("ROLL;S;TIE;8;1;OS;" .. ITEM .. ";Alice:0:1,Officer:0:1", "Lead", "RAID")
  eq(f.buttons[1].label:GetText(), "Roll 99")
  click(f.buttons[1])
  eq(wow.rolled[3][2], 99, "tie on OS is /roll 99")
  addonMsg("ROLL;N", "Lead", "RAID")
  eq(f.result:GetText(), "|cffa8a8a8No one rolled.|r")
  done()
end)

test("the roll window takes the docked bid window's place, and its texts are set again", function()
  local f = P:Frame()
  local was = sepgp_bid_popup
  local anchor = CreateFrame("Frame")
  sepgp_bid_popup = CreateFrame("Frame")
  sepgp_bid_popup.docked = true
  sepgp_bid_popup:SetPoint("BOTTOM", anchor, "BOTTOMLEFT", 120, 30)
  f.textScale = nil
  P:Place()
  local p1, rel, p2 = f:GetPoint(1)
  eq(p1, "BOTTOM") eq(rel, anchor) eq(p2, "BOTTOMLEFT")
  ok(f.docked, "docked")
  eq(f.textScale, 1, "texts measured at this size")
  -- the dock off: back to the popup's own place
  sepgp_bid_popup.docked = nil
  P:Place()
  ok(not f.docked, "free again")
  local q1, qrel = f:GetPoint(1)
  eq(qrel, UIParent)
  sepgp_bid_popup = was
  done()
end)

runTests()
