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
-- Styles (Settings > Windows): Normal (all of the above), Compact (no info
-- lines or bid list) and Slim (one bar: item, your place, the five bid
-- buttons, the countdown). With pfUI it can sit in a chat panel (docked).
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
local SLIM_W, SLIM_H = 620, 44   -- the Slim bar
local SLIM_NAME = 150            -- its item name / status column
local SLIM_BW = 62               -- its bid buttons
local BW, GAP = 52, 4            -- the bid buttons (Normal, Compact): each its own, a small gap between

-- the chosen style: "normal", "compact" or "slim"
local function bidStyle()
  local A0 = sepgp_anim
  -- docked: the dock's own style (Compact by default: a dock is small)
  if A0 and A0:Pref("bidDock") ~= "off" and sepgp.BidDockArea and sepgp:BidDockArea() then
    local d = A0:Pref("bidDockStyle")
    if d == "slim" or d == "compact" then return d end
  end
  local s = A0 and A0:Pref("bidStyle")
  if s == "slim" or s == "compact" then return s end
  return "normal"
end
sepgp.BidStyle = bidStyle
local function pref(k) return sepgp_anim and sepgp_anim:Pref(k) end

-- the style shown now: the + / - button folds the window into the Slim bar
-- or opens it up (f.override), for this item only
local function shownStyle(f)
  local s = bidStyle()
  if f and f.override == "slim" then return "slim" end
  if f and f.override == "full" then return (s == "slim") and "normal" or s end
  return s
end

-- where it was dragged to, kept between sessions (sepgp_ui_state)
local function savedPlace(key)
  local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
  local p = st and st[key]
  if type(p) == "table" and p[1] then return { p[1], UIParent, p[2], p[3], p[4] } end
end
local function savePlace(key, f)
  local p, _, rp, x, y = f:GetPoint(1)
  if not p then return nil end
  local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
  if st then st[key] = { p, rp or p, x or 0, y or 0 } end
  return { p, UIParent, rp or p, x or 0, y or 0 }
end
sepgp.SavedPopupPlace, sepgp.SavePopupPlace = savedPlace, savePlace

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
-- the window's border colour (Settings > Colours)
local function borderColor()
  if sepgp_ui and sepgp_ui.ThemeColor then return { sepgp_ui:ThemeColor("border") } end
  return { 0.29, 0.29, 0.32 }
end

-- the border in a colour, on its way from or to its own one. The ForeverUI
-- look's bronze is tinted instead, and white is its own
local function edgeRest() return S().Forever() and { 1, 1, 1 } or borderColor() end
local function paintEdge(f, c, fresh)
  if S().Forever() then S().forever.Tint(f, c[1], c[2], c[3], fresh) return end
  f:SetBackdropBorderColor(c[1], c[2], c[3], 1)
