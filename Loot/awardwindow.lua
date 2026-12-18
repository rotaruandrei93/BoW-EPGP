-- awardwindow.lua
-- Shown on the master looter's screen when a bid countdown ends. It lives INSIDE
-- the bid popup (no second window) and follows the pfUI / default theme.
-- Chat gets the winner announcement; GP is charged ONLY when you give it.
--   Give to = a menu of who gets it (the bidders first): a bidder pays their
--             own bid, anyone else 0 GP. Nothing is given on its own.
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
  return rows, list[copies + 1], list
end

-- The winner of a single copy: the top bid, or the bidder the master looter
-- clicked instead (sepgp._awardPick). Returns the winner and who is next.
local function effective(info)
  local w = info.rows[1] and info.rows[1].winner
  local pick = (info.copies == 1) and sepgp._awardPick or nil
  if pick and info.list then
    for i = 1, table.getn(info.list) do
      if info.list[i].name == pick then return info.list[i], w end
    end
  end
  return w, info.nextUp
end

local function pluralItems(n) return n == 1 and "1 item" or (n .. " items") end

-- The lines under the board: who would pay what, and the nobody-bid choice.
local function buildLines(info)
  local copies, rows = info.copies, info.rows
  local lines = {}
  local grey = "|cffa8a8a8"
  if copies == 1 then
    local r = rows[1] or {}
    local w = effective(info)
    if w then
      local txt = string.format("%sTop bid:|r %s %spays|r |cffffd100%d GP|r", grey, colorName(w.name, w.class), grey, w.gp)
      if r.mule then txt = txt .. string.format("%s, then|r |cff33dddd%s|r %strades it (transmog)|r", grey, r.mule, grey) end
      table.insert(lines, txt)
      local won = sepgp_insights and sepgp_insights:RecentWins(w.name) or 0
      if won > 0 then
        table.insert(lines, string.format("%s%s has won %s tonight|r", grey, w.name, pluralItems(won)))
      end
    end
  else
    for k = 1, table.getn(rows) do
      local r = rows[k]
      if r.winner then
        local txt = string.format("%sCopy %d:|r %s %s·|r |cffffd100%d GP|r", grey, k, colorName(r.winner.name, r.winner.class), grey, r.winner.gp)
        if r.mule then txt = txt .. string.format(" %svia TM|r |cff33dddd%s|r", grey, r.mule) end
        table.insert(lines, txt)
      end
    end
  end
  for k = 1, table.getn(rows) do
    local r = rows[k]
    local none = (copies > 1) and string.format("Copy %d: ", k) or ""
    if not r.winner and r.mule then
      table.insert(lines, string.format("%s%sNo MS, FLEX or OS bids: transmog to|r |cff33dddd%s|r %s(TM, 0 GP)|r", grey, none, r.mule, grey))
    elseif not r.winner then
      local who, kind = sepgp:GetNoBidRecipient()
      if who then
        local desired = (sepgp_nobid_target == "banker") and "bank" or "DE"
        local warn = ""
        if kind ~= desired then warn = string.format(" |cffff9900[no %s set]|r", desired) end
        table.insert(lines, string.format("%s%sNobody bid: give it to|r %s %s(%s)|r%s", grey, none, who, grey, kind, warn))
      else
        table.insert(lines, grey .. none .. "Nobody bid: set /banker or /deadd|r")
      end
    end
  end
  -- wishlisted by someone who did not bid
  local bidders = {}
  for i = 1, table.getn(info.list or {}) do bidders[info.list[i].name] = true end
  for i = 1, table.getn(sepgp.bids_tm or {}) do bidders[sepgp.bids_tm[i][1]] = true end
  local wants = {}
  for name in pairs(sepgp.bid_wants or {}) do
    if not bidders[name] then table.insert(wants, name) end
  end
  if table.getn(wants) > 0 then
    table.sort(wants)
    table.insert(lines, "|cff7bd88fOn wishlists, no bid: " .. table.concat(wants, ", ") .. "|r")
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

