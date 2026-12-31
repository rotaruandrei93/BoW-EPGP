-- rollpopup.lua
-- The raiders' roll window for soft-reserve raids: when the master looter
-- starts a roll (rolls.lua), every raider with the addon gets a small window
-- in the bid window's style:
--   header (title, countdown, close) and a countdown bar
--   the item, and what kind of roll it is ("You soft-reserved this (+10)",
--   "Soft-reserve roll: Alice, Bob", "Free roll", "Tie: ...")
--   roll buttons: MS (/roll), OS (/roll 99), TMOG (/roll 98) for a free roll;
--   one Roll button for soft-reservers or the tied players; none otherwise
--   the rolls that count, best first, and the winner at the end
-- Driven by the master looter's ROLL; addon messages (see rolls.lua), which
-- are only taken from the raid leader, assistants, officers or the master
-- looter (sepgp:isBidSyncSender). Turn it off on the Soft-res tab.
-- WoW 1.12 / Lua 5.0 compatible.

local P = {}
sepgp_rollPopup = P

local W, PAD = 300, 10
local INNER = W - 2 * PAD
local MAXLINES = 8
local ROW_H = 18
local KIND_TEXT = { SR = "SR", MS = "MS", OS = "OS", TM = "TMOG", RAID = "raid-roll" }
local PRIORITY = { SR = 0, MS = 1, OS = 2, TM = 3 }
local BUTTONS = {
  { key = "MS", label = "MS", hi = 100, r = 1.0, g = 0.35, b = 0.35 },
  { key = "OS", label = "OS", hi = 99, r = 0.27, g = 0.8, b = 0.4 },
  { key = "TM", label = "TMOG", hi = 98, r = 0.2, g = 0.87, b = 0.87 },
}

local function me() return sepgp._playerName or UnitName("player") end
function P:Enabled() return sepgp_roll_popup ~= false end

local function split(s, sep)
  local out = {}
  for part in string.gfind((s or "") .. sep, "(.-)" .. sep) do table.insert(out, part) end
  return out
end

---------------------------------------------------------------------------
-- Messages from the master looter
---------------------------------------------------------------------------
function P:Handle(msg, sender)
  local f = split(string.sub(msg or "", 6), ";")
  local what = f[1]
  if what == "S" then
    -- S;kind;seconds;count;tieType;link;who
    local link = f[6]
    if not (link and string.find(link, "item:%d+")) then return end
    local cur = { kind = f[2], seconds = tonumber(f[3]) or 0, count = tonumber(f[4]) or 1,
      tieType = (f[5] ~= "-") and f[5] or nil, link = link, rolls = {}, from = sender, clicked = {} }
    cur.endsAt = GetTime() + cur.seconds
    local who = f[7] or "-"
    if who ~= "-" and who ~= "*" then
      cur.allowed = {}
      for _, part in ipairs(split(who, ",")) do
        local p = split(part, ":")
        if p[1] and p[1] ~= "" then cur.allowed[p[1]] = { plus = tonumber(p[2]) or 0, left = tonumber(p[3]) or 1 } end
      end
    end
    -- a tie keeps the rolls already won
    self.cur = cur
    self.result = nil
    self.hideAt = nil
    -- the master looter's own roll: its buttons are in the roll window
    -- (rolls.lua), under the loot window; no popup of its own
    local R = sepgp_rollsMod
    if sender == me() and R and R.cur and R.cur.link == link
        and not (sepgp_anim and not sepgp_anim:Pref("mlRollHere")) then
      if self.frame then self.frame:Hide() end
      if R.frame and R.frame:IsShown() then R:Refresh() else R:ShowWindow() end
      return
    end
    if self:Enabled() then self:Show() end
    return
  end
  local cur = self.cur
  if not cur then return end
  if what == "R" then
    -- R;name;total;type;raw[;main spec +1s]
    local name, total, rtype = f[2], tonumber(f[3]), f[4]
    if not (name and total) then return end
    table.insert(cur.rolls, { name = name, roll = total, type = rtype, raw = tonumber(f[5]), ones = tonumber(f[6]) })
    if name == me() and cur.allowed and cur.allowed[name] then
      cur.allowed[name].left = math.max(0, cur.allowed[name].left - 1)
    end
  elseif what == "W" then
    -- W;how;link;name:roll:type,...
    if f[3] ~= cur.link then return end
    local winners = {}
    for _, part in ipairs(split(f[4] or "", ",")) do
      local p = split(part, ":")
      if p[1] and p[1] ~= "" then
        table.insert(winners, { name = p[1], roll = tonumber(p[2]), type = p[3], tm = (p[4] ~= "" and p[4]) or nil })
      end
    end
    self.result = { winners = winners, how = f[2] }
    if sender ~= me() and sender ~= "" and sepgp_plusOne then sepgp_plusOne:Heard(cur.link, winners, cur.rolls) end
    if sender ~= me() and sender ~= "" and sepgp_softresMod then sepgp_softresMod:RollWon(cur.link, winners, true) end
    cur.done = true
    self.hideAt = GetTime() + 10
  elseif what == "N" then
    self.result = { none = true }
    cur.done = true
    self.hideAt = GetTime() + 6
  elseif what == "C" then
    self.result = { canceled = true }
    cur.done = true
    self.hideAt = GetTime() + 4
  else
    return
  end
  self:Refresh()
