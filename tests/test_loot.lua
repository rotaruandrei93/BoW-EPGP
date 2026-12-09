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

runTests()
