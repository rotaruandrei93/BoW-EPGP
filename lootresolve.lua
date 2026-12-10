-- lootresolve.lua
-- Loot resolution: works out who gets an item (MS > FLEX > OS, transmog, DE/bank),
-- master-loots it, charges GP and announces it.
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local DF = AceLibrary("Deformat-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

----------------------------------------------
-- Fully Automatic Loot Resolution (no popup, no manual confirm)
----------------------------------------------
-- AutoResolveLoot(data) is the single entry point: pre-computes the
-- resolution plan (analyzeLootResolution: MS > FLEX > OS, TM mule
-- routed/awarded first, DE fallback for unclaimed items) and immediately
-- executes it -- GP charge, winner announce, TM roll, DE assignment,
-- raid chat, officer chat, loot history, advance queue. No frame, no
-- Confirm/Remind Later/Cancel buttons -- there is nothing left to confirm.
-- Callers: sepgp_bids's countdown (bids.lua), endBidNow, endTestBid, and
-- showNextLootPopup (organic loot captured via WoW's master loot UI).
local sepgp_resolution_data = nil
local sepgp_resolution_plan = nil

-- Shared TM roll function. Single source of truth for TM winners.
-- Idempotent: if winners are already rolled for the current bid_item.link,
-- returns them unchanged. Otherwise rolls fresh, stores in sepgp.tm_winner /
-- sepgp.tm_winner2 / sepgp.tm_roll_id, and returns them.
--
-- WHY: Previously rollAndAnnounceTM (bids.lua) and analyzeLootResolution
-- both rolled independently with separate math.random calls, producing
-- different TM winners between raid chat and officer chat for the same bid.
-- This function makes both code paths use one and only one roll.
--
-- The roll is tied to bid_item.link via tm_roll_id so a new bid invalidates
-- the previous roll automatically.
function sepgp:rollTmWinners()
  local tmCount = table.getn(self.bids_tm)
  if tmCount == 0 then
    self.tm_winner = nil
    self.tm_winner2 = nil
    self.tm_roll_id = nil
    return nil, nil
  end

  local currentRollId = (self.bid_item and self.bid_item.link) or "no-bid"
  -- If already rolled for this bid AND winner count matches what we'd produce, reuse.
  if self.tm_winner and self.tm_roll_id == currentRollId then
    -- For 1 bidder: tm_winner2 must be nil. For 2+ bidders: tm_winner2 must be set.
    if (tmCount == 1 and self.tm_winner2 == nil) or
       (tmCount >= 2 and self.tm_winner2 ~= nil) then
      return self.tm_winner, self.tm_winner2
    end
  end

  -- Fresh roll
  if tmCount == 1 then
    self.tm_winner = self.bids_tm[1][1]
    self.tm_winner2 = nil
  else
    local roll1 = math.random(1, tmCount)
    self.tm_winner = self.bids_tm[roll1][1]
    local remaining = {}
    for i = 1, tmCount do
      if i ~= roll1 then table.insert(remaining, self.bids_tm[i]) end
    end
    if table.getn(remaining) > 0 then
      local roll2 = math.random(1, table.getn(remaining))
      self.tm_winner2 = remaining[roll2][1]
    else
      self.tm_winner2 = nil
    end
  end

  -- DE-aware swap. If this is a TM-only scenario (no MS/FLEX/OS
  -- winner) AND tm_winner is a disenchanter while tm_winner2 isn't, swap them
  -- so the DE-capable player ends up LAST in the chain. Doing the swap here
  -- (instead of only in analyzeLootResolution) ensures the raid chat
  -- announcements show the SAME order as the officer chat post-confirm.
  self.tm_swapped = false
  local hasGpWinner = (table.getn(self.bids_main) > 0) or
                      (table.getn(self.bids_flex) > 0) or
                      (table.getn(self.bids_off) > 0)
  if not hasGpWinner and self.tm_winner and self.tm_winner2 then
    local w1De = self:isDisenchanter(self.tm_winner)
    local w2De = self:isDisenchanter(self.tm_winner2)
    if w1De and not w2De then
      local tmp = self.tm_winner
      self.tm_winner = self.tm_winner2
      self.tm_winner2 = tmp
      self.tm_swapped = true
      self:writeDebugLog("TM_ROLL | SWAPPED for DE: " .. self.tm_winner2 .. " moved to last")
    end
  end

  self.tm_roll_id = currentRollId
  self:writeDebugLog(string.format("TM_ROLL | id=%s | tm1=%s | tm2=%s",
    tostring(currentRollId), tostring(self.tm_winner), tostring(self.tm_winner2)))
  return self.tm_winner, self.tm_winner2
end

-- Compute resolution plan from current bid state + popup data.
-- Returns a table describing who wins, GP cost, TM chain, DE, warnings.
function sepgp:analyzeLootResolution(data)
  local plan = {
    itemLink = data[self.loot_index.item],
    itemDisplayName = self:extractItemName(data[self.loot_index.item]),
    gpCost = data[self.loot_index.price] or 0,
    osPrice = data[self.loot_index.off_price] or 0,
    bidsMs = {},    -- sorted copies
    bidsFlex = {},
    bidsOs = {},
    bidsTm = {},
    winner = nil,   -- {name, specType, gpCost}
    tm1 = nil,      -- first TM winner (gets from ML, transmogs)
    tm2 = nil,      -- second TM winner (gets trade, optional)
    route = {},     -- array of step strings
    warnings = {},
    swapped = false,
    noDE = false,
    scenario = "",  -- description tag for debug log
  }

  -- Shallow-copy bid arrays
  for i = 1, table.getn(self.bids_main) do table.insert(plan.bidsMs, self.bids_main[i]) end
  for i = 1, table.getn(self.bids_flex) do table.insert(plan.bidsFlex, self.bids_flex[i]) end
  for i = 1, table.getn(self.bids_off) do table.insert(plan.bidsOs, self.bids_off[i]) end
  for i = 1, table.getn(self.bids_tm) do table.insert(plan.bidsTm, self.bids_tm[i]) end

  -- Sort by PR (index 5) descending
  local pr_sort = sepgp.bidSort
  table.sort(plan.bidsMs, pr_sort)
  table.sort(plan.bidsFlex, pr_sort)
  table.sort(plan.bidsOs, pr_sort)

  -- Determine the GP winner (MS > FLEX > OS)
  if table.getn(plan.bidsMs) > 0 then
    plan.winner = { name = plan.bidsMs[1][1], specType = "MS", gpCost = plan.gpCost, pr = plan.bidsMs[1][5] }
  elseif table.getn(plan.bidsFlex) > 0 then
    plan.winner = { name = plan.bidsFlex[1][1], specType = "FLEX", gpCost = plan.gpCost, pr = plan.bidsFlex[1][5] }
  elseif table.getn(plan.bidsOs) > 0 then
    plan.winner = { name = plan.bidsOs[1][1], specType = "OS", gpCost = plan.osPrice, pr = plan.bidsOs[1][5] }
  end
  -- the master looter clicked another bidder in the award box (one copy only)
  local pick = self._awardPick
  if pick then
    local function find(list, spec, cost)
      for i = 1, table.getn(list) do
        if list[i][1] == pick then return { name = pick, specType = spec, gpCost = cost, pr = list[i][5] } end
      end
    end
    plan.winner = find(plan.bidsMs, "MS", plan.gpCost) or find(plan.bidsFlex, "FLEX", plan.gpCost)
      or find(plan.bidsOs, "OS", plan.osPrice) or plan.winner
  end

  -- Use shared rollTmWinners() for single source of truth.
  -- Previously this had its own math.random calls separate from rollAndAnnounceTM,
  -- producing inconsistent TM winner names between raid chat and officer chat.
  local tmCount = table.getn(plan.bidsTm)
  if tmCount > 0 then
    self:rollTmWinners()
    plan.tm1 = self.tm_winner
    plan.tm2 = self.tm_winner2
  end

  -- Build item route based on scenario
  if plan.winner and plan.tm1 then
    -- Scenario: MS/FLEX/OS winner + TM mule
    plan.scenario = "WINNER+TM"
    table.insert(plan.route, "1. Master loot to: " .. plan.tm1 .. " (TM - 0 GP)")
    table.insert(plan.route, "2. " .. plan.tm1 .. " transmogs, trades to " .. plan.winner.name)
    table.insert(plan.route, ">> " .. plan.winner.name .. " receives item (" .. plan.winner.specType .. " - " .. plan.winner.gpCost .. " GP)")
  elseif plan.winner and not plan.tm1 then
    -- Scenario: Direct MS/FLEX/OS winner, no TM
    plan.scenario = "WINNER_NOTM"
    table.insert(plan.route, "1. Master loot to: " .. plan.winner.name .. " (" .. plan.winner.specType .. " - " .. plan.winner.gpCost .. " GP)")
  elseif not plan.winner and plan.tm1 and plan.tm2 then
    -- Scenario: TM only, 2 bidders
    -- RollTmWinners() now does the DE-swap internally so the raid
    -- chat announcements and the officer chat post-confirm see the same order.
    -- plan.tm1 and plan.tm2 here are already in final (post-swap) order.
    plan.scenario = "TM2"
    local tm1 = plan.tm1
    local tm2 = plan.tm2
    local tm1De = self:isDisenchanter(tm1)
    local tm2De = self:isDisenchanter(tm2)
    if self.tm_swapped then
      plan.swapped = true
      table.insert(plan.warnings, "ORDER SWAPPED: " .. tm2 .. " has DE, moved to last position")
    end
    table.insert(plan.route, "1. Master loot to: " .. tm1 .. " (TM - 0 GP)")
    table.insert(plan.route, "2. " .. tm1 .. " transmogs, trades to " .. tm2)
    if tm2De then
      table.insert(plan.route, ">> " .. tm2 .. " transmogs, disenchants after [DE]")
    else
      table.insert(plan.route, ">> " .. tm2 .. " transmogs, item destroyed (no DE available)")
      plan.noDE = true
      table.insert(plan.warnings, "NO DE: No disenchanter in chain. Item will be lost.")
    end
  elseif not plan.winner and plan.tm1 and not plan.tm2 then
    -- Scenario: TM only, 1 bidder
    plan.scenario = "TM1"
    local tm1 = plan.tm1
    if self:isDisenchanter(tm1) then
      table.insert(plan.route, "1. Master loot to: " .. tm1 .. " (TM - 0 GP)")
      table.insert(plan.route, ">> " .. tm1 .. " transmogs, disenchants after [DE]")
    else
      -- Find a DE player from roster to trade to
      local dePlayer = nil
      if sepgp_de_roster then
        for name, v in pairs(sepgp_de_roster) do
          if v == true and name ~= tm1 then
            dePlayer = name
            break
          end
        end
      end
      if dePlayer then
        table.insert(plan.route, "1. Master loot to: " .. tm1 .. " (TM - 0 GP)")
        table.insert(plan.route, "2. " .. tm1 .. " transmogs, trades to " .. dePlayer .. " [DE]")
        table.insert(plan.route, ">> " .. dePlayer .. " disenchants")
        plan.dePlayer = dePlayer
      else
        table.insert(plan.route, "1. Master loot to: " .. tm1 .. " (TM - 0 GP)")
        table.insert(plan.route, ">> " .. tm1 .. " transmogs (no DE assigned)")
        plan.noDE = true
        table.insert(plan.warnings, "NO DE: No disenchanter available. Assign one via /deadd.")
      end
    end
  else
    -- Scenario: No bids at all, straight DE
    plan.scenario = "NOBIDS_DE"
    -- Banker or disenchanter (see GetNoBidRecipient)
    local dePlayer, kind = self:GetNoBidRecipient()
    if dePlayer then
      table.insert(plan.route, "1. Master loot to: " .. dePlayer .. " [" .. kind .. "]")
      plan.dePlayer = dePlayer
      plan.noBidKind = kind
    else
      table.insert(plan.route, "1. No banker or disenchanter set. Click Cancel and set one.")
      plan.noDE = true
      table.insert(plan.warnings, "NO DE/BANKER: set one via /deadd or /banker before resolving.")
    end
  end

  return plan
end


-- Build the item's loot-data record, run analyzeLootResolution on it, and
-- resolve it immediately via ResolveLootConfirm. data only needs to carry
-- item/price info (time, item, bind, price, off_price) -- ResolveLootConfirm
-- fills in the looter name/color from the plan's actual winner once it's
-- computed, so it's always accurate even though nothing was "clicked".
function sepgp:AutoResolveLoot(data)
  if not data then return end
  if data._gp_charged then return end
  sepgp_resolution_data = data
  sepgp_resolution_plan = self:analyzeLootResolution(data)
  self:ResolveLootConfirm()
end

-- Execute the resolution: GP charge, winner announce, raid/officer chat,
-- advance queue. Uses the plan AutoResolveLoot just computed.
-- Master-loot an item straight from the open loot window to a player.
-- Returns true only if the give was sent; otherwise prints what is wrong
-- (nothing is charged by the caller in that case).
function sepgp:GiveLootTo(itemLink, playerName)
  if not (itemLink and playerName) then return false end
  local _, _, wantId = string.find(itemLink, "item:(%d+)")
  if not wantId then return false end
  local nSlots = GetNumLootItems and GetNumLootItems() or 0
  if nSlots == 0 then
    self:defaultPrint(string.format("NOT AWARDED (%s): loot window is closed. Open the corpse loot and use Give to again.", itemLink))
    return false
  end
  self._usedSlots = self._usedSlots or {}
  local slot = nil
  for i = 1, nSlots do
    if not self._usedSlots[i] then
      local link = GetLootSlotLink(i)
      if link then
        local _, _, id = string.find(link, "item:(%d+)")
        if id == wantId then slot = i; break end
      end
    end
  end
  if not slot then
    self:defaultPrint(string.format("NOT AWARDED (%s): item is not in the open loot window. Open the right corpse and use Give to again.", itemLink))
    return false
  end
  local cand = nil
  for i = 1, 40 do
    local n = GetMasterLootCandidate(i)
    if n and string.lower(n) == string.lower(playerName) then cand = i; break end
  end
  if not cand then
    self:defaultPrint(string.format("NOT AWARDED (%s): %s is out of range / not eligible for this loot. Get them closer and use Give to again.", itemLink, playerName))
    return false
  end
  self._usedSlots[slot] = true
  GiveMasterLoot(slot, cand)
  return true, slot, wantId
end

-- Gives the item and WAITS to see what the game does. cb(true) only when the
-- slot really emptied; cb(false) (with a message saying why) if the item is
-- still in the loot window after ~2s (bags full, out of range, ...).
local giveWatch = CreateFrame("Frame")
giveWatch.active = false
giveWatch:RegisterEvent("UI_ERROR_MESSAGE")
giveWatch:SetScript("OnEvent", function()
  if this.active and arg1 then this.lastErr = arg1 end
end)
giveWatch:SetScript("OnUpdate", function()
  if not this.active then return end
  this.t = this.t + arg1
  local n = GetNumLootItems and GetNumLootItems() or 0
  local cleared = false
  if n == 0 then
    cleared = true
  else
    local link = GetLootSlotLink(this.slot)
    local id = nil
    if link then local _, _, i = string.find(link, "item:(%d+)"); id = i end
    if id ~= this.wantId then cleared = true end
  end
  if cleared and not (n == 0 and this.lastErr) then
    this.active = false
    sepgp:defaultPrint(string.format("Item sent to %s: %s", this.player, this.link or "item"))
    this.cb(true)
  elseif this.t > 2 or (cleared and this.lastErr) then
    this.active = false
    local err = this.lastErr
    if err and string.find(string.lower(err), "full") then
      sepgp:defaultPrint(string.format("NOT AWARDED (%s): %s's bags are full. Ask them to free a slot, then use Give to again.", this.link or "item", this.player))
    elseif err then
      sepgp:defaultPrint(string.format("NOT AWARDED (%s): the game refused the give (%s). Fix it and use Give to again.", this.link or "item", err))
    else
      sepgp:defaultPrint(string.format("NOT AWARDED (%s): the item stayed in the loot window (%s may be out of range or have full bags). Fix it and use Give to again.", this.link or "item", this.player))
    end
    this.cb(false)
  end
end)

function sepgp:GiveLootToAsync(itemLink, playerName, cb)
  local ok, slot, wantId = self:GiveLootTo(itemLink, playerName)
  if not ok then cb(false) return end
  giveWatch.slot, giveWatch.wantId, giveWatch.player = slot, wantId, playerName
  giveWatch.link = itemLink
  giveWatch.cb, giveWatch.t, giveWatch.lastErr = cb, 0, nil
  giveWatch.active = true
end

function sepgp:ResolveLootConfirm(keepBids)
  local data = sepgp_resolution_data
  local plan = sepgp_resolution_plan
  if not data or not plan then return end
  if data._gp_charged then
    self:defaultPrint("This item has already been resolved.")
    return
  end

  -- No name was clicked to get here -- fill in the loot-history "Looter"
  -- fields from the plan's real winner (or TM mule / DE player / self as
  -- last resort) so the history entry still shows someone sensible.
  if not data[self.loot_index.player] or data[self.loot_index.player] == "" then
    local looter = (plan.winner and plan.winner.name) or plan.tm1 or plan.dePlayer or self._playerName
    local class = self:resolveLooterClass(looter)
    local color = "|cffFFFFFF" .. looter .. "|r"
    if class then
      local BC = AceLibrary("Babble-Class-2.2")
      color = "|c" .. (BC and BC:GetHexColor(class) or "ffFFFFFF") .. looter .. "|r"
    end
    data[self.loot_index.player] = looter
    data[self.loot_index.player_c] = color
  end

  local itemDisplayName = plan.itemDisplayName
  local officer = UnitName("player")

  -- Cancel bid timer
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end

  if plan.winner then
    -- Scenario: WINNER (+optional TM mule)
    local winnerName = plan.winner.name
    local specType = plan.winner.specType  -- "MS", "FLEX", or "OS"
    local specTypeFull = specType
    if specType == "MS" then specTypeFull = "Main Spec"
    elseif specType == "OS" then specTypeFull = "Off Spec"
    elseif specType == "FLEX" then specTypeFull = "Flex" end
    local gpCost = plan.winner.gpCost

    local routeInfo = nil
    if plan.tm1 then
      routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(%s)", plan.tm1, plan.tm1, winnerName, specType)
    end

    -- Charge GP (writes officer note + sends [EPGP-AUDIT] to officer chat)
    self:givename_gp(winnerName, gpCost, plan.itemLink or itemDisplayName, specTypeFull, routeInfo)
    data._gp_charged = true

    -- Announce winner to /raid. Use plan.itemLink (the real |Hitem:..|h
    -- hyperlink) here, not itemDisplayName -- extractItemName() strips the
    -- |H..|h markup along with keeping the color, so itemDisplayName is
    -- colored text but not an actual clickable/hoverable item link.
    self:announceWinner(winnerName, specTypeFull, plan.itemLink or itemDisplayName, gpCost)

    -- Trade instruction if TM mule is involved
    if plan.tm1 then
      SendChatMessage(string.format("[EPGP] Transmog: %s - Trade to %s (%s, %d GP) within 10 min - %s", plan.tm1, winnerName, specType, gpCost, plan.itemLink or "item"), "RAID")
      -- Track pending trade
      sepgp:trackPendingTrade(plan.tm1, winnerName, itemDisplayName, specType, plan.itemLink)
    end

    data[self.loot_index.action] = (specType == "MS" and self.VARS.msgp) or (specType == "OS" and self.VARS.osgp) or self.VARS.flexgp
    self:writeDebugLog(string.format("RESOLUTION_CONFIRM | WINNER | %s | %s | %d GP | %s | tm=%s",
      winnerName, specType, gpCost, itemDisplayName or "?", plan.tm1 or "none"))

  elseif plan.tm1 and plan.tm2 then
    -- Scenario: TM2 (two TM winners, no GP)
    data._gp_charged = true
    local tm1 = plan.tm1
    local tm2 = plan.tm2
    local tm2De = self:isDisenchanter(tm2)
    local deTag = tm2De and (" - DE: " .. tm2) or ""
    local raidMsg, auditMsg
    if tm2De then
      raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (TM+DE) - %s", tm1, tm2, plan.itemLink or "item")
      auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s%s - Route: %s(TM) -> %s(TM+DE)",
        officer, plan.itemLink or itemDisplayName or "?", tm1, tm2, deTag, tm1, tm2)
    else
      raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (NO DE) - %s", tm1, tm2, plan.itemLink or "item")
      auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s - Route: %s(TM) -> %s(TM) - NO DE",
        officer, plan.itemLink or itemDisplayName or "?", tm1, tm2, tm1, tm2)
    end
    SendChatMessage(raidMsg, "RAID")
    self:adminSay(auditMsg)
    data[self.loot_index.action] = self.VARS.tmgp
    self:writeDebugLog(string.format("RESOLUTION_CONFIRM | TM2 | tm1=%s tm2=%s de=%s swapped=%s | %s",
      tm1, tm2, tostring(tm2De), tostring(plan.swapped), itemDisplayName or "?"))

  elseif plan.tm1 and not plan.tm2 then
    -- Scenario: TM1 (one TM winner)
    data._gp_charged = true
    local tm1 = plan.tm1
    if self:isDisenchanter(tm1) then
      -- Self-DE
      SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s (TM+DE) - %s", tm1, plan.itemLink or "item"), "RAID")
      self:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM+DE: %s", officer, plan.itemLink or itemDisplayName or "?", tm1))
      self:writeDebugLog(string.format("RESOLUTION_CONFIRM | TM1_SELFDE | %s | %s", tm1, itemDisplayName or "?"))
    elseif plan.dePlayer then
      -- Trade to DE player
      SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s -> trade to %s for DE - %s", tm1, plan.dePlayer, plan.itemLink or "item"), "RAID")
      self:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s - DE: %s - Route: %s(TM) -> %s(DE)",
        officer, plan.itemLink or itemDisplayName or "?", tm1, plan.dePlayer, tm1, plan.dePlayer))
      -- Track pending trade
      sepgp:trackPendingTrade(tm1, plan.dePlayer, itemDisplayName, "DE", plan.itemLink)
      self:writeDebugLog(string.format("RESOLUTION_CONFIRM | TM1_DETRADE | %s -> %s | %s", tm1, plan.dePlayer, itemDisplayName or "?"))
    else
      -- No DE assigned
      SendChatMessage(string.format("[EPGP] Transmog only (0 GP) - %s - %s", tm1, plan.itemLink or "item"), "RAID")
      self:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s (no DE assigned)", officer, plan.itemLink or itemDisplayName or "?", tm1))
      self:writeDebugLog(string.format("RESOLUTION_CONFIRM | TM1_NODE | %s | %s", tm1, itemDisplayName or "?"))
    end
    data[self.loot_index.action] = self.VARS.tmgp

  else
    -- Scenario: No bids, straight to DE (or bank)
    data._gp_charged = true
    if plan.dePlayer then
      local kindTxt = (plan.noBidKind == "bank") and "the bank" or "disenchant"
      local kindTag = (plan.noBidKind == "bank") and "Bank" or "DE"
      SendChatMessage(string.format("[EPGP] No bids - %s sent to %s: %s", plan.itemLink or (itemDisplayName and self:stripColors(itemDisplayName)) or "item", kindTxt, plan.dePlayer), "RAID")
      self:adminSay(string.format("[EPGP-AUDIT] %s: %s -> %s (%s)", officer, plan.itemLink or itemDisplayName or "?", kindTag, plan.dePlayer))
      self:writeDebugLog(string.format("RESOLUTION_CONFIRM | NOBIDS_DE | %s | %s", plan.dePlayer, itemDisplayName or "?"))
    else
      self:adminSay(string.format("[EPGP-AUDIT] %s: %s -> Bank (no bids, no DE)", officer, plan.itemLink or itemDisplayName or "?"))
      self:writeDebugLog(string.format("RESOLUTION_CONFIRM | NOBIDS_BANK | %s", itemDisplayName or "?"))
    end
    data[self.loot_index.action] = self.VARS.bankde
  end

  -- Clear bids and advance queue (multi-copy: keep bids until the last copy)
  if not keepBids then self:clearBidsQuiet() end
  self:refreshPRTablets()
  local update = data[self.loot_index.update] ~= nil
  -- Trace log immediately before addOrUpdateLoot so we
  -- can verify the flow reaches this point if loot history comes up empty.
  self:writeDebugLog(string.format("RESOLUTION_CONFIRM_INSERT | %s | action=%s | sepgp_looted size before=%d",
    data[self.loot_index.item] or "?",
    tostring(data[self.loot_index.action] or "?"),
    table.getn(sepgp_looted or {})))
  self:addOrUpdateLoot(data, update)
  self:writeDebugLog(string.format("RESOLUTION_CONFIRM_INSERTED | %s | sepgp_looted size after=%d",
    data[self.loot_index.item] or "?",
    table.getn(sepgp_looted or {})))
  sepgp_resolution_data = nil
  sepgp_resolution_plan = nil
  if not keepBids then self:advanceLootQueue() end
  sepgp_loot:Refresh()
