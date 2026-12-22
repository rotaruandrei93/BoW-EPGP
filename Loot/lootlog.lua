-- lootlog.lua
-- Loot received: its popup, the queue of popups, and the loot list.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local shared = sepgp._shared
local function admin() return sepgp._isAdmin() end
local hexColorQuality = shared.hexColorQuality

-- Set up item tooltip hover on a StaticPopup dialog frame.
-- Must be called AFTER dialog.data is assigned.
function sepgp:setupPopupTooltip(dialog)
  if not dialog or not dialog.data then return end
  local itemLink = dialog.data[sepgp.loot_index.item]
  if not itemLink then return end
  -- Create a transparent Button overlay on the popup text area.
  -- This is exactly how the bid popup does it (line 2304-2318):
  -- a Button frame catches OnEnter/OnLeave and shows GameTooltip.
  if not dialog._sepgpTooltipBtn then
    local btn = CreateFrame("Button", nil, dialog)
    -- Single anchor + explicit size. Two-point anchoring (TOPLEFT+BOTTOMRIGHT)
    -- to a FontString yields zero-size buttons in vanilla 1.12 because the
    -- layout engine hasn't computed FontString bounds yet. This matches the
    -- working bid popup pattern (line 2304): one anchor + SetWidth/SetHeight.
    local textRegion = getglobal(dialog:GetName() .. "Text")
    if textRegion then
      btn:SetPoint("CENTER", textRegion, "CENTER", 0, 0)
    else
      btn:SetPoint("TOP", dialog, "TOP", 0, -10)
    end
    btn:SetWidth(250)
    btn:SetHeight(40)
    btn:SetFrameLevel(dialog:GetFrameLevel() + 10)
    btn:SetScript("OnEnter", function()
      if this._itemLink then
        -- Extract bare link ref (item:ID:0:0:0) from full hyperlink.
        -- Native SetHyperlink rejects the full |c..|H..|h format ("unknown link type").
        local _, _, linkRef = string.find(this._itemLink, "|H([^|]+)|h")
        GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(linkRef or this._itemLink)
        GameTooltip:Show()
      end
    end)
    btn:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    dialog._sepgpTooltipBtn = btn
  end
  dialog._sepgpTooltipBtn._itemLink = itemLink
  dialog._sepgpTooltipBtn:Show()
  self:writeDebugLog("POPUP_TOOLTIP | " .. tostring(itemLink))
end

-- (moved to lootresolve.lua)

-- (moved to trade.lua)

function sepgp:tradeLoot(playerState,targetState)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not (UnitInRaid("player") and self:lootMaster() and admin()) then return end
  if (playerState ~= nil and targetState ~= nil) and playerState == 1 and targetState == 1 then
    local itemLink
    for id=1,MAX_TRADABLE_ITEMS do
      itemLink = GetTradePlayerItemLink(id)
      if (itemLink) then
        break  
      end
    end
    if (itemLink) then
      local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
      if (link_found) then
        local price = sepgp_prices:GetPrice(itemString,sepgp_progress)
        if not (price) or price == 0 then
          return
        end
        local bind = self:itemBinding(itemString)
        if (not bind) or (bind ~= self.VARS.boe) then return end
        if UnitExists("target") and UnitIsPlayer("target") and UnitCanCooperate("player","target") and (not UnitIsUnit("player","target")) then
          local tradeTarget = UnitName("target")
          local class = self:resolveLooterClass(tradeTarget)
          if not (class) then return end
          local target_color = C:Colorize(BC:GetHexColor(class),tradeTarget)
          local timestamp = date("%b/%d %H:%M:%S")
          local data = self:findLootReminder(itemLink)
          if (data) then
            data[self.loot_index.time] = timestamp
            data[self.loot_index.player] = tradeTarget
            data[self.loot_index.player_c] = target_color
            data[self.loot_index.update] = 1
            local dialog = StaticPopup_Show("SHOOTY_EPGP_AUTO_GEARPOINTS",data[self.loot_index.player_c],data[self.loot_index.item],data)
            if (dialog) then
              dialog.data = data
      sepgp:setupPopupTooltip(dialog)
            end
          end
        end
      end
    end
  end
end

