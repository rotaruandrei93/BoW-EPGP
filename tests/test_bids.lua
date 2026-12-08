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

runTests()
