-- One soft-reserve is good for one copy (Loot/softres.lua): the item drops
-- again, from another boss or twice in one loot.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local SR, R, O, LW = sepgp_softresMod, sepgp_rollsMod, sepgp_plusOne, sepgp_lootWin
local ID = 19876
local ITEM = "|cffa335ee|Hitem:19876:0:0:0|h[Primal Idol]|h|r"

-- by: { Name = how many times they reserved it }
local function start(by, zone)
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 }, { "Carl", 60, 1 } })
  wow.zone = zone or "Zul'Gurub"
  sepgp_anim:SetPref("lootWindow", false)
  wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID, wow.raidLeader = "master", 0, nil, 1
  sepgp_lootmode, sepgp_plusone_on, sepgp_plusones = zone and "sr" or nil, nil, nil
  SR.pend, SR.ahead = {}, {}
  R.cur, R.result, R.awardIndex, R.announced, R.history = nil, nil, nil, {}, {}
  O.res, O.inRaid, O.wasML, O.asked, O.askAt, O.sendAt, O.answerAt, O.takeOverAt, O.got, O.gotUsed = nil
  local list, players = {}, {}
  for n, k in pairs(by) do table.insert(list, { name = n, rolls = k }) players[n] = { ID } end
  sepgp_softres = { items = { [ID] = list }, players = players, hr = {}, raid = "sheet1" }
  wow.loot, wow.given, wow.rolled = { ITEM }, {}, {}
  wow.reset()
end
local function done()
  wow.zone, wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID, wow.raidLeader, wow.loot = nil, nil, nil, nil, nil, {}
  sepgp_plusones, sepgp_softres, sepgp_lootmode, SR.pend, SR.ahead = nil, nil, nil, {}, {}
end
local function chat(name) wow.fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM, name, ITEM)) end
-- given by the addon, and chat says so
local function give(name) R:Award(name, ITEM) chat(name) end
local function left()
  local t = {}
  for _, r in ipairs((SR:Left(ITEM))) do table.insert(t, r.name .. (r.rolls > 1 and r.rolls or "")) end
  return table.concat(t, ",")
end

for _, zone in ipairs({ false, "Molten Core" }) do
  test("one soft-reserver: the first is theirs, the second a free roll (" .. (zone or "Zul'Gurub") .. ")", function()
    start({ Alice = 1 }, zone or nil)
    R:Start(ITEM)
    eq(R.result.winners[1].name, "Alice")
    eq(left(), "Alice", "not spent before it is hers")
    give("Alice")
    eq(left(), "", "spent, once")
    -- another boss
    wow.loot = { ITEM }
    R:Start(ITEM)
    eq(R.cur.kind, "NORMAL", "free roll")
    ok(wow.said("Alice already got .* with a soft%-reserve"), "and the raid is told why")
    wow.roll("Alice", 50) wow.roll("Bob", 90)
    R:FinishNow()
    eq(R.result.winners[1].name, "Bob")
    done()
  end)
end

test("two soft-reservers: they roll, then the other one gets the second; a third is free", function()
  start({ Alice = 1, Bob = 1 })
  R:Start(ITEM)
  eq(R.cur.kind, "SR")
  wow.roll("Alice", 20) wow.roll("Bob", 80)
  eq(R.result.winners[1].name, "Bob")
  give("Bob")
  R:Start(ITEM)
  eq(R.result.winners[1].name, "Alice", "no roll needed")
  eq(R.result.how, "SR")
  give("Alice")
  R:Start(ITEM)
  eq(R.cur.kind, "NORMAL")
  R:Cancel()
  done()
end)

test("three soft-reservers: the first winner is out, the other two roll", function()
  start({ Alice = 1, Bob = 1, Carl = 1 })
  R:Start(ITEM)
  wow.roll("Alice", 20) wow.roll("Bob", 80) wow.roll("Carl", 50)
  give("Bob")
  R:Start(ITEM)
  eq(R.cur.kind, "SR")
  ok(R.cur.allowed.Alice and R.cur.allowed.Carl and not R.cur.allowed.Bob, "Alice and Carl")
  wow.roll("Bob", 100)
  wow.roll("Alice", 20) wow.roll("Carl", 50)
  eq(R.result.winners[1].name, "Carl")
  done()
end)

