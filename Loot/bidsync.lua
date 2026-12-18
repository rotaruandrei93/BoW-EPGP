-- bidsync.lua
-- Bid sync: BID;... addon messages from the master looter fill every raider's bid window.
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local DF = AceLibrary("Deformat-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

--------------------------
-- Feature 1: Bid Sync
--------------------------
function sepgp:handleBidSync(message, sender, channel)
  -- Parse BID messages: BID;TYPE;args...
  local parts = {}
  for part in string.gfind(message, "([^;]+)") do
    table.insert(parts, part)
  end
  if table.getn(parts) < 3 then return end

  local bid_type = parts[2] -- MS, OS, CLEAR, ITEM

  if bid_type == "CLEAR" then
    sepgp._lastBidRound = nil
    -- Only clear on non-ML clients; ML manages bid_item locally
    if not sepgp:lootMaster() then
      sepgp.bid_item = {}
      sepgp.bids_main = {}
      sepgp.bids_flex = {}
      sepgp.bids_off = {}
      sepgp.bids_tm = {}
      sepgp:HideBidPopup()
    end
    return
  end

  if bid_type == "ITEM" then
    -- ML already set bid_item locally; only process on non-ML clients
    if sepgp:lootMaster() then
      -- ML: just show the popup, don't overwrite bid_item (price would be lost)
      local mlName = parts[4] or sender
      local gpCost = parts[5] or "?"
      local mlCopies = sepgp.bid_item and tonumber(sepgp.bid_item.copies) or 1
      local mlShown = (sepgp.bid_item and sepgp.bid_item.name) or ""
      if mlCopies > 1 then mlShown = mlShown .. string.format(" x%d", mlCopies) end
      sepgp:ShowBidPopup(sepgp.bid_item and sepgp.bid_item.linkFull, mlShown, gpCost, mlName)
      return
    end
    -- Format: BID;ITEM;itemString;mlName;gpCost;displayName;fullLink
    local itemString = parts[3]
    local mlName = parts[4] or sender
    local gpCost = parts[5] or "?"
    local mlDisplayName = parts[6]  -- transmitted from ML
    local mlFullLink = parts[7]     -- transmitted from ML
    -- Same round already on screen (periodic re-send from the ML): ignore it,
    -- so it doesn't pop back up after the raider closed it or reset their bid.
    -- A whispered copy (the raider asked for it) always shows.
    local roundId = tonumber(parts[9])
    if roundId and roundId == sepgp._lastBidRound and channel ~= "WHISPER" then
      return
    end
    sepgp._lastBidRound = roundId
    if itemString and itemString ~= "" then
      sepgp.bid_item.link = itemString
      -- Store ML's transmitted price so bid window shows correct GP
      local mlPrice = tonumber(gpCost)
      if mlPrice then
        sepgp.bid_item.price = mlPrice
        sepgp.bid_item.off_price = math.floor(mlPrice * (sepgp_discount or 0.25))
      end
      -- Try to get the item name and color from the item cache
      local itemName, itemLink, itemQuality = GetItemInfo(itemString)
      if itemName and itemLink then
        local _, _, itemColor, _, displayName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
        if itemColor and displayName then
          sepgp.bid_item.linkFull = itemLink
          sepgp.bid_item.name = string.format("%s%s|r", itemColor, displayName)
        else
          -- Vanilla/TurtleWoW GetItemInfo returns a plain "item:..." string,
          -- not a colored hyperlink, so build the rarity color from quality.
          local qc = itemQuality and ITEM_QUALITY_COLORS[itemQuality]
          if qc and qc.hex then
            sepgp.bid_item.name = qc.hex .. itemName .. "|r"
          elseif mlDisplayName and mlDisplayName ~= "" then
            sepgp.bid_item.name = mlDisplayName
          else
            sepgp.bid_item.name = itemName
          end
          if mlFullLink and mlFullLink ~= "" then
            itemLink = mlFullLink
          elseif qc and qc.hex then
            itemLink = string.format("%s|H%s|h[%s]|h|r", qc.hex, itemString, itemName)
          end
          sepgp.bid_item.linkFull = itemLink
        end
      else
        -- Item not in client cache. Use ML's transmitted name and link.
        if mlDisplayName and mlDisplayName ~= "" then
          sepgp.bid_item.name = mlDisplayName
        else
          sepgp.bid_item.name = itemString
        end
        if mlFullLink and mlFullLink ~= "" then
          sepgp.bid_item.linkFull = mlFullLink
          itemLink = mlFullLink
        else
          itemLink = nil
        end
      end
      -- The officer table stays master-looter-only now; non-ML raiders get
      -- the merged bid popup below instead.
      -- Show the raider bid popup with item, GP cost, and ML name
      sepgp:ShowBidPopup(itemLink or itemString, sepgp.bid_item.name, gpCost, mlName)
      if sepgp.StopBidTimer then sepgp:StopBidTimer() end
      local dur = tonumber(parts[8])
      if dur and dur > 0 and sepgp.StartBidTimer then sepgp:StartBidTimer(dur) end
    end
    return
  end

  if bid_type == "CLOSED" then
    if sepgp.StopBidTimer then sepgp:StopBidTimer("Closed") end
    return
  end

  -- Handle PASS sync from master looter
  if bid_type == "PASS" then
    if self:lootMaster() then return end
    local pass_name = parts[3]
    if pass_name then
      local function removeBidSync(list)
        for i = table.getn(list), 1, -1 do
          if list[i][1] == pass_name then
            table.remove(list, i)
          end
        end
      end
      removeBidSync(sepgp.bids_main)
      removeBidSync(sepgp.bids_flex)
      removeBidSync(sepgp.bids_off)
      removeBidSync(sepgp.bids_tm)
      self:UpdateBidPopupList()
    end
    return
  end

  -- Handle TM sync (only name and class, no PR)
  if bid_type == "TM" and table.getn(parts) >= 4 then
    if self:lootMaster() then return end
    local bidder_name = parts[3]
    local bidder_class = parts[4]
    table.insert(sepgp.bids_tm, {bidder_name, bidder_class})
    self:UpdateBidPopupList()
    return
  end

  if (bid_type == "MS" or bid_type == "OS" or bid_type == "FLEX") and table.getn(parts) >= 7 then
    local bidder_name = parts[3]
    local bidder_class = parts[4]
    local bidder_ep = tonumber(parts[5]) or 0
    local bidder_gp = tonumber(parts[6]) or 0
    local bidder_pr = tonumber(parts[7]) or 0
    local bidder_main = parts[8] -- may be nil

    -- Don't duplicate if we already have this bid (master looter has it locally)
    if self:lootMaster() then return end

    local entry
    if bidder_main and bidder_main ~= "" then
      entry = {bidder_name, bidder_class, bidder_ep, bidder_gp, bidder_pr, bidder_main}
    else
      entry = {bidder_name, bidder_class, bidder_ep, bidder_gp, bidder_pr}
    end

    if bid_type == "MS" then
      table.insert(sepgp.bids_main, entry)
    elseif bid_type == "FLEX" then
      table.insert(sepgp.bids_flex, entry)
    else
      table.insert(sepgp.bids_off, entry)
    end
    self:UpdateBidPopupList()
    return
  end
end