sepgp.item_bind_patterns = {
  CRAFT = "("..ITEM_SPELL_TRIGGER_ONUSE..")",
  BOP = "("..ITEM_BIND_ON_PICKUP..")",
  QUEST = "("..ITEM_BIND_QUEST..")",
  BOU = "("..ITEM_BIND_ON_EQUIP..")",
  BOE = "("..ITEM_BIND_ON_USE..")"
}
function sepgp:itemBinding(item)
  G:SetHyperlink(item)
  if G:Find(self.item_bind_patterns.CRAFT,2,4,nil,true) then
  else
    if G:Find(self.item_bind_patterns.BOP,2,4,nil,true) then
      return sepgp.VARS.bop
    elseif G:Find(self.item_bind_patterns.QUEST,2,4,nil,true) then
      return sepgp.VARS.bop
    elseif G:Find(self.item_bind_patterns.BOE,2,4,nil,true) then
      return sepgp.VARS.boe
    elseif G:Find(self.item_bind_patterns.BOU,2,4,nil,true) then
      return sepgp.VARS.boe
    else
      return sepgp.VARS.nobind
    end
  end
  return
end

function sepgp:addOrUpdateLoot(data,update)
  if not (update) then
    -- the zone, for the Loot tab's nights ("Thu Dec 05 · Molten Core")
    if data[self.loot_index.zone] == nil and GetRealZoneText then
      local z = GetRealZoneText()
      if z and z ~= "" then data[self.loot_index.zone] = z end
    end
    table.insert(sepgp_looted,data)
  end
end

local raidStatus,lastRaidStatus
function sepgp:testLootPrompt()
  raidStatus = UnitInRaid("player") and true or false
  if lastRaidStatus == nil then
    lastRaidStatus = raidStatus
  end
  if (raidStatus == false) and (lastRaidStatus == true) then
    local hasLoot = table.getn(sepgp_looted)
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_CLEAR_LOOT")
    if (not (dialog)) and (hasLoot > 0) then
      StaticPopup_Show("SHOOTY_EPGP_CLEAR_LOOT",hasLoot)
    end
  end
  lastRaidStatus = raidStatus
end

------------
-- Logging
------------
function sepgp:addToLog(line,skipTime)
  local over = table.getn(sepgp_log)-sepgp.VARS.maxloglines+1
  if over > 0 then
    for i=1,over do
      table.remove(sepgp_log,1)
    end
  end
  local timestamp
  if (skipTime) then
    timestamp = ""
  else
    timestamp = date("%b/%d %H:%M:%S")
  end
  table.insert(sepgp_log,{timestamp,line})
end

------------
-- Utility 
------------
function sepgp:num_round(i)
  return math.floor(i+0.5)
end

function sepgp:strsplit(delimiter, subject)
  local delimiter, fields = delimiter or ":", {}
  local pattern = string.format("([^%s]+)", delimiter)
  string.gsub(subject, pattern, function(c) fields[table.getn(fields)+1] = c end)
  return unpack(fields)
end

function sepgp:processLootDupe(player,itemName,source)
  local now = GetTime()
  local player_name = player == YOU and self._playerName or player
  local player_item = string.format("%s%s",player_name,itemName)
  if ((self._lastPlayerItem) and self._lastPlayerItem == player_item)
  and ((self._lastPlayerItemTime) and (now - self._lastPlayerItemTime) < 3)
  and ((self._lastPlayerItemSource) and self._lastPlayerItemSource ~= source) then
    return true, player_item, now
  end
  return false, player_item, now
end

