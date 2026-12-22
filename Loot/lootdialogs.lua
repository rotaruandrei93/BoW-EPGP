-- lootdialogs.lua
-- The loot popups (who pays which GP) and the master loot menu's shortcuts.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

-------------
-- Dialogs
-------------
StaticPopupDialogs["SHOOTY_EPGP_CLEAR_LOOT"] = {
  text = L["There are %d loot drops stored. It is recommended to clear loot info before a new raid. Do you want to clear it now?"],
  button1 = TEXT(YES),
  button2 = L["Show me"],
  OnAccept = function()
    sepgp_looted = {}
    sepgp:defaultPrint(L["Loot info cleared"])
  end,
  OnCancel = function(_,reason)
    if reason == "clicked" then
      sepgp_loot:Toggle(true)
      sepgp:defaultPrint(L["Loot info can be cleared at any time from the Tablet context menu or '/bowepgp clearloot' command"])
    end
  end,
  timeout = 0,
  whileDead = 1,
  exclusive = 0,
  hideOnEscape = 1
}
StaticPopupDialogs["SHOOTY_EPGP_CONFIRM_RESET"] = {
  text = L["|cffff0000Are you sure you want to Reset ALL EPGP?|r"],
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function()
    sepgp:gp_reset_v3()
  end,
  timeout = 0,
  whileDead = 1,
  exclusive = 1,
  showAlert = 1,
  hideOnEscape = 1
}

-- Guard flag prevents double-click on loot popup menu items.
-- WHY: The loot popup is the SOLE place where GP is charged (bid window only
--   announces winners). Each popup's data table carries a _gp_charged flag
--   to prevent double-charging. Set AFTER GP is applied so errors before
--   that point allow retry. Per-data flag means reopening the menu or
--   erroring in a later step (announceWinner, SendChatMessage) never blocks
--   subsequent clicks.

