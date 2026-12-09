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
    if self:Enabled() then self:Show() end
    return
  end
  local cur = self.cur
  if not cur then return end
  if what == "R" then
    -- R;name;total;type;raw
    local name, total, rtype = f[2], tonumber(f[3]), f[4]
    if not (name and total) then return end
    table.insert(cur.rolls, { name = name, roll = total, type = rtype, raw = tonumber(f[5]) })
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
    if this.dragging and sepgp.SavePopupPlace then sepgp.SavePopupPlace("rollPos", this) end
    this.dragging = nil
  end)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  local title = text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -9)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  local sub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66)
  sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
  sub:SetText("Loot roll")
  f.sub = sub

  local close = CreateFrame("Button", nil, f)
  close:SetWidth(18) close:SetHeight(18)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  flat(close, 0.16, 0.07, 0.07, 1, 0.35, 0.16, 0.16)
  local cx = text(close, "GameFontNormalSmall", 1, 0.44, 0.44)
  cx:SetPoint("CENTER", close, "CENTER", 0, 0)
  cx:SetText("X")
  close:SetScript("OnClick", function() f:Hide() end)
  f.closeBtn = close

  f.timerText = text(f, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  f.timerText:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local fill = glowBar(f, 8)
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
  fill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  fill:FitTo(f, 2)
  f.timerFill = fill

  -- the item
  local iconFrame = CreateFrame("Button", nil, f)
  iconFrame:SetWidth(38) iconFrame:SetHeight(38)
  iconFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -42)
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
  f.itemSub = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  f.itemSub:SetPoint("TOPLEFT", f.itemName, "BOTTOMLEFT", 0, -4)
  f.itemSub:SetWidth(INNER - 46) f.itemSub.sepgpWidth = INNER - 46

  -- roll buttons (the most a raider gets is three)
  f.buttons = {}
  for i = 1, 3 do
    local b = button(f, "Roll", function() P:Roll(this.key) end)
    b:SetHeight(26)
    b:Hide()
    f.buttons[i] = b
  end
  f.note = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  f.note:SetWidth(INNER) f.note.sepgpWidth = INNER

  f.lines = {}
  for i = 1, MAXLINES do
    local l = text(f, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
    l:SetWidth(INNER - 8) l.sepgpWidth = INNER - 8
    l:Hide()
    f.lines[i] = l
  end
  f.result = text(f, "GameFontNormal", 0.48, 0.85, 0.56, "LEFT")
  f.result:SetWidth(INNER) f.result.sepgpWidth = INNER

  f:SetScript("OnUpdate", function()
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

function P:Show()
  local f = self:Frame()
  if sepgp_anim then sepgp_anim:Open(f, -18, "bidflash") else f:Show() end
  self:Refresh()
end

-- best roll per player, SR/MS before OS before TMOG, then highest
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
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.name < b.name
  end)
  return list
end
P.ranked = ranked

local function rollText(r)
  if r.raw and r.raw ~= r.roll then return string.format("%d+%d=%d", r.raw, r.roll - r.raw, r.roll) end
  return tostring(r.roll)
end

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
  local kind
  if cur.kind == "NORMAL" then
    kind = "Free roll: MS, OS or TMOG"
  elseif cur.kind == "RAID" then
    kind = "Raid roll: a random raider gets it"
  elseif cur.kind == "TIE" or cur.kind == "TIE-SR" then
    kind = "Tie: " .. (cur.allowed and names(cur.allowed) or "")
  elseif mine then
    kind = "|cff7bd88fYou soft-reserved this|r" .. ((mine.plus or 0) > 0 and string.format(" (+%d)", mine.plus) or "")
  else
    kind = "Soft-reserve roll" .. (cur.allowed and (": " .. names(cur.allowed)) or "")
  end
  f.itemSub:SetText(kind)
  -- below the icon, or below the name and subtitle when they wrap
  local y = math.max(42 + 38 + 10, 42 + 3 + sepgp_textHeight(f.itemName) + 4 + sepgp_textHeight(f.itemSub, 12) + 8)

  -- buttons
  local btns = self:Buttons()
  local x = PAD
  local w = (table.getn(btns) > 0) and math.floor((INNER - 6 * (table.getn(btns) - 1)) / table.getn(btns)) or 0
  for i = 1, 3 do
    local b, def = f.buttons[i], btns[i]
    if def then
      b.key = def.key
      b:SetLabel(def.label)
      b:SetWidth(w)
      b:SetEnabledState(not cur.clicked[def.key])
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
      b:Show()
      x = x + w + 6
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

  -- rolls
  local list = ranked(cur.rolls)
  for i = 1, MAXLINES do
    local l, r = f.lines[i], list[i]
    if r then
      local nm = (r.name == name) and ("|cffffd100" .. r.name .. "|r") or r.name
      l:SetText(string.format("%d. %s  |cffffd100%s|r  |cffa8a8a8%s|r", i, nm, rollText(r), KIND_TEXT[r.type] or r.type or ""))
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -y)
      l:Show()
      y = y + math.max(15, sepgp_textHeight(l, 12) + 3)
    else
      l:Hide()
    end
  end
  if table.getn(list) == 0 and not cur.done and cur.kind ~= "RAID" then
    f.lines[1]:SetText("|cffa8a8a8Waiting for rolls|r")
    f.lines[1]:ClearAllPoints()
    f.lines[1]:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, -y)
    f.lines[1]:Show()
    y = y + 15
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
