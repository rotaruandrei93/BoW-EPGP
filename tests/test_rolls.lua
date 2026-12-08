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
  wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = "master", 0, 1
  sepgp_lootmode, sepgp_softres, sepgp_roll_seconds, sepgp_roll_announce = nil, nil, nil, nil
  R.cur, R.result, R.awardIndex, R.announced, R.history = nil, nil, nil, {}, {}
  R.timer:Hide()
  wow.loot, wow.given, wow.rolled = {}, {}, {}
  wow.reset()
end
local function done() wow.zone, wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = nil, nil, nil, nil end
local function lastSaid() return wow.chat[table.getn(wow.chat)] and wow.chat[table.getn(wow.chat)][2] end

test("loot mode: soft-reserve in ZG/AQ20/Lower Kara, EPGP elsewhere, can be forced", function()
  zg()
  ok(sepgp:IsSoftResMode(), "ZG")
  wow.zone = "Ruins of Ahn'Qiraj" ok(sepgp:IsSoftResMode(), "AQ20")
  wow.zone = "Lower Karazhan Halls" ok(sepgp:IsSoftResMode(), "Lower Kara")
  wow.zone = "Tower of Karazhan" ok(not sepgp:IsSoftResMode(), "Upper Kara is EPGP")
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
  ok(string.find(f.award.label:GetText(), "Award to Bob"), f.award.label:GetText())
  click(f.award)
  eq(wow.given[1][1], "Bob", "given by master loot")
  ok(string.find(wow.given[1][2], "Primalist"), "the right item")
  -- and the Raid night summary lists it
  local lines = table.concat(sepgp_insights:Summary(sepgp_insights:NightKey(time())), "\n")
  ok(string.find(lines, "Rolled loot %(1%):\n  %d%d:%d%d  %[Primalist's Band%]  Bob %(SR%)"), lines)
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

runTests()