local sepgp_auto_gp_menu = {
  --{text = "Choose an Action", isTitle = true},
  {text = L["Add MainSpec GP"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    sepgp:writeDebugLog("MS_CLICK | charged=" .. tostring(data._gp_charged) .. " | admin=" .. tostring(admin()))
    if data._gp_charged then return end
    if (dialog) then
      local price = data[sepgp.loot_index.price]
      -- If MS bids exist, charge the top MS bidder (not the looter/TM holder)
      local actual_name
      if table.getn(sepgp.bids_main) > 0 then
        table.sort(sepgp.bids_main, sepgp.bidSort)
        actual_name = sepgp.bids_main[1][1]
      else
        local player = data[sepgp.loot_index.player]
        actual_name = (player==YOU and sepgp._playerName or player)
      end
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      -- Build routeInfo if TM bids exist (paper trail for officer chat)
      -- Use shared rollTmWinners() helper instead of inline math.random
      local routeInfo = nil
      if table.getn(sepgp.bids_tm) > 0 then
        sepgp:rollTmWinners()
        local tm_name = sepgp.tm_winner
        routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(MS)", tm_name, tm_name, actual_name)
      end
      sepgp:givename_gp(actual_name, price, itemLink or itemDisplayName, "MS", routeInfo)
      data._gp_charged = true
      -- Cancel the 5-min bid timeout so it doesn't re-announce all bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      -- Announce winner to /raid with the real item link (clickable/hoverable),
      -- not itemDisplayName -- extractItemName() strips the |H..|h hyperlink
      -- markup, leaving colored text that isn't an actual item link.
      sepgp:announceWinner(actual_name, "MS", itemLink, price)
      -- Clear bids without re-announcing (bids resolved)
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.msgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | MS | %s | %d GP | %s | %s", actual_name, price, itemDisplayName or "?", routeInfo or "no TM"))
    end
  end},
  {text = L["Add OffSpec GP"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    if data._gp_charged then return end
    if (dialog) then
      local off_price = data[sepgp.loot_index.off_price]
      -- If OS bids exist, charge the top OS bidder (not the looter/TM holder)
      local actual_name
      if table.getn(sepgp.bids_off) > 0 then
        table.sort(sepgp.bids_off, sepgp.bidSort)
        actual_name = sepgp.bids_off[1][1]
      elseif table.getn(sepgp.bids_flex) > 0 then
        table.sort(sepgp.bids_flex, sepgp.bidSort)
        actual_name = sepgp.bids_flex[1][1]
      else
        local player = data[sepgp.loot_index.player]
        actual_name = (player==YOU and sepgp._playerName or player)
      end
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      -- Build routeInfo if TM bids exist (paper trail for officer chat)
      -- Use shared rollTmWinners() helper instead of inline math.random
      local routeInfo = nil
      if table.getn(sepgp.bids_tm) > 0 then
        sepgp:rollTmWinners()
        local tm_name = sepgp.tm_winner
        routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(OS)", tm_name, tm_name, actual_name)
      end
      sepgp:givename_gp(actual_name, off_price, itemLink or itemDisplayName, "OS", routeInfo)
      data._gp_charged = true
      -- Cancel the 5-min bid timeout so it doesn't re-announce all bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      -- Announce winner to /raid with the real item link (clickable/hoverable),
      -- not itemDisplayName -- extractItemName() strips the |H..|h hyperlink
      -- markup, leaving colored text that isn't an actual item link.
      sepgp:announceWinner(actual_name, "OS", itemLink, off_price)
      -- Clear bids without re-announcing (bids resolved)
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.osgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | OS | %s | %d GP | %s | %s", actual_name, off_price, itemDisplayName or "?", routeInfo or "no TM"))
    end
  end},
  {text = "Transmog (0 GP)", func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    if data._gp_charged then return end
    if (dialog) then
      -- Transmog: the loot holder is NOT the real winner.
      -- If there's an MS/FLEX/OS winner, charge THEM the GP.
      -- The transmog holder (who looted the item) pays 0 GP.
      local tm_holder = data[sepgp.loot_index.player]
      if tm_holder == YOU then tm_holder = sepgp._playerName end

      -- Find the MS/FLEX/OS winner (highest priority bidder)
      local real_winner = nil
      local spec_type = nil
      local gp_cost = 0
      if table.getn(sepgp.bids_main) > 0 then
        table.sort(sepgp.bids_main, sepgp.bidSort)
        real_winner = sepgp.bids_main[1][1]
        spec_type = "Main Spec"
        gp_cost = data[sepgp.loot_index.price] or 0
      elseif table.getn(sepgp.bids_flex) > 0 then
        table.sort(sepgp.bids_flex, sepgp.bidSort)
        real_winner = sepgp.bids_flex[1][1]
        spec_type = "Flex"
        gp_cost = data[sepgp.loot_index.price] or 0
      elseif table.getn(sepgp.bids_off) > 0 then
        table.sort(sepgp.bids_off, sepgp.bidSort)
        real_winner = sepgp.bids_off[1][1]
        spec_type = "Off Spec"
        gp_cost = data[sepgp.loot_index.off_price] or 0
      end

      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)

      if real_winner and gp_cost > 0 then
        -- Build route string for enhanced officer chat
        local routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(%s)", tm_holder, tm_holder, real_winner, spec_type)
        sepgp:givename_gp(real_winner, gp_cost, itemLink or itemDisplayName, spec_type, routeInfo)
        data._gp_charged = true
        -- Announce with the real item link (clickable/hoverable), not
        -- itemDisplayName -- extractItemName() strips the |H..|h hyperlink
        -- markup, leaving colored text that isn't an actual item link.
        sepgp:announceWinner(real_winner, spec_type, itemLink, gp_cost)
        -- Use dash instead of pipe to avoid ChatThrottleLib "invalid escape code" from aux-addons
        SendChatMessage(string.format("[EPGP] Transmog: %s - Trade to %s (%s, %d GP) within 10 min - %s", tm_holder, real_winner, spec_type, gp_cost, itemLink or "item"), "RAID")
        sepgp:writeDebugLog(string.format("TM_RAID_MSG | holder=%s winner=%s spec=%s GP=%d", tm_holder, real_winner, spec_type, gp_cost))
        -- Track pending trade
        sepgp:trackPendingTrade(tm_holder, real_winner, itemDisplayName, spec_type, itemLink)
        sepgp:writeDebugLog(string.format("POPUP_ACTION | TM+%s | holder=%s | winner=%s | %d GP | %s | %s", spec_type, tm_holder, real_winner, gp_cost, itemDisplayName or "?", routeInfo))
      else
        -- TM only (no MS/FLEX/OS bids). Handle all TM+DE scenarios.
        data._gp_charged = true
        local tm_count = table.getn(sepgp.bids_tm)

        if tm_count >= 2 and sepgp.tm_winner2 then
          -- 2+ TM bidders: TM#1 transmogs, trades to TM#2
          local tm1 = sepgp.tm_winner or tm_holder
          local tm2_name = sepgp.tm_winner2

          -- Check DE capability and swap if needed
          local tm1_de = sepgp:isDisenchanter(tm1)
          local tm2_de = sepgp:isDisenchanter(tm2_name)
          local swapped = false
          if tm1_de and not tm2_de then
            -- Swap: DE-capable player should be last in chain
            tm1, tm2_name = tm2_name, tm1
            tm1_de, tm2_de = tm2_de, tm1_de
            swapped = true
          end

          local deTag = ""
          local raidMsg
          local auditMsg
          if tm2_de then
            deTag = string.format(" - DE: %s", tm2_name)
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (TM+DE) - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s%s - Route: %s(TM) -> %s(TM+DE)", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, deTag, tm1, tm2_name)
          elseif tm1_de then
            -- shouldn't happen after swap, but safety
            deTag = string.format(" - DE: %s", tm1)
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s (TM+DE) -> trades to %s - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s%s - Route: %s(TM+DE) -> %s(TM)", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, deTag, tm1, tm2_name)
          else
            -- Neither can DE
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (NO DE available) - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s - Route: %s(TM) -> %s(TM) - NO DE", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, tm1, tm2_name)
            sepgp:defaultPrint("|cffFF0000[WARNING]|r No disenchanter in TM chain for " .. (itemLink or itemDisplayName or "item"))
          end
          if swapped then
            sepgp:defaultPrint(string.format("|cffFFFF00[SWAP]|r TM order swapped: %s has DE, moved to last position", tm2_name))
          end
          SendChatMessage(raidMsg, "RAID")
          sepgp:adminSay(auditMsg)
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_2 | tm1=%s | tm2=%s | de=%s | swapped=%s | %s", tm1, tm2_name, tostring(tm2_de or tm1_de), tostring(swapped), itemDisplayName or "?"))

        elseif tm_count == 1 or tm_holder then
          -- 1 TM bidder
          local tm_name = tm_holder
          local tm_is_de = sepgp:isDisenchanter(tm_name)

          if tm_is_de then
            -- Self-DE: TM winner transmogs and disenchants
            SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s (TM+DE) - %s", tm_name, itemLink or "item"), "RAID")
            sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM+DE: %s", UnitName("player"), itemLink or itemDisplayName or "?", tm_name))
          else
            -- Find a DE player from roster to trade to
            local de_player = sepgp:GetDisenchanter()
            if de_player == tm_name then de_player = nil end
            if de_player then
              SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s -> trade to %s for DE - %s", tm_name, de_player, itemLink or "item"), "RAID")
              sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s - DE: %s - Route: %s(TM) -> %s(DE)", UnitName("player"), itemLink or itemDisplayName or "?", tm_name, de_player, tm_name, de_player))
              -- Track pending trade
              sepgp:trackPendingTrade(tm_name, de_player, itemDisplayName, "DE", itemLink)
            else
              SendChatMessage(string.format("[EPGP] Transmog only (0 GP) - %s - %s", tm_name, itemLink or "item"), "RAID")
              sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s (no DE assigned)", UnitName("player"), itemLink or itemDisplayName or "?", tm_name))
            end
          end
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_1 | holder=%s | de=%s | %s", tm_name, tostring(tm_is_de), itemDisplayName or "?"))

        else
          -- Fallback: no TM info at all
          SendChatMessage(string.format("[EPGP] Transmog only (0 GP) - %s - %s", tm_holder, itemLink or "item"), "RAID")
          sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s", UnitName("player"), itemLink or itemDisplayName or "?", tm_holder))
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_FALLBACK | holder=%s | %s", tm_holder, itemDisplayName or "?"))
        end
      end

      -- Cancel timer and clear bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.tmgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
    end
  end},
  {text = L["Bank or D/E"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if (dialog) then
      local data = dialog.data
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      local player = data[sepgp.loot_index.player]
      if player == YOU then player = sepgp._playerName end
      -- Cancel bid timer and clear bids (item is done)
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp._runningBid = false
      sepgp:clearBidsQuiet()
      data[sepgp.loot_index.action] = sepgp.VARS.bankde
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      -- Post DE to officer chat for tracking
      sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s -> DE (%s)", UnitName("player"), itemLink or itemDisplayName or "?", player))
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | BANK_DE | %s | %s", player, itemDisplayName or "?"))
    end
  end}
}
StaticPopupDialogs["SHOOTY_EPGP_AUTO_GEARPOINTS"] = {
  text = L["%s looted %s. What do you want to do?"],
  button1 = L["GP Actions"],
  button2 = L["Remind me Later"],
  OnAccept = function()
    -- Guard is per-data (_gp_charged), no global reset needed
    sepgp:EasyMenu(sepgp_auto_gp_menu, sepgp._menuFrame, this, 0, 0, "MENU", 1)
    return true
  end,
  OnCancel = function(data,reason)
    if reason == "override" or reason == "clicked" then
      -- Cancel bid timer so stale announcements don't fire
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp._runningBid = false
      data[sepgp.loot_index.action] = sepgp.VARS.reminder
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      sepgp_loot:Refresh()
      sepgp:writeDebugLog("POPUP_ACTION | REMIND_LATER | " .. (data[sepgp.loot_index.item] or "?"))
      sepgp:advanceLootQueue()
      return
    elseif reason == "timeout" then
      return
    end
  end,
  OnShow = function()
    -- Guard is per-data (_gp_charged), no global reset needed
    sepgp._menuFrame = sepgp._menuFrame or CreateFrame("Frame", "sepgp_auto_gp_menuframe", UIParent, "UIDropDownMenuTemplate")
  end,
  OnHide = function()
    CloseDropDownMenus()
  end,
  timeout = 0,
  exclusive = 1,
  whileDead = 1,
  hideOnEscape = 1
}
function sepgp:EasyMenu_Initialize(level, menuList)
  for i, info in ipairs(menuList) do
    if (info.text) then
      info.index = i
      UIDropDownMenu_AddButton( info, level )
    end
  end
end
function sepgp:EasyMenu(menuList, menuFrame, anchor, x, y, displayMode, level)
  if ( displayMode == "MENU" ) then
    menuFrame.displayMode = displayMode
  end
  UIDropDownMenu_Initialize(menuFrame, function() sepgp:EasyMenu_Initialize(level, menuList) end, displayMode, level)
  ToggleDropDownMenu(1, nil, menuFrame, anchor, x, y)
end

----------------------------------------------
-- Master loot menu ("Give Loot To:") shortcuts: Banker and Disenchanter
----------------------------------------------
local lootDDOrig
local function lootDDWrapper(level)
  if lootDDOrig then lootDDOrig(level) end
  if (level or UIDROPDOWNMENU_MENU_LEVEL or 1) == 1 then
    sepgp:AddLootDropdownEntries()
  end
end

function sepgp:GiveSelectedLootTo(name)
  local slot = LootFrame and LootFrame.selectedSlot
  if not slot then
    self:defaultPrint("Could not tell which loot slot is selected. Right-click the item again.")
    return
  end
  local cand
  for i = 1, 40 do
    local n = GetMasterLootCandidate(i)
    if n and string.lower(n) == string.lower(name) then cand = i; break end
  end
  if not cand then
    self:defaultPrint(string.format("%s is out of range / not eligible for this loot.", name))
    return
  end
  local link = GetLootSlotLink(slot)
  GiveMasterLoot(slot, cand)
  self:defaultPrint(string.format("Giving %s to %s.", link or "item", name))
  CloseDropDownMenus()
end

function sepgp:AddLootDropdownEntries()
  local bank = self:GetBanker()
  local de = self:GetDisenchanter()
  if bank then
    local info = {}
    info.text = "|cff00ff00Banker:|r " .. bank
    info.notCheckable = 1
    info.func = function() sepgp:GiveSelectedLootTo(bank) end
    UIDropDownMenu_AddButton(info, 1)
  end
  if de then
    local info = {}
    info.text = "|cff00ccffDisenchanter:|r " .. de
    info.notCheckable = 1
    info.func = function() sepgp:GiveSelectedLootTo(de) end
    UIDropDownMenu_AddButton(info, 1)
  end
end

function sepgp:HookLootDropdown()
  if self._lootDDHooked then return end
  if not (GroupLootDropDown and UIDropDownMenu_Initialize) then return end
  self._lootDDHooked = true
  -- the menu may already have been initialised with Blizzard's function
  if GroupLootDropDown.initialize and GroupLootDropDown.initialize ~= lootDDWrapper then
    lootDDOrig = GroupLootDropDown.initialize
    GroupLootDropDown.initialize = lootDDWrapper
  end
  -- and it can be re-initialised later, so catch that too
  local origInit = UIDropDownMenu_Initialize
  UIDropDownMenu_Initialize = function(frame, initFunction, displayMode, level)
    if frame == GroupLootDropDown and initFunction and initFunction ~= lootDDWrapper then
      lootDDOrig = initFunction
      initFunction = lootDDWrapper
    end
    return origInit(frame, initFunction, displayMode, level)
  end
end


-- GLOBALS: sepgp_saychannel,sepgp_groupbyclass,sepgp_groupbyarmor,sepgp_groupbyrole,sepgp_raidonly,sepgp_decay,sepgp_minep,sepgp_bidtimerchannel,sepgp_main,sepgp_progress,sepgp_discount,sepgp_altspool,sepgp_altpercent,sepgp_log,sepgp_dbver,sepgp_looted,sepgp_debug,sepgp_fubar
-- GLOBALS: sepgp,sepgp_prices,sepgp_standings,sepgp_bids,sepgp_loot,sepgp_alts,sepgp_logs
