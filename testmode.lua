-- testmode.lua
-- Test mode: fake bid rounds and bids for trying the bid flow without a raid.
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local DF = AceLibrary("Deformat-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

--------------------------
-- Test Mode: Bid Testing
--------------------------
-- Test mode: simulates a loot drop for testing bid keywords
-- Usage: /bowepgp test [gp_cost] -- starts a fake bid cycle
function sepgp:startTestBid(gp_cost)
  if not UnitInRaid("player") then
    self:defaultPrint("Test mode requires being in a raid group.")
    return
  end
  if not (IsRaidLeader() or self:lootMaster()) then
    self:defaultPrint("Test mode requires raid leader or master looter.")
    return
  end
  local cost = tonumber(gp_cost) or 100
  -- Clear any existing bids
  self:clearBidsQuiet()
  -- Set up fake bid item
  sepgp.bid_item = {}
  sepgp.bid_item.link = "test-item"
  sepgp.bid_item.linkFull = "|cffa335ee|Hitem:0:0:0:0|h[Test Epic Item]|h|r"
  sepgp.bid_item.name = "|cffa335eeTest Epic Item|r"
  sepgp.test_gp_cost = cost
  sepgp.bid_item.price = cost
  sepgp.bid_item.off_price = math.floor(cost * (sepgp_discount or 0.25))
  -- Start bid timer
  self:ScheduleEvent("shootyepgpBidTimeout", self.clearBids, 300, self)
  sepgp._runningBid = true
  self:debugPrint("TEST MODE: Capturing bids for 5min.")
  -- Send the 3 announcement messages
  SendChatMessage(string.format("[EPGP] TEST - Bids open: %s (GP: %d) - Whisper me MS, FLEX, OS, or TM to bid!", sepgp.bid_item.linkFull or "Test Epic Item", cost), "RAID_WARNING")
  -- Stagger message 2 to avoid WoW server-side chat throttle
  self:ScheduleEvent("shootyepgpBidMsg2", function()
    SendChatMessage("[EPGP] MS = Main Spec, FLEX = MS but willing to pass, OS = Off Spec, TM = Transmog (0 GP), PASS = withdraw current bid", "RAID")
  end, 1.5)
  self:addonMessage("BID;CLEAR;0", "RAID")
  self:addonMessage(string.format("BID;ITEM;test-item;%s;%d", self._playerName, cost), "RAID")
  -- Show popup locally for testing
  self:ShowBidPopup(nil, "|cffa335ee[Test Epic Item]|r", cost, self._playerName)
  -- Auto-start the countdown, same as a real bid opening.
  sepgp_bids:bidCountdown()
  self:defaultPrint("Test bid started. Whisper MS, FLEX, OS, TM, or PASS to test. Use '/bowepgp testend' to end.")
end

-- 2026-04-06 v4.22: production parity with endTestBid. Officers can
-- manually end the current bid cycle and force the resolution popup
-- with /bowepgp end, instead of having to wait for the loot capture
-- chain (CHAT_MSG_LOOT or GiveMasterLoot hook) to fire the popup.
-- Mirrors endTestBid but reads bid_item from the real bid state
-- rather than test_gp_cost.
function sepgp:endBidNow()
  if not sepgp._runningBid then
    self:defaultPrint("No bid running.")
    return
  end
  if not (sepgp.bid_item and sepgp.bid_item.linkFull) then
    self:defaultPrint("No bid item set. Cannot show resolution popup.")
    return
  end
  -- End the countdown now: locks bids and shows the Award / Re-bid window
  sepgp_bids:countdownFinish(false)
end

function sepgp:endTestBid()
  if not sepgp._runningBid then
    self:defaultPrint("No test bid running.")
    return
  end
  sepgp_bids:countdownFinish(false)
end

-- Inject a fake bid for test mode. Simulates another player bidding
-- without needing them in the raid. Usage: /bowepgp testbid ms SomeName
function sepgp:injectTestBid(input)
  if not sepgp._runningBid then
    self:defaultPrint("No test bid running. Start one with /bowepgp test")
    return
  end
  -- Parse "keyword name" from input
  local keyword, name
  for k, n in string.gfind(input, "(%S+)%s+(%S+)") do
    keyword = k
    name = n
  end
  if not keyword or not name then
    self:defaultPrint("Usage: /bowepgp testbid ms PlayerName")
    return
  end
  local bid = sepgp._parseBidKeyword(keyword)
  if not bid then
    self:defaultPrint("Invalid keyword. Use ms, flex, os, tm, or pass.")
    return
  end
  if bid == "pass" then
    -- Remove fake bids for this name
    local function removeBid(list)
      for i = table.getn(list), 1, -1 do
        if list[i][1] == name then table.remove(list, i) end
      end
    end
    removeBid(sepgp.bids_main)
    removeBid(sepgp.bids_flex)
    removeBid(sepgp.bids_off)
    removeBid(sepgp.bids_tm)
    sepgp._bidsBlacklist[name] = nil
    self:defaultPrint(string.format("Test: %s withdrew bid (PASS)", name))
    return
  end
  if sepgp._bidsBlacklist[name] then
    self:defaultPrint(string.format("Test: %s already bid. Use pass first to change.", name))
    return
  end
  sepgp._bidsBlacklist[name] = true
  -- Use fake EP/GP values for test
  local fake_ep = math.random(500, 5000)
  local fake_gp = math.random(100, 500)
  local fake_pr = fake_ep / fake_gp
  if bid == "tm" then
    table.insert(sepgp.bids_tm, {name, "Unknown"})
    self:defaultPrint(string.format("Test: %s bid TM (transmog)", name))
  elseif bid == "ms" then
    table.insert(sepgp.bids_main, {name, "Unknown", fake_ep, fake_gp, fake_pr})
    self:defaultPrint(string.format("Test: %s bid MS (PR %.2f)", name, fake_pr))
  elseif bid == "flex" then
    table.insert(sepgp.bids_flex, {name, "Unknown", fake_ep, fake_gp, fake_pr})
    self:defaultPrint(string.format("Test: %s bid FLEX (PR %.2f)", name, fake_pr))
  elseif bid == "os" then
    table.insert(sepgp.bids_off, {name, "Unknown", fake_ep, fake_gp, fake_pr})
    self:defaultPrint(string.format("Test: %s bid OS (PR %.2f)", name, fake_pr))
  end
end

----------------------------------------------
-- Phase 4: Enhanced Test Mode
----------------------------------------------
-- Test with a specific item ID from prices.lua.
-- Usage: /bowepgp testitem 21682  (Bile-Covered Gauntlets)
-- This creates a test bid with the real item name and GP cost.
function sepgp:startTestWithItem(itemIdStr)
  if not UnitInRaid("player") then
    self:defaultPrint("Test mode requires being in a raid group.")
    return
  end
  if not (IsRaidLeader() or self:lootMaster()) then
    self:defaultPrint("Test mode requires raid leader or master looter.")
    return
  end
  local itemId = tonumber(itemIdStr)
  if not itemId then
    self:defaultPrint("Usage: /bowepgp testitem <itemId>  (e.g. /bowepgp testitem 21682)")
    return
  end
  -- Look up price from prices.lua
  local itemString = string.format("item:%d:0:0:0:0:0:0:0", itemId)
  local price = sepgp_prices:GetPrice(itemString, sepgp_progress)
  if not price or price == 0 then
    self:defaultPrint(string.format("Item %d has no GP cost or 0 GP. Cannot test.", itemId))
    return
  end
  -- Try to get item info from client cache
  -- NOTE: In vanilla 1.12/TurtleWoW, GetItemInfo returns the item string as
  -- second value (e.g. "item:21682:0:0:0"), NOT a formatted hyperlink.
  -- We must build the hyperlink ourselves from the name.
  local itemName, itemStringRaw, itemQuality = GetItemInfo(itemId)
  local itemLink
  if itemName then
    -- Build proper hyperlink from name
    local colorCode = "|cffa335ee"  -- epic purple default
    if itemQuality == 3 then colorCode = "|cff0070dd"      -- rare blue
    elseif itemQuality == 2 then colorCode = "|cff1eff00"   -- uncommon green
    elseif itemQuality == 5 then colorCode = "|cffff8000"   -- legendary orange
    end
    itemLink = string.format("%s|Hitem:%d:0:0:0|h[%s]|h|r", colorCode, itemId, itemName)
  end
  if not itemName then
    -- Item not cached. Query server by creating a tooltip, then retry after delay.
    if not sepgp._testTooltip then
      sepgp._testTooltip = CreateFrame("GameTooltip", "SepgpTestItemTooltip", nil, "GameTooltipTemplate")
    end
    sepgp._testTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
    sepgp._testTooltip:SetHyperlink("item:" .. itemId .. ":0:0:0")
    -- Read name from tooltip line 1
    local ttName = SepgpTestItemTooltipTextLeft1 and SepgpTestItemTooltipTextLeft1:GetText()
    if ttName and ttName ~= "" and ttName ~= "Retrieving item information" then
      itemName = ttName
    end
    if not itemName then
      -- Server hasn't responded yet. Schedule retry in 1 second.
      self:defaultPrint("Fetching item data from server... retrying in 1 second.")
      self:ScheduleEvent("sepgpTestItemRetry", function()
        sepgp:startTestWithItem(itemIdStr)
      end, 1)
      return
    end
    -- Build proper item link with real name (5-field vanilla format for clickable chat links)
    itemLink = string.format("|cffa335ee|Hitem:%d:0:0:0|h[%s]|h|r", itemId, itemName)
  end
  local off_price = math.floor(price * (sepgp_discount or 0.25))

  -- Clear any existing bids
  self:clearBidsQuiet()
  -- Set up bid item
  sepgp.bid_item = {}
  sepgp.bid_item.link = itemString
  sepgp.bid_item.linkFull = itemLink
  local extractedName = self:extractItemName(itemLink)
  self:writeDebugLog(string.format("TEST_EXTRACT | itemLink=%s | extracted=%s | itemName=%s", tostring(itemLink), tostring(extractedName), tostring(itemName)))
  sepgp.bid_item.name = extractedName or itemName
  sepgp.bid_item.price = price
  sepgp.bid_item.off_price = off_price
  sepgp.test_gp_cost = price

  -- Start bid timer
  self:ScheduleEvent("shootyepgpBidTimeout", self.clearBids, 300, self)
  sepgp._runningBid = true

  -- Announce to raid (use full hyperlink for clickable item link in chat log)
  local displayName = sepgp.bid_item.name or itemName
  SendChatMessage(string.format("[EPGP] TEST - Bids open: %s (GP: %d / OS: %d) - Whisper me MS, FLEX, OS, or TM!", sepgp.bid_item.linkFull or displayName, price, off_price), "RAID_WARNING")
  self:ScheduleEvent("shootyepgpBidMsg2", function()
    SendChatMessage("[EPGP] MS = Main Spec, FLEX = MS but willing to pass, OS = Off Spec, TM = Transmog (0 GP), PASS = withdraw", "RAID")
  end, 1.5)
  self:addonMessage("BID;CLEAR;0", "RAID")
  local bidName = sepgp.bid_item.name or ""
  local bidLink = sepgp.bid_item.linkFull or ""
  self:addonMessage(string.format("BID;ITEM;%s;%s;%d;%s;%s", itemString, self._playerName, price, bidName, bidLink), "RAID")
  self:ShowBidPopup(itemLink, displayName, price, self._playerName)
  -- Auto-start the countdown, same as a real bid opening.
  sepgp_bids:bidCountdown()

  self:defaultPrint(string.format("Test started: %s (ID: %d, GP: %d, OS: %d)", itemLink or displayName, itemId, price, off_price))
  self:defaultPrint("Use /bowepgp testbid ms|os|tm <Name> to simulate bids, /bowepgp testend to resolve.")
  self:writeDebugLog(string.format("TEST_START | itemId=%d | %s | price=%d | os=%d", itemId, displayName, price, off_price))
end