end

---------------------------------------------------------------------------
-- Rolling
---------------------------------------------------------------------------
-- the buttons this raider gets for the current roll: { {key, label, hi}, ... }
function P:Buttons()
  local cur = self.cur
  if not cur or cur.done then return {} end
  local name = me()
  if cur.kind == "NORMAL" then return BUTTONS end
  if cur.kind == "RAID" then return {} end
  if cur.allowed and not cur.allowed[name] then return {} end
  local hi, label = 100, "Roll"
  if cur.kind == "TIE" then
    for _, b in ipairs(BUTTONS) do if b.key == cur.tieType then hi = b.hi end end
    label = "Roll" .. ((hi == 99 and " 99") or (hi == 98 and " 98") or "")
  elseif cur.kind == "SR" or cur.kind == "TIE-SR" then
    label = "Roll (SR)"
  end
  return { { key = "ROLL", label = label, hi = hi, r = 1, g = 0.82, b = 0 } }
end

function P:Roll(key)
  local cur = self.cur
  if not cur or cur.done then return end
  for _, b in ipairs(self:Buttons()) do
    if b.key == key then
      RandomRoll(1, b.hi)
      -- one free roll of each kind; soft-reservers can have more than one
      local mine = cur.allowed and cur.allowed[me()]
      if not (mine and mine.left > 1) then cur.clicked[key] = true end
      self:Refresh()
      return true
    end
  end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
