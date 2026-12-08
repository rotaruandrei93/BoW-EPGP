-- Bid ordering and who may drive raiders' bid windows.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local function names(list)
  local t = {}
  for _, b in ipairs(list) do table.insert(t, b[1]) end
  return table.concat(t, ",")
end

test("bids sort by PR, highest first, ties by name", function()
  sepgp_minep = 0
  local b = { { "Low", "", 50, 10, 5.0 }, { "High", "", 200, 100, 2.0 }, { "Zed", "", 300, 100, 3.0 }, { "Amy", "", 300, 100, 3.0 } }
  table.sort(b, sepgp.bidSort)
  eq(names(b), "Low,Amy,Zed,High")
end)

test("with a Minimum EP, bidders reaching it rank first", function()
  sepgp_minep = 100
  local b = { { "Low", "", 50, 10, 5.0 }, { "High", "", 200, 100, 2.0 } }
  table.sort(b, sepgp.bidSort)
  eq(names(b), "High,Low")
  sepgp_minep = 0
end)

test("bid window messages: raid leader/assistant/officer yes, plain raider no", function()
  setup({ { "Joe", 3, "" }, { "Asst", 3, "" }, { "Offy", 1, "" }, { "Away", 1, "" } })
  raid({ { "Joe", 60, 1, nil, 0 }, { "Asst", 60, 1, nil, 1 }, { "Offy", 60, 1, nil, 0 } })
  eq(sepgp:isBidSyncSender("Joe"), false, "plain guild raider")
  eq(sepgp:isBidSyncSender("Asst"), true, "raid assistant")
  eq(sepgp:isBidSyncSender("Offy"), true, "officer in raid")
  eq(sepgp:isBidSyncSender("Away"), false, "officer not in raid")
end)

test("whispered bids are recorded with the bidder's PR", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  wow.raidLeader = 1
  sepgp:clearBidsQuiet()
  sepgp.bid_item = { link = "item:1:0:0:0", linkFull = "[Sword]", name = "[Sword]", price = 20 }
  sepgp:startBidRound("item:1:0:0:0", "[Sword]", "[Sword]", 20, 1)
  wow.fire("CHAT_MSG_WHISPER", "ms", "Alice")
  wow.fire("CHAT_MSG_WHISPER", "ms", "Bob")
  local list = {}
  for _, b in ipairs(sepgp.bids_main) do table.insert(list, b) end
  table.sort(list, sepgp.bidSort)
  eq(names(list), "Bob,Alice")
  eq(list[1][5], 5, "Bob's PR")
end)

test("alt bids on its main's EPGP; external main on its banker's; TM has no PR", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{Alice}" }, { "Bank", 3, "{30:10}{X:Grim}" }, { "Tess", 3, "{0:10}" } })
  sepgp_altspool = true
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 }, { "Grim", 60, 1 }, { "Tess", 60, 1 } })
  wow.raidLeader = 1
  sepgp:clearBidsQuiet()
  sepgp:startBidRound("item:1:0:0:0", "[Sword]", "[Sword]", 20, 1)
  wow.fire("CHAT_MSG_WHISPER", "ms", "Bob")
  wow.fire("CHAT_MSG_WHISPER", "os", "Grim")
  wow.fire("CHAT_MSG_WHISPER", "tm", "Tess")
  eq(sepgp.bids_main[1][5], 2, "Bob uses Alice's PR")
  eq(sepgp.bids_main[1][6], "Alice", "Bob's main recorded")
  eq(sepgp.bids_off[1][5], 3, "Grim uses the banker's PR")
  eq(sepgp.bids_tm[1][1], "Tess", "TM bid")
  wow.fire("CHAT_MSG_WHISPER", "flex", "Bob")
  eq(table.getn(sepgp.bids_flex), 0, "second bid from the same player ignored")
  local sent
  for _, m in ipairs(wow.addon) do if string.find(m[2], "^BID;MS;Bob;") then sent = m[2] end end
  eq(sent, "BID;MS;Bob;Warrior;100;50;2.00;Alice", "raid sync message")
end)

test("bid results are announced per spec, highest PR first, split to fit chat", function()
  setup({})
  raid({ { "Officer", 60, 1 } })
  wow.raidLeader = 1
  sepgp.bids_main, sepgp.bids_flex, sepgp.bids_off, sepgp.bids_tm = {}, {}, {}, {}
  for i = 1, 30 do table.insert(sepgp.bids_main, { "Player" .. i, "Warrior", i, 10, i / 10 }) end
  sepgp.bids_off = { { "Osy", "Mage", 10, 10, 1 } }
  sepgp:announceBidResults()
  local ms = wow.said("^%[EPGP%] MS Bids: ", "RAID_WARNING")
  ok(ms and string.find(ms, "^%[EPGP%] MS Bids: Player30 %(3%.00%), Player29"), "MS first line, best first")
  ok(string.len(ms) <= 240, "fits in chat")
  ok(wow.said("^%[EPGP%] MS Bids %(cont%): ", "RAID_WARNING"), "continuation line")
  ok(wow.said("^%[EPGP%] OS Bids: Osy %(1%.00%)$", "RAID_WARNING"), "OS line")
  ok(not wow.said("FLEX Bids"), "no FLEX line without FLEX bids")
end)

runTests()
