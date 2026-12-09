-- awardwindow.lua
-- Shown on the master looter's screen when a bid countdown ends. It lives INSIDE
-- the bid popup (no second window) and follows the pfUI / default theme.
-- Chat gets the winner announcement; GP is charged ONLY when you click Award.
--   Award  = charge GP + normal announcements/trade tracking (same as before)
--   Reopen = reopen bidding for the same item (no points touched)
--   Cancel = close without awarding anything
-- Multi-copy drops ("x2" in the loot call) show one row per copy.
-- WoW 1.12 / Lua 5.0 compatible.

local BC = AceLibrary("Babble-Class-2.2")

local win = nil
local MAX_ROWS = 10

sepgp._awardInfo = nil

local function colorName(name, class)
  local hex = class and BC and BC:GetHexColor(class) or nil
  if hex then
    if string.len(hex) == 6 then hex = "ff" .. hex end
    return "|c" .. hex .. name .. "|r"
  end
  return "|cffFFFFFF" .. name .. "|r"
end

local function pr_sort(a, b)
  return sepgp.bidSort(a, b) -- min EP rule, then PR (BoW-EPGP.lua)
end

-- Shuffle bids_tm once so the transmog order is fixed (same for chat, window and award)
local function shuffleTm()
  local t = sepgp.bids_tm
  for i = table.getn(t), 2, -1 do
    local j = math.random(1, i)
    t[i], t[j] = t[j], t[i]
  end
end

-- Works out who would win each copy (nothing is charged here).
local function buildPreview(copies)
  local item = sepgp.bid_item or {}
  local gp = item.price or 0
  local osgp = item.off_price or 0
  local list = {}
  local function add(src, spec, cost)
    local c = {}
    for i = 1, table.getn(src) do table.insert(c, src[i]) end
    table.sort(c, pr_sort)
    for i = 1, table.getn(c) do
      table.insert(list, { name = c[i][1], class = c[i][2], spec = spec, pr = c[i][5] or 0, gp = cost })
    end
  end
  add(sepgp.bids_main, "MS", gp)
  add(sepgp.bids_flex, "FLEX", gp)
  add(sepgp.bids_off, "OS", osgp)

  local tmWinner = nil
  if table.getn(sepgp.bids_tm) > 0 then
    if copies > 1 then
      shuffleTm()
    else
      tmWinner = sepgp:rollTmWinners()
    end
  end

  local rows = {}
  for k = 1, copies do
    local w = list[k]
    local mule = nil
    if copies > 1 then
      if sepgp.bids_tm[k] then mule = sepgp.bids_tm[k][1] end
    else
      mule = tmWinner
    end
    if w then
      table.insert(rows, { winner = w, mule = (w and mule) or nil })
    else
      table.insert(rows, { winner = nil, mule = (copies == 1) and mule or nil })
    end
  end
  return rows, list[copies + 1]
end

-- Turns the preview rows into short lines for the award box (left-aligned,
-- about 50 characters wide). nextUp: who would get it if the winner can't.
local function buildLines(copies, rows, nextUp)
  local lines = {}
  local grey = "|cffa8a8a8"
  for k = 1, table.getn(rows) do
    local r = rows[k]
    local pre = (copies > 1) and string.format("%d) ", k) or "Winner: "
    if r.winner then
      local w = r.winner
      if copies > 1 then
        table.insert(lines, string.format("%s%s  ·  %s  ·  PR %.2f  ·  |cffffd100%d GP|r", pre, colorName(w.name, w.class), w.spec, w.pr, w.gp))
      else
        table.insert(lines, string.format("%s%s  ·  %s  ·  PR %.2f", pre, colorName(w.name, w.class), w.spec, w.pr))
        table.insert(lines, string.format("%sAward charges|r |cffffd100%d GP|r", grey, w.gp))
        local won = sepgp_insights and sepgp_insights:RecentWins(w.name) or 0
        if won > 0 then
          table.insert(lines, string.format("%s%s has won %d item%s tonight|r", grey, w.name, won, won == 1 and "" or "s"))
        end
      end
      if r.mule then table.insert(lines, string.format("|cff33ddddvia TM: %s|r", r.mule)) end
    elseif r.mule then
      table.insert(lines, string.format("%s|cff33dddd%s|r (TM, 0 GP)", pre, r.mule))
      table.insert(lines, grey .. "No MS, FLEX or OS bids|r")
    else
      local none = (copies > 1) and string.format("%d) ", k) or ""
      local who, kind = sepgp:GetNoBidRecipient()
      if who then
        local desired = (sepgp_nobid_target == "banker") and "bank" or "DE"
        local warn = ""
        if kind ~= desired then warn = string.format(" |cffff9900[no %s set]|r", desired) end
        table.insert(lines, string.format("%s%sNobody bid: goes to|r %s %s(%s)|r%s", grey, none, who, grey, kind, warn))
      else
        table.insert(lines, grey .. none .. "Nobody bid: set /banker or /deadd|r")
      end
    end
  end
  local wants = {}
  for name in pairs(sepgp.bid_wants or {}) do table.insert(wants, name) end
  if table.getn(wants) > 0 then
    table.sort(wants)
    table.insert(lines, "|cff7bd88fOn wishlists: " .. table.concat(wants, ", ") .. "|r")
  end
  if nextUp and copies == 1 and rows[1] and rows[1].winner then
    table.insert(lines, string.format("%sNext in line: %s (%s, PR %.2f)|r", grey, nextUp.name, nextUp.spec, nextUp.pr))
  end
  return lines