function P:Frame()
  if self.frame then return self.frame end
  local U = sepgp_ui
  -- (the Blizzard look: more room inside the game's thick border; read
  -- here, once the settings are loaded)
  if U.Blizz() then PAD = 18 INNER = W - 2 * PAD end
  local text, flat, button, glowBar = U.text, U.flat, U.button, U.glowBar
  local f = CreateFrame("Frame", "BoWEPGPRollPopup", UIParent)
  if sepgp_scale then sepgp_scale(f, "popup") end
  f:SetWidth(W) f:SetHeight(160)
  -- where it was last dragged to, if anywhere (kept between sessions)
  local saved = sepgp.SavedPopupPlace and sepgp.SavedPopupPlace("rollPos")
  if saved then f:SetPoint(saved[1], saved[2], saved[3], saved[4], saved[5])
  else f:SetPoint("TOP", UIParent, "TOP", 0, -260) end
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:SetMovable(true) f:EnableMouse(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function()
    if sepgp_anim and sepgp_anim:Pref("bidLock") then return end
    this:StartMoving() this.dragging = true
  end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    if this.dragging and not this.docked and sepgp.SavePopupPlace then sepgp.SavePopupPlace("rollPos", this) end
    this.dragging = nil
  end)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  local title = text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -9)
  title:SetWidth(72) title:SetJustifyH("LEFT")    -- room to spare: never "BoW-"
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  local sub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
  sub:SetHeight(12)
  sub.sepgpTruncates = true
  sub:SetText("Loot roll")
  f.sub = sub

  local close = CreateFrame("Button", nil, f)
  close:SetWidth(18) close:SetHeight(18)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  flat(close, 0.16, 0.07, 0.07, 1, 0.35, 0.16, 0.16)
  local cx = text(close, "GameFontNormalSmall", 1, 0.44, 0.44)
  cx:SetAllPoints(close) cx:SetJustifyH("CENTER")
  cx:SetText("X")
  close:SetScript("OnClick", function() f:Hide() end)
  if sepgp_ui.Blizz() then sepgp_ui.BlizzClose(close, cx) close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4) end
  f.closeBtn = close

  f.timerText = text(f, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  f.timerText:SetPoint("RIGHT", close, "LEFT", -8, 0)
  f.timerText:SetWidth(34)
  -- the subtitle stops before the countdown, which stops before the X
  sub:SetPoint("RIGHT", f.timerText, "LEFT", -6, 0)
  local fill = glowBar(f, 8)
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
  fill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  fill:FitTo(f, 2)
  -- the Blizzard look: the name in the game's gold, the bar inside the
  -- border, under the close button
  if sepgp_ui.Blizz() then
    title:SetText("BoW-EPGP")
    -- (in the middle of Turtle's title bar; our own band is lower)
    title.blzSkip = sepgp_ui.GameArt() or nil
    title:ClearAllPoints() title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, sepgp_ui.GameArt() and -7 or -15)
    sepgp_ui.BlizzTitleBar(f, close, 26)
    fill:ClearAllPoints()
    -- (under the title band's iron bar)
    fill:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -48)
    fill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -48)
    fill:FitTo(f, 2 * PAD)
  end
  f.timerFill = fill

  -- the item
  local iconFrame = CreateFrame("Button", nil, f)
  iconFrame:SetWidth(38) iconFrame:SetHeight(38)
  f.top = sepgp_ui.Blizz() and 62 or 42
  iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -f.top)
  flat(iconFrame, 0, 0, 0, 1, 0.64, 0.21, 0.93)
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
  icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  f.icon, f.iconFrame = icon, iconFrame
  iconFrame:SetScript("OnEnter", function()
    local _, _, s = string.find((P.cur and P.cur.link) or "", "(item:[%-%d:]+)")
    if s then GameTooltip:SetOwner(this, "ANCHOR_RIGHT") GameTooltip:SetHyperlink(s) GameTooltip:Show() end
  end)
  iconFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.itemName = text(f, "GameFontNormal", 1, 1, 1, "LEFT")
  f.itemName:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 8, -3)
  f.itemName:SetWidth(INNER - 46) f.itemName.sepgpWidth = INNER - 46
  -- what kind of roll it is, for you: a badge under the name
  local badge = CreateFrame("Frame", nil, f)
  badge:SetHeight(16)
  badge:SetWidth(INNER - 46)
  badge:SetPoint("TOPLEFT", f.itemName, "BOTTOMLEFT", 0, -4)
  flat(badge, 0.08, 0.08, 0.09, 1, 0.29, 0.29, 0.32)
  f.badge = badge
  f.itemSub = text(badge, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  f.itemSub:SetPoint("LEFT", badge, "LEFT", 5, 0)
  f.itemSub:SetWidth(INNER - 56) f.itemSub.sepgpWidth = INNER - 56
  f.itemSub:SetHeight(12)
  f.itemSub.sepgpTruncates = true

  -- roll buttons (the most a raider gets is three)
  f.buttons = {}
  for i = 1, 3 do
    local b = button(f, "Roll", function() P:Roll(this.key) end)
    b:SetHeight(26)
    if U.Forever() then U.forever.RedButton(b) end
    b:Hide()
    f.buttons[i] = b
  end
  f.note = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  f.note:SetWidth(INNER) f.note.sepgpWidth = INNER

  -- the leaderboard: a heading, then one row per roller (best first) and
  -- the players who may roll but haven't yet
  f.boardHead = text(f, "GameFontNormalSmall", 1, 0.82, 0, "LEFT")
  f.boardHead:SetWidth(INNER) f.boardHead:SetHeight(12)
  f.boardHead.sepgpTruncates = true
  local function cell(row, x, w, justify)
    local fs = text(row, "GameFontHighlightSmall", 0.93, 0.93, 0.93, justify)
    fs:SetPoint("LEFT", row, "LEFT", x, 0)
    fs:SetWidth(w) fs:SetHeight(ROW_H)
    fs.sepgpWidth = w
    fs.sepgpTruncates = true
    return fs
  end
  f.rows = {}
  for i = 1, MAXLINES do
    local row = CreateFrame("Frame", nil, f)
    row:SetWidth(INNER) row:SetHeight(ROW_H)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.edge = row:CreateTexture(nil, "ARTWORK")
    row.edge:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.edge:SetVertexColor(1, 0.82, 0, 1)
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.edge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.num = cell(row, 6, 16, "LEFT")
    row.name = cell(row, 24, 128, "LEFT")
    row.kind = cell(row, 154, 40, "LEFT")
    row.roll = cell(row, 194, INNER - 194 - 6, "RIGHT")
    row:Hide()
    f.rows[i] = row
  end
  f.result = text(f, "GameFontNormal", 0.48, 0.85, 0.56, "LEFT")
  f.result:SetWidth(INNER) f.result.sepgpWidth = INNER

  f:SetScript("OnUpdate", function()
    -- the texts again once the new size is drawn: set in the same frame as
    -- the scale, the game can measure them at the old size ("TMO", "BoW-")
    if this.resetIn then
      this.resetIn = this.resetIn - 1
      if this.resetIn <= 0 then
        this.resetIn = nil
        if sepgp_ui and sepgp_ui.ResetTexts then sepgp_ui:ResetTexts(this) end
      end
    end
    local cur = P.cur
    if P.hideAt and GetTime() >= P.hideAt then P.hideAt = nil this:Hide() return end
    if not cur or cur.done or not cur.endsAt or cur.seconds <= 0 then
      this.timerText:SetText("") this.timerFill:Hide()
      return
    end
    local left = cur.endsAt - GetTime()
    this.timerText:SetText(math.max(0, math.ceil(left)) .. " s")
    local frac = math.max(0, left) / cur.seconds
    if frac <= 0.25 then this.timerFill:SetColor(1, 0.3, 0.3) else this.timerFill:SetColor(1, 0.82, 0) end
    this.timerFill:SetUrgent(frac <= 0.12)
    this.timerFill:SetProgress(frac)
    this.timerFill:Show()
  end)
  self.frame = f
  return f
end

-- Where and how big: with the bid window docked (Settings > Bid window),
-- the roll window takes its place and its size, no wider than the dock;
-- otherwise the popup size, where it was last dragged to. Its texts are set
-- again when its size on screen changes (the game keeps a text's width from
-- when it was set: "TMO" for TMOG, "BoW-" for BoW-EPGP, an empty X).
function P:Place()
  local f = self.frame
  if not f then return end
  local bp = sepgp_bid_popup
  local scale = sepgp_ui and sepgp_ui.ScaleOf and sepgp_ui:ScaleOf("popup") or 1
  local point, rel, relPoint, x, y
  if bp and bp.docked and bp.GetPoint then
    point, rel, relPoint, x, y = bp:GetPoint(1)
  end
  if point and rel then
    local bs = bp:GetScale() or 1
    local room = (bp:GetWidth() or W) * bs
    -- no bigger than the popup size (Settings > Windows): the bid window
    -- docked large would make this one large too
    scale = math.max(0.3, math.min(bs, room / W, scale))
    f:SetScale(scale)
    f:ClearAllPoints()
    -- the same spot on screen at this frame's own scale
    f:SetPoint(point, rel, relPoint, (x or 0) * bs / scale, (y or 0) * bs / scale)
    f.docked = true
  else
    f:SetScale(scale)
    if f.docked then
      f:ClearAllPoints()
      local saved = sepgp.SavedPopupPlace and sepgp.SavedPopupPlace("rollPos")
      if saved then f:SetPoint(saved[1], saved[2], saved[3], saved[4], saved[5])
      else f:SetPoint("TOP", UIParent, "TOP", 0, -260) end
    end
    f.docked = nil
  end
  local k = f:GetEffectiveScale()
  if not f.textScale or math.abs(f.textScale - k) > 0.001 then
    if sepgp_ui and sepgp_ui.ResetTexts then sepgp_ui:ResetTexts(f) end
  end
  f.textScale = k
  f.resetIn = 2
end

function P:Show()
  local f = self:Frame()
  self:Place()
  if sepgp_anim then sepgp_anim:Open(f, -18, "bidflash") else f:Show() end
  self:Refresh()
end

-- best roll per player, SR/MS before OS before TMOG, then the fewest main
-- spec +1s, then highest
local function ranked(rolls)
  local best = {}
  for _, r in ipairs(rolls) do
    local b = best[r.name]
    local pr, pb = PRIORITY[r.type] or 9, b and (PRIORITY[b.type] or 9)
    if not b or pr < pb or (pr == pb and r.roll > b.roll) then best[r.name] = r end
  end
  local list = {}
  for _, r in pairs(best) do table.insert(list, r) end
  table.sort(list, function(a, b)
    local pa, pb = PRIORITY[a.type] or 9, PRIORITY[b.type] or 9
    if pa ~= pb then return pa < pb end
    if (a.ones or 0) ~= (b.ones or 0) then return (a.ones or 0) < (b.ones or 0) end
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.name < b.name
  end)
  return list
end
P.ranked = ranked

-- "88  78 +10": the total, then the roll and the SR+ bonus in grey
local function rollText(r)
  if r.raw and r.raw ~= r.roll then
    return string.format("|cffffffff%d|r  |cffa8a8a8%d +%d|r", r.roll, r.raw, r.roll - r.raw)
  end
  return "|cffffffff" .. r.roll .. "|r"
end
P.rollText = rollText

-- the badge's colours: you may roll (green), anyone may (gold), you can't (grey)
local BADGE = {
  you  = { 0.08, 0.2, 0.1, 0.3, 0.6, 0.35, 0.48, 0.85, 0.56 },
  open = { 0.16, 0.13, 0.04, 0.42, 0.35, 0.12, 1, 0.82, 0 },
  tie  = { 0.2, 0.11, 0.04, 0.55, 0.33, 0.12, 1, 0.6, 0.3 },
  no   = { 0.08, 0.08, 0.09, 0.29, 0.29, 0.32, 0.66, 0.66, 0.66 },
}

local function names(allowed)
  local out = {}
  for n in pairs(allowed or {}) do table.insert(out, n) end
  table.sort(out)
  return sepgp_rollsMod and sepgp_rollsMod.joinNames(out) or table.concat(out, ", ")
end

function P:Refresh()
  local f = self.frame
  local cur = self.cur
  if not (f and f:IsShown() and cur) then return end
  local name = me()

  -- the item
  local _, _, id = string.find(cur.link, "item:(%d+)")
  local _, _, quality, _, _, _, _, _, tex = GetItemInfo("item:" .. (id or 0) .. ":0:0:0")
  f.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  -- border in the item's quality colour: from the item cache, or else from
  -- the link's own colour code (the item may not be cached yet)
  local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  local r, g, b
  if qc then
    r, g, b = qc.r, qc.g, qc.b
  else
    local _, _, hex = string.find(cur.link or "", "|c%x%x(%x%x%x%x%x%x)")
    if hex then
      r = tonumber(string.sub(hex, 1, 2), 16) / 255
      g = tonumber(string.sub(hex, 3, 4), 16) / 255
      b = tonumber(string.sub(hex, 5, 6), 16) / 255
    end
  end
  if r then f.iconFrame:SetBackdropBorderColor(r, g, b, 1)
  else f.iconFrame:SetBackdropBorderColor(0.29, 0.29, 0.32, 1) end
  f.itemName:SetText((cur.count > 1 and (cur.count .. "x ") or "") .. cur.link)
  local mine = cur.allowed and cur.allowed[name]
  local kind, look
  if cur.kind == "NORMAL" then
    kind, look = "Free roll: MS, OS or TMOG", "open"
  elseif cur.kind == "RAID" then
    kind, look = "Raid roll: a random raider gets it", "open"
  elseif cur.kind == "TIE" or cur.kind == "TIE-SR" then
    kind = "Tie: " .. (cur.allowed and names(cur.allowed) or "")
    look = (not cur.allowed or mine) and "tie" or "no"
  elseif mine then
    kind = "You soft-reserved this" .. ((mine.plus or 0) > 0 and string.format(" · +%d", mine.plus) or "")
    if (mine.left or 1) > 1 then kind = kind .. string.format(" · %d rolls", mine.left) end
    look = "you"
  else
    kind, look = "Soft-reserve roll" .. (cur.allowed and (": " .. names(cur.allowed)) or ""), "no"
  end
  f.itemSub:SetText(kind)
  local c = BADGE[look]
  f.badge:SetBackdropColor(c[1], c[2], c[3], 1)
  f.badge:SetBackdropBorderColor(c[4], c[5], c[6], 1)
  f.itemSub:SetTextColor(c[7], c[8], c[9])
  -- as wide as its text, never wider than the room beside the icon
  f.badge:SetWidth(math.min(INNER - 46, math.max(40, (f.itemSub:GetStringWidth() or 0) + 12)))
  -- below the icon, or below the name and badge when the name wraps
  local top = f.top or 42
  local y = math.max(top + 38 + 10, top + 3 + sepgp_textHeight(f.itemName) + 4 + 16 + 8)

  -- buttons
  local btns = self:Buttons()
  local x = PAD
  -- one joined switch, edge on edge, as the bid window's (a click rolls)
  local n = table.getn(btns)
  local w = (n > 0) and math.floor((INNER + (n - 1)) / n) or 0
  for i = 1, 3 do
    local b, def = f.buttons[i], btns[i]
    if def then
      b.key = def.key
      local bw = (i == n) and (INNER - (x - PAD)) or w
      b:SetWidth(bw)
      b.fixedWidth = true
      -- a label of its own width: an auto-sized one can keep a width from
      -- a smaller scale and cut the word ("O" for OS, "TMO" for TMOG)
      b.label:SetWidth(bw - 8)
      b.label:SetJustifyH("CENTER")
      b:SetLabel(def.label)
      b:SetEnabledState(not cur.clicked[def.key])
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
      b:Show()
      x = x + w - 1
    else
      b:Hide()
    end
  end
  if table.getn(btns) > 0 then y = y + 32 end
  local note
  if cur.done then
    note = nil
  elseif cur.kind == "RAID" then
    note = nil
  elseif table.getn(btns) == 0 then
    note = (cur.kind == "TIE" or cur.kind == "TIE-SR") and "Only the tied players roll." or "Only soft-reservers roll for this item."
  end
  if note then
    f.note:SetText(note)
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    f.note:Show()
    y = y + sepgp_textHeight(f.note, 12) + 4
  else
    f.note:Hide()
  end

  -- the leaderboard
  local list = ranked(cur.rolls)
  local rolled = {}
  for _, r in ipairs(list) do rolled[r.name] = true end
  local waiting = {}
  if cur.allowed and not cur.done then
    for n in pairs(cur.allowed) do if not rolled[n] then table.insert(waiting, n) end end
    table.sort(waiting)
  end
  local head
  local nAllowed = 0
  for _ in pairs(cur.allowed or {}) do nAllowed = nAllowed + 1 end
  if cur.kind == "RAID" then head = "RAID ROLL"
  elseif cur.kind == "TIE" or cur.kind == "TIE-SR" then head = string.format("TIE · %d ROLL AGAIN", nAllowed)
  elseif cur.kind == "NORMAL" then head = string.format("FREE ROLL · %d ROLLED", table.getn(list))
  else head = string.format("SOFT-RESERVE ROLL · %d CAN ROLL", nAllowed) end
  local showBoard = cur.kind ~= "RAID" and (table.getn(list) > 0 or table.getn(waiting) > 0 or not cur.done)
  if showBoard then
    f.boardHead:SetText(head)
    f.boardHead:ClearAllPoints()
    f.boardHead:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(y + 2))
    f.boardHead:Show()
    y = y + 2 + 12 + 4
  else
    f.boardHead:Hide()
  end
  local lines = {}
  for i, r in ipairs(list) do
    table.insert(lines, { num = tostring(i), who = r.name, kind = (KIND_TEXT[r.type] or r.type or "") .. ((r.ones or 0) > 0 and (" |cffffd100+" .. r.ones .. "|r") or ""),
      roll = rollText(r), lead = (i == 1) })
  end
  for _, n in ipairs(waiting) do
    table.insert(lines, { num = "-", who = n, kind = "", roll = "|cffa8a8a8not rolled|r", waiting = true })
  end
  if showBoard and table.getn(lines) == 0 then
    table.insert(lines, { num = "", who = "|cffa8a8a8Waiting for rolls|r", kind = "", roll = "", plain = true })
  end
  for i = 1, MAXLINES do
    local row, l = f.rows[i], lines[i]
    if l then
      local you = (l.who == name)
      local nm = l.plain and l.who or (you and "You" or l.who)
      if l.waiting then nm = "|cff8a9a7a" .. nm .. "|r" elseif you then nm = "|cffffffff" .. nm .. "|r" end
      row.num:SetText(l.lead and ("|cffffd100" .. l.num .. "|r") or ("|cffa8a8a8" .. l.num .. "|r"))
      row.name:SetText(nm)
      row.kind:SetText(l.kind ~= "" and ("|cffa8a8a8" .. l.kind .. "|r") or "")
      row.roll:SetText(l.roll)
      row.who = l.who
      if l.lead then row.bg:SetVertexColor(1, 0.82, 0, 0.12) row.bg:Show() row.edge:Show()
      elseif you then row.bg:SetVertexColor(0.3, 0.5, 0.9, 0.14) row.bg:Show() row.edge:Hide()
      else row.bg:Hide() row.edge:Hide() end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
      row:Show()
      y = y + ROW_H + 1
    else
      row:Hide()
    end
  end
  if table.getn(lines) > MAXLINES then
    f.rows[MAXLINES].name:SetText(string.format("|cffa8a8a8+%d more|r", table.getn(lines) - MAXLINES + 1))
    f.rows[MAXLINES].num:SetText("") f.rows[MAXLINES].kind:SetText("") f.rows[MAXLINES].roll:SetText("")
    f.rows[MAXLINES].bg:Hide() f.rows[MAXLINES].edge:Hide()
  end

  -- result
  local res = self.result
  if res then
    local s
    if res.canceled then s = "|cffa8a8a8Roll canceled.|r"
    elseif res.none then s = "|cffa8a8a8No one rolled.|r"
    else
      local parts = {}
      for _, wnr in ipairs(res.winners or {}) do
        local how = (wnr.type == "RAID" and " (raid-roll)") or ((wnr.roll or 0) > 0 and string.format(" with %d%s", wnr.roll,
          (wnr.type and wnr.type ~= "MS") and (" " .. (KIND_TEXT[wnr.type] or wnr.type)) or "")) or ""
        table.insert(parts, ((wnr.name == name) and "|cffffd100You win|r" or (wnr.name .. " wins")) .. how)
        if wnr.tm then
          table.insert(parts, "|cffa8a8a8" .. ((wnr.tm == name) and "You get" or (wnr.tm .. " gets"))
            .. " it first (TMOG), then trade" .. ((wnr.tm == name) and "" or "s") .. " it to "
            .. ((wnr.name == name) and "you" or wnr.name) .. "|r")
        end
      end
      s = table.concat(parts, "\n")
    end
    f.result:SetText(s)
    f.result:ClearAllPoints()
    f.result:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(y + 4))
    f.result:Show()
    y = y + 4 + sepgp_textHeight(f.result, 16)
  else
    f.result:Hide()
  end
  f:SetHeight(y + PAD)
end

-- GLOBALS: sepgp, sepgp_rollPopup, sepgp_rollsMod, sepgp_roll_popup, sepgp_ui