test("two copies in one loot, rolled one after the other before either is given", function()
  start({ Alice = 1 })
  wow.loot = { ITEM, ITEM }
  R:Start(ITEM)
  R:Start(ITEM)
  eq(R.cur.kind, "NORMAL", "the second is free")
  wow.roll("Bob", 90)
  R:FinishNow()
  give("Alice") give("Bob")
  eq(left(), "")
  -- reserved twice: two copies
  start({ Alice = 2, Bob = 1 })
  wow.loot = { ITEM, ITEM }
  R:Start(ITEM)
  wow.roll("Alice", 90) wow.roll("Alice", 10) wow.roll("Bob", 50)
  R:Start(ITEM)
  eq(left(), "Alice,Bob", "one of Alice's two is spent")
  R:Cancel()
  give("Alice")
  eq(left(), "Alice,Bob", "not counted again when handed over")
  done()
end)

test("the same copy rolled again (nothing given): still the soft-reserver's", function()
  start({ Alice = 1 })
  R:Start(ITEM)
  R:Start(ITEM)
  eq(R.result.winners[1].name, "Alice")
  eq(left(), "Alice")
  done()
end)

test("given with no roll, from the game's own menu, or taken by the master looter to trade", function()
  start({ Alice = 1, Bob = 1 })
  chat("Alice")
  eq(left(), "Bob", "only chat tells")
  chat("Carl")
  eq(left(), "Bob", "Carl had none")
  -- rolled, then taken by the master looter for the winner
  start({ Alice = 1, Bob = 1 })
  R:Start(ITEM)
  wow.roll("Alice", 90) wow.roll("Bob", 10)
  give("Officer")
  eq(left(), "Bob", "the winner's is spent")
  -- the winner passes, the other one gets it
  start({ Alice = 1, Bob = 1 })
  R:Start(ITEM)
  wow.roll("Alice", 90) wow.roll("Bob", 10)
  give("Bob")
  eq(left(), "Alice")
  -- picked up by the master looter, who reserved it too, before any roll
  start({ Officer = 1, Bob = 1 })
  chat("Officer")
  eq(left(), "Bob,Officer", "still both in line")
  -- rolled from the bags
  wow.loot = {}
  R:Start(ITEM)
  wow.roll("Officer", 90) wow.roll("Bob", 10)
  eq(left(), "Bob")
  done()
end)

test("kept through a reload and a new use of the sheet; from the start in another raid", function()
  start({ Alice = 1 })
  chat("Alice")
  SR.pend, SR.ahead = {}, {}
  eq(left(), "")
  sepgp_softres.raid = "sheet2"
  eq(left(), "Alice", "another sheet")
  sepgp_softres.raid = "sheet1"
  O:DB().at = time() - O.RESET_AFTER - 10
  eq(left(), "Alice", "hours later")
  done()
end)

test("another master looter goes on from the same list; +1s being reset leaves it", function()
  start({ Alice = 1, Bob = 1 })
  chat("Alice")
  O:Reset()
  eq(left(), "Bob")
  local msgs = {}
  for _, m in ipairs(wow.addon) do if m[3] == "RAID" and string.find(m[2], "^PONE;[US];") then table.insert(msgs, m[2]) end end
  -- the same messages, on Bob's side of it
  start({ Alice = 1, Bob = 1 })
  wow.lootMasterPartyID, wow.lootMasterRaidID = nil, 3
  wow.fire("PARTY_LOOT_METHOD_CHANGED")
  for _, m in ipairs(msgs) do addonMsg(m, "Bob", "RAID") end
  eq(left(), "Bob", "Alice's is spent here too")
  ok(not O:Enabled(), "the +1s stay off")
  chat("Bob")
  eq(left(), "Bob", "only the master looter counts")
  wow.lootMasterPartyID, wow.lootMasterRaidID = 0, nil
  wow.fire("PARTY_LOOT_METHOD_CHANGED")
  wow.advance(10)
  R:Start(ITEM)
  eq(R.result.winners[1].name, "Bob")
  give("Bob")
  eq(left(), "")
  done()
end)

test("many names: sent in parts, all of them kept", function()
  start({ Alice = 1 })
  O:Touch()
  local d = O:DB()
  d.used, d.usedFor = {}, "sheet1"
  for i = 1, 30 do d.used["Longname" .. string.char(64 + i) .. ":19876"] = 1 end
  wow.reset()
  O:Changed()
  local msgs = {}
  for _, m in ipairs(wow.addon) do
    if m[3] == "RAID" and string.find(m[2], "^PONE;[US];") then ok(string.len(m[2]) < 240) table.insert(msgs, m[2]) end
  end
  ok(table.getn(msgs) > 3)
  start({ Alice = 1 })
  wow.lootMasterPartyID, wow.lootMasterRaidID = nil, 3
  for _, m in ipairs(msgs) do addonMsg(m, "Bob", "RAID") end
  local n = 0
  for _ in pairs(O:DB().used or {}) do n = n + 1 end
  eq(n, 30)
  done()
end)

runTests()