end

local function chatText(k, copies, r)
  local prefix = (copies > 1) and string.format("%d) ", k) or ""
  if r.winner then
    local w = r.winner
    local txt = string.format("%s%s (%s, PR %.2f)", prefix, w.name, w.spec, w.pr)
    if r.mule then txt = txt .. string.format(" via TM %s", r.mule) end
    return txt
  end
  if r.mule then return string.format("%sTM only - %s", prefix, r.mule) end
  return prefix .. "no bids"
end

-- Countdown in the bid window's header, with the bar under it (ML and raiders).
local timerFrame
local timerEnd, timerTotal, timerActive = 0, 1, false
local timerLastSec = nil   -- only rebuild the text when the displayed second changes

local function ensureTimer()
  if timerFrame then return end
  local f = sepgp:CreateBidPopup()
  timerFrame = CreateFrame("Frame", nil, f)
  timerFrame:SetScript("OnUpdate", function()
    if not timerActive then return end
    local rem = timerEnd - GetTime()
    if rem < 0 then rem = 0 end
    f.timerFill:SetProgress(rem / timerTotal)
    local sec = math.ceil(rem)
    if sec ~= timerLastSec then
      timerLastSec = sec
      local r, g, b = 1, 0.82, 0
      if sec <= 5 then r, g, b = 1, 0.3, 0.3 elseif sec <= 10 then r, g, b = 1, 0.54, 0.35 end
      f.timerText:SetTextColor(r, g, b)
      f.timerFill:SetColor(r, g, b)
      sepgp:SetBidPopupUrgent(sec <= 5 and sec > 0)
      if sec >= 60 then
        local m = math.floor(sec / 60)
        f.timerText:SetText(string.format("%d:%02d", m, sec - m * 60))
      else
        f.timerText:SetText(sec .. " s")
      end
    end
    if rem <= 0 then timerActive = false end
  end)
end

function sepgp:StartBidTimer(seconds)
  seconds = tonumber(seconds)
  if not seconds or seconds <= 0 then return end
  ensureTimer()
  timerEnd = GetTime() + seconds
  timerTotal = seconds
  timerLastSec = nil
  timerActive = true
  local f = sepgp:CreateBidPopup()
  f.timerFill:Show()
end

-- the countdown now: seconds left and the whole, or nil when none runs
function sepgp:BidTimerLeft()
  if not timerActive then return nil end
  return math.max(0, timerEnd - GetTime()), timerTotal
end

-- text (optional): shown instead of the time, e.g. "Closed"; it also marks
-- the bid window as closed (no more bid buttons).
function sepgp:StopBidTimer(text)
  timerActive = false
  timerLastSec = nil
  local f = sepgp.CreateBidPopup and sepgp:CreateBidPopup()
  if not f then return end
  if sepgp.SetBidPopupUrgent then sepgp:SetBidPopupUrgent(false) end
  f.timerFill:Hide()
  f.timerText:SetTextColor(0.66, 0.66, 0.66)
  f.timerText:SetText(text and string.lower(text) or "")
  if text then sepgp:SetBidPopupClosed(true) end
end