-- The award box sits in the bid window, where the bid buttons were: a ranked
-- board (place, name in class colour, bid, PR, PR after for the winner), what
-- Award will do, and the buttons. Every text has a fixed width and truncates.
local INNER_W = 280
local ROW_W = INNER_W - 20
local ROW_H = 16
local MAX_BOARD = 8   -- bidders shown; more become "+N more"
local SPEC_HEX = { MS = "ff5a5a", FLEX = "ffaa33", OS = "44cc66", TM = "33dddd" }

local function fixedText(parent, x, w, justify, font)
  local fs = sepgp_ui.text(parent, font or "GameFontHighlightSmall", 0.93, 0.93, 0.93, justify or "LEFT")
  fs:SetPoint("LEFT", parent, "LEFT", x, 0)
  fs:SetWidth(w)
  fs:SetHeight(ROW_H)
  fs.sepgpWidth = w
  fs.sepgpTruncates = true
  return fs
end

local function boardRow(sec, i)
  local r = CreateFrame("Button", nil, sec)
  r:SetWidth(ROW_W)
  r:SetHeight(ROW_H)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints(r)
  r.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
  r.bg:Hide()
  r.edge = r:CreateTexture(nil, "ARTWORK")
  r.edge:SetTexture("Interface\\Buttons\\WHITE8X8")
  r.edge:SetVertexColor(1, 0.82, 0, 1)
  r.edge:SetWidth(2)
  r.edge:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
  r.edge:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
  r.edge:Hide()
  r.num = fixedText(r, 4, 16, "LEFT")
  r.name = fixedText(r, 22, 100, "LEFT")
  r.tag = fixedText(r, 124, 34, "LEFT")
  r.pr = fixedText(r, 160, 46, "LEFT")
  r.after = fixedText(r, 206, ROW_W - 206 - 2, "RIGHT")
  r:SetScript("OnEnter", function()
    if this.pickable then this.bg:SetVertexColor(1, 1, 1, 0.08) this.bg:Show() end
    if this.entry then sepgp:BidderCard(this, this.entry.name) end
  end)
  r:SetScript("OnLeave", function() sepgp:PaintAwardRow(this) GameTooltip:Hide() end)
  r:SetScript("OnClick", function() if this.pickable then sepgp:PickAwardWinner(this.entry.name) end end)
  r:Hide()
  sec.board[i] = r
  return r
end

-- the bidder's card (hover a row of the board): how often they come, their
-- last item, how many this month, and what they wear in that slot
function sepgp:BidderCard(owner, name)
  local I = sepgp_insights
  if not (I and I.Fairness) then return end
  local F = I:Fairness(name)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(name)
  if F.nights > 0 then
    local pct = math.floor(F.att * 100 / F.nights + 0.5)
    GameTooltip:AddDoubleLine("Attendance", string.format("%d of the last %d raids (%d%%)", F.att, F.nights, pct), 0.66, 0.66, 0.66, 1, 1, 1)
  end
  if F.last then
    GameTooltip:AddDoubleLine("Last item", string.format("%s, %s", F.last.item, F.lastAgo), 0.66, 0.66, 0.66, 1, 1, 1)
  else
    GameTooltip:AddDoubleLine("Last item", "none in the EP/GP log", 0.66, 0.66, 0.66, 1, 1, 1)
  end
  GameTooltip:AddDoubleLine("Items, last 30 days", tostring(F.month), 0.66, 0.66, 0.66, 1, 1, 1)
  local worn = self.bid_worn and self.bid_worn[name]
  if worn and table.getn(worn) > 0 then
    local t = {}
    for _, id in ipairs(worn) do
      table.insert(t, sepgp_srsheet and sepgp_srsheet:ItemLink(id) or ("item " .. id))
    end
    GameTooltip:AddDoubleLine("Wears", table.concat(t, ", "), 0.66, 0.66, 0.66, 1, 1, 1)
  elseif worn then
    GameTooltip:AddDoubleLine("Wears", "nothing in that slot", 0.66, 0.66, 0.66, 0.5, 1, 0.5)
  end
  GameTooltip:Show()