end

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
  -- (the Blizzard look: more room inside the game's thick border; read
  -- here, once the settings are loaded)
  if S().Blizz() then PAD = 18 INNER = W - 2 * PAD end

  local f = CreateFrame("Frame", "SepgpBidPopup", UIParent)
  if sepgp_scale then sepgp_scale(f, "popup") end
  f:SetWidth(W)
  f:SetHeight(200)
  -- Below Blizzard's RaidWarningFrame / countdown text near the top-center.
  f:SetPoint("TOP", UIParent, "TOP", 0, -260)
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:SetMovable(true)
  f:EnableMouse(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:RegisterForDrag("LeftButton")
  -- where you drag it is kept. Docked, it's locked to the dock (Settings >
  -- Docking); unlocked, how far you moved it from its dock spot is kept
  -- (that dock's own). Settings > Windows can lock it in place anywhere
  f:SetScript("OnDragStart", function()
    if pref("bidLock") then return end
    if this.docked and pref("bidDockLock") ~= false then return end
    this.dragFrom = { this:GetLeft(), this:GetBottom() }
    this:StartMoving() this.dragging = true
  end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    if not this.dragging then return end
    this.dragging = nil
    if this.docked then
      local from, l, b = this.dragFrom, this:GetLeft(), this:GetBottom()
      local where = pref("bidDock")
      local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
      if st and from and from[1] and from[2] and l and b and where then
        local k = this:GetScale() or 1
        st.bidDockShift = type(st.bidDockShift) == "table" and st.bidDockShift or {}
        local sh = st.bidDockShift[where] or { 0, 0 }
        st.bidDockShift[where] = { sh[1] + (l - from[1]) * k, sh[2] + (b - from[2]) * k }
      end
      sepgp:PlaceBidPopup()
    else
      this.freePoint = savePlace("bidPos", this) or this.freePoint
    end
    this.dragFrom = nil
  end)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  -- Header: title, countdown, close
  local title = text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -9)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  -- (fixed widths, with room to spare: a text measured at another scale
  -- was cut off, "BoW-", "FLE", "O")
  title:SetWidth(72) title:SetJustifyH("LEFT")
  f.title = title
  -- the Blizzard look: the name in the game's gold, lower, clear of the border
  if S().Blizz() then
    title:SetText("BoW-EPGP")
    title:ClearAllPoints()
    -- (in the middle of Turtle's title bar; our own band is lower)
    title.blzSkip = S().GameArt() or nil
    title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, S().GameArt() and -7 or -15)
  end
  local sub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66)
  sub:SetWidth(70) sub:SetJustifyH("LEFT")
  sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
  sub:SetText("Loot bid")
  f.subTitle = sub

  local close = CreateFrame("Button", nil, f)
  close:SetWidth(18) close:SetHeight(18)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  flat(close, 0.16, 0.07, 0.07, 1, 0.35, 0.16, 0.16)
  local cx = text(close, "GameFontNormalSmall", 1, 0.44, 0.44)
  cx:SetAllPoints(close)
  cx:SetJustifyH("CENTER")
  cx:SetText("X")
  close:SetScript("OnClick", function() f:Hide() end)
  close:SetScript("OnEnter", function() this:SetBackdropColor(0.3, 0.1, 0.1, 1) end)
  close:SetScript("OnLeave", function() this:SetBackdropColor(0.16, 0.07, 0.07, 1) end)
  if S().Blizz() then S().BlizzClose(close, cx) close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4) end
  f.closeBtn = close

  -- fold into the Slim bar / open up again
  local minBtn = CreateFrame("Button", nil, f)
  minBtn:SetWidth(18) minBtn:SetHeight(18)
  minBtn:SetPoint("RIGHT", close, "LEFT", -4, 0)
  flat(minBtn, 0.08, 0.08, 0.09, 1, 0.29, 0.29, 0.32)
  local mx = text(minBtn, "GameFontNormalSmall", 0.85, 0.85, 0.85)
  mx:SetAllPoints(minBtn)
  mx:SetJustifyH("CENTER")
  mx:SetText("-")
  minBtn.text = mx
  minBtn:SetScript("OnClick", function()
    f.override = (f.mode == "slim") and "full" or "slim"
    sepgp:LayoutBidPopup()
  end)
  minBtn:SetScript("OnEnter", function()
    this:SetBackdropColor(0.16, 0.16, 0.18, 1)
    GameTooltip:SetOwner(this, "ANCHOR_TOP")
    GameTooltip:SetText(f.mode == "slim" and "Show the whole bid window" or "Fold into one bar")
    GameTooltip:Show()
  end)
  minBtn:SetScript("OnLeave", function() this:SetBackdropColor(0.08, 0.08, 0.09, 1) GameTooltip:Hide() end)
  if S().Blizz() then
    S().BlizzButton(minBtn)
    minBtn:SetWidth(26) minBtn:SetHeight(22)
    mx:SetTextColor(1, 0.82, 0)
  end
  f.minBtn = minBtn
  -- the Blizzard look: the auction house's title bar along the top, the
  -- close button at its end (the Slim bar has none: anchorMode)
  if S().Blizz() then
    S().BlizzTitleBar(f, close, 26) minBtn:SetHeight(20)
    minBtn:ClearAllPoints()
    minBtn:SetPoint("RIGHT", close, "LEFT", -S().BarGap(), 0)
  end

  -- closes the window a few seconds after you bid or bidding closes
  -- (Settings > Bid window), and takes back an unconfirmed PASS
  local hider = CreateFrame("Frame", nil, f)
  hider:SetScript("OnUpdate", function()
    local now = GetTime()
    if f.passArmed and now >= f.passArmed then
      f.passArmed = nil
      f.bidButtons[5].label:SetText("PASS")
    end
    if f.hideAt and (f.awardSection and f.awardSection:IsShown()) then f.hideAt = nil end
    if f.hideAt and now >= f.hideAt then
      f.hideAt = nil
      if sepgp_anim then sepgp_anim:Close(f) else f:Hide() end
    end
    if not (f.passArmed or f.hideAt) then this:Hide() end
  end)
  hider:Hide()
  f.hider = hider
  -- the texts set again once the new scale is drawn: set in the same frame
  -- as the scale, the game measures them at the old size and cuts them off
  local resetter = CreateFrame("Frame", nil, f)
  resetter:SetScript("OnUpdate", function()
    this.left = (this.left or 2) - 1
    if this.left <= 0 then
      this.left = nil
      this:Hide()
      if sepgp_ui and sepgp_ui.ResetTexts then sepgp_ui:ResetTexts(f) end
    end
  end)
  resetter:Hide()
  f.resetter = resetter

  local timerText = text(f, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  timerText:SetPoint("RIGHT", minBtn, "LEFT", -6, 0)
  timerText:SetText("")
  f.timerText = timerText

  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.15, 0.15, 0.17, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -29)
  line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -29)
  f.headLine = line
  -- the countdown: a glowing bar under the header
  local fill = S().glowBar(f, 8)
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
  fill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  fill:FitTo(f, 2)
  -- the Blizzard look: inside the border, under the close button
  if S().Blizz() then
    line:Hide() line.Show = function() end
    fill:FitTo(f, 2 * PAD)
  end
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
  -- where you'd stand: before you bid, your place for each bid; after, what
  -- would move you up
  local standText = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  standText:SetWidth(INNER) standText.sepgpWidth = INNER
  f.standText = standText

  -- Bid buttons, each with its cost under the keyword
  local buttonBar = CreateFrame("Frame", nil, f)
  buttonBar:SetWidth(INNER) buttonBar:SetHeight(34)
  f.buttonBar = buttonBar
  f.bidButtons = {}
  local keys = { "MS", "FLEX", "OS", "TM", "PASS" }
  for i = 1, 5 do
    local k = keys[i]
    local c = SPEC[k]
    local b = CreateFrame("Button", nil, buttonBar)
    -- (across the window, a small gap between; the last takes what rounding left)
    local bw0 = math.floor((INNER - 4 * GAP) / 5)
    b:SetWidth(i == 5 and (INNER - 4 * (bw0 + GAP)) or bw0) b:SetHeight(34)
    b:SetPoint("TOPLEFT", buttonBar, "TOPLEFT", (i - 1) * (bw0 + GAP), 0)
    -- (each fully in its colour: its edge, and a fill tinted with it; the
    -- chosen one fills in deeper with a brighter edge)
    flat(b, c.r * 0.14, c.g * 0.14, c.b * 0.14, 1, c.r, c.g, c.b)
    local l = text(b, "GameFontNormal", c.r, c.g, c.b)
    l:SetPoint("TOP", b, "TOP", 0, -4)
    l:SetText(k)
    local cost = text(b, "GameFontHighlightSmall", 0.81, 0.81, 0.81)
    cost:SetPoint("BOTTOM", b, "BOTTOM", 0, 4)
    b.label, b.cost, b.keyword = l, cost, k
    b.bgc = { c.r * 0.14, c.g * 0.14, c.b * 0.14 }
    b:SetScript("OnEnter", function()
      local c = SPEC[this.keyword]
      this:SetBackdropColor(c.r * 0.24, c.g * 0.24, c.b * 0.24, 1)
      -- (in front of its neighbours, so its edge shows whole)
      if this.SetFrameLevel and this.GetFrameLevel then this:SetFrameLevel(buttonBar:GetFrameLevel() + 3) end
    end)
    b:SetScript("OnLeave", function() local c = this.bgc this:SetBackdropColor(c[1], c[2], c[3], 1) end)
    b:SetScript("OnClick", function()
      -- PASS closes the window: with "Ask before PASS" the first click asks
      if this.keyword == "PASS" and pref("confirmPass") and not f.closed and not f.passArmed then
        f.passArmed = GetTime() + 3
        this.label:SetText("Sure?")
        f.hider:Show()
        return
      end
      if this.keyword == "PASS" then f.passArmed = nil this.label:SetText("PASS") end
      sepgp:PlaceBid(this.keyword)
    end)
    f.bidButtons[i] = b
    -- the Blizzard look: the game's red buttons, the keyword in its colour
    if S().Blizz() then
      S().BlizzButton(b)
      if S().Forever() then S().forever.RedButton(b) end
      b:SetScript("OnMouseDown", function() if not this.pressLock then this.blzUp:Hide() this.blzDown:Show() end end)
      b:SetScript("OnMouseUp", function() if not this.pressLock then this.blzDown:Hide() this.blzUp:Show() end end)
    end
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

  -- Slim: one short line under the item name (your bid and place, or the costs)
  local slimInfo = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  slimInfo:SetWidth(SLIM_NAME) slimInfo:SetHeight(12)
  slimInfo:Hide()
  f.slimInfo = slimInfo
  f.mode = "normal"

  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(f, function()
      sepgp_pfui.SkinFrame(f)
      -- pfUI's own panel transparency would let the world behind show
      -- through the text: ours (Settings > Colours, 95% by default) instead
      pcall(function() S():LookFrame(f) end)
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
  -- (the preview: your bid joins the made-up ones, no whisper sent)
  local preview = sepgp_ui and sepgp_ui.PreviewBid and sepgp_ui.PreviewBid(keyword)
  if preview then
    f.changing = nil
    if keyword == "PASS" then f.currentBid = nil f:Hide() return end
    f.currentBid = keyword
    self:UpdateBidPopupList()
    return
  end
  if keyword ~= "PASS" and f.currentBid and f.currentBid ~= keyword then
    SendChatMessage("PASS", "WHISPER", nil, sepgp_bid_popup_ml)
  end
  SendChatMessage(keyword, "WHISPER", nil, sepgp_bid_popup_ml)
  -- what I wear in that slot, for the master looter's view of the bids
  if keyword ~= "PASS" and f.equipped and f.equipped.equippable and f.equipped.links and GetNumRaidMembers() > 0 then
    local ids = {}
    for _, l in ipairs(f.equipped.links) do
      local _, _, id = string.find(l, "item:(%d+)")
      if id then table.insert(ids, id) end
    end
    self:addonMessage("BID;WORN;" .. table.concat(ids, ","), "RAID")
  end
  f.changing = nil
  if keyword == "PASS" then
    f.currentBid = nil
    f:Hide()   -- PASS also closes the bid window
    return
  end
  f.currentBid = keyword
  self:UpdateBidPopupList()
  if pref("bidAutoHide") == "bid" then self:HideBidPopupIn(5) end
end

-- close the bid window in `sec` seconds (auto-hide); nil cancels
function sepgp:HideBidPopupIn(sec)
  local f = sepgp_bid_popup
  if not f then return end
  f.hideAt = sec and (GetTime() + sec) or nil
  if f.hideAt then f.hider:Show() end
end

-- one list line: a group header ("MS · 3" and a rule) or a bidder
local function listRow(f, i)
  local row = f.listRows[i]
  if row then return row end
  local text = S().text
  row = CreateFrame("Frame", nil, f)
  row:SetWidth((f.fw or W) - 2 * PAD) row:SetHeight(ROW_H)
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

-- Normal and Compact at width fw: W, or wider when docked so the window
-- fills the dock's width (the text gets the room; the bid buttons share it)
local function setWidth(f, fw)
  fw = math.floor((fw or W) + 0.5)
  f.fw = fw
  f:SetWidth(fw)
  local inner = fw - 2 * PAD
  f.itemName:SetWidth(inner - (f.tightHead and 60 or 46)) f.itemSub:SetWidth(inner - 46)
  f.itemBtn:SetWidth(inner)
  for _, fs in ipairs({ f.gpText, f.historyText, f.prioText, f.prText, f.standText, f.statusText }) do
    fs:SetWidth(inner)
    if fs.sepgpWidth then fs.sepgpWidth = inner end
  end
  f.equipped:SetWidth(inner)
  f.yourBid:SetWidth(inner)
  f.yourBid.place:SetWidth(inner - 80) f.yourBid.place.sepgpWidth = inner - 80
  f.listSep:SetWidth(fw - 2)
  -- the award box spans the window (docked: wider, so it can be shorter)
  if f.awardSection then
    f.awardSection.w = inner
    f.awardSection:SetWidth(inner)
    if f.awardSection:IsShown() and sepgp.LayoutAwardSection then sepgp:LayoutAwardSection() end
  end
  for _, row in ipairs(f.listRows) do row:SetWidth(inner) end
  local bw = math.max(BW, math.floor((inner - 4 * GAP) / 5))
  f.buttonBar:SetWidth(5 * bw + 4 * GAP)
  for i, b in ipairs(f.bidButtons) do
    -- (the last one takes what rounding left: the switch ends at the edge)
    b:SetWidth(i == 5 and math.max(bw, inner - 4 * (bw + GAP)) or bw)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f.buttonBar, "TOPLEFT", (i - 1) * (bw + GAP), 0)
  end
