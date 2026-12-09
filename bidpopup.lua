-- bidpopup.lua
-- Raider bid window: shown to every raider while the master looter runs a bid.
-- Same flat dark/gold look as the main window (ui.lua):
--   header (title, countdown, close) and a countdown bar
--   the item (icon framed in its quality colour, name, type)
--   the costs (MS / FLEX, OS, TM)
--   five bid buttons with their cost; once you bid they fold into a
--   "Your bid: MS - 2nd in line" box with a Change button
--   the master looter's award box (awardwindow.lua) once bidding closes
--   everyone's bids, grouped MS / FLEX / OS / TM in winning order
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).
-- The style helpers come from ui.lua (loaded last); the window is only built
-- the first time it is shown, when every file is loaded.

local BC = AceLibrary("Babble-Class-2.2")

local sepgp_bid_popup = nil
local sepgp_bid_popup_ml = nil -- master looter name for whispers

local W = 300          -- window width
local PAD = 10         -- inner padding
local INNER = W - 2 * PAD
local ROW_H = 16
local GROUP_H = 18

-- colours per bid type (same as the buttons and the mockup)
local SPEC = {
  MS   = { r = 1.0,  g = 0.35, b = 0.35, hex = "ff5a5a" },
  FLEX = { r = 1.0,  g = 0.67, b = 0.2,  hex = "ffaa33" },
  OS   = { r = 0.27, g = 0.8,  b = 0.4,  hex = "44cc66" },
  TM   = { r = 0.2,  g = 0.87, b = 0.87, hex = "33dddd" },
  PASS = { r = 0.66, g = 0.66, b = 0.66, hex = "a8a8a8" },
}
sepgp.BID_SPEC_COLORS = SPEC

local function S() return sepgp_ui end

local function classHex(class)
  local hex = class and BC:GetHexColor(class)
  return hex or "ffffff"
end

local function ordinal(n)
  local m100 = math.mod(n, 100)
  local m10 = math.mod(n, 10)
  local suf = "th"
  if m100 < 11 or m100 > 13 then
    if m10 == 1 then suf = "st" elseif m10 == 2 then suf = "nd" elseif m10 == 3 then suf = "rd" end
  end
  return n .. suf
end
sepgp.ordinal = ordinal

local function me() return sepgp._playerName or UnitName("player") end