end

function sepgp:PaintAwardRow(r)
  if r.winnerRow then
    r.bg:SetVertexColor(1, 0.82, 0, 0.14) r.bg:Show() r.edge:Show()
  else
    r.bg:Hide() r.edge:Hide()
  end
end

local function buildSection()
  local f = sepgp:CreateBidPopup()
  local text, flat, button = sepgp_ui.text, sepgp_ui.flat, sepgp_ui.button
  local sec = CreateFrame("Frame", nil, f)
  -- as wide as the window inside its padding (docked: wider)
  sec.w = math.max(INNER_W, (f.fw or 300) - 20)
  sec:SetWidth(sec.w)
  sec:SetHeight(100)
  flat(sec, 0.11, 0.09, 0.04, 1, 0.42, 0.35, 0.12)
  sec:Hide()

  local head = sepgp_ui.AccentText(text(sec, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  head:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -8)
  head:SetWidth(ROW_W)
  head:SetHeight(12)
  head.sepgpTruncates = true
  head:SetText("BIDDING CLOSED")
  sec.head = head

  sec.board = {}
  for i = 1, MAX_BOARD + 1 do boardRow(sec, i) end

  sec.rows = {}
  for i = 1, MAX_ROWS do
    local fs = text(sec, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
    fs:SetWidth(ROW_W)
    fs.sepgpWidth = ROW_W
    fs:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -8 - 16 - (i - 1) * 15)
    fs:Hide()
    sec.rows[i] = fs
  end

  sec.hint = text(sec, "GameFontDisableSmall", 0.55, 0.55, 0.55, "LEFT")
  sec.hint:SetWidth(ROW_W)
  sec.hint:SetHeight(12)
  sec.hint.sepgpTruncates = true
  sec.hint:SetText("Click another bidder to award to them instead")
  sec.hint:Hide()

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

  -- who gets it: Give to... picks from a menu; with Settings > Loot >
  -- "Award to the winner", one click gives it to the winner (right-click:
  -- the menu). Nothing is given without a click.
  sec.award = button(sec, "Give to", function(b)
    if sepgp:OneClickAward() and arg1 ~= "RightButton" then sepgp:AwardPendingLoot()
    else sepgp:GiveToMenu(b) end
  end)
  sec.award:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  sec.reopen = button(sec, "Reopen", function() sepgp:RebidPendingLoot() end)
  sec.cancel = button(sec, "Cancel", function() sepgp:SkipPendingLoot() end, true)
  -- Award takes the room the other two leave
  local rest = ROW_W - sec.reopen:GetWidth() - sec.cancel:GetWidth() - 12
  sec.award:SetWidth(math.max(sec.award:GetWidth(), rest))
  sec.awardW = rest

  f.awardSection = sec
  return sec
end

function sepgp:HideAwardWindow()
  sepgp._awardInfo = nil
  sepgp._awardPick = nil
  local f = sepgp.CreateBidPopup and sepgp:CreateBidPopup()
  if f and f.awardSection and f.awardSection:IsShown() then
    f.awardSection:Hide()
    sepgp:UpdateBidPopupList()
  end
end

-- What winning costs the winner: their PR after the GP
local function prAfter(name, cost)
  local holder = sepgp.epgpHolder and sepgp:epgpHolder(name)
  if not holder then return nil end
  local ep, gp = sepgp:get_ep_v3(holder), sepgp:get_gp_v3(holder)
  if not (ep and gp) then return nil end
  local base = sepgp.VARS and sepgp.VARS.basegp or 1
  return ep / math.max(gp + (cost or 0), base, 1)
end

-- The ranked board's lines: { entry, num, name, tag, pr, after, winnerRow, pickable }
local function boardLines(info)
  local out = {}
  local list = info.list or {}
  local winner = effective(info)
  local winners = {}
  if info.copies == 1 then
    if winner then winners[winner.name] = true end
  else
    for k = 1, table.getn(info.rows) do
      if info.rows[k].winner then winners[info.rows[k].winner.name] = true end
    end
  end
  local pickable = info.copies == 1 and table.getn(list) > 1
  local shown = math.min(table.getn(list), MAX_BOARD)
  for i = 1, shown do
    local e = list[i]
    local isW = winners[e.name] and true or false
    local name = colorName(e.name, e.class)
    if sepgp.bid_wants and sepgp.bid_wants[e.name] then name = name .. " |cff7bd88fwishlist|r" end
    local after = ""
    if isW then
      local a = prAfter(e.name, e.gp)
      if a then after = string.format("|cffa8a8a8after|r %.2f", a) end
    else
      local won = sepgp_insights and sepgp_insights:RecentWins(e.name) or 0
      if won > 0 then after = string.format("|cffa8a8a8won %d|r", won)
      else
        -- how often they come: green from 80%, yellow from 50%, red under
        local F = sepgp_insights and sepgp_insights.Fairness and sepgp_insights:Fairness(e.name)
        if F and F.nights > 0 then
          local pct = math.floor(F.att * 100 / F.nights + 0.5)
          after = string.format("|cff%s%d%%|r", pct >= 80 and "7bd88f" or (pct >= 50 and "ffd100" or "ff8a6a"), pct)
        end
      end
    end
    table.insert(out, { entry = e, winnerRow = isW, pickable = pickable,
      num = (isW and "|cffffd100" or "|cffa8a8a8") .. i .. "|r",
      name = name,
      tag = string.format("|cff%s%s|r", SPEC_HEX[e.spec] or "ffffff", e.spec),
      pr = string.format(isW and "PR |cffffffff%.2f|r" or "PR %.2f", e.pr),
      after = after })
  end
  if table.getn(list) > shown then
    table.insert(out, { num = "", name = string.format("|cffa8a8a8+%d more|r", table.getn(list) - shown), tag = "", pr = "", after = "" })
  end
  local tm = sepgp.bids_tm or {}
  if table.getn(tm) > 0 then
    local names = {}
    for i = 1, table.getn(tm) do table.insert(names, tm[i][1]) end
    local mules = {}
    for k = 1, table.getn(info.rows) do
      if info.rows[k].mule then table.insert(mules, info.rows[k].mule) end
    end
    table.insert(out, { num = "|cffa8a8a8TM|r", name = table.concat(names, ", "),
      tag = "|cff33ddddTM|r", pr = "|cffa8a8a8roll|r",
      after = table.getn(mules) > 0 and ("|cff33dddd" .. table.concat(mules, ", ") .. "|r") or "" })
  end
  return out
end

function sepgp:ShowAwardWindow(info)
  local f = sepgp:CreateBidPopup()
  local sec = f.awardSection or buildSection()
  local list = info.list or {}
  local nb = table.getn(list) + table.getn(sepgp.bids_tm or {})
  sec.head:SetText(string.format("BIDDING CLOSED  |cffa8a8a8%d bid%s|r", nb, nb == 1 and "" or "s"))
  sec.info, sec.bl, sec.lines = info, boardLines(info), buildLines(info)
  -- Bank / Disenchant choice when at least one copy has no bidder at all
  sec.needSel = false
  for k = 1, table.getn(info.rows) do
    if (not info.rows[k].winner) and (not info.rows[k].mule) then sec.needSel = true end
  end
  sec.winner = (info.copies == 1) and effective(info) or nil
  sec.many = table.getn(list) > 1
  self:LayoutAwardSection()
  sec:Show()
  f.closed = true
  sepgp:UpdateBidPopupList()
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- always above the loot window and other frames
  f:Show()
  f:Raise()
end

-- Lays the award box out for its width. Docked in a chat panel (short and
-- wide), it is made as short as it can be: the Bank / Disenchant choice and
-- Award / Reopen / Cancel on one row, no hint under them, at most 4 bidders
-- on the board ("+N more").
function sepgp:LayoutAwardSection()
  local f = sepgp:CreateBidPopup()
  local sec = f.awardSection
  if not (sec and sec.info) then return end
  local docked = f.docked
  local secW = sec.w or INNER_W
  local y = 8 + 16
  -- the ranked board
  local bl = sec.bl or {}
  local maxRows = docked and 4 or table.getn(sec.board)
  local shown = math.min(table.getn(bl), maxRows)
  for i = 1, table.getn(sec.board) do
    local r = sec.board[i]
    local l = bl[i]
    if l and i <= shown then
      if i == maxRows and table.getn(bl) > maxRows then
        l = { num = "", name = string.format("|cffa8a8a8+%d more|r", table.getn(bl) - maxRows + 1), tag = "", pr = "", after = "" }
      end
      r.entry, r.winnerRow, r.pickable = l.entry, l.winnerRow, (l.pickable and l.entry and not l.winnerRow) and true or false
      r.num:SetText(l.num) r.name:SetText(l.name) r.tag:SetText(l.tag) r.pr:SetText(l.pr) r.after:SetText(l.after)
      self:PaintAwardRow(r)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y)
      r:Show()
      y = y + ROW_H + 1
    else
      r:Hide()
    end
  end
  if shown > 0 then y = y + 5 end

  -- what Award does
  local lines = sec.lines or {}
  local n = math.min(table.getn(lines), MAX_ROWS)
  for i = 1, MAX_ROWS do
    local fs = sec.rows[i]
    if i <= n then
      fs:SetWidth(secW - 20) fs.sepgpWidth = secW - 20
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

  -- the buttons; docked and wide enough: the choice on the same row
  local bankSel = (sepgp_nobid_target == "banker")
  local selW = 0
  if sec.needSel then
    sec.selBank:SetLabel(bankSel and "|cff50cd32Bank|r" or "Bank")
    sec.selDE:SetLabel(bankSel and "Disenchant" or "|cff50cd32Disenchant|r")
    selW = sec.selBank:GetWidth() + sec.selDE:GetWidth() + 6 + 12
  end
  local fixed = sec.reopen:GetWidth() + sec.cancel:GetWidth() + 12
  local oneRow = docked and sec.needSel and (secW - 20 - selW - fixed) >= 70
  if sec.needSel then
    sec.selBank:ClearAllPoints()
    sec.selBank:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y)
    sec.selDE:ClearAllPoints()
    sec.selDE:SetPoint("LEFT", sec.selBank, "RIGHT", 6, 0)
    sec.selBank:Show()
    sec.selDE:Show()
    if not oneRow then y = y + 22 + 6 end
  else
    sec.selBank:Hide()
    sec.selDE:Hide()
  end
  local awardW = secW - 20 - fixed - (oneRow and selW or 0)
  awardW = math.max(awardW, 60)
  sec.award:SetWidth(awardW)
  sec.awardW = awardW
  local label = "Give to"
  if sepgp:OneClickAward() then
    label = "Award"
    if sec.winner then
      sec.award:SetLabel("Award to " .. sec.winner.name)
      if (sec.award.label:GetStringWidth() or 0) <= awardW - 12 then label = "Award to " .. sec.winner.name end
    end
  end
  sec.award:SetLabel(label)
  sec.award:ClearAllPoints()
  if oneRow then sec.award:SetPoint("LEFT", sec.selDE, "RIGHT", 12, 0)
  else sec.award:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -y) end
  sec.reopen:ClearAllPoints()
  sec.reopen:SetPoint("LEFT", sec.award, "RIGHT", 6, 0)
  sec.cancel:ClearAllPoints()
  sec.cancel:SetPoint("LEFT", sec.reopen, "RIGHT", 6, 0)
  y = y + 22
  if not docked and sec.winner and sec.many then
    sec.hint:ClearAllPoints()
    sec.hint:SetPoint("TOPLEFT", sec, "TOPLEFT", 10, -(y + 5))
    sec.hint:Show()
    y = y + 5 + 12
  else
    sec.hint:Hide()
  end
  sec:SetHeight(y + 10)