end

-- Anchors the header, item and bid buttons for "normal" (Normal and Compact,
-- and the master looter's award box) or "slim" (the one-bar style).
local function anchorMode(f, mode)
  local slim = mode == "slim"
  f.mode = mode
  f:SetWidth(slim and SLIM_W or W)
  -- Slim's name and status are one line each and end in "..." if longer
  f.itemName.sepgpTruncates = slim or nil
  f.slimInfo.sepgpTruncates = true
  if slim then f.title:Hide() f.subTitle:Hide() f.headLine:Hide() f.gpText:Hide()
  else f.title:Show() f.subTitle:Show() f.headLine:Show() f.gpText:Show() f.slimInfo:Hide() end
  f.closeBtn:ClearAllPoints()
  if f.blzBar and not slim then
    f.blzBar:Show()
    if f.blzBar.metal then f.blzBar.metal:Show() end
    S().BlizzBarClose(f.closeBtn, f.blzBar)
  else
    if f.blzBar then
      f.blzBar:Hide() if f.blzBar.metal then f.blzBar.metal:Hide() end
      f.closeBtn:SetWidth(30) f.closeBtn:SetHeight(30)
      if f.closeBtn.blzMetal then f.closeBtn.blzMetal:Show() end
    end
    f.closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", S().Blizz() and -4 or -6, slim and (S().Blizz() and -7 or -9) or (S().Blizz() and -4 or -6))
  end
  f.timerFill:ClearAllPoints()
  local bz = S().Blizz()
  f.timerFill:FitTo(f, bz and (slim and 20 or 2 * PAD) or 2)
  if slim then
    f.timerFill:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", bz and 10 or 1, bz and 10 or 1)
    f.timerFill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", bz and -10 or -1, bz and 10 or 1)
  elseif bz then
    f.timerFill:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -36)
    f.timerFill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -36)
  else
    f.timerFill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
    f.timerFill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  end
  local iconS = slim and 28 or 38
  f.iconFrame:SetWidth(iconS) f.iconFrame:SetHeight(iconS)
  f.iconFrame:ClearAllPoints()
  f.iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, slim and -6 or -42)
  f.itemName:ClearAllPoints()
  f.itemSub:ClearAllPoints()
  f.itemBtn:ClearAllPoints()
  if slim then
    f.itemName:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 36, -7)
    f.itemName:SetWidth(SLIM_NAME) f.itemName:SetHeight(13)
    f.itemSub:Hide()
    f.slimInfo:ClearAllPoints()
    f.slimInfo:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 36, -22)
    f.itemBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -6)
    f.itemBtn:SetWidth(36 + SLIM_NAME) f.itemBtn:SetHeight(28)
  else
    f.itemName:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 46, -42)
    f.itemName:SetWidth(INNER - 46) f.itemName:SetHeight(28)
    f.itemSub:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 46, -70)
    f.itemSub:Show()
    f.itemBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -42)
    f.itemBtn:SetWidth(INNER) f.itemBtn:SetHeight(38)
  end
  -- the bid buttons: keyword over cost, or side by side in the bar
  local bw, bh = slim and SLIM_BW or BW, slim and 26 or 34
  -- (Normal: the switch spans the window, as setWidth makes it)
  if not slim then bw = math.max(BW, math.floor(((f.fw or W) - 2 * PAD - 4 * GAP) / 5)) end
  f.buttonBar:SetWidth(5 * bw + 4 * GAP) f.buttonBar:SetHeight(bh)
  for i, b in ipairs(f.bidButtons) do
    b:SetWidth((i == 5 and not slim) and math.max(bw, (f.fw or W) - 2 * PAD - 4 * (bw + GAP)) or bw) b:SetHeight(bh)
    if slim then
      b.label:SetWidth(bw * 0.6) b.cost:SetWidth(bw * 0.4 - 6)
      b.label:SetJustifyH("LEFT") b.cost:SetJustifyH("RIGHT")
    else
      b.label:SetWidth(bw - 6) b.cost:SetWidth(bw - 6)
      b.label:SetJustifyH("CENTER") b.cost:SetJustifyH("CENTER")
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f.buttonBar, "TOPLEFT", (i - 1) * (bw + GAP), 0)
    b.label:ClearAllPoints() b.cost:ClearAllPoints()
    if slim then
      b.label:SetPoint("LEFT", b, "LEFT", 6, 0)
      b.cost:SetPoint("RIGHT", b, "RIGHT", -5, 0)
    else
      b.label:SetPoint("TOP", b, "TOP", 0, -4)
      b.cost:SetPoint("BOTTOM", b, "BOTTOM", 0, 4)
    end
  end
  if slim then
    f.prioText:Hide() f.historyText:Hide() f.equipped:Hide() f.prText:Hide() f.standText:Hide()
    f.yourBid:Hide() f.listSep:Hide() f.statusText:Hide()
    for _, row in ipairs(f.listRows) do row:Hide() end
    f.buttonBar:ClearAllPoints()
    f.buttonBar:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 36 + SLIM_NAME + 8, -9)
  else
    f.statusText:Show()
    setWidth(f, f.fw or W)
  end
end

-- The Blizzard look: the game's group loot roll frame. One item: its icon
-- in a slot, its name in its colour on the name plate, a line under it (the
-- costs, then your bid and place), the five bid buttons in a row and the
-- countdown along the bottom, in the gold border with the dragon over its
-- left side. Bidding again changes your bid; PASS closes it.
local ROLL_W, ROLL_H = 300, 124
-- (ForeverUI: everything this much lower, under the close button)
local function drop() return S().Forever() and 14 or 0 end
-- (the game's gold border, a size smaller than its own: sharper)
local ROLL_BD = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = true, tileSize = 32, edgeSize = 24,
  insets = { left = 8, right = 8, top = 8, bottom = 8 },
}
-- a sunken box drawn on the window itself (its texts lie on the window: a
-- frame would cover them), with a frame for its edge only. top: how far the
-- shadow under its top edge reaches
local function sunkBox(f, top)
  local rim = CreateFrame("Frame", nil, f)
  rim.blzSkip = true
  S().forever.Border(rim, ROLL_W - 24)
  local parts = { rim }
  local function shade(layer, p1, p2, w, h)
    local t = f:CreateTexture(nil, layer)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    -- (x, y from the corner, inside the edge)
    local function at(p) t:SetPoint(p, rim, p, string.find(p, "LEFT") and 3 or -3, string.find(p, "TOP") and -3 or 3) end
    at(p1) at(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    table.insert(parts, t)
    return t
  end
  shade("BORDER", "TOPLEFT", "BOTTOMRIGHT"):SetVertexColor(0, 0, 0, 0.72)
  shade("ARTWORK", "TOPLEFT", "TOPRIGHT", nil, top):SetGradientAlpha("VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.95)
  shade("ARTWORK", "TOPLEFT", "BOTTOMLEFT", 18):SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0.85, 0, 0, 0, 0)
  shade("ARTWORK", "BOTTOMLEFT", "BOTTOMRIGHT", nil, 10):SetGradientAlpha("VERTICAL", 0, 0, 0, 0.45, 0, 0, 0, 0)
  shade("ARTWORK", "TOPRIGHT", "BOTTOMRIGHT", 10):SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, 0.4)
  -- the light its bottom and right edges catch
  shade("ARTWORK", "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1):SetVertexColor(1, 1, 1, 0.16)
  shade("ARTWORK", "TOPRIGHT", "BOTTOMRIGHT", 1):SetVertexColor(1, 1, 1, 0.12)
  local box = { rim = rim, parts = parts }
  function box:Place(y1, y2)
    rim:ClearAllPoints()
    rim:SetPoint("TOPLEFT", f, "TOPLEFT", 12, y1) rim:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -12, y2)
  end
  function box:Show() for _, t in ipairs(parts) do t:Show() end self.shown = true end
  function box:Hide() for _, t in ipairs(parts) do t:Hide() end self.shown = nil end
  box:Hide()
  return box