-- The award box sits in the bid window, where the bid buttons were.
local INNER_W = 280
local function buildSection()
  local f = sepgp:CreateBidPopup()
  local text, flat, button = sepgp_ui.text, sepgp_ui.flat, sepgp_ui.button
  local sec = CreateFrame("Frame", nil, f)
  sec:SetWidth(INNER_W)
  sec:SetHeight(100)
  flat(sec, 0.11, 0.09, 0.04, 1, 0.42, 0.35, 0.12)
  sec:Hide()

  local head = text(sec, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT")
  head:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -8)
  head:SetText("BIDDING CLOSED")
  sec.head = head

  sec.rows = {}
  for i = 1, MAX_ROWS do
    local fs = text(sec, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
    fs:SetWidth(INNER_W - 20)
    fs.sepgpWidth = INNER_W - 20
    fs:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -8 - 16 - (i - 1) * 15)
    fs:Hide()
    sec.rows[i] = fs
  end

  -- Bank / Disenchant choice (only when nobody bid)
  local function mkSel(label, target)
    local b = button(sec, label, function()
      sepgp_nobid_target = target
      if sepgp._awardInfo then sepgp:ShowAwardWindow(sepgp._awardInfo) end
    end)
    b:Hide()
    return b
  end
  sec.selBank = mkSel("Bank", "banker")
  sec.selDE = mkSel("Disenchant", "de")

  sec.award = button(sec, "Award", function() sepgp:AwardPendingLoot() end)
  sec.reopen = button(sec, "Reopen", function() sepgp:RebidPendingLoot() end)
  sec.cancel = button(sec, "Cancel", function() sepgp:SkipPendingLoot() end, true)
  -- Award takes the room the other two leave
  local rest = INNER_W - 20 - sec.reopen:GetWidth() - sec.cancel:GetWidth() - 12
  sec.award:SetWidth(math.max(sec.award:GetWidth(), rest))

  f.awardSection = sec
  return sec
end

function sepgp:HideAwardWindow()
  sepgp._awardInfo = nil
  local f = sepgp.CreateBidPopup and sepgp:CreateBidPopup()
  if f and f.awardSection and f.awardSection:IsShown() then
    f.awardSection:Hide()
    sepgp:UpdateBidPopupList()
  end
end

function sepgp:ShowAwardWindow(info)
  local f = sepgp:CreateBidPopup()
  local sec = f.awardSection or buildSection()
  local lines = buildLines(info.copies, info.rows, info.nextUp)
  local n = math.min(table.getn(lines), MAX_ROWS)
  local y = 8 + 16
  for i = 1, MAX_ROWS do
    local fs = sec.rows[i]
    if i <= n then
      fs:SetText(lines[i])
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y)
      fs:Show()
      y = y + math.max(15, sepgp_textHeight(fs, 12) + 3)
    else
      fs:Hide()
    end
  end
  y = y + 6
  -- Bank / Disenchant choice when at least one copy has no bidder at all
  local needSel = false
  for k = 1, table.getn(info.rows) do
    if (not info.rows[k].winner) and (not info.rows[k].mule) then needSel = true end
  end
  if needSel then
    local bankSel = (sepgp_nobid_target == "banker")
    sec.selBank:SetLabel(bankSel and "|cff50cd32Bank|r" or "Bank")
    sec.selDE:SetLabel(bankSel and "Disenchant" or "|cff50cd32Disenchant|r")
    sec.selBank:ClearAllPoints()
    sec.selBank:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y)
    sec.selDE:ClearAllPoints()
    sec.selDE:SetPoint("LEFT", sec.selBank, "RIGHT", 6, 0)
    sec.selBank:Show()
    sec.selDE:Show()
    y = y + 22 + 6
  else
    sec.selBank:Hide()
    sec.selDE:Hide()
  end
  sec.award:ClearAllPoints()
  sec.award:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y)
  sec.reopen:ClearAllPoints()
  sec.reopen:SetPoint("LEFT", sec.award, "RIGHT", 6, 0)
  sec.cancel:ClearAllPoints()
  sec.cancel:SetPoint("LEFT", sec.reopen, "RIGHT", 6, 0)
  sec:SetHeight(y + 22 + 10)
  sec:Show()
  f.closed = true
  sepgp:UpdateBidPopupList()
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- always above the loot window and other frames
  f:Show()
  f:Raise()
end