end

-- The master looter clicked another bidder on the board: they get it instead
-- (one copy only). Clicking the top bid again goes back to the normal order.
function sepgp:PickAwardWinner(name)
  local info = self._awardInfo
  if not (info and info.copies == 1 and info.list) then return end
  local top = info.rows[1] and info.rows[1].winner
  local entry = nil
  for i = 1, table.getn(info.list) do
    if info.list[i].name == name then entry = info.list[i] end
  end
  if not entry then return end
  if top and top.name == name then self._awardPick = nil else self._awardPick = name end
  self:widestAudience(string.format("[EPGP] Winner changed %s: %s (%s, PR %.2f)", info.itemLink or "", entry.name, entry.spec, entry.pr))
  self:ShowAwardWindow(info)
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
  local rows, nextUp, list = buildPreview(copies)
  self._awardPick = nil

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

  self._awardInfo = { data = data, copies = copies, rows = rows, nextUp = nextUp, list = list, itemLink = item.linkFull, fixedOrder = (copies > 1) }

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
      for i = 1, done do
        local gone = table.remove(info.rows, 1)
        if gone and gone.winner and info.list then
          for j = table.getn(info.list), 1, -1 do
            if info.list[j].name == gone.winner.name then table.remove(info.list, j) end
          end
        end
      end
      info.copies = info.copies - done
      sepgp:ShowAwardWindow(info)
    end
    sepgp:defaultPrint("GP was NOT charged for the undelivered item(s). Fix the problem, then " .. (sepgp:OneClickAward() and "click Award" or "use Give to") .. " again (or Reopen / Cancel).")
  end)