end
local function rollArt(f)
  if f.roll then return f.roll end
  local r = {}
  local holder = CreateFrame("Frame", nil, f)
  holder.blzSkip = true
  holder:SetAllPoints(f)
  if holder.SetFrameLevel then holder:SetFrameLevel((f.iconFrame:GetFrameLevel() or 1) + 1) end
  r.holder = holder
  local FU = S().Forever() and S().forever
  local dragon = holder:CreateTexture(nil, "OVERLAY")
  if FU and FU.Has("drake") then
    -- ForeverUI's winged dragon, turned over: its back along the icon's
    -- left side, its head over it, its tail behind the first bid button
    FU.Set(dragon, "drake", true)
    dragon:SetDrawLayer("ARTWORK")
    dragon:SetWidth(97) dragon:SetHeight(90)
    dragon:SetPoint("TOPLEFT", f, "TOPLEFT", -21, 6 - drop())
  else
    dragon:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Gold-Dragon")
    -- (a little smaller than the game's, square as drawn: our window is
    -- taller, and at full size its tail lay across the bid buttons)
    -- (its claw clear of the bid buttons, which are drawn over it)
    dragon:SetWidth(96) dragon:SetHeight(96)
    -- (its body just outside the border's left edge, not crossed by it)
    dragon:SetPoint("TOPLEFT", f, "TOPLEFT", -30, 14 - drop())
  end
  r.dragon = dragon
  local slot = holder:CreateTexture(nil, "OVERLAY")
  slot:SetTexture(S().SlotArt())
  slot:SetWidth(66) slot:SetHeight(66)
  slot:SetPoint("CENTER", f.iconFrame, "CENTER", 0, 0)
  r.slot = slot
  -- (in three: its ends as drawn, only the middle stretched, so the
  -- rounded left end still tucks under the icon)
  local pl, pm, pr = f:CreateTexture(nil, "BORDER"), f:CreateTexture(nil, "BORDER"), f:CreateTexture(nil, "BORDER")
  for _, t in ipairs({ pl, pm, pr }) do t:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame") t:SetHeight(62) end
  pl:SetTexCoord(0, 0.6, 0, 1) pl:SetWidth(77)
  pl:SetPoint("LEFT", f.iconFrame, "RIGHT", -10, 0)
  pr:SetTexCoord(0.7, 1, 0, 1) pr:SetWidth(38)
  -- (level with the left end: on the icon's middle, not the window's)
  -- (the icon: 40 square, 18 down: its middle 38 down, the plate's top 7)
  pr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -7)
  pm:SetTexCoord(0.6, 0.7, 0, 1)
  pm:SetPoint("LEFT", pl, "RIGHT", 0, 0) pm:SetPoint("RIGHT", pr, "LEFT", 0, 0)
  -- (ForeverUI: two sunken boxes as the loot window's list, dark, with a
  -- shadow inside: the item in one, the bids in the other)
  if FU then
    for _, t in ipairs({ pl, pm, pr }) do t:Hide() end
    r.itemBox, r.bidBox = sunkBox(f, 20), sunkBox(f, 16)
    r.itemBox:Place(-11 - drop(), -66 - drop())
    local rar = S().text(holder, "GameFontHighlightSmall", 1, 1, 1, "RIGHT")
    rar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -18 - drop())
    r.rarity = rar
    pl, pm, pr = r.itemBox, nil, nil
  end
  local plate = { parts = { pl, pm, pr } }
  function plate:Show() for _, t in ipairs(self.parts) do t:Show() end end
  function plate:Hide() for _, t in ipairs(self.parts) do t:Hide() end end
  r.plate = plate
  -- the countdown's frame: the game's skill bar border
  -- (ForeverUI: the bar has its cast bar's own)
  if not f.timerFill.castFrame then
    local rim = holder:CreateTexture(nil, "OVERLAY")
    rim:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    rim:SetPoint("TOPLEFT", f.timerFill, "TOPLEFT", -5, 7)
    rim:SetPoint("BOTTOMRIGHT", f.timerFill, "BOTTOMRIGHT", 5, -7)
    r.rim = rim
  end
  local secs = S().text(holder, "GameFontHighlightSmall", 1, 1, 1, "CENTER")
  secs:SetPoint("CENTER", f.timerFill, "CENTER", 0, 0)
  secs.SetTextColor = function() end
  r.secs = secs
  -- the bids so far: how many, and who leads (between the buttons and the bar)
  local bids = S().text(holder, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "CENTER")
  bids:SetPoint("TOP", f, "TOP", 0, -116)
  bids:SetWidth(ROLL_W - 44) bids:SetHeight(12)
  bids.sepgpTruncates = true
  r.bids = bids
  f.roll = r
  return r
end
local function rollOn(f, on)
  local r = rollArt(f)
  if (f.rollShown and true or false) == (on and true or false) then return end
  f.rollShown = on and true or nil
  for _, t in pairs({ r.dragon, r.slot, r.plate, r.rim, r.secs, r.rarity }) do if on then t:Show() else t:Hide() end end
  if not on then
    r.bids:Hide()
    if r.bidBox then r.bidBox:Hide() end
    for _, row in ipairs(r.bidRows or {}) do row.l:Hide() row.r:Hide() row.bg:Hide() end
  end
  -- (the ForeverUI look: its bronze frame and stone stay, the dragon over it)
  if S().Forever() then
    if f.blzBar and f.blzBar.metal then if on then f.blzBar.metal:Hide() else f.blzBar.metal:Show() end end
    return
  end
  f.blzStoneOff = on and true or nil
  if on then
    f:SetBackdrop(ROLL_BD)
    if f.blzSetBorder then f:blzSetBorder(1, 1, 1, 1) else f:SetBackdropBorderColor(1, 1, 1, 1) end
    f:SetBackdropColor(1, 1, 1, 1)
    if f.blzRim then f.blzRim:Hide() end
    -- (no iron frame or title band inside the gold border: hidden even
    -- while the window itself is, when the band's OnHide doesn't run)
    if f.blzMetal then f.blzMetal:Hide() end
    if f.blzBar and f.blzBar.metal then f.blzBar.metal:Hide() end
  else
    if f.blzMetal then f.blzMetal:Show() end
    f:SetBackdrop(S().BLZ_SOLID)
    f:SetBackdropColor(0.11, 0.1, 0.09, 1)
    if f.blzRim then f.blzRim:Show() end
  end
  if f.blzTile then f.blzTile() end
end
local function anchorRoll(f)
  f.mode = "roll"
  f:SetWidth(ROLL_W)
  f.title:Hide() f.subTitle:Hide() f.headLine:Hide() f.gpText:Hide() f.itemSub:Hide()
  f.minBtn:Hide() f.closeBtn:Hide()
  -- the seconds on the bar, in white (the countdown writes to f.timerText)
  local r = rollArt(f)
  if f.timerText ~= r.secs then
    f.headTimer = f.timerText
    f.headTimer:Hide()
    r.secs:SetText(f.headTimer:GetText() or "")
    f.timerText = r.secs
  end
  if f.blzBar then f.blzBar:Hide() end
  -- (ForeverUI: its close button in the corner, as the loot window's. It
  -- only hides the window: a bid stands)
  if S().Forever() then
    f.closeBtn:ClearAllPoints()
    f.closeBtn:SetPoint("CENTER", f, "TOPRIGHT", -12, -13)
    f.closeBtn:SetWidth(18) f.closeBtn:SetHeight(18)
    f.closeBtn:Show()
  end
  f.prioText:Hide() f.historyText:Hide() f.equipped:Hide() f.prText:Hide() f.standText:Hide()
  f.yourBid:Hide() f.listSep:Hide() f.statusText:Hide()
  for _, row in ipairs(f.listRows) do row:Hide() end
  f.iconFrame:SetWidth(40) f.iconFrame:SetHeight(40)
  f.iconFrame:ClearAllPoints()
  f.iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -18 - drop())
  -- (the name and the line under it, together centred on the icon)
  f.itemName:ClearAllPoints()
  f.itemName:SetPoint("BOTTOMLEFT", f.iconFrame, "RIGHT", 10, 1)
  f.itemName:SetWidth(ROLL_W - 98) f.itemName:SetHeight(14)
  f.itemName.sepgpTruncates = true
  if f.itemName.SetJustifyV then f.itemName:SetJustifyV("BOTTOM") end
  f.slimInfo:ClearAllPoints()
  f.slimInfo:SetPoint("TOPLEFT", f.iconFrame, "RIGHT", 10, -3)
  f.slimInfo:SetWidth(ROLL_W - 98) f.slimInfo:SetHeight(12)
  f.slimInfo.sepgpTruncates = true
  f.slimInfo:Show()
  f.itemBtn:ClearAllPoints()
  f.itemBtn:SetPoint("TOPLEFT", f.iconFrame, "TOPLEFT", 0, 0)
  f.itemBtn:SetWidth(ROLL_W - 40) f.itemBtn:SetHeight(40)
  -- five across, a small gap between
  local inner, gap = ROLL_W - 40, 3
  local bw = math.floor((inner - 4 * gap) / 5)
  f.buttonBar:ClearAllPoints()
  f.buttonBar:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -70 - drop())
  f.buttonBar:SetWidth(inner) f.buttonBar:SetHeight(22)
  for i, b in ipairs(f.bidButtons) do
    b:SetWidth(i == 5 and (inner - 4 * (bw + gap)) or bw) b:SetHeight(22)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f.buttonBar, "TOPLEFT", (i - 1) * (bw + gap), 0)
    b.label:ClearAllPoints() b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetWidth(bw - 4) b.label:SetJustifyH("CENTER")
    b.cost:Hide()
  end
  f.buttonBar:Show()
  -- (the dragon well above the window's own border, which it lies over;
  -- the buttons above the dragon's claw. Set each time: a window's levels
  -- can be reset when it is raised)
  if r.holder.SetFrameLevel and f.GetFrameLevel then
    local lv = (f:GetFrameLevel() or 1) + 10
    -- (over ForeverUI's bronze frame, which stays)
    if S().Forever() and f.blzMetal and f.blzMetal.GetFrameLevel then lv = math.max(lv, (f.blzMetal:GetFrameLevel() or 0) + 1) end
    r.holder:SetFrameLevel(lv)
    f.buttonBar:SetFrameLevel(lv + 1)
    for _, b in ipairs(f.bidButtons) do b:SetFrameLevel(lv + 2) end
    f.closeBtn:SetFrameLevel(lv + 2)
  end
  f.timerFill:ClearAllPoints()
  f.timerFill:SetHeight(10)
  f.timerFill:FitTo(f, 50)
  -- (under the buttons, where it stays: the bids list grows below it)
  f.timerFill:SetPoint("TOPLEFT", f, "TOPLEFT", 25, -98 - drop())
  f.timerFill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -25, -98 - drop())
  rollOn(f, true)
