-- Loot resolution end to end: who gets the item, what is charged, what is said.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local function raiders()
  raid({ { "Officer", 60, 1, nil, 2 }, { "Alice", 60, 1 }, { "Bob", 60, 1 }, { "Tess", 60, 1 }, { "Dee", 60, 1 } })
  wow.raidLeader = 1
end

test("highest MS bid wins, is charged full GP and announced", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  bids({ { "Alice", "Warrior", 100, 50, 2 }, { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AutoResolveLoot(lootData(SWORD, 50))
  eq(note("Bob"), "{100:70}", "Bob charged")
  eq(note("Alice"), "{100:50}", "Alice not charged")
  ok(wow.said("^%[EPGP%] Bob won .*Thunderfury.*Main Spec.*Awarded 50 GP", "RAID"), "winner announced")
  local last = sepgp_looted[table.getn(sepgp_looted)]
  eq(last[sepgp.loot_index.player], "Bob", "loot history")
end)

test("MS beats a higher-PR OS bid; OS pays the offspec price", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  bids({ { "Alice", "Warrior", 100, 50, 2 } }, {}, { { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AutoResolveLoot(lootData(SWORD, 50))
  eq(note("Alice"), "{100:100}", "MS charged")
  setup({ { "Bob", 3, "{100:20}" } })
  raiders()
  bids({}, {}, { { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AutoResolveLoot(lootData(SWORD, 50))
  eq(note("Bob"), "{100:32}", "OS charged 25%")
end)

test("transmog holder gets it first and owes a trade; TRADEDONE clears it", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Tess", 3, "{0:10}" } })
  raiders()
  bids({ { "Alice", "Warrior", 100, 50, 2 } }, {}, {}, { { "Tess", "Warrior" } })
  sepgp._pendingTrades = {}
  sepgp:AutoResolveLoot(lootData(SWORD, 50))
  eq(note("Alice"), "{100:100}", "winner charged")
  eq(note("Tess"), "{0:10}", "TM free")
  ok(wow.said("Transmog: Tess %- Trade to Alice", "RAID"), "trade instruction")
  eq(table.getn(sepgp._pendingTrades), 1, "trade pending")
  addonMsg("TRADEDONE;Tess;Alice;[Thunderfury]", "Tess", "RAID")
  eq(table.getn(sepgp._pendingTrades), 0, "trade done")
end)

test("nobody bid: item goes to the banker, no GP", function()
  setup({ { "Dee", 3, "{0:10}" } })
  raiders()
  bids()
  sepgp_banker = "Dee"
  sepgp:AutoResolveLoot(lootData(SWORD, 50))
  eq(note("Dee"), "{0:10}", "no GP")
  ok(wow.said("No bids", "RAID"), "announced")
end)

test("two copies: master-looted to the top two bidders, each charged once", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  bids({ { "Alice", "Warrior", 100, 50, 2 }, { "Bob", "Warrior", 100, 20, 5 } })
  wow.loot = { SWORD, SWORD }
  sepgp._usedSlots = {}
  local done
  sepgp:ResolveMultiLoot(lootData(SWORD, 50), 2, true, function(n) done = n end)
  wow.advance(5)
  eq(done, 2, "both delivered")
  eq(note("Bob"), "{100:70}", "Bob")
  eq(note("Alice"), "{100:100}", "Alice")
  eq(wow.given[1][1], "Bob", "first copy to the top bidder")
end)

test("a give that fails (full bags) charges nothing", function()
  setup({ { "Bob", 3, "{100:20}" } })
  raiders()
  bids({ { "Bob", "Warrior", 100, 20, 5 } })
  wow.loot = { SWORD }
  wow.bagsFull.Bob = true
  sepgp._usedSlots = {}
  local done
  sepgp:ResolveMultiLoot(lootData(SWORD, 50), 1, false, function(n) done = n end)
  wow.advance(5)
  eq(done, 0, "nothing delivered")
  eq(note("Bob"), "{100:20}", "not charged")
end)

test("test mode: fake round with an injected bid runs to the end", function()
  setup({ { "Alice", 3, "{100:50}" } })
  raiders()
  sepgp:startTestBid(30)
  sepgp:injectTestBid("ms Fakey")
  eq(sepgp.bids_main[1][1], "Fakey", "fake bid recorded")
  sepgp:endTestBid()
  ok(wow.said("Fakey"), "result mentions the fake bidder")
end)

-- Alt+click an item (loot window or bags) as master looter: bid call in raid
local ASHKANDI = "|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r"
local function masterLooter()
  setup({ { "Alice", 3, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 } })
  wow.raidLeader = 1
  wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID = "master", 0, 1
  SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
  wow.chat = {}
end
local function bidCall()
  for _, c in ipairs(wow.chat) do
    if c[1] == "RAID_WARNING" and string.find(c[2], "^Whisper Officer MS, FLEX, OS, or TM for ") then return c[2] end
  end
end

test("Alt+middle-click on a pfUI-style loot slot (no quality kept) calls for bids and opens the bid window", function()
  masterLooter()
  wow.loot = { ASHKANDI }
  local alt = IsAltKeyDown
  IsAltKeyDown = function() return 1 end
  local slot = CreateFrame("Button")
  slot.GetID = function() return 1 end                 -- pfUI's slot: an ID, no .quality
  this = slot
  sepgp:LootFrameItem_OnClick("MiddleButton", slot)
  local msg = bidCall()
  ok(msg, "bid call said")
  wow.fire("CHAT_MSG_RAID_WARNING", msg, "Officer")
  ok(sepgp:CreateBidPopup():IsShown(), "bid window open")
  IsAltKeyDown = alt
end)

test("the bag tooltip lets a bag addon's item button (pfUI bags) take the middle click", function()
  masterLooter()
  local gcl, ib, gmf = GetContainerItemLink, sepgp.itemBinding, GetMouseFocus
  GetContainerItemLink = function(bag, slot) if bag == 2 and slot == 5 then return ASHKANDI end end
  sepgp.itemBinding = function() return sepgp.VARS.boe end
  local bagFrame = CreateFrame("Frame", "pfBag2")
  bagFrame.GetID = function() return 2 end
  local btn = CreateFrame("Button", "pfBag2item5", bagFrame)
  btn.GetID = function() return 5 end
  btn.GetParent = function() return bagFrame end
  btn.IsFrameType = function(_, t) return t == "Button" end
  local registered
  btn.RegisterForClicks = function(_, a, b, c) registered = c end
  local nl = GameTooltip.NumLines
  GameTooltip.NumLines = function() return 1 end
  GetMouseFocus = function() return btn end
  GameTooltip:SetBagItem(2, 5)
  eq(registered, "MiddleButtonUp", "middle click on")
  -- another addon's button that isn't this bag slot: left alone
  local other = CreateFrame("Button", "BagshuiItem1")
  other.GetID = function() return 1 end
  other.GetParent = function() return UIParent end
  other.IsFrameType = btn.IsFrameType
  local touched
  other.RegisterForClicks = function() touched = true end
  GetMouseFocus = function() return other end
  GameTooltip:SetBagItem(2, 5)
  ok(not touched, "not touched")
  GetContainerItemLink, sepgp.itemBinding, GetMouseFocus = gcl, ib, gmf
  GameTooltip.NumLines = nl
end)


test("Give to: the master looter picks who gets it; a bidder pays their own bid, anyone else 0 GP", function()
  local function round(copies, ms, os)
    bids(ms, {}, os)
    sepgp.bid_item = { link = "item:19019:0:0:0", linkFull = SWORD, name = "Thunderfury", price = 50, off_price = 12, copies = copies }
    sepgp:OnBidCountdownEnd()
    return sepgp._awardInfo
  end
  local menu
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, items) menu = items end
  local function texts()
    local t = {}
    for _, it in ipairs(menu) do table.insert(t, it.text) end
    return table.concat(t, "\n")
  end
  local function pick(name)
    for _, it in ipairs(menu) do
      if it.func and string.find(it.text, name, 1, true) then it.func() return end
    end
    error("no " .. name .. " in the menu:\n" .. texts())
  end
  -- a bidder other than the top bid: charged their own (OS) price
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.loot = { SWORD }
  sepgp._usedSlots = {}
  round(1, { { "Bob", "Warrior", 100, 20, 5 } }, { { "Alice", "Warrior", 100, 50, 2 } })
  eq(table.getn(wow.given), 0, "nothing given on its own")
  sepgp:GiveToMenu(nil)
  local t = texts()
  ok(string.find(t, "^Bids\n.-Bob.-MS · 50 GP · top bid.-\n.-Alice.-OS · 12 GP"), t)
  ok(string.find(t, "Raid %(0 GP%)\nDee") and string.find(t, "Tess"), "then the raid")
  pick("Alice")
  wow.advance(5)
  eq(wow.given[1][1], "Alice", "given to the one picked")
  eq(note("Alice"), "{100:62}", "Alice pays the OS price")
  eq(note("Bob"), "{100:20}", "Bob nothing")
  ok(wow.said("Winner changed .*Alice"), "the change announced")
  ok(not sepgp._awardInfo or not sepgp._bidsLocked, "done")
  -- someone who didn't bid: 0 GP
  setup({ { "Bob", 3, "{100:20}" }, { "Dee", 3, "{0:10}" } })
  raiders()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.loot = { SWORD }
  wow.given = {}
  round(1, { { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:GiveToMenu(nil)
  pick("Dee")
  wow.advance(5)
  eq(wow.given[1][1], "Dee", "given to Dee")
  eq(note("Dee"), "{0:10}", "no GP")
  eq(note("Bob"), "{100:20}", "Bob nothing")
  ok(wow.said("given to Dee %(0 GP%)"), "announced")
  ok(not sepgp._bidsLocked, "the round is over")
  -- two copies: one at a time, the box stays for the second
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.loot = { SWORD, SWORD }
  wow.given = {}
  round(2, { { "Alice", "Warrior", 100, 50, 2 }, { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:GiveToMenu(nil)
  pick("Alice")
  wow.advance(5)
  eq(note("Alice"), "{100:100}", "Alice charged")
  eq(sepgp._awardInfo.copies, 1, "one copy left")
  ok(sepgp._bidsLocked, "still open")
  sepgp:GiveToMenu(nil)
  local bidsPart = string.gsub(texts(), "\nRaid.*", "")
  ok(not string.find(bidsPart, "Alice") and string.find(bidsPart, "Bob"), "Alice isn't a bidder any more: " .. bidsPart)
  pick("Bob")
  wow.advance(5)
  eq(note("Bob"), "{100:70}", "Bob charged")
  eq(wow.given[2][1], "Bob", "second copy to Bob")
  ok(not sepgp._bidsLocked, "both given")
  sepgp_ui.OpenMenu = was
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("Settings > Loot > Award to the winner: Award to Name gives it to the top bid in one click", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  sepgp_anim:SetPref("awardMode", "award")
  raiders()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.loot = { SWORD }
  wow.given = {}
  sepgp._usedSlots = {}
  bids({ { "Bob", "Warrior", 100, 20, 5 } }, {}, {})
  sepgp.bid_item = { link = "item:19019:0:0:0", linkFull = SWORD, name = "Thunderfury", price = 50, off_price = 12, copies = 1 }
  sepgp:OnBidCountdownEnd()
  eq(table.getn(wow.given), 0, "nothing given on its own")
  local sec = sepgp:CreateBidPopup().awardSection
  eq(sec.award.label:GetText(), "Award to Bob")
  this = sec.award arg1 = "LeftButton" sec.award.__scripts.OnClick() arg1 = nil
  wow.advance(5)
  eq(wow.given[1][1], "Bob", "given to the top bid")
  eq(note("Bob"), "{100:70}", "Bob pays")
  sepgp_anim:SetPref("awardMode", "give")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("fairness: the board shows how often a bidder comes; hovering shows their card and what they wear", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  local I = sepgp_insights
  local wasAtt, wasWins = I.Attendance, I.Wins
  I.Attendance = function() return { Alice = 9, Bob = 4 }, 10 end
  I.Wins = function(_, name, since)
    local t = time() - 20 * 86400
    if name == "Alice" and (not since or t >= since) then return { { item = "[Old Sword]", t = t, gp = 50 } } end
    return {}
  end
  -- Alice wears something in that slot (her bid window sent it)
  addonMsg("BID;WORN;19019", "Alice", "RAID")
  bids({ { "Bob", "Warrior", 100, 20, 5 }, { "Alice", "Warrior", 100, 50, 2 } }, {}, {})
  sepgp.bid_item = { link = "item:19019:0:0:0", linkFull = SWORD, name = "Thunderfury", price = 50, off_price = 12, copies = 1 }
  sepgp:OnBidCountdownEnd()
  local sec = sepgp:CreateBidPopup().awardSection
  local alice
  for _, r in ipairs(sec.board) do if r.entry and r.entry.name == "Alice" then alice = r end end
  ok(alice, "Alice on the board")
  ok(string.find(alice.after:GetText(), "90%%"), "her attendance: " .. tostring(alice.after:GetText()))
  local lines = {}
  local was = GameTooltip.AddDoubleLine
  GameTooltip.AddDoubleLine = function(_, a, b) table.insert(lines, a .. ": " .. b) end
  this = alice alice.__scripts.OnEnter()
  GameTooltip.AddDoubleLine = was
  local t = table.concat(lines, "\n")
  ok(string.find(t, "Attendance: 9 of the last 10 raids %(90%%%)"), t)
  ok(string.find(t, "Last item: %[Old Sword%], 2 weeks ago"), t)
  ok(string.find(t, "Items, last 30 days: 1"), t)
  ok(string.find(t, "Wears: "), t)
  I.Attendance, I.Wins = wasAtt, wasWins
  sepgp:SkipPendingLoot()
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("Undo a give: the GP back and the item asked back; Trade to: the GP goes to the right player; the raid is told, nobody whispered", function()
  local function round(ms)
    bids(ms, {}, {})
    sepgp.bid_item = { link = "item:19019:0:0:0", linkFull = SWORD, name = "Thunderfury", price = 50, off_price = 12, copies = 1 }
    sepgp:OnBidCountdownEnd()
  end
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raiders()
  sepgp_undoGive.gives, sepgp_undoGive.last = {}, nil
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  wow.loot = { SWORD }
  sepgp._usedSlots = {}
  round({ { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AwardPendingLoot()
  wow.advance(5)
  eq(note("Bob"), "{100:70}", "Bob charged")
  local U = sepgp_undoGive
  ok(U.bar and U.bar:IsShown(), "the Undo bar")
  ok(string.find(U.bar.text:GetText(), "to Bob"), U.bar.text:GetText())
  wow.chat = {}
  U:Undo()
  eq(note("Bob"), "{100:20}", "GP back")
  ok(not U.bar:IsShown(), "bar gone")
  local toRaid, whispered
  for _, m in ipairs(wow.chat) do
    if m[1] == "RAID" and string.find(m[2] or "", "trade it back to") then toRaid = m[2] end
    if m[1] == "WHISPER" then whispered = true end
  end
  ok(toRaid, "the raid is told to trade it back")
  ok(not whispered, "nobody whispered")
  ok(string.find(U.bar.move.label:GetText(), "^Trade [Tt]o"), U.bar.move.label:GetText())
  -- Trade to: given to Bob, should have been Alice's
  wow.loot = { SWORD }
  wow.given = {}
  sepgp._usedSlots = {}
  round({ { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AwardPendingLoot()
  wow.advance(5)
  eq(note("Bob"), "{100:70}")
  wow.chat = {}
  U:Move("Alice")
  eq(note("Bob"), "{100:20}", "Bob's GP back")
  eq(note("Alice"), "{100:100}", "Alice charged the same")
  local said
  whispered = false
  for _, m in ipairs(wow.chat) do
    if m[1] == "RAID" and string.find(m[2] or "", "please trade it to Alice") then said = m[2] end
    if m[1] == "WHISPER" then whispered = true end
  end
  ok(said, "the raid is told to trade it to Alice")
  ok(not whispered, "nobody whispered")
  -- after 2 minutes: nothing to undo
  wow.loot = { SWORD }
  sepgp._usedSlots = {}
  round({ { "Bob", "Warrior", 100, 20, 5 } })
  sepgp:AwardPendingLoot()
  wow.advance(5)
  for _ = 1, 61 do wow.advance(10) end
  ok(not U:Current(), "too late")
  ok(not U.bar:IsShown(), "the bar went by itself")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

runTests()