function sepgp:processLoot(player,itemLink,source)
  local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
  if link_found then
    -- Award window is open for this item: it decides, loot capture must not charge GP on its own
    if self._awaitingAward and self.bid_item and self.bid_item.linkFull == itemLink then
      self:writeDebugLog("PROCESS_LOOT_SKIP | award window pending | " .. tostring(itemLink))
      return
    end
    -- Skip queueing if a popup was already shown for
    -- this exact item link via the bid window winner click within the
    -- last 60 seconds. Prevents the loot capture chain from creating a
    -- duplicate popup when the officer assigns the loot via WoW's
    -- master loot UI after already triggering the popup from bids.
    if self._popupShownLinks and self._popupShownLinks[itemLink] then
      local age = GetTime() - self._popupShownLinks[itemLink]
      if age < 60 then
        self:writeDebugLog(string.format("PROCESS_LOOT_SKIP_DUPE | %s | already shown via bid window %.1fs ago", itemLink, age))
        return
      end
    end
    -- Item was announced as a random roll: the roll winner just got it. No bids
    -- exist, so do NOT run the no-bid (bank/DE) resolution and do not charge GP.
    self._randomRollItems = self._randomRollItems or {}
    self._randomRollDone = self._randomRollDone or {}
    local rrNow = GetTime()
    local rrWho = (player == YOU) and self._playerName or player
    local rrDone = self._randomRollDone[itemLink]
    if rrDone and rrDone.player == rrWho and (rrNow - rrDone.t) < 5 then
      return -- second event (chat + masterloot) for the same hand-out
    end
    local rrT = self._randomRollItems[itemLink]
    if rrT then
      self._randomRollItems[itemLink] = nil
      if (rrNow - rrT) < 300 then
        self._randomRollDone[itemLink] = { player = rrWho, t = rrNow }
        self:defaultPrint(string.format("Random roll: %s went to %s - no GP charged, not sent to bank/DE.", itemLink, tostring(rrWho)))
        self:adminSay(string.format("[EPGP-AUDIT] %s: %s -> %s (random roll, 0 GP)", UnitName("player"), itemLink, tostring(rrWho)))
        self:writeDebugLog(string.format("PROCESS_LOOT_SKIP | random roll | %s | %s", tostring(rrWho), itemLink))
        return
      end
    end
    local dupe, player_item, now = self:processLootDupe(player,itemName,source)
    if dupe then
      return
    end
    local bind = self:itemBinding(itemString)
    if not (bind) then return end
    local price = sepgp_prices:GetPrice(itemString,sepgp_progress)
    if (not (price)) or (price == 0) then
      return
    end
    local class,_
    if player == YOU then player = self._playerName end
    if player == self._playerName then 
      class = UnitClass("player") -- localized
    else
      class = self:resolveLooterClass(player) -- localized
    end
    if not (class) then return end
    self._lastPlayerItem, self._lastPlayerItemTime, self._lastPlayerItemSource = player_item, now, source
    -- Ensure bid_item is populated so the bid window path can find the price
    if not sepgp.bid_item then sepgp.bid_item = {} end
    if not sepgp.bid_item.link then
      sepgp.bid_item.link = itemString
      sepgp.bid_item.linkFull = itemLink
      sepgp.bid_item.name = string.format("%s%s|r", itemColor, itemName)
    end
    -- Always store/update the price on bid_item
    sepgp.bid_item.price = price
    sepgp.bid_item.off_price = math.floor(price * sepgp_discount)
    local player_color = C:Colorize(BC:GetHexColor(class),player)
    local off_price = math.floor(price*sepgp_discount)
    local quality = hexColorQuality[itemColor] or -1
    local timestamp = date("%b/%d %H:%M:%S")
    local data = {[self.loot_index.time]=timestamp,[self.loot_index.player]=player,[self.loot_index.player_c]=player_color,[self.loot_index.item]=itemLink,[self.loot_index.bind]=bind,[self.loot_index.price]=price,[self.loot_index.off_price]=off_price}
    self:writeDebugLog(string.format("PROCESS_LOOT | %s | %s | price=%s | os=%s | source=%s", player, itemLink or "?", tostring(price), tostring(off_price), source or "?"))
    -- Queue loot instead of showing popup immediately.
    -- Each item gets its own self-contained data entry. No globals overwritten.
    self:queueLootPopup(data)
  end
end

----------------------------------------------
-- Loot Queue System
----------------------------------------------
-- FIFO queue for loot popups. Each item's data is self-contained.
-- Popups process one at a time. Next popup shows when current is resolved.
sepgp._lootQueue = {}
sepgp._lootQueueActive = false

function sepgp:queueLootPopup(data)
  table.insert(self._lootQueue, data)
  self:writeDebugLog(string.format("QUEUE_ADD | %s | %s | queue_size=%d", data[self.loot_index.player], data[self.loot_index.item] or "?", table.getn(self._lootQueue)))
  -- If no popup is currently active, show the first queued item
  if not self._lootQueueActive then
    self:showNextLootPopup()
  end
end

function sepgp:showNextLootPopup()
  if table.getn(self._lootQueue) == 0 then
    self._lootQueueActive = false
    return
  end
  local data = self._lootQueue[1]
  table.remove(self._lootQueue, 1)
  self._lootQueueActive = true
  self:writeDebugLog(string.format("QUEUE_SHOW | %s | %s | remaining=%d", data[self.loot_index.player], data[self.loot_index.item] or "?", table.getn(self._lootQueue)))
  -- Auto-resolve immediately, no popup.
  self:AutoResolveLoot(data)
end

-- Called after any resolution (auto or legacy popup) to advance the queue.
-- Idempotent -- cancels any existing pending schedule before scheduling a
-- new one, so calling it more than once for the same item is harmless.
function sepgp:advanceLootQueue()
  self._lootQueueActive = false
  if self:IsEventScheduled("sepgpLootQueueNext") then
    self:CancelScheduledEvent("sepgpLootQueueNext")
  end
  if table.getn(self._lootQueue) > 0 then
    -- Small delay so the previous popup fully closes before the next opens
    self:ScheduleEvent("sepgpLootQueueNext", self.showNextLootPopup, 0.3, self)
  end
end