end

-- Give to: the menu of who gets the item. The bidders first (the top bid
-- first), each with what they'd be charged; then the bank / disenchanter,
-- then the rest of the raid.
local function lootCandidates()
  local out = {}
  for i = 1, 40 do
    local n = GetMasterLootCandidate and GetMasterLootCandidate(i)
    if n then out[n] = i end
  end
  return out
end

function sepgp:GiveToMenu(owner)
  local info = stillPending()
  if not info then return end
  local cand, seen, items = lootCandidates(), {}, {}
  local grey = "  |cffa8a8a8"
  local top = effective(info)
  local function add(name, right, color)
    if not name or seen[name] then return end
    seen[name] = true
    local label = (color and colorName(name, color) or name) .. (right and (grey .. right .. "|r") or "")
    if not cand[name] then label = "|cff808080" .. name .. "|r" .. grey .. "(out of range)|r" end
    table.insert(items, { text = label, func = function() sepgp:GivePendingTo(name) end })
  end
  if info.list and table.getn(info.list) > 0 then
    table.insert(items, { text = "Bids", title = true })
    for _, b in ipairs(info.list) do
      local right = string.format("%s · %d GP", b.spec, b.gp or 0)
      if top and top.name == b.name and info.copies == 1 then
        right = right .. " · top bid"
        local mule = info.rows[1] and info.rows[1].mule
        if mule then right = right .. " · via " .. mule .. " (TMOG)" end
      end
      add(b.name, right, b.class)
    end
  end
  if sepgp.bids_tm and table.getn(sepgp.bids_tm) > 0 then
    table.insert(items, { text = "Transmog", title = true })
    for _, t in ipairs(sepgp.bids_tm) do add(t[1], "TMOG · 0 GP", t[2]) end
  end
  local LW = sepgp_lootWin
  local bank = LW and LW.SendTarget and LW.SendTarget("bank")
  local de = LW and LW.SendTarget and LW.SendTarget("de")
  if (bank and not seen[bank]) or (de and not seen[de]) then
    table.insert(items, { text = "Bank / D/E", title = true })
    if bank then add(bank, "0 GP") end
    if de and de ~= bank then add(de, "0 GP") end
  end
  local names = {}
  for n in pairs(cand) do if not seen[n] then table.insert(names, n) end end
  table.sort(names)
  local per = 12
  for i, n in ipairs(names) do
    if math.mod(i - 1, per) == 0 then
      table.insert(items, { text = i == 1 and "Raid (0 GP)" or " ", title = true, newColumn = (i > 1) or (table.getn(items) >= per) })
    end
    add(n)
  end
  if table.getn(items) == 0 then table.insert(items, { text = "Nobody can receive it", title = true }) end
  sepgp_ui:OpenMenu(owner, items, 200)