end
-- what the line under the name says, and the buttons: yours held down
local function layoutRoll(f)
  local txt
  if f.closed then
    txt = f.currentBid and ("Your bid: " .. f.currentBid .. " · bidding closed") or "Bidding closed"
  elseif f.currentBid then
    local c = SPEC[f.currentBid] or SPEC.PASS
    txt = string.format("Your bid: |cff%s%s|r · %s", c.hex, f.currentBid, f.placeText or "")
  else
    txt = f.costText or ""
  end
  f.slimInfo:SetText(txt)
  -- (ForeverUI: the item's rarity, in its colour)
  if f.roll and f.roll.rarity then
    local c = f.itemColor or { r = 1, g = 1, b = 1 }
    f.roll.rarity:SetTextColor(c.r, c.g, c.b)
    f.roll.rarity:SetText(f.itemQuality and getglobal("ITEM_QUALITY" .. f.itemQuality .. "_DESC") or "")
  end
  for _, b in ipairs(f.bidButtons) do
    local on = f.currentBid == b.keyword
    b.pressLock = on or nil
    if on then b.blzUp:Hide() b.blzDown:Show() else b.blzDown:Hide() b.blzUp:Show() end
    if on and b.LockHighlight then b:LockHighlight() elseif b.UnlockHighlight then b:UnlockHighlight() end
    b:SetAlpha(f.closed and 0.5 or 1)
    if f.closed then b:Disable() else b:Enable() end
  end
  -- the bids so far: how many and who leads, then each bidder with their
  -- bid (in winning order: MS, FLEX, OS by PR; TM rolls), as the master
  -- looter has them
  local rows = {}
  local me = UnitName("player")
  for _, g in ipairs({ { "bids_main", "MS", true }, { "bids_flex", "FLEX", true }, { "bids_off", "OS", true }, { "bids_tm", "TM" } }) do
    local list = {}
    for _, e in ipairs(sepgp[g[1]] or {}) do table.insert(list, e) end
    if g[3] and sepgp.bidSort then table.sort(list, sepgp.bidSort) end
    for _, e in ipairs(list) do table.insert(rows, { e = e, spec = g[2], pr = g[3] }) end
  end
  local n = table.getn(rows)
  local h = ROLL_H + drop()
  local r = f.roll
  -- (the rows' top: a little lower inside the bids' box)
  local y0 = (r and r.bidBox) and 136 + drop() or 130
  if r then
    r.bidRows = r.bidRows or {}
    local MAXR = 8
    local shown = math.min(n, MAXR)
    for i = 1, math.max(shown, table.getn(r.bidRows)) do
      local row = r.bidRows[i]
      if i <= shown and not row then
        row = {}
        -- (every other row a little lighter; the winner's in gold)
        row.bg = r.holder:CreateTexture(nil, "BACKGROUND")
        row.bg:SetTexture(1, 1, 1, 1)
        row.bg:SetHeight(13)
        row.l = S().text(r.holder, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
        row.l:SetWidth(ROLL_W - 160) row.l:SetHeight(12)
        row.l.sepgpTruncates = true
        row.r = S().text(r.holder, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "RIGHT")
        row.r:SetWidth(110) row.r:SetHeight(12)
        r.bidRows[i] = row
      end
      if row then
        if i <= shown then
          local x = rows[i]
          local e = x.e
          local c = SPEC[x.spec] or SPEC.PASS
          row.l:ClearAllPoints() row.r:ClearAllPoints() row.bg:ClearAllPoints()
          row.l:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -y0 - (i - 1) * 13)
          row.r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -26, -y0 - (i - 1) * 13)
          row.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -y0 - (i - 1) * 13 + 1)
          row.bg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -22, -y0 - (i - 1) * 13 + 1)
          -- the winner: the first in line for each copy (TM rolls: not known yet)
          local wins = x.pr and i <= (f.copies or 1) and not (i == MAXR and n > MAXR)
          if wins then row.bg:SetVertexColor(1, 0.82, 0, 0.16)
          elseif math.mod(i, 2) == 0 then row.bg:SetVertexColor(1, 1, 1, 0.06)
          else row.bg:SetVertexColor(1, 1, 1, 0) end
          row.bg:Show()
          if i == MAXR and n > MAXR then
            row.l:SetText(string.format("|cffa8a8a8+%d more|r", n - MAXR + 1)) row.r:SetText("")
          else
            row.l:SetText(string.format("|cff%s%s|r  |cff%s%s|r%s", classHex(e[2]), e[1] or "?", c.hex, x.spec,
              (e[1] == me) and " |cffa8a8a8(you)|r" or ""))
            local prText = x.pr and string.format("PR %.2f", tonumber(e[5]) or 0) or "roll"
            row.r:SetText(wins and ("|cffffd100" .. (f.closed and "Winner" or "Winning") .. "|r  ·  " .. prText) or prText)
          end
          row.l:Show() row.r:Show()
        else
          row.l:Hide() row.r:Hide() row.bg:Hide()
        end
      end
    end
    if n > 0 then
      local lead = rows[1].pr and rows[1] or nil
      local who = ""
      if lead then
        local c = SPEC[lead.spec] or SPEC.PASS
        who = string.format("  ·  Leading: |cff%s%s|r |cff%s%s|r", classHex(lead.e[2]), lead.e[1], c.hex, lead.spec)
      end
      r.bids:SetText(string.format("|cffffd100%d bid%s|r%s", n, n == 1 and "" or "s", who))
      r.bids:Show()
      -- (the bids line at 116, the rows from 130, 13 apart, then the border)
      h = y0 + shown * 13 + 14
      if r.bidBox then
        h = h + 5
        r.bids:SetPoint("TOP", f, "TOP", 0, -121 - drop())
        r.bidBox:Place(-114 - drop(), -(y0 + shown * 13 + 7))
        r.bidBox:Show()
      end
    else
      r.bids:Hide()
      if r.bidBox then r.bidBox:Hide() end
    end
  end
  f:SetHeight(h)
  f.contentH, f.dockFilled = h, nil