-- Called by bids.lua when the countdown ends (or /bowepgp end).
function sepgp:OnBidCountdownEnd()
  if not (self.bid_item and self.bid_item.linkFull) then return end
  -- already pending: just bring the window back
  if self._bidsLocked and self._awardInfo then
    self:ShowAwardWindow(self._awardInfo)
    return
  end
  self._bidsLocked = true
  self._awaitingAward = true
  self:StopBidTimer("Closed")
  self:addonMessage("BID;CLOSED;0", "RAID")
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end

  local item = self.bid_item
  local copies = tonumber(item.copies) or 1
  local rows, nextUp = buildPreview(copies)

  local data = {
    [self.loot_index.time] = date("%H:%M"),
    [self.loot_index.item] = item.linkFull,
    [self.loot_index.bind] = self.VARS.bop,
    [self.loot_index.price] = item.price or 0,
    [self.loot_index.off_price] = item.off_price or 0,
  }
  -- Keep the loot-capture chain from also resolving this item on its own
  self._popupShownLinks = self._popupShownLinks or {}
  self._popupShownLinks[item.linkFull] = GetTime()

  self._awardInfo = { data = data, copies = copies, rows = rows, nextUp = nextUp, itemLink = item.linkFull, fixedOrder = (copies > 1) }

  -- Chat announcement (no GP charged yet)
  local hasAny = false
  local parts = {}
  for k = 1, table.getn(rows) do
    if rows[k].winner then hasAny = true end
    table.insert(parts, chatText(k, copies, rows[k]))
  end
  if copies > 1 then
    self:widestAudience(string.format("[EPGP] Winners (x%d) %s: %s", copies, item.linkFull, table.concat(parts, ", ")))
  elseif hasAny then
    self:widestAudience(string.format("[EPGP] Winner %s: %s", item.linkFull, parts[1]))
  elseif rows[1] and rows[1].mule then
    self:widestAudience(string.format("[EPGP] No MS/FLEX/OS bids on %s - TM winner: %s", item.linkFull, rows[1].mule))
  else
    self:widestAudience(string.format("[EPGP] No GP bids on %s", item.linkFull))
  end

  self:writeDebugLog("AWARD_WINDOW | " .. tostring(item.linkFull) .. " | copies=" .. tostring(copies))
  self:ShowAwardWindow(self._awardInfo)
end

local function stillPending()
  local info = sepgp._awardInfo
  if info and sepgp._bidsLocked and sepgp.bid_item and sepgp.bid_item.linkFull == info.itemLink then
    return info
  end
  sepgp:defaultPrint("This item was already resolved or cancelled.")
  sepgp:HideAwardWindow()
  return nil
end

function sepgp:AwardPendingLoot()
  if self._awardBusy then return end   -- still waiting for the game to confirm a give
  local info = stillPending()
  if not info then return end
  self._popupShownLinks = self._popupShownLinks or {}
  self._popupShownLinks[info.itemLink] = GetTime()
  self._usedSlots = {}
  self._awardBusy = true
  self:ResolveMultiLoot(info.data, info.copies, info.fixedOrder, function(done)
    sepgp._awardBusy = nil
    if done >= info.copies then
      sepgp:HideAwardWindow()   -- all delivered; bids already cleared
      return
    end
    -- Something failed (message already printed). Window stays open for a retry.
    if done > 0 and sepgp._awardInfo then
      for i = 1, done do table.remove(info.rows, 1) end
      info.copies = info.copies - done
      sepgp:ShowAwardWindow(info)
    end
    sepgp:defaultPrint("GP was NOT charged for the undelivered item(s). Fix the problem, then click Award again (or Reopen / Cancel).")
  end)
end

function sepgp:RebidPendingLoot()
  local info = stillPending()
  if not info then return end
  local bi = self.bid_item
  local keep = { link = bi.link, linkFull = bi.linkFull, name = bi.name, price = bi.price, copies = bi.copies }
  self:clearBidsQuiet()   -- wipes bids + hides window, touches no points
  self:startBidRound(keep.link, keep.linkFull, keep.name, keep.price, keep.copies, true)
end

function sepgp:SkipPendingLoot()
  local info = stillPending()
  if not info then return end
  local link = info.itemLink
  self:clearBidsQuiet()
  self:widestAudience(string.format("[EPGP] Bid cancelled: %s", link))
  self:defaultPrint("Bid cancelled - no GP charged.")
end

-- GLOBALS: sepgp