-- "50" -> MS/FLEX 50, OS 12 (the guild's OS discount), TM 0
local function costs(gpCost)
  local gp = tonumber(gpCost)
  if not gp then return nil end
  return gp, math.floor(gp * (sepgp_discount or 0.5))
end

----------------------------------------------
-- Building the window
----------------------------------------------
function sepgp:CreateBidPopup()
  if sepgp_bid_popup then return sepgp_bid_popup end
  local text, flat, button = S().text, S().flat, S().button

  local f = CreateFrame("Frame", "SepgpBidPopup", UIParent)
  f:SetWidth(W)
  f:SetHeight(200)
  -- Below Blizzard's RaidWarningFrame / countdown text near the top-center.
  f:SetPoint("TOP", UIParent, "TOP", 0, -260)
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:SetMovable(true)
  f:EnableMouse(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  -- Header: title, countdown, close
  local title = text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -9)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  f.title = title
  local sub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66)
  sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
  sub:SetText("Loot bid")

  local close = CreateFrame("Button", nil, f)
  close:SetWidth(18) close:SetHeight(18)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  flat(close, 0.16, 0.07, 0.07, 1, 0.35, 0.16, 0.16)
  local cx = text(close, "GameFontNormalSmall", 1, 0.44, 0.44)
  cx:SetPoint("CENTER", close, "CENTER", 0, 0)
  cx:SetText("X")
  close:SetScript("OnClick", function() f:Hide() end)
  close:SetScript("OnEnter", function() this:SetBackdropColor(0.3, 0.1, 0.1, 1) end)
  close:SetScript("OnLeave", function() this:SetBackdropColor(0.16, 0.07, 0.07, 1) end)
  f.closeBtn = close

  local timerText = text(f, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  timerText:SetPoint("RIGHT", close, "LEFT", -8, 0)
  timerText:SetText("")
  f.timerText = timerText

  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.15, 0.15, 0.17, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -29)
  line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -29)
  -- the countdown: a glowing bar under the header
  local fill = S().glowBar(f, 8)
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
  fill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  fill:Hide()
  f.timerFill = fill

  -- Item: icon framed in its quality colour, name and type
  -- a plain frame: the item button below (hover, Shift-click) covers it
  local iconFrame = CreateFrame("Frame", "SepgpBidPopupItem", f)
  iconFrame:SetWidth(38) iconFrame:SetHeight(38)
  iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -42)
  flat(iconFrame, 0, 0, 0, 1, 0.64, 0.21, 0.93)
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
  icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  f.icon = icon
  f.iconFrame = iconFrame
  -- a flash of the item's colour over the icon when a new item comes up
  local flash = iconFrame:CreateTexture(nil, "OVERLAY")
  flash:SetAllPoints(icon)
  flash:SetTexture("Interface\\Buttons\\WHITE8X8")
  flash:SetBlendMode("ADD")
  flash:SetAlpha(0)
  f.iconFlash = flash

  local itemName = text(f, "GameFontNormal", 0.75, 0.55, 1, "LEFT")
  itemName:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 46, -42)
  itemName:SetWidth(INNER - 46)
  itemName:SetHeight(28)
  if itemName.SetJustifyV then itemName:SetJustifyV("TOP") end
  f.itemName = itemName
  local itemSub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  itemSub:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 46, -70)
  itemSub:SetWidth(INNER - 46)
  f.itemSub = itemSub

  -- The whole item area shows the tooltip; Shift-click links it in chat.
  local itemBtn = CreateFrame("Button", nil, f)
  itemBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -42)
  itemBtn:SetWidth(INNER) itemBtn:SetHeight(38)
  itemBtn:SetScript("OnEnter", function()
    if f.itemLink then
      -- Native SetHyperlink wants the bare "item:ID:0:0:0", not the full |c..|H..|h link.
      local _, _, linkRef = string.find(f.itemLink, "|H([^|]+)|h")
      GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
      GameTooltip:SetHyperlink(linkRef or f.itemLink)
      GameTooltip:Show()
    end
  end)
  itemBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  itemBtn:SetScript("OnClick", function()
    if f.itemLink and IsShiftKeyDown() and ChatFrameEditBox:IsVisible() then
      ChatFrameEditBox:Insert(f.itemLink)
    end
  end)
  f.itemBtn = itemBtn

  local gpText = text(f, "GameFontHighlightSmall", 0.81, 0.81, 0.81, "LEFT")
  gpText:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -88)
  gpText:SetWidth(INNER)
  f.gpText = gpText

  -- who got this item before (EP/GP log), and what you wear in its slot
  local history = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  history:SetWidth(INNER) history.sepgpWidth = INNER
  f.historyText = history
  local prio = text(f, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT")
  prio:SetWidth(INNER) prio.sepgpWidth = INNER
  f.prioText = prio
  local equipped = CreateFrame("Button", nil, f)
  equipped:SetWidth(INNER) equipped:SetHeight(14)
  local eqText = text(equipped, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  eqText:SetAllPoints(equipped)
  equipped.text = eqText
  equipped:SetScript("OnEnter", function()
    local l = this.links and this.links[1]
    local _, _, ref = string.find(l or "", "(item:[%-%d:]+)")
    if ref then
      GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
      GameTooltip:SetHyperlink(ref)
      GameTooltip:Show()
    end
  end)
  equipped:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.equipped = equipped
  local prText = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  prText:SetWidth(INNER) prText.sepgpWidth = INNER
  f.prText = prText

  -- Bid buttons, each with its cost under the keyword
  local buttonBar = CreateFrame("Frame", nil, f)
  buttonBar:SetWidth(INNER) buttonBar:SetHeight(34)
  f.buttonBar = buttonBar
  local BW, GAP = 52, 5
  f.bidButtons = {}
  local keys = { "MS", "FLEX", "OS", "TM", "PASS" }
  for i = 1, 5 do
    local k = keys[i]
    local c = SPEC[k]
    local b = CreateFrame("Button", nil, buttonBar)
    b:SetWidth(BW) b:SetHeight(34)
    b:SetPoint("TOPLEFT", buttonBar, "TOPLEFT", (i - 1) * (BW + GAP), 0)
    flat(b, 0.06, 0.06, 0.07, 1, c.r, c.g, c.b)
    local l = text(b, "GameFontNormal", c.r, c.g, c.b)
    l:SetPoint("TOP", b, "TOP", 0, -4)
    l:SetText(k)
    local cost = text(b, "GameFontHighlightSmall", 0.81, 0.81, 0.81)
    cost:SetPoint("BOTTOM", b, "BOTTOM", 0, 4)
    b.label, b.cost, b.keyword = l, cost, k
    b:SetScript("OnEnter", function() this:SetBackdropColor(0.13, 0.13, 0.15, 1) end)
    b:SetScript("OnLeave", function() this:SetBackdropColor(0.06, 0.06, 0.07, 1) end)
    b:SetScript("OnClick", function() sepgp:PlaceBid(this.keyword) end)
    f.bidButtons[i] = b
  end

  -- "Your bid" box (replaces the buttons once you bid)
  local yours = CreateFrame("Frame", nil, f)
  yours:SetWidth(INNER) yours:SetHeight(40)
  flat(yours, 0.11, 0.09, 0.04, 1, 0.42, 0.35, 0.12)
  local yb = text(yours, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
  yb:SetPoint("TOPLEFT", yours, "TOPLEFT", 10, -7)
  local yp = text(yours, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  yp:SetPoint("TOPLEFT", yours, "TOPLEFT", 10, -22)
  yp:SetWidth(INNER - 80) yp.sepgpWidth = INNER - 80
  local change = button(yours, "Change", function()
    if f.closed then return end
    f.changing = true
    sepgp:LayoutBidPopup()
  end)
  change:SetPoint("RIGHT", yours, "RIGHT", -8, 0)
  yours.bid, yours.place, yours.change = yb, yp, change
  yours:Hide()
  f.yourBid = yours

  -- Separator above the bid list, the list itself, and a hint line
  local sep = f:CreateTexture(nil, "ARTWORK")
  sep:SetTexture(0.15, 0.15, 0.17, 1)
  sep:SetHeight(1)
  sep:SetWidth(W - 2)
  f.listSep = sep
  f.listRows = {}
  f.listRowCount = 0
  f.lines = {}

  local hint = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  hint:SetWidth(INNER)
  f.statusText = hint

  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(f, function()
      sepgp_pfui.SkinFrame(f)
      -- solid: pfUI's own panel transparency lets the world behind show
      -- through the text
      pcall(function()
        local bd = f.backdrop or f
        local r, g, b = bd:GetBackdropColor()
        if r then bd:SetBackdropColor(r, g, b, 1) end
      end)
    end)
  end

  sepgp_bid_popup = f
  return f
end

-- Whisper the keyword to the master looter. Changing a bid sends PASS first
-- (the master looter only keeps one bid per player).
function sepgp:PlaceBid(keyword)
  local f = sepgp_bid_popup
  if not (f and sepgp_bid_popup_ml) or f.closed then return end
  if keyword ~= "PASS" and f.currentBid and f.currentBid ~= keyword then
    SendChatMessage("PASS", "WHISPER", nil, sepgp_bid_popup_ml)
  end
  SendChatMessage(keyword, "WHISPER", nil, sepgp_bid_popup_ml)
  f.changing = nil
  if keyword == "PASS" then
    f.currentBid = nil
    f:Hide()   -- PASS also closes the bid window
    return
  end
  f.currentBid = keyword
  self:UpdateBidPopupList()
end

-- one list line: a group header ("MS · 3" and a rule) or a bidder
local function listRow(f, i)
  local row = f.listRows[i]
  if row then return row end
  local text = S().text
  row = CreateFrame("Frame", nil, f)
  row:SetWidth(INNER) row:SetHeight(ROW_H)
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(row)
  bg:SetTexture(0.16, 0.14, 0.06, 1)
  bg:Hide()
  row.bg = bg
  row.num = text(row, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  row.num:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.num:SetWidth(18)
  row.name = text(row, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  row.name:SetPoint("LEFT", row, "LEFT", 24, 0)
  row.tag = text(row, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT")
  row.tag:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
  row.pr = text(row, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  row.pr:SetPoint("RIGHT", row, "RIGHT", -6, 0)
  row.head = text(row, "GameFontNormalSmall", 1, 1, 1, "LEFT")
  row.head:SetPoint("LEFT", row, "LEFT", 0, -2)
  row.rule = row:CreateTexture(nil, "ARTWORK")
  row.rule:SetTexture(0.15, 0.15, 0.17, 1)
  row.rule:SetHeight(1)
  row.rule:SetPoint("LEFT", row.head, "RIGHT", 6, 0)
  row.rule:SetPoint("RIGHT", row, "RIGHT", 0, -2)
  f.listRows[i] = row
  return row
end

-- Puts every part in place from the top down and sizes the window.
-- Call after anything that shows/hides a part (UpdateBidPopupList does).
function sepgp:LayoutBidPopup()
  local f = sepgp_bid_popup
  if not f then return end
  local y = 104
  local function place(frame, h, gap)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    frame:Show()
    y = y + h + (gap or 8)
  end
  -- info lines under the costs; a line that wraps takes the room it needs
  local function lineH(fs) return sepgp_textHeight(fs, 12) end
  y = y - 2
  if (f.prioText:GetText() or "") ~= "" then place(f.prioText, lineH(f.prioText), 2) else f.prioText:Hide() end
  if (f.historyText:GetText() or "") ~= "" then place(f.historyText, lineH(f.historyText), 2) else f.historyText:Hide() end
  if (f.equipped.text:GetText() or "") ~= "" then place(f.equipped, 12, 2) else f.equipped:Hide() end
  if (f.prText:GetText() or "") ~= "" then place(f.prText, lineH(f.prText), 2) else f.prText:Hide() end
  y = y + 2

  local award = f.awardSection and f.awardSection:IsShown()
  local showButtons = (not award) and (not f.closed) and (f.changing or not f.currentBid)
  local showYours = (not award) and f.currentBid and not showButtons

  if showButtons then place(f.buttonBar, 34) else f.buttonBar:Hide() end
  if showYours then
    if f.closed then f.yourBid.change:Hide() else f.yourBid.change:Show() end
    local yh = math.max(40, 22 + lineH(f.yourBid.place) + 7)
    f.yourBid:SetHeight(yh)
    place(f.yourBid, yh)
  else
    f.yourBid:Hide()
  end
  if award then place(f.awardSection, f.awardSection:GetHeight()) end

  f.listSep:ClearAllPoints()
  f.listSep:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -y)
  y = y + 4
  local n = f.listRowCount or 0
  for i = 1, n do
    local row = f.listRows[i]
    local h = row.isHead and GROUP_H or ROW_H
    row:SetHeight(h)
    place(row, h, 1)
  end
  for i = n + 1, table.getn(f.listRows) do f.listRows[i]:Hide() end

  y = y + 4
  f.statusText:ClearAllPoints()
  f.statusText:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
  y = y + 12 + PAD
  f:SetHeight(y)
end

-- Rebuilds the bid list from sepgp.bids_main/flex/off/tm, plus your place in
-- line. Safe to call any time those tables change; a no-op until the window
-- has been built.
function sepgp:UpdateBidPopupList()
  local f = sepgp_bid_popup
  if not f then return end
  local myName = me()
  local copies = f.copies or 1
  local lines = {}
  local place, placeSpec, ahead = nil, nil, nil
  local n = 0
  local last = nil

  -- Grouped MS, FLEX, OS, then TM; inside a group in winning order (highest
  -- PR first, with the Minimum EP rule, sepgp.bidSort). Sorted on a copy so
  -- the live bid lists keep their order. TM has no PR and rolls.
  local function group(src, spec, hasPR)
    local list = {}
    for i = 1, table.getn(src or {}) do table.insert(list, src[i]) end
    if table.getn(list) == 0 then return end
    if hasPR then table.sort(list, sepgp.bidSort) end
    table.insert(lines, { head = spec, count = table.getn(list) })
    for i = 1, table.getn(list) do
      local e = list[i]
      local mine = (e[1] == myName)
      local row = { name = e[1], class = e[2], mine = mine,
        wins = sepgp_insights and sepgp_insights:RecentWins(e[1]) or 0,
        wants = sepgp.bid_wants and sepgp.bid_wants[e[1]],
        lowEP = hasPR and (tonumber(sepgp_minep) or 0) > 0 and (tonumber(e[3]) or 0) < tonumber(sepgp_minep) }
      if hasPR then
        n = n + 1
        row.num = n
        row.pr = string.format("PR %.2f", e[5] or 0)
        if n <= copies then row.tag = "leading" end
        if mine then place, placeSpec, ahead = n, spec, last end
        last = e[1]
      else
        row.pr = "roll"
        if mine then place, placeSpec = 0, spec end
      end
      table.insert(lines, row)
    end
  end
  group(sepgp.bids_main, "MS", true)
  group(sepgp.bids_flex, "FLEX", true)
  group(sepgp.bids_off, "OS", true)
  group(sepgp.bids_tm, "TM", false)

  for i = 1, table.getn(lines) do
    local l = lines[i]
    local row = listRow(f, i)
    row.isHead = l.head and true or false
    if l.head then
      local c = SPEC[l.head]
      row.head:SetText(string.format("|cff%s%s  %d|r", c.hex, l.head, l.count))
      row.head:Show() row.rule:Show()
      row.num:Hide() row.name:Hide() row.tag:Hide() row.pr:Hide() row.bg:Hide()
    else
      row.head:Hide() row.rule:Hide()
      row.num:SetText(l.num and tostring(l.num) or "")
      row.name:SetText("|cff" .. classHex(l.class) .. l.name .. "|r" .. (l.mine and " |cffa8a8a8(you)|r" or ""))
      local tags = {}
      if l.tag then table.insert(tags, l.tag) end
      if l.wants then table.insert(tags, "|cff7bd88fwishlist|r") end
      if l.lowEP then table.insert(tags, "|cffff8a6abelow min EP|r") end
      row.tag:SetText(table.concat(tags, "  "))
      row.pr:SetText((l.wins > 0 and string.format("|cffa8a8a8won %d|r   ", l.wins) or "") .. l.pr)
      row.num:Show() row.name:Show() row.tag:Show() row.pr:Show()
      if l.mine then row.bg:Show() else row.bg:Hide() end
    end
  end
  f.listRowCount = table.getn(lines)
  if f.listRowCount == 0 then f.listSep:Hide() else f.listSep:Show() end

  -- Your bid and your place in line (the bid list comes from the master
  -- looter, so it shows once your whisper has been counted).
  if f.currentBid then
    local c = SPEC[f.currentBid] or SPEC.PASS
    f.yourBid.bid:SetText(string.format("Your bid: |cff%s%s|r", c.hex, f.currentBid))
    local txt
    if place == 0 then
      txt = "TM bids roll at the end, 0 GP"
    elseif place then
      if place <= copies then
        txt = (copies > 1) and string.format("%s in line: you win a copy now", ordinal(place)) or "1st in line: you win now"
      elseif ahead then
        txt = string.format("%s in line, behind %s", ordinal(place), ahead)
      else
        txt = ordinal(place) .. " in line"
      end
    else
      txt = "Waiting for the master looter"
    end
    f.yourBid.place:SetText(txt)
  end

  -- hint line at the bottom
  if f.awardSection and f.awardSection:IsShown() then
    f.statusText:SetText("Award gives the item and charges GP once the game confirms it.")
  elseif f.closed then
    f.statusText:SetText("Bidding closed.")
  elseif f.listRowCount == 0 then
    f.statusText:SetText("No bids yet. Whispering MS, FLEX, OS, TM or PASS also works.")
  else
    f.statusText:SetText("MS, then FLEX, then OS, highest PR first. TM rolls. \"won\" = items won tonight.")
  end

  self:LayoutBidPopup()
end

-- "Your PR 2.10 > MS/FLEX 1.62 · OS 1.95": what winning would do to your PR
function sepgp:PRAfterText(gp, osgp)
  if not gp then return nil end
  local holder = self:epgpHolder(me())
  local ep, have = self:get_ep_v3(holder), self:get_gp_v3(holder)
  if not (ep and have) then return nil end
  local base = sepgp.VARS.basegp
  local function pr(g) return ep / math.max(g, base, 1) end
  local s = string.format("PR %.2f |cffa8a8a8if you win:|r MS/FLEX %.2f", pr(have), pr(have + gp))
  if osgp and osgp ~= gp then s = s .. string.format(" · OS %.2f", pr(have + osgp)) end
  return s
end

function sepgp:ShowBidPopup(itemLink, itemName, gpCost, mlName)
  local f = self:CreateBidPopup()
  sepgp_bid_popup_ml = mlName
  f.itemLink = itemLink

  -- name, and the number of copies from a trailing " x2"
  local shown = (itemName and itemName ~= "") and itemName or "|cffff00ffUnknown Item|r"
  local _, _, cp = string.find(shown, " x(%d+)$")
  f.copies = tonumber(cp) or 1
  f.itemName:SetText(shown)

  -- icon, quality colour and type from the client's item cache
  local _, _, ref = string.find(itemLink or "", "(item:[%-%d:]+)")
  local quality, iType, iSub, tex
  if ref then
    local _n, _l, _m, _s, _e
    _n, _l, quality, _m, iType, iSub, _s, _e, tex = GetItemInfo(ref)
  end
  f.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if qc then f.iconFrame:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
  else f.iconFrame:SetBackdropBorderColor(0.64, 0.21, 0.93, 1) end
  local typeText = iSub or iType or "Loot"
  if f.copies > 1 then typeText = typeText .. string.format("  ·  %d copies", f.copies) end
  f.wanted = sepgp_wishMod and sepgp_wishMod:OnBidItem(itemLink) or nil
  if f.wanted then typeText = typeText .. "  ·  |cff7bd88fon your wishlist|r" end
  f.itemSub:SetText(typeText)

  -- the item's past, and your current item for that slot
  local I = sepgp_insights
  local prio = sepgp_itemInfo and itemLink and sepgp_itemInfo:Note(itemLink)
  f.prioText:SetText(prio and ("Priority: " .. prio) or "")
  local hist = I and itemLink and I:ItemHistory(itemLink)
  f.historyText:SetText(hist and hist.text or (itemLink and "|cffa8a8a8Never handed out before (in the EP/GP log)|r" or ""))
  local worn, equippable = {}, false
  if I and itemLink then worn, equippable = I:Equipped(itemLink) end
  f.equipped.links = worn
  if table.getn(worn) > 0 then
    f.equipped.text:SetText("You wear: " .. table.concat(worn, ", "))
  elseif equippable then
    f.equipped.text:SetText("You wear: |cffa8a8a8nothing in that slot|r")
  else
    f.equipped.text:SetText("")
  end

  -- costs
  local gp, osgp = costs(gpCost)
  if gp then
    f.gpText:SetText(string.format("MS / FLEX |cffffd100%d GP|r     OS |cffffd100%d GP|r     TM |cffffd1000 GP|r", gp, osgp))
    f.bidButtons[1].cost:SetText(gp .. " GP")
    f.bidButtons[2].cost:SetText(gp .. " GP")
    f.bidButtons[3].cost:SetText(osgp .. " GP")
  else
    f.gpText:SetText("TM |cffffd1000 GP|r")
    f.bidButtons[1].cost:SetText("GP")
    f.bidButtons[2].cost:SetText("GP")
    f.bidButtons[3].cost:SetText("GP")
  end
  f.prText:SetText(sepgp:PRAfterText(gp, osgp) or "")
  f.bidButtons[4].cost:SetText("0 GP")
  f.bidButtons[5].cost:SetText("withdraw")

  -- a new item: fresh state
  f.currentBid, f.changing, f.closed = nil, nil, nil
  self:UpdateBidPopupList()
  local A = sepgp_anim
  if not A then f:Show() return end
  -- slides down from the top of the screen; the item's colour flashes on
  -- the icon and the window's border, then settles
  A:Open(f, -18, "bidflash")
  local q = qc or { r = 0.64, g = 0.21, b = 0.93 }
  f.iconFlash:SetVertexColor(q.r, q.g, q.b)
  A:Tween(f.iconFlash, "alpha", 0.8, 0, A:Dur("bidflash", 0.7), function(t, v) t:SetAlpha(v) end)
  if not A:Busy(f, "urgent") then
    A:Tween(f, "border", { q.r, q.g, q.b }, { 0.29, 0.29, 0.32 }, A:Dur("bidflash", 1.0), function(w, c)
      w:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    end)
  end
end

-- the last seconds of bidding: the window's border pulses red
function sepgp:SetBidPopupUrgent(on)
  local f = sepgp_bid_popup
  local A = sepgp_anim
  if not (f and A) then return end
  if on and not A:On("urgent") then on = false end
  if f.timerFill and f.timerFill.SetUrgent then f.timerFill:SetUrgent(on) end
  if on then
    if A:Busy(f, "urgent") then return end
    A:Stop(f, "border")
    A:Loop(f, "urgent", function(w, t)
      local k = t and (0.5 + 0.5 * math.sin(t * 8)) or 1
      w:SetBackdropBorderColor(A.lerp(0.29, 1, k), A.lerp(0.29, 0.3, k), A.lerp(0.32, 0.3, k), 1)
    end)
  else
    A:Stop(f, "urgent")
    f:SetBackdropBorderColor(0.29, 0.29, 0.32, 1)
  end
end

-- Bidding closed (countdown end, or the master looter's CLOSED message).
function sepgp:SetBidPopupClosed(closed)
  local f = sepgp_bid_popup
  if not f then return end
  f.closed = closed and true or nil
  if closed then f.changing = nil end
  self:UpdateBidPopupList()
end

-- /bowepgp bid: bring the bid window back. The master looter just re-shows
-- it; everyone else asks the master looter to send it again.
function sepgp:RequestBidPopup()
  if GetNumRaidMembers() == 0 then
    self:defaultPrint("You must be in a raid to get the bid window.")
    return
  end
  if (IsRaidLeader() or self:lootMaster()) and sepgp._runningBid and self.bid_item and self.bid_item.link then
    self:ShowBidPopup(self.bid_item.linkFull, self.bid_item.name, self.bid_item.price or "?", self._playerName)
    return
  end
  self:addonMessage("BID;REQ;0", "RAID")
  self:defaultPrint("Asked the master looter for the bid window (nothing appears if no bid is open).")
end

function sepgp:HideBidPopup()
  if self.StopBidTimer then self:StopBidTimer() end
  self:SetBidPopupUrgent(false)
  if sepgp_bid_popup and sepgp_bid_popup:IsShown() then
    sepgp_bid_popup:Hide()
  end
  sepgp_bid_popup_ml = nil
end