end

-- Multi-copy resolution (e.g. 2x T2 legs, one bidding round): runs the normal
-- single-item resolution once per copy. After each copy the winner (and the
-- transmog mule used) is removed from the pool, so copy 2 goes to the next
-- bidder in line (MS > FLEX > OS, then PR).
local function removeBidByName(list, name)
  if not name then return end
  for i = table.getn(list), 1, -1 do
    if list[i][1] == name then table.remove(list, i) end
  end
end

-- Award button engine. For each copy: master-loot it first, WAIT for the game
-- to confirm the slot emptied, and only then charge GP / announce. If a give
-- fails nothing is charged for that copy and onDone(copiesDone) is called so
-- the ML can fix the problem and retry.
-- fixedOrder = true for multi-copy drops (TM order was shuffled once).
-- keepBids = true: the bids stay after the last copy too (Give to: one copy
-- of several, the rest still to give)
function sepgp:ResolveMultiLoot(baseData, copies, fixedOrder, onDone, keepBids)
  copies = tonumber(copies) or 1
  local k = 0
  local step
  step = function()
    k = k + 1
    if k > copies then
      if onDone then onDone(copies) end
      return
    end
    local d = {}
    for i, v in pairs(baseData) do d[i] = v end
    d._gp_charged = nil
    local isLast = (k == copies) and not keepBids
    if fixedOrder then
      local tmN = table.getn(sepgp.bids_tm)
      if tmN > 0 then
        sepgp.tm_winner = sepgp.bids_tm[1][1]
        sepgp.tm_winner2 = sepgp.bids_tm[2] and sepgp.bids_tm[2][1] or nil
        sepgp.tm_roll_id = (sepgp.bid_item and sepgp.bid_item.link) or "no-bid"
      else
        sepgp.tm_winner, sepgp.tm_winner2, sepgp.tm_roll_id = nil, nil, nil
      end
    end
    local plan = sepgp:analyzeLootResolution(d)
    local function finish()
      sepgp_resolution_data = d
      sepgp_resolution_plan = plan
      sepgp:ResolveLootConfirm(not isLast)
      if not isLast then
        if plan.winner then
          removeBidByName(sepgp.bids_main, plan.winner.name)
          removeBidByName(sepgp.bids_flex, plan.winner.name)
          removeBidByName(sepgp.bids_off, plan.winner.name)
        end
        removeBidByName(sepgp.bids_tm, plan.tm1)
        if plan.scenario == "TM2" then removeBidByName(sepgp.bids_tm, plan.tm2) end
        sepgp.tm_winner, sepgp.tm_winner2, sepgp.tm_roll_id = nil, nil, nil
      end
      step()
    end
    local recipient = plan.tm1 or (plan.winner and plan.winner.name) or plan.dePlayer
    if recipient then
      sepgp._popupShownLinks = sepgp._popupShownLinks or {}
      sepgp._popupShownLinks[plan.itemLink] = GetTime()
      sepgp:GiveLootToAsync(plan.itemLink, recipient, function(ok)
        if ok then finish() elseif onDone then onDone(k - 1) end
      end)
    else
      finish()
    end
  end
  step()