end

-- gives the item (one copy) to name: a bidder pays their own bid (MS / FLEX
-- price, or the OS price); anyone else gets it for 0 GP
function sepgp:GivePendingTo(name)
  if self._awardBusy then return end
  local info = stillPending()
  if not (info and name) then return end
  local bid
  for _, b in ipairs(info.list or {}) do if b.name == name then bid = b end end
  if bid then
    if info.copies == 1 then
      local top = info.rows[1] and info.rows[1].winner
      if top and top.name ~= name then
        self:widestAudience(string.format("[EPGP] Winner changed %s: %s (%s, PR %.2f)", info.itemLink or "", bid.name, bid.spec, bid.pr or 0))
      end
      self._awardPick = (top and top.name == name) and nil or name
      return self:AwardPendingLoot()
    end
    -- one copy of several: this bidder's, the others stay to give
    self._awardPick = name
    self._usedSlots = {}
    self._awardBusy = true
    self:ResolveMultiLoot(info.data, 1, info.fixedOrder, function(done)
      sepgp._awardBusy = nil
      sepgp._awardPick = nil
      if done < 1 then
        sepgp:defaultPrint("GP was NOT charged: the item wasn't given. Fix the problem, then pick them again.")
        return
      end
      info.copies = info.copies - 1
      info.rows, info.nextUp, info.list = buildPreview(info.copies)
      info.fixedOrder = info.copies > 1
      sepgp:ShowAwardWindow(info)
    end, true)
    return
  end
  -- not a bidder (the bank, a disenchanter, a transmog roller, anyone): 0 GP
  self._usedSlots = {}
  self._awardBusy = true
  local link = info.itemLink
  self:GiveLootToAsync(link, name, function(okGive)
    sepgp._awardBusy = nil
    if not okGive then return end
    local LW = sepgp_lootWin
    local bank, de = LW and LW.SendTarget and LW.SendTarget("bank"), LW and LW.SendTarget and LW.SendTarget("de")
    local kind = (name == bank and "bank") or (name == de and "D/E") or nil
    sepgp:widestAudience(string.format("[EPGP] %s given to %s%s (0 GP)", link or "item", name, kind and (" (" .. kind .. ")") or ""))
    sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s -> %s (0 GP, given by hand)", UnitName("player") or "?", link or "?", name))
    if kind then
      local d = {}
      for k, v in pairs(info.data) do d[k] = v end
      d[sepgp.loot_index.player] = name
      d[sepgp.loot_index.player_c] = "|cffFFFFFF" .. name .. "|r"
      d[sepgp.loot_index.action] = sepgp.VARS.bankde
      sepgp:addOrUpdateLoot(d, false)
    end
    -- a transmog roller who was given it isn't in the transmog line any more
    for i = table.getn(sepgp.bids_tm or {}), 1, -1 do
      if sepgp.bids_tm[i][1] == name then table.remove(sepgp.bids_tm, i) end
    end
    if info.copies > 1 then
      info.copies = info.copies - 1
      info.rows, info.nextUp, info.list = buildPreview(info.copies)
      info.fixedOrder = info.copies > 1
      sepgp:ShowAwardWindow(info)
    else
      sepgp:clearBidsQuiet()
      if sepgp.advanceLootQueue then sepgp:advanceLootQueue() end
    end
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