end

-- The award box docked in a chat panel: the header is one row (a small icon,
-- the item's name, the close button) so the box is short and can be bigger
-- in the panel. off: the usual header again.
local function tightHeader(f, on)
  if (f.tightHead and true or false) == (on and true or false) then return end
  if not on then f.tightHead = nil anchorMode(f, f.mode or "normal") return end
  f.tightHead = true
  f.title:Hide() f.subTitle:Hide() f.headLine:Hide() f.gpText:Hide() f.itemSub:Hide()
  f.iconFrame:SetWidth(24) f.iconFrame:SetHeight(24)
  f.iconFrame:ClearAllPoints()
  f.iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -6)
  f.itemName:ClearAllPoints()
  f.itemName:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 32, -6)
  f.itemName:SetHeight(24)
  f.itemName:SetWidth((f.fw or W) - 2 * PAD - 60)
  f.itemName.sepgpTruncates = true
  f.itemBtn:ClearAllPoints()
  f.itemBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -6)
  f.itemBtn:SetWidth((f.fw or W) - 2 * PAD - 30) f.itemBtn:SetHeight(24)
end

-- the bid buttons: your bid lit in its colour; greyed out once bidding closes
local function paintButtons(f)
  for _, b in ipairs(f.bidButtons) do
    local c = SPEC[b.keyword]
    local was = b.bgc
    local on = f.currentBid == b.keyword
    if on then b.bgc = { c.r * 0.34, c.g * 0.34, c.b * 0.34 }
    else b.bgc = { c.r * 0.14, c.g * 0.14, c.b * 0.14 } end
    -- every edge in its colour; the chosen one's brighter, on top of its
    -- neighbours'
    if on then b:SetBackdropBorderColor(0.5 + c.r * 0.5, 0.5 + c.g * 0.5, 0.5 + c.b * 0.5, 1)
    else b:SetBackdropBorderColor(c.r * 0.8, c.g * 0.8, c.b * 0.8, 1) end
    if b.SetFrameLevel and f.buttonBar.GetFrameLevel then
      b:SetFrameLevel(f.buttonBar:GetFrameLevel() + (on and 2 or 1))
    end
    -- (its fill eases in or out)
    if sepgp_ui and sepgp_ui.FadeBg and was and (was[1] ~= b.bgc[1] or was[2] ~= b.bgc[2]) then
      b.curBg = was
      sepgp_ui.FadeBg(b, b.bgc, 0.2)
    else
      b:SetBackdropColor(b.bgc[1], b.bgc[2], b.bgc[3], 1)
    end
    b:SetAlpha(f.closed and 0.4 or 1)
    -- Slim has no room for "GP" (the line under the item says it) or "withdraw"
    local cost = b.costFull or ""
    if f.mode == "slim" then cost = (b.keyword == "PASS") and "" or string.gsub(cost, " GP$", "") end
    b.cost:SetText(cost)
  end
end

-- Slim: one bar. Your bid and place (or the costs) under the item name; the
-- buttons stay, so a click on another one changes your bid.
local function layoutSlim(f)
  local txt
  if f.closed then
    txt = f.currentBid and ("Bid " .. f.currentBid .. " · closed") or "Bidding closed"
  elseif f.currentBid then
    local c = SPEC[f.currentBid] or SPEC.PASS
    txt = string.format("|cff%s%s|r · %s", c.hex, f.currentBid, f.placeText or "")
  else
    txt = f.costText or ""
  end
  f.slimInfo:SetText(txt)
  f.slimInfo:Show()
  f.buttonBar:Show()
  f:SetHeight(SLIM_H)
  f.contentH, f.dockFilled = SLIM_H, nil
end

-- Puts every part in place from the top down and sizes the window.
-- Call after anything that shows/hides a part (UpdateBidPopupList does).
function sepgp:LayoutBidPopup()
  local f = sepgp_bid_popup
  if not f then return end
  local award = f.awardSection and f.awardSection:IsShown()
  local style = shownStyle(f)
  -- the master looter's award box needs the full window
  local mode = (style == "slim" and not award) and "slim" or "normal"
  -- the Blizzard look: the game's roll frame (the award box: the window)
  if S().Blizz() and not award then mode = "roll" end
  local was = f.mode
  if mode == "roll" then
    if was ~= "roll" then anchorRoll(f) end
    paintButtons(f)
    layoutRoll(f)
    if was ~= mode then self:PlaceBidPopup() end
    return
  end
  if was == "roll" then
    rollOn(f, false)
    f.closeBtn:Show() f.itemName:SetWidth(INNER - 46)
    if f.headTimer then
      f.headTimer:SetText(f.timerText:GetText() or "")
      f.timerText:SetText("")
      f.timerText = f.headTimer
      f.timerText:Show()
      f.headTimer = nil
    end
    for _, b in ipairs(f.bidButtons) do b.cost:Show() b.pressLock = nil b:Enable() if b.UnlockHighlight then b:UnlockHighlight() end end
    f.timerFill:SetHeight(8)
  end
  if was ~= mode then f.tightHead = nil anchorMode(f, mode) end
  local tight = award and f.docked and mode == "normal"
  tightHeader(f, tight)
  paintButtons(f)
  -- + / -: only where folding makes sense (not with the award box)
  if award then f.minBtn:Hide() else f.minBtn:Show() end
  f.minBtn.text:SetText(mode == "slim" and "+" or "-")
  if mode == "slim" then
    layoutSlim(f)
    if was ~= mode or (f.docked and math.abs((f.dockFitH or 0) - SLIM_H) > 1) then self:PlaceBidPopup() end
    return
  end
  local compact = style == "compact" or tight
  local y = tight and 36 or 104
  local function place(frame, h, gap)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    frame:Show()
    y = y + h + (gap or 8)
  end
  -- info lines under the costs; a line that wraps takes the room it needs
  local function lineH(fs) return sepgp_textHeight(fs, 12) end
  -- Compact leaves out the info lines and the bid list
  -- and each line can be turned off (Settings > Bid window)
  local function info(fs, key, h)
    if not compact and pref(key) ~= false and (fs.text or fs):GetText() and (fs.text or fs):GetText() ~= "" then
      place(fs, h or lineH(fs), 2)
    else fs:Hide() end
  end
  y = y - 2
  info(f.prioText, "infoPrio") info(f.historyText, "infoHistory") info(f.equipped, "infoWorn", 12) info(f.prText, "infoPR")
  info(f.standText, "infoStand")
  y = y + 2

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
  -- the award box has its own ranked board, so the bid list steps aside
  local n = (compact or award) and 0 or (f.listRowCount or 0)
  if n == 0 then f.listSep:Hide() end
  for i = 1, n do
    local row = f.listRows[i]
    local h = row.isHead and GROUP_H or ROW_H
    row:SetHeight(h)
    place(row, h, 1)
  end
  for i = n + 1, table.getn(f.listRows) do f.listRows[i]:Hide() end

  y = y + 4
  if (compact and not award) or (award and f.docked) then
    f.statusText:Hide()
    y = y + PAD - 4
  else
    f.statusText:ClearAllPoints()
    f.statusText:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    f.statusText:Show()
    y = y + 12 + PAD
  end
  f:SetHeight(y)
  f.contentH, f.dockFilled = y, nil
  -- docked: fits the dock again when it grows or shrinks (bids coming in)
  if was ~= mode or (f.docked and math.abs((f.dockFitH or 0) - y) > 1) then self:PlaceBidPopup() end