end

----------------
-- Loot Tracker
----------------
-- /script DEFAULT_CHAT_FRAME:AddMessage("\124cffa335ee\124Hitem:16864:0:0:0:0:0:0:0:0\124h[Belt of Might]\124h\124r");
-- test: "You receive loot: \124cffa335ee\124Hitem:16866:0:0:0\124h[Helm of Might]\124h\124r."
-- test: /run sepgp:captureLoot("Raerlas receives loot: \124cffa335ee\124Hitem:16846:0:0:0\124h[Giantstalker's Helmet]\124h\124r.")
-- test: /run sepgp:captureLoot("You receive loot: \124cffa335ee\124Hitem:16864:0:0:0\124h[Belt of Might]\124h\124r.")
sepgp.loot_index = {
  time=1,
  player=2,
  player_c=3,
  item=4,
  bind=5,
  price=6,
  off_price=7,
  action=8,
  update=9,
  zone=10   -- where it dropped (new entries only)
}
function sepgp:captureLoot(message)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not (UnitInRaid("player") and self:lootMaster() and admin()) then return end
  local who,what,amount,player,itemLink
  who,what,amount = DF:Deformat(message,LOOT_ITEM_MULTIPLE)
  if (amount) then -- skip multiples / stacks
  else
    player, itemLink = DF:Deformat(message,LOOT_ITEM)
  end
  who,what,amount = YOU, DF:Deformat(message,LOOT_ITEM_SELF_MULTIPLE)
  if (amount) then -- skip multiples / stacks
  else
    if not (player and itemLink) then
      player, itemLink = YOU, DF:Deformat(message,LOOT_ITEM_SELF)
    end
  end
  if not (player and itemLink) then return end
  self:processLoot(player,itemLink,"chat")
end

function sepgp:GiveMasterLoot(slot, index)
  if LootSlotIsItem(slot) then
    local texture, itemname, quantity, quality = GetLootSlotInfo(slot)
    if quantity == 1 and quality >= 3 then -- not a stack and rare or higher
      local itemLink = GetLootSlotLink(slot)
      local player = GetMasterLootCandidate(index)
      if not (player and itemLink) then return end
      self:processLoot(player,itemLink,"masterloot")
    end
  end
end

function sepgp:findLootReminder(itemLink)
  for i,data in ipairs(sepgp_looted) do
    if data[self.loot_index.item] == itemLink and data[self.loot_index.action] == self.VARS.reminder then
      return data
    end
  end
end