end

-- Where the bid window docks: { anchor = a frame, x, y = the dock's bottom
-- left corner from the anchor's, w, h } (UIParent's units); nil when it
-- isn't docked or nothing to dock in was found.
--   right / left  pfUI's chat panel on that side, above pfUI's info bar in
--                 it. Placed by anchoring to the panel: that works when
--                 pfUI hides it (no chat in it, a meter like DPSMate there),
--                 and a hidden frame can't say where it is. With no chat
--                 panel at all: above pfUI's info bar on that side.
--   (custom, an own spot from older versions, is gone: it floats)
local function ratio(f)
  return (f.GetEffectiveScale and f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
end
local function sized(f)
  return type(f) == "table" and f.GetWidth and (f:GetWidth() or 0) >= 40 and f
end
function sepgp:BidDockArea()
  local where = pref("bidDock")
  if (where ~= "right" and where ~= "left") or type(pfUI) ~= "table" then return nil end
  local chat = sized(type(pfUI.chat) == "table" and pfUI.chat[where])
    or sized(getglobal(where == "right" and "pfChatRight" or "pfChatLeft"))
  local bar = sized(type(pfUI.panel) == "table" and pfUI.panel[where])
    or sized(getglobal(where == "right" and "pfPanelRight" or "pfPanelLeft"))
  local barH = 0
  if bar and bar:IsShown() then barH = (bar:GetHeight() or 0) * ratio(bar) + 3 end
  if chat then
    local k = ratio(chat)
    local w, h = (chat:GetWidth() or 0) * k, (chat:GetHeight() or 0) * k - barH
    if h < 30 then h = 180 end
    return { anchor = chat, x = 0, y = barH, w = w, h = h }
  end
  if bar then
    return { anchor = bar, x = 0, y = barH, w = (bar:GetWidth() or 0) * ratio(bar), h = 180 }
  end
  return nil
end
-- (older name)
function sepgp:BidDockPanel()
  return self:BidDockArea() and true or nil
end

-- forget where it was dragged to
function sepgp:ResetBidPopupPlace()
  if sepgp_bid_popup then sepgp_bid_popup.freePoint = nil end
  local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
  if st then st.bidPos = nil st.rollPos = nil st.bidDockShift = nil end
  if sepgp_rollPopup and sepgp_rollPopup.frame then
    local rf = sepgp_rollPopup.frame
    rf:ClearAllPoints()
    rf:SetPoint("TOP", UIParent, "TOP", 0, -260)
  end
  self:PlaceBidPopup()
end

-- Scale and place the bid window: docked (a share of the dock's width, at
-- its bottom or top), or where you last dragged it.
function sepgp:PlaceBidPopup()
  local f = sepgp_bid_popup
  if not f then return end
  if f.placing then return end
  local scale = sepgp_ui and sepgp_ui.ScaleOf and sepgp_ui:ScaleOf("popup") or 1
  local a = self:BidDockArea()
  if sepgp_anim then sepgp_anim:Stop(f, "slide") end
  local normal = f.mode ~= "slim" and f.mode ~= "roll"
  -- a new width changes how the text wraps: lay out again, no re-placing
  local function widen(fw)
    if not normal or math.abs((f.fw or W) - fw) < 1 then return end
    f.placing = true
    setWidth(f, fw)
    self:LayoutBidPopup()
    f.placing = nil
  end
  f:ClearAllPoints()
  f.docked = a and true or nil
  if a then
    -- its share of the dock's width, never taller than the dock: small
    -- enough for the height, then (Normal, Compact) stretched to the width
    local share = tonumber(pref("bidDockSize")) or 1
    if share < 0.3 or share > 1 then share = 1 end
    local want = a.w * share - 4
    for _ = 1, 3 do
      local fw = normal and W or (f:GetWidth() or W)
      local fh = (f.dockFilled and f.contentH) or f:GetHeight() or 200
      scale = 1
      if fw > 0 and a.w > 8 then scale = want / fw end
      if fh > 0 and a.h > 8 then scale = math.min(scale, (a.h - 4) / fh) end
      scale = math.max(0.3, math.min(2, scale))
      if not normal or a.w <= 8 then break end
      local target = math.max(W, want / scale)
      if math.abs((f.fw or W) - target) < 1 then break end
      widen(target)
    end
    f:SetScale(scale)
    f.dockFitH = (f.dockFilled and f.contentH) or f:GetHeight() or 200
    f.contentH = f.dockFitH
    -- the whole dock: as tall as it is (what's inside stays at the top)
    if normal and a.h > 8 then
      f:SetHeight(math.max(f.dockFitH, (a.h - 4) / scale))
      f.dockFilled = true
    end
    -- (moved by dragging: kept per dock)
    local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
    local sh = pref("bidDockLock") == false and st and type(st.bidDockShift) == "table" and st.bidDockShift[pref("bidDock")]
    local dx, dy = 0, 0
    if type(sh) == "table" then dx, dy = tonumber(sh[1]) or 0, tonumber(sh[2]) or 0 end
    local x = a.x + a.w / 2 + dx
    if pref("bidDockAlign") == "top" then
      f:SetPoint("TOP", a.anchor, "BOTTOMLEFT", x / scale, (a.y + a.h - 2 + dy) / scale)
    else
      f:SetPoint("BOTTOM", a.anchor, "BOTTOMLEFT", x / scale, (a.y + 2 + dy) / scale)
    end
    f.docked = true
  else
    widen(W)
    f:SetScale(scale)
    if f.dockFilled and f.contentH then f:SetHeight(f.contentH) end
    f.dockFilled = nil
    local p = f.freePoint or savedPlace("bidPos")
    f.freePoint = p
    if p then f:SetPoint(p[1], p[2], p[3], p[4], p[5])
    else f:SetPoint("TOP", UIParent, "TOP", 0, -260) end
    f.docked = nil
  end
  -- a new scale: its texts set again, or they'd be cut off
  local k = f:GetEffectiveScale()
  if (not f.textScale or math.abs(f.textScale - k) > 0.001) and sepgp_ui and sepgp_ui.ResetTexts then
    sepgp_ui:ResetTexts(f)
  end
  f.textScale = k
  -- and again a couple of frames later, at the size drawn
  if f.resetter then f.resetter.left = 2 f.resetter:Show() end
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
    f.placeText = txt
  end

  f.standText:SetText(self:StandText(f) or "")

  -- hint line at the bottom
  if f.awardSection and f.awardSection:IsShown() then
    f.statusText:SetText("Give to: pick who gets it. A bidder pays their bid once the game confirms it.")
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

-- Where you'd stand. Before you bid: "If you bid now: MS 2nd · FLEX 2nd ·
-- OS 1st" (green: you'd win). After a bid that isn't winning: how much EP
-- would put you past the one ahead, and a bid that would place you higher.
local GROUPS = { { "MS", "bids_main" }, { "FLEX", "bids_flex" }, { "OS", "bids_off" } }
function sepgp:StandPlaces()
  local name = me()
  local holder = self:epgpHolder(name)
  local ep, gp = self:get_ep_v3(holder), self:get_gp_v3(holder)
  if not (ep and gp) then return nil end
  local mine = { name, nil, ep, gp, ep / math.max(gp, sepgp.VARS.basegp, 1) }
  local before, out = 0, {}
  for _, g in ipairs(GROUPS) do
    local others = {}
    for _, e in ipairs(self[g[2]] or {}) do if e[1] ~= name then table.insert(others, e) end end
    table.sort(others, sepgp.bidSort)
    local rank, ahead = before + 1, nil
    for _, e in ipairs(others) do
      if sepgp.bidSort(e, mine) then rank = rank + 1 ahead = e end
    end
    out[g[1]] = { rank = rank, ahead = ahead }
    before = before + table.getn(others)
  end
  return out, mine
end

function sepgp:StandText(f)
  if f.closed or (f.awardSection and f.awardSection:IsShown()) then return nil end
  local places, mine = self:StandPlaces()
  if not places then return nil end
  local copies = f.copies or 1
  local function show(spec)
    local p = places[spec]
    local o = ordinal(p.rank)
    return string.format("%s %s", spec, p.rank <= copies and ("|cff7bd88f" .. o .. "|r") or o)
  end
  if not f.currentBid or f.changing then
    return "If you bid now: " .. show("MS") .. " · " .. show("FLEX") .. " · " .. show("OS")
  end
  local p = places[f.currentBid]
  if not p or p.rank <= copies then return nil end
  local parts = {}
  local a = p.ahead
  if a then
    -- EP that would lift your PR past theirs (and over the minimum EP)
    local need = math.floor((tonumber(a[5]) or 0) * mine[4]) + 1 - mine[3]
    local minep = tonumber(sepgp_minep) or 0
    if minep > 0 and mine[3] < minep and (tonumber(a[3]) or 0) >= minep then need = math.max(need, minep - mine[3]) end
    if need > 0 then table.insert(parts, string.format("%d more EP would put you ahead of %s", need, a[1])) end
  end
  for _, g in ipairs(GROUPS) do
    if g[1] == f.currentBid then break end
    if places[g[1]].rank < p.rank then
      table.insert(parts, string.format("%s would be %s", g[1], ordinal(places[g[1]].rank)))
      break
    end
  end
  return table.getn(parts) > 0 and table.concat(parts, " · ") or nil
end

function sepgp:ShowBidPopup(itemLink, itemName, gpCost, mlName)
  local f = self:CreateBidPopup()
  sepgp_bid_popup_ml = mlName
  f.itemLink = itemLink

  -- name, and the number of copies from a trailing " x2"
  local shown = (itemName and itemName ~= "") and itemName or "|cffff00ffUnknown Item|r"
  local _, _, cp = string.find(shown, " x(%d+)$")
  f.copies = tonumber(cp) or 1
  -- (the Blizzard look: the name without its brackets, as the game's roll frame)
  if S().Blizz() then shown = string.gsub(shown, "^%[(.-)%]", "%1") end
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
  f.itemQuality, f.itemColor = quality, qc
  -- the name in its colour (as the game's loot windows)
  if qc then f.itemName:SetTextColor(qc.r, qc.g, qc.b) else f.itemName:SetTextColor(0.75, 0.55, 1) end
  if qc then f.iconFrame:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
  else f.iconFrame:SetBackdropBorderColor(0.64, 0.21, 0.93, 1) end
  local typeText = iSub or iType or "Loot"
  if f.copies > 1 then typeText = typeText .. string.format("  ·  %d copies", f.copies) end
  f.wanted = sepgp_wishMod and sepgp_wishMod:OnBidItem(itemLink) or nil
  if f.wanted and pref("infoWish") ~= false then typeText = typeText .. "  ·  |cff7bd88fon your wishlist|r" end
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
  f.equipped.equippable = equippable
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
    f.costText = string.format("MS/FLEX |cffffd100%d|r  OS |cffffd100%d|r  TM |cffffd1000|r GP", gp, osgp)
    f.bidButtons[1].costFull = gp .. " GP"
    f.bidButtons[2].costFull = gp .. " GP"
    f.bidButtons[3].costFull = osgp .. " GP"
  else
    f.gpText:SetText("TM |cffffd1000 GP|r")
    f.costText = "TM |cffffd1000 GP|r"
    f.bidButtons[1].costFull = "GP"
    f.bidButtons[2].costFull = "GP"
    f.bidButtons[3].costFull = "GP"
  end
  f.prText:SetText(sepgp:PRAfterText(gp, osgp) or "")
  f.bidButtons[4].costFull = "0 GP"
  f.bidButtons[5].costFull = "withdraw"

  -- a new item: fresh state
  f.currentBid, f.changing, f.closed, f.placeText = nil, nil, nil, nil
  f.hideAt, f.passArmed, f.urgentOn = nil, nil, nil
  f.bidButtons[5].label:SetText("PASS")
  -- "Open as the Slim bar": folded until + is clicked
  f.override = (pref("bidMinimized") and bidStyle() ~= "slim") and "slim" or nil
  self:UpdateBidPopupList()
  if not f:IsShown() then
    self:PlaceBidPopup()
    -- Settings > Sounds: a sound as it pops up
    local snd = sepgp_anim and sepgp_anim:Pref("bidSound")
    if snd and snd ~= "off" and sepgp_fx then sepgp_fx:PlayWinSound(snd) end
  end
  local A = sepgp_anim
  if not A then f:Show() return end
  -- slides down from the top of the screen; the item's colour flashes on
  -- the icon and the window's border, then settles
  A:Open(f, -18, "bidflash")
  local q = qc or { r = 0.64, g = 0.21, b = 0.93 }
  f.iconFlash:SetVertexColor(q.r, q.g, q.b)
  A:Tween(f.iconFlash, "alpha", 0.8, 0, A:Dur("bidflash", 0.7), function(t, v) t:SetAlpha(v) end)
  if not A:Busy(f, "urgent") then
    paintEdge(f, edgeRest(), true)
    A:Tween(f, "border", { q.r, q.g, q.b }, edgeRest(), A:Dur("bidflash", 1.0), function(w, c) paintEdge(w, c) end)
  end
end

-- the last seconds of bidding: the window's border pulses red
function sepgp:SetBidPopupUrgent(on)
  local f = sepgp_bid_popup
  local A = sepgp_anim
  if not (f and A) then return end
  -- Settings > Sounds: once, as the last seconds start, if you haven't bid
  if on and not f.urgentOn and f:IsShown() and not f.currentBid and not f.closed then
    local snd = A:Pref("urgentSound")
    if snd and snd ~= "off" and sepgp_fx then sepgp_fx:PlayWinSound(snd) end
  end
  f.urgentOn = on and true or nil
  if on and not A:On("urgent") then on = false end
  if f.timerFill and f.timerFill.SetUrgent then f.timerFill:SetUrgent(on) end
  if on then
    if A:Busy(f, "urgent") then return end
    A:Stop(f, "border")
    local bc = edgeRest()
    paintEdge(f, bc, true)
    A:Loop(f, "urgent", function(w, t)
      local k = t and (0.5 + 0.5 * math.sin(t * 8)) or 1
      paintEdge(w, A.lerp(bc, { 1, 0.3, 0.3 }, k))
    end)
  else
    A:Stop(f, "urgent")
    paintEdge(f, edgeRest())
  end
end

-- Bidding closed (countdown end, or the master looter's CLOSED message).
function sepgp:SetBidPopupClosed(closed)
  local f = sepgp_bid_popup
  if not f then return end
  f.closed = closed and true or nil
  if closed then f.changing = nil end
  self:UpdateBidPopupList()
  local auto = pref("bidAutoHide")
  if closed and (auto == "closed" or auto == "bid") then self:HideBidPopupIn(5) end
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
