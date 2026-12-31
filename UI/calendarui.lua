-- calendarui.lua
-- The Calendar tab: the guild's raids from Discord (raidcal.lua) on the
-- left; on the right the chosen raid: who signed up, your sign-up, and its
-- soft-reserve sheet (srsheet.lua) with the item picker.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local text, button, dropdown, card, list, editbox = K.text, K.button, K.dropdown, K.card, K.list, K.editbox
local W = K.W

local function admin() return sepgp._isAdmin() end
-- may I manage this soft-reserve sheet? Its opener (any rank) and officers
local function manages(sh) return sepgp_srsheet and sepgp_srsheet:CanManage(sh) end
-- an option (Settings > Calendar); on unless turned off
local function calPref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end
local function say(msg) sepgp:defaultPrint(msg) end

local LEFT_W = 252
local RIGHT_W = W - 28 - LEFT_W - 8   -- 492

-- a one-line text that ends in "..." rather than running past its box
local function line(parent, font, width, r, g, b)
  local fs = text(parent, font or "GameFontHighlightSmall", r, g, b, "LEFT")
  fs:SetWidth(width)
  fs:SetHeight(14)
  fs.sepgpTruncates = true
  return fs
end

local STATUS = { Late = "Late", Bench = "Bench", Tentative = "Maybe", Absence = "Absent" }
local STATUS_COLOR = { Late = "ffd100", Bench = "a8a8a8", Tentative = "ffd100", Absence = "ff6a6a" }

-- "In", "Late", ... for your sign-up; "" when you have none
local function youText(su)
  if not su then return "" end
  local c = su.className
  if STATUS[c] then return "|cff" .. STATUS_COLOR[c] .. STATUS[c] .. "|r" end
  return "|cff40ff40In|r"
end

local function whenText(t)
  t = tonumber(t)
  if not t then return "?" end
  return date("%a %d", t) .. " " .. date("%H:%M", t)
end

-- the raid of the srdb list a Discord raid's title names, if any
local function guessRaid(title)
  title = string.lower(title or "")
  local best
  for _, r in ipairs(sepgp_srsheet:Raids()) do
    local short = string.lower(r.short)
    local plain = string.gsub(short, "%d+$", "")
    if string.find(title, string.lower(r.label), 1, true) or string.find(title, string.lower(r.zone), 1, true) then
      -- "Karazhan" names both halls: the label tells them apart
      if not best or string.find(title, string.lower(r.label), 1, true) then best = r.short end
    elseif string.find(" " .. title .. " ", "[^%w]" .. plain .. "[^%w]") and not best then
      best = r.short
    end
  end
  return best
end
UI.guessRaid = guessRaid

-- The sign-ups, laid out like raid-helper's post on Discord: three columns
-- of class (or role) blocks, each with its icon, its count and its players
-- (sign-up number, spec icon, name), four to a row; late / maybe / bench / absent under
-- them. They fade in one after another when a raid is picked or changes.
local CLASS_ICON = {
  Tank = "Ability_Warrior_DefensiveStance", Healer = "Spell_Holy_FlashHeal", Melee = "Ability_DualWield",
  Ranged = "INV_Weapon_Bow_07", DPS = "Ability_DualWield",
  Warrior = "INV_Sword_27", Druid = "Ability_Druid_Maul", Paladin = "Spell_Holy_SealOfMight",
  Rogue = "INV_ThrowingKnife_04", Hunter = "INV_Weapon_Bow_07", Mage = "INV_Staff_13",
  Priest = "INV_Staff_30", Warlock = "Spell_Shadow_DeathCoil", Shaman = "Spell_Nature_BloodLust",
}
local SPEC_ICON = {
  ["Warrior:Protection"] = "Ability_Warrior_DefensiveStance", ["Paladin:Protection"] = "Spell_Holy_DevotionAura",
  Protection = "Ability_Warrior_DefensiveStance", Arms = "Ability_Warrior_SavageBlow", Fury = "Ability_Warrior_InnerRage",
  Guardian = "Ability_Racial_BearForm", Feral = "Ability_Druid_CatForm", Balance = "Spell_Nature_StarFall",
  ["Druid:Restoration"] = "Spell_Nature_HealingTouch", ["Shaman:Restoration"] = "Spell_Nature_MagicImmunity",
  Restoration = "Spell_Nature_HealingTouch", Dreamstate = "Spell_Nature_Sleep",
  Holy = "Spell_Holy_HolyBolt", Retribution = "Spell_Holy_AuraOfLight",
  Assassination = "Ability_Rogue_Eviscerate", Combat = "Ability_BackStab", Subtlety = "Ability_Stealth",
  Beastmastery = "Ability_Hunter_BeastTaming", Marksmanship = "Ability_Marksmanship", Survival = "Ability_Hunter_SwiftStrike",
  Discipline = "Spell_Holy_WordFortitude", Shadow = "Spell_Shadow_ShadowWordPain", Smite = "Spell_Holy_HolySmite",
  Arcane = "Spell_Holy_MagicalSentry", Fire = "Spell_Fire_FireBolt02", Frost = "Spell_Frost_FrostBolt02",
  Affliction = "Spell_Shadow_DeathCoil", Demonology = "Spell_Shadow_Metamorphosis", Destruction = "Spell_Shadow_RainOfFire",
  Elemental = "Spell_Nature_Lightning", Enhancement = "Spell_Nature_LightningShield",
}
-- what a spec does in the raid, for the Tanks / Healers / Ranged / Melee line
local SPEC_ROLE = {
  Protection = "Tank", Guardian = "Tank",
  Holy = "Healer", Restoration = "Healer", Discipline = "Healer", Dreamstate = "Healer",
  Arms = "Melee", Fury = "Melee", Feral = "Melee", Retribution = "Melee", Assassination = "Melee",
  Combat = "Melee", Subtlety = "Melee", Enhancement = "Melee", Survival = "Ranged",
  Balance = "Ranged", Beastmastery = "Ranged", Marksmanship = "Ranged", Shadow = "Ranged", Smite = "Ranged",
  Arcane = "Ranged", Fire = "Ranged", Frost = "Ranged", Affliction = "Ranged", Demonology = "Ranged",
  Destruction = "Ranged", Elemental = "Ranged",
}
local ROLE_OF_CLASS = { Tank = "Tank", Healer = "Healer", Melee = "Melee", Ranged = "Ranged",
  Rogue = "Melee", Warrior = "Melee", Hunter = "Ranged", Mage = "Ranged", Warlock = "Ranged" }
local ICONS = "Interface\\Icons\\"
local QUESTION = ICONS .. "INV_Misc_QuestionMark"

-- "Protection1" (raid-helper numbers specs of the same name): "Protection"
local function specName(sp) return (string.gsub(sp or "", "%d+$", "")) end
local function specIcon(class, sp)
  local s = specName(sp)
  local i = SPEC_ICON[(class or "") .. ":" .. s] or SPEC_ICON[s] or CLASS_ICON[class or ""]
  return i and (ICONS .. i) or QUESTION
end
local function classColor(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[string.upper(class)]
  if c then return c.r, c.g, c.b end
end
UI.rosterRole = function(class, sp)
  return SPEC_ROLE[specName(sp)] or ROLE_OF_CLASS[class or ""]
end

-- v rounded to a whole screen pixel of frame f (UI units are not pixels
-- once the UI is scaled): from the game's resolution, "1920x1080"
function UI.SnapPixel(f, v)
  local _, _, ph = string.find(tostring(GetCVar and GetCVar("gxResolution") or ""), "%d+x(%d+)")
  ph = tonumber(ph)
  local sc = (f and f.GetEffectiveScale and f:GetEffectiveScale()) or 1
  if not ph or ph <= 0 or sc <= 0 then return math.floor(v + 0.5) end
  local px = 768 / (ph * sc)
  return math.floor(v / px + 0.5) * px
end

-- What is reserved, and by whom: a card per item (its icon, its name in its
-- rarity colour, its boss and how many reserved it), and the players who
-- reserved it side by side on it as chips (spec icon, name in class
-- colour, SR+). The cards fade and slide in one after another; hovering
-- one lights it up. Scrolls with the mouse wheel.
-- items = { { id, icon, qc = {r,g,b}, name, boss, who = { { name, hex,
-- cc = {r,g,b}, icon, spec, plus, rolls } } } }
local function makeReserved(parent, width)
  local A, flat = sepgp_anim, K.flat
  local V = CreateFrame("Frame", nil, parent)
  V:SetWidth(width) V:SetHeight(40)
  -- (not the game's ScrollFrame: it left the rows above the view drawn over
  -- the buttons and its range ran past the list. The list moves itself and
  -- shows only the cards that fit in the view.)
  local C = CreateFrame("Frame", nil, V)
  C:SetWidth(width - 8) C:SetHeight(40)
  C:SetPoint("TOPLEFT", V, "TOPLEFT", 0, 0)
  V.scroll = 0
  -- a slim thumb on the right: where you are in the list
  local track = V:CreateTexture(nil, "ARTWORK")
  track:SetTexture(1, 1, 1, 0.05)
  track:SetWidth(3)
  track:SetPoint("TOPRIGHT", V, "TOPRIGHT", -1, 0)
  track:SetPoint("BOTTOMRIGHT", V, "BOTTOMRIGHT", -1, 0)
  local thumb = V:CreateTexture(nil, "OVERLAY")
  thumb:SetTexture(1, 0.78, 0.35, 0.55)
  thumb:SetWidth(3)
  V.track, V.thumb = track, thumb
  -- its height: from its top down to the frame it ends above (bottomTo,
  -- bottomPad under it), measured; the game kept a frame anchored at both
  -- ends at the height it was made with
  function V:ViewH()
    local to = self.bottomTo
    if to then
      local t, b = self:GetTop(), to:GetBottom()
      if t and b and t - b - (self.bottomPad or 0) > 20 then
        local h = math.floor(t - b - (self.bottomPad or 0))
        if math.abs((self:GetHeight() or 0) - h) > 0.5 then self:SetHeight(h) end
        return h
      end
    end
    return self:GetHeight() or 0
  end
  -- the furthest it scrolls: to the first card from which the rest fits
  function V:MaxScroll()
    local h, ch = self:ViewH(), self.contentH or 0
    if ch <= h + 1 then return 0 end
    for _, c in ipairs(self.cards) do
      if c.used and ch - c.y <= h + 1 then return c.y end
    end
    return math.max(0, ch - h)
  end
  function V:PaintThumb(at)
    local h, ch = self:ViewH(), self.contentH or 0
    if ch <= h + 1 or h <= 0 then track:Hide() thumb:Hide() return end
    local max = self:MaxScroll()
    local th = math.max(16, h * h / ch)
    local v = math.max(0, math.min(max, at or self.scroll or 0))
    thumb:SetHeight(th)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", V, "TOPRIGHT", -1, -(h - th) * (max > 0 and v / max or 0))
    track:Show() thumb:Show()
  end
  -- move the list to v (px from its top): only whole cards in the view show
  function V:Place(v)
    v = v or self.scroll or 0
    local h = self:ViewH()
    C:ClearAllPoints()
    C:SetPoint("TOPLEFT", V, "TOPLEFT", 0, v)
    -- (its height unknown yet, before it's laid out: all of them, for now)
    local known = h > 20
    for _, c in ipairs(self.cards) do
      if c.used and (not known or (c.y >= v - 1 and c.y + (c.h or 0) <= v + h + 1)) then c:Show() else c:Hide() end
    end
    self:PaintThumb(v)
  end
  -- once more on the next frame, when the game has laid it out
  local later = CreateFrame("Frame", nil, V)
  later:Hide()
  later:SetScript("OnUpdate", function() this:Hide() V:ScrollTo(V.scroll or 0) end)
  V.later = later
  function V:ScrollTo(to, animate)
    to = math.max(0, math.min(self:MaxScroll(), to))
    self.scroll = to
    A:Tween(C, "scroll", self.shownAt or to, to, animate and A:Dur("scroll", 0.16) or 0, function(_, v)
      V.shownAt = v
      V:Place(v)
    end)
  end
  -- the wheel moves a card at a time
  V:EnableMouseWheel(true)
  V:SetScript("OnMouseWheel", function()
    local cur, to = this.scroll or 0
    if (arg1 or 0) < 0 then
      for _, c in ipairs(this.cards) do if c.used and c.y > cur + 1 then to = c.y break end end
    else
      to = 0
      for _, c in ipairs(this.cards) do if c.used and c.y < cur - 1 then to = c.y end end
    end
    if to then this:ScrollTo(to, true) end
  end)
  V.content, V.cards = C, {}

  local CARD_BG, CARD_HI = { 0.075, 0.075, 0.08 }, { 0.13, 0.12, 0.09 }
  local NAME_X, NAME_W, CHIP_H, GAP = 42, 168, 18, 4
  local function tip(owner, f)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    f()
    GameTooltip:Show()
  end
  local function newChip(card)
    local c = CreateFrame("Frame", nil, card)
    c.card = card
    c:SetHeight(CHIP_H)
    flat(c, 0.1, 0.1, 0.1, 1, 0.3, 0.3, 0.3)
    c.icon = c:CreateTexture(nil, "OVERLAY")
    c.icon:SetWidth(CHIP_H - 4) c.icon:SetHeight(CHIP_H - 4)
    c.icon:SetPoint("LEFT", c, "LEFT", 2, 0)
    if c.icon.SetTexCoord then c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    c.name = text(c, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    c.name:SetPoint("LEFT", c, "LEFT", CHIP_H + 1, 0)
    c.plus = text(c, "GameFontHighlightSmall", 0.25, 1, 0.25, "LEFT")
    c.plus:SetPoint("LEFT", c.name, "RIGHT", 4, 0)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function()
      local w = this.w
      if not w then return end
      local cc = w.cc
      this:SetBackdropBorderColor(cc[1], cc[2], cc[3], 1)
      tip(this, function()
        GameTooltip:AddLine(w.hex .. w.name .. "|r")
        if w.spec then GameTooltip:AddLine(w.spec, 0.66, 0.66, 0.66) end
        if w.plus then GameTooltip:AddLine("SR+ " .. w.plus, 0.25, 1, 0.25) end
        if (w.rolls or 1) > 1 then GameTooltip:AddLine("Reserved it " .. w.rolls .. " times", 1, 0.82, 0) end
        if w.via then GameTooltip:AddLine("By whisper, through " .. w.via, 0.6, 0.8, 1) end
        if V.canRemove and V.canRemove(w.name) then GameTooltip:AddLine("Right-click: take it off", 0.6, 0.6, 0.6) end
      end)
    end)
    c:SetScript("OnMouseUp", function()
      local w, card = this.w, this.card
      if arg1 == "RightButton" and w and card and card.it and V.canRemove and V.canRemove(w.name) and V.onRemove then
        GameTooltip:Hide()
        V.onRemove(card.it.id, w.name)
      end
    end)
    c:SetScript("OnLeave", function()
      local cc = this.w and this.w.cc or { 0.3, 0.3, 0.3 }
      this:SetBackdropBorderColor(cc[1] * 0.55, cc[2] * 0.55, cc[3] * 0.55, 1)
      GameTooltip:Hide()
    end)
    return c
  end
  local function newCard()
    local card = CreateFrame("Frame", nil, C)
    flat(card, CARD_BG[1], CARD_BG[2], CARD_BG[3], 1, 0.16, 0.16, 0.17)
    card.bgColor = CARD_BG
    card.accent = card:CreateTexture(nil, "ARTWORK")
    card.accent:SetWidth(2)
    card.accent:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    card.accent:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 1, 1)
    card.iconBorder = card:CreateTexture(nil, "ARTWORK")
    card.iconBorder:SetTexture(1, 1, 1, 1)
    card.iconBorder:SetWidth(26) card.iconBorder:SetHeight(26)
    card.iconBorder:SetPoint("TOPLEFT", card, "TOPLEFT", 9, -7)
    card.icon = card:CreateTexture(nil, "OVERLAY")
    card.icon:SetWidth(24) card.icon:SetHeight(24)
    card.icon:SetPoint("CENTER", card.iconBorder, "CENTER", 0, 0)
    if card.icon.SetTexCoord then card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    card.name = text(card, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    card.name:SetPoint("TOPLEFT", card, "TOPLEFT", NAME_X, -8)
    card.name:SetWidth(NAME_W) card.name:SetHeight(14)
    card.name.sepgpTruncates = true
    card.sub = text(card, "GameFontDisableSmall", 0.6, 0.6, 0.6, "LEFT")
    card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -1)
    card.sub:SetWidth(NAME_W) card.sub:SetHeight(12)
    card.sub.sepgpTruncates = true
    card.chips = {}
    card:EnableMouse(true)
    card:SetScript("OnEnter", function()
      UI.FadeBg(this, CARD_HI, 0.12)
      if this.it and this.it.id then
        tip(this, function() GameTooltip:SetHyperlink("item:" .. this.it.id .. ":0:0:0") end)
      end
    end)
    card:SetScript("OnLeave", function()
      UI.FadeBg(this, CARD_BG, 0.25)
      GameTooltip:Hide()
    end)
    return card
  end

  -- animate = true: the cards come in one after another
  function V:SetData(items, animate)
    self.data = items
    local cw = width - 8
    local chipX, right = NAME_X + NAME_W + 10, cw - 8
    local icons = calPref("calIcons")
    local y = 0
    for i, it in ipairs(items) do
      local card = self.cards[i] or newCard()
      self.cards[i] = card
      card.it = it
      card:SetWidth(cw)
      local q = it.qc or { 0.64, 0.21, 0.93 }
      card.accent:SetTexture(q[1], q[2], q[3], 0.9)
      card.iconBorder:SetVertexColor(q[1], q[2], q[3], 0.9)
      card.icon:SetTexture(it.icon)
      UI.ShowIf(card.iconBorder, icons) UI.ShowIf(card.icon, icons)
      card.name:ClearAllPoints()
      card.name:SetPoint("TOPLEFT", card, "TOPLEFT", icons and NAME_X or 12, -8)
      card.name:SetText(it.name)
      local n = table.getn(it.who)
      card.sub:SetText((it.boss and (it.boss .. " · ") or "") ..
        (n > 1 and string.format("|cffffb347%d reserved|r", n) or "1 reserved"))
      -- the chips, left to right, onto a new line when the line is full
      local x, line = chipX, 0
      for j, w in ipairs(it.who) do
        local c = card.chips[j] or newChip(card)
        card.chips[j] = c
        c.w = w
        c.icon:SetTexture(w.icon)
        UI.ShowIf(c.icon, icons)
        c.name:ClearAllPoints()
        c.name:SetPoint("LEFT", c, "LEFT", icons and (CHIP_H + 1) or 5, 0)
        c.name:SetText(w.hex .. w.name .. "|r")
        local extra = (w.plus and ("+" .. w.plus) or "") .. ((w.rolls or 1) > 1 and (" |cffffd100x" .. w.rolls .. "|r") or "")
        c.plus:SetText(extra)
        local cwid = (icons and (CHIP_H + 1) or 5) + (c.name:GetStringWidth() or 40)
          + (extra ~= "" and ((c.plus:GetStringWidth() or 16) + 4) or 0) + 6
        cwid = math.min(cwid, right - chipX)
        c:SetWidth(cwid)
        if x + cwid > right and x > chipX then x, line = chipX, line + 1 end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(10 + line * (CHIP_H + GAP)))
        c:SetBackdropColor(w.cc[1] * 0.22, w.cc[2] * 0.22, w.cc[3] * 0.22, 1)
        c:SetBackdropBorderColor(w.cc[1] * 0.55, w.cc[2] * 0.55, w.cc[3] * 0.55, 1)
        c:Show()
        x = x + cwid + GAP
      end
      for j = n + 1, table.getn(card.chips) do card.chips[j]:Hide() end
      local h = math.max(40, 20 + (line + 1) * (CHIP_H + GAP) - GAP)
      card:SetHeight(h)
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", C, "TOPLEFT", 0, -y)
      card.y, card.h, card.used = y, h, true
      card:Show()
      if animate then
        -- in one after another: fade up and slide in from the right
        local delay, d = (i - 1) * 0.045, 0.28
        local total = A:Dur("windows", delay + d)
        if total > 0 then
          local k = total / (delay + d)
          A:Tween(card, "in", 0, 1, total, function(f, t)
            local u = (t * total - delay * k) / (d * k)
            if u < 0 then u = 0 elseif u > 1 then u = 1 end
            u = A.ease.out(u)
            f:SetAlpha(u)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", C, "TOPLEFT", (1 - u) * 16, -f.y)
          end, nil, A.ease.linear)
        else
          card:SetAlpha(1)
        end
      else
        if not A:Busy(card, "in") then card:SetAlpha(1) end
      end
      y = y + h + 5
    end
    for i = table.getn(items) + 1, table.getn(self.cards) do self.cards[i].used = nil self.cards[i]:Hide() end
    C:SetHeight(math.max(1, y - 5))
    self.contentH = math.max(0, y - 5)
    if animate then self.scroll = 0 end
    self:ScrollTo(self.scroll or 0)
    later:Show()
  end
  -- (its size is known only once it's laid out: place the cards again then)
  V:SetScript("OnSizeChanged", function() this:ScrollTo(this.scroll or 0) end)
  V:SetScript("OnShow", function() this:ScrollTo(this.scroll or 0) end)
  return V
end

local function makeRoster(parent, width)
  local A = sepgp_anim
  -- a window onto the list (V), cut at a whole line when there are more
  -- sign-ups than room (V:Fit); the list itself is R. Only the full list,
  -- opened over the rest, scrolls if even it is too tall
  local V = CreateFrame("Frame", nil, parent)
  V:SetWidth(width) V:SetHeight(20)
  local sf = CreateFrame("ScrollFrame", nil, V)
  sf:SetAllPoints(V)
  local R = CreateFrame("Frame", nil, sf)
  R:SetWidth(width) R:SetHeight(20)
  sf:SetScrollChild(R)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function()
    if not V.open then return end
    local max = math.max(0, (R:GetHeight() or 0) - (V:GetHeight() or 0))
    local v = math.max(0, math.min(max, (this:GetVerticalScroll() or 0) - (arg1 or 0) * 28))
    this:SetVerticalScroll(v)
    if v >= max - 1 then V.more:Hide() elseif max > 0 then V.more:Show() end
  end)
  -- "more below"
  V.more = V:CreateTexture(nil, "OVERLAY")
  V.more:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\caret")
  V.more:SetWidth(16) V.more:SetHeight(16)
  UI.AccentTex(V.more)
  V.more:SetPoint("BOTTOMRIGHT", V, "BOTTOMRIGHT", 0, -6)
  V.more:Hide()
  V.sf, V.list = sf, R
  R.heads, R.rows, R.notes = {}, {}, {}
  V.heads, V.rows, V.notes = R.heads, R.rows, R.notes
  local COLS, HEAD_H, ROW_H, GAP = 4, 17, 13, 7
  local colW = math.floor((width - (COLS - 1) * 10) / COLS)

  local function head(i)
    local h = R.heads[i]
    if h then return h end
    h = CreateFrame("Frame", nil, R)
    h:SetWidth(colW) h:SetHeight(HEAD_H)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetWidth(16) h.icon:SetHeight(16)
    h.icon:SetPoint("LEFT", h, "LEFT", 0, 0)
    h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    h.label = text(h, "GameFontNormalSmall", 1, 1, 1, "LEFT")
    h.label:SetPoint("LEFT", h.icon, "RIGHT", 5, 0)
    h.label:SetWidth(colW - 22)
    h.line = h:CreateTexture(nil, "ARTWORK")
    -- on the head's own edge (whole units), not under the text's middle
    h.line:SetHeight(1)
    h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 21, 1)
    h.line:SetWidth(40)
    R.heads[i] = h
    return h
  end
  local function row(i)
    local r = R.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, R)
    r:SetWidth(colW) r:SetHeight(ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints(r)
    r.num = text(r, "GameFontDisableSmall", 0.6, 0.6, 0.65, "RIGHT")
    r.num:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.num:SetWidth(18)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetWidth(12) r.icon:SetHeight(12)
    r.icon:SetPoint("LEFT", r.num, "RIGHT", 4, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetWidth(colW - 40)
    R.rows[i] = r
    return r
  end
  local function note(i)
    local n = R.notes[i]
    if n then return n end
    n = text(R, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
    n:SetWidth(width)
    R.notes[i] = n
    return n
  end

  -- as tall as maxH at most, cut between lines (never through one); the
  -- number of sign-ups that don't show
  function V:Fit(maxH)
    local full = self.full or 14
    local h, hidden = full, 0
    if maxH and full > maxH + 1 then
      h = 0
      for _, a in ipairs(self.spans or {}) do
        local c = a[2]
        -- (not just under a class name: it would stand alone)
        if c <= maxH and c > h and a[3] > 0 then
          local cuts = false
          for _, b in ipairs(self.spans) do if b[1] < c - 0.5 and b[2] > c + 0.5 then cuts = true end end
          if not cuts then h = c end
        end
      end
      h = math.max(h, 14)
      for _, a in ipairs(self.spans or {}) do if a[2] > h + 0.5 then hidden = hidden + a[3] end end
    end
    if self.target ~= h then
      local from = self:GetHeight() or h
      self.target = h
      if self.painted and math.abs(from - h) > 1 then
        -- each step on a whole screen pixel: a clip edge between pixels
        -- makes the 1 px lines under the class names flicker as it moves
        A:Tween(self, "h", from, h, A:Dur("tabs", 0.2), function(ob, v) ob:SetHeight(UI.SnapPixel(ob, v)) end)
      else
        A:Stop(self, "h")
        self:SetHeight(h)
      end
    end
    self.painted = true
    local scrollMax = math.max(0, full - h)
    if (sf:GetVerticalScroll() or 0) > scrollMax then sf:SetVerticalScroll(scrollMax) end
    if self.open and full > h + 1 and (sf:GetVerticalScroll() or 0) < scrollMax - 1 then self.more:Show() else self.more:Hide() end
    return hidden
  end

  -- e: the raid; myId: my Discord id; classOf: [player name] = class
  function V:Paint(e, myId, classOf, statusText, statusColor)
    local main = sepgp_raidcal:Choices(e)
    local by, order, statuses = {}, {}, {}
    for _, c in ipairs(main) do by[c.name] = {} table.insert(order, c.name) end
    for _, s in ipairs(e.signUps or {}) do
      local c = s.className or "?"
      if statusText[c] then
        statuses[c] = statuses[c] or {}
        table.insert(statuses[c], s)
      else
        if not by[c] then by[c] = {} table.insert(order, c) end
        table.insert(by[c], s)
      end
    end
    local byPos = function(a, b) return (tonumber(a.position) or 999) < (tonumber(b.position) or 999) end
    local nh, nr, nn, shown = 0, 0, 0, {}
    -- where each thing sits, top and bottom, and how many sign-ups it shows
    local spans = {}
    self.spans = spans
    local col, rowTop, rowH, y = 0, 0, 0, 0
    for _, cname in ipairs(order) do
      local list = by[cname]
      if table.getn(list) > 0 then
        table.sort(list, byPos)
        if col == COLS then col, rowTop, rowH = 0, rowTop + rowH + GAP, 0 end
        local x = col * (colW + 10)
        nh = nh + 1
        local h = head(nh)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", R, "TOPLEFT", x, -rowTop)
        h.icon:SetTexture(CLASS_ICON[cname] and (ICONS .. CLASS_ICON[cname]) or QUESTION)
        local r, g, b = classColor(cname)
        h.label:SetText(cname .. " |cffa8a8a8(" .. table.getn(list) .. ")|r")
        h.label:SetTextColor(r or 1, g or 0.82, b or 0.3)
        h.line:SetTexture(r or 1, g or 0.82, b or 0.3, 0.5)
        h.line:SetWidth(math.min(colW - 22, (h.label:GetStringWidth() or 40)))
        h:Show()
        table.insert(shown, h)
        table.insert(spans, { rowTop, rowTop + HEAD_H, 0 })
        local yy = HEAD_H + 2
        for _, s in ipairs(list) do
          nr = nr + 1
          local rw = row(nr)
          rw:ClearAllPoints()
          rw:SetPoint("TOPLEFT", R, "TOPLEFT", x, -(rowTop + yy))
          rw.num:SetText(s.position or "")
          rw.icon:SetTexture(specIcon(cname, s.specName))
          local who = s.name or "?"
          local mine = myId and tostring(s.userId) == tostring(myId)
          local cls = classColor(cname) and cname or (classOf[who] or classOf[string.gsub(who, "[^%a].*$", "")])
          local cr, cg, cb = classColor(cls)
          rw.name:SetText(who)
          UI.FitText(rw.name)
          rw.name:SetTextColor(cr or 0.93, cg or 0.93, cb or 0.93)
          if mine then local ac = UI:Accent() rw.bg:SetTexture(ac[1], ac[2], ac[3], 0.12) else rw.bg:SetTexture(0, 0, 0, 0) end
          rw:Show()
          table.insert(shown, rw)
          table.insert(spans, { rowTop + yy, rowTop + yy + ROW_H, 1 })
          yy = yy + ROW_H
        end
        rowH = math.max(rowH, yy)
        col = col + 1
      end
    end
    y = rowTop + rowH
    for i = nh + 1, table.getn(R.heads) do R.heads[i]:Hide() end
    for i = nr + 1, table.getn(R.rows) do R.rows[i]:Hide() end
    -- late / maybe / bench / absent: one line each
    for _, st in ipairs({ "Late", "Tentative", "Bench", "Absence" }) do
      local list = statuses[st]
      if list then
        table.sort(list, byPos)
        local names = {}
        for _, s in ipairs(list) do
          table.insert(names, "|cff808080" .. (s.position or "") .. "|r " .. (s.name or "?"))
        end
        nn = nn + 1
        local n = note(nn)
        n:ClearAllPoints()
        n:SetPoint("TOPLEFT", R, "TOPLEFT", 0, -(y + (nn == 1 and 8 or 4)))
        n:SetText("|cff" .. statusColor[st] .. statusText[st] .. " (" .. table.getn(list) .. ")|r:  " .. table.concat(names, ", "))
        n:Show()
        table.insert(shown, n)
        local top = y + (nn == 1 and 8 or 4)
        y = top + ((n:GetHeight() or 12) > 4 and n:GetHeight() or 12)
        table.insert(spans, { top, y, table.getn(list) })
      end
    end
    for i = nn + 1, table.getn(R.notes) do R.notes[i]:Hide() end
    if nh == 0 and nn == 0 then
      nn = nn + 1
      local n = note(nn)
      n:ClearAllPoints()
      n:SetPoint("TOPLEFT", R, "TOPLEFT", 0, 0)
      n:SetText("|cff808080Nobody has signed up yet.|r")
      n:Show()
      y = 14
    end
    R:SetHeight(math.max(14, y))
    self.full = math.max(14, y)
    local key0 = tostring(e.id)
    if key0 ~= R.lastRaid then R.lastRaid = key0 sf:SetVerticalScroll(0) end
    -- fade in, one after another, when the raid or its sign-ups changed
    local key = tostring(e.id) .. ":" .. table.getn(e.signUps or {})
    if key ~= R.lastKey then
      R.lastKey = key
      for i, o in ipairs(shown) do
        A:Tween(o, "in", -i * 0.05, 1, A:Dur("tabs", 0.25 + i * 0.01), function(ob, v) ob:SetAlpha(math.max(0, v)) end)
      end
    end
  end
  return V
end

-- p.srOnly: the Soft-res tab's Reserve view (softresui.lua): the same page with
-- only the soft-reserve sheets, so raiders reserve where they look for it
function UI.builders.calendar(p)
  local RC, SS = sepgp_raidcal, sepgp_srsheet
  local srOnly = p.srOnly
  p.sel = nil           -- "e:<eventId>" or "s:<sheetId>"
  p.picking = false

  -- top: Discord and the bot
  -- two views: the raids (sign-ups, soft-reserves) and the resets
  local st = UI:State()
  p.view = (not srOnly and st.calView) or "raids"
  -- (the window's side menu picks one: Calendar or Resets)
  function p:ShowView(v) if not srOnly then p.view = v st.calView = v end end
  -- the head: the page's name, how Discord stands, and "..." for the rest
  local KIT = UI.kit
  local head = KIT.head(p, srOnly and "Spell_Holy_SealOfMight" or "INV_Misc_PocketWatch_01", srOnly and "Soft-Res" or "Calendar")
  p.head = head
  -- Soft-Res: the sheets, or the loot master's side of it (one switch)
  if srOnly then
    local seg = KIT.headSeg(head, { { "reserve", "Sheet" }, { "setup", "Loot Master Tools" } }, function(key)
      local page = sepgp_ui.pages.softres
      page:ShowView(key) page:Refresh()
    end)
    seg:Set("reserve", true)
    p.seg = seg
  end
  local status = { SetText = function(_, t) p.statusText = t head:Set(nil, t) end,
    GetText = function() return p.statusText end }
  -- the "..." items: what to do here, now
  function p:MoreItems()
    local d = RC:DB()
    local out = {}
    if p.view == "resets" then return out end
    table.insert(out, { text = "Refresh", func = function()
      if not RC:DB().bot then RC:AskBot() end
      RC:RequestEvents()
      SS:Ask()
      p:Refresh()
    end })
    if srOnly then
      if IsInGuild and IsInGuild() then
        table.insert(out, { text = "New SR Sheet", func = function() p.sel = "new" p.picking = false p.newEvent = nil p:Refresh() end })
      end
      -- the loot master's side of it (softresui.lua), for everyone: set it up
      -- before a raid you'll loot
      table.insert(out, { text = "Loot Master Tools", func = function()
        local page = sepgp_ui.pages.softres
        page:ShowView("setup") page:Refresh()
      end })
    elseif d.discordId then
      table.insert(out, { text = "Unlink Discord", danger = true, func = function() RC:Unlink() p:Refresh() end })
    end
    return out
  end
  KIT.headMore(head, function() return p:MoreItems() end)
  -- (for anything that wants them by name)
  function p:More(label)
    for _, it in ipairs(self:MoreItems()) do if it.text == label then return it end end
  end

  -- left: the raids
  local L = list(p, { { title = "When", width = 80 }, { title = "Raid", width = 100 }, { title = "You", width = 30 } }, 18)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  L:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  L:SetWidth(LEFT_W)
  L.onClick = function(row, item)
    if p.sel ~= item.key then p.newRaid = nil p.role = nil p.newEvent = nil end
    p.sel = item.key
    p.picking = false
    if item.eventId then RC:RequestEvent(item.eventId) RC:CheckAccess(item.eventId) end
    p:Refresh()
  end
  for _, row in ipairs(L.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end
  -- the date in three parts, so day names, day numbers and times each line up
  L.renderRow = sepgp_ui.WhenParts

  -- right: the chosen raid
  local R = card(p)
  R:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT_W + 8, -44)
  R:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local IN = RIGHT_W - 24
  local title = UI.AccentText(line(R, "GameFontNormal", IN))
  title:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -10)
  local sub = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  local roles = line(R, "GameFontDisableSmall", IN, 0.66, 0.66, 0.66)
  roles:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -4)

  -- officers: invite the sign-ups, and sort the raid into groups (raidinvite.lua)
  local sortB = button(R, "Sort groups", function()
    local okS, err = sepgp_invite:SortGroups()
    if not okS and err then say(err) end
  end)
  sortB:SetPoint("TOPRIGHT", R, "TOPRIGHT", -10, -8)
  local inviteB = button(R, "Invite sign-ups", function()
    local okI, err = sepgp_invite:Start(p.event)
    if not okI and err then say(err) end
  end)
  inviteB:SetPoint("RIGHT", sortB, "LEFT", -6, 0)
  p.inviteB, p.sortB = inviteB, sortB
  function p:OfficerButtons(e)
    local on = e and sepgp_invite and sepgp_invite:MayRun(e)
    local w = IN
    if on then
      inviteB:Show() sortB:Show()
      w = IN - (inviteB:GetWidth() or 100) - (sortB:GetWidth() or 90) - 16
    else
      inviteB:Hide() sortB:Hide()
    end
    title:SetWidth(w) sub:SetWidth(w)
  end

  -- who signed up, as on Discord
  p.card = R
  local roster = makeRoster(R, IN)
  roster:SetPoint("TOPLEFT", roles, "BOTTOMLEFT", 0, -10)
  p.roster = roster
  -- "+7 more · Show all", by the summary when the list doesn't fit
  local allB = CreateFrame("Button", nil, R)
  allB:SetHeight(14)
  allB.text = line(allB, "GameFontNormalSmall", 160, 1, 0.82, 0.3)
  allB.text:SetJustifyH("RIGHT")
  allB.text:SetPoint("RIGHT", allB, "RIGHT", 0, 0)
  allB:SetWidth(160)
  allB:SetPoint("RIGHT", roles, "RIGHT", 0, 0)
  allB:SetScript("OnClick", function()
    p.rosterOpen = not p.rosterOpen
    -- back what the full list covered; Refresh hides what it should
    if not p.rosterOpen then for o in pairs(p.rosterHid or {}) do o:Show() end p.rosterHid = nil end
    p:Refresh()
  end)
  allB:SetScript("OnEnter", function() this.text:SetTextColor(1, 0.95, 0.7) end)
  allB:SetScript("OnLeave", function() this.text:SetTextColor(1, 0.82, 0.3) end)
  allB:Hide()
  p.rosterAll = allB

  -- your sign-up
  local signHead = UI.AccentText(line(R, "GameFontNormalSmall", IN, 1, 0.72, 0.3))
  signHead:SetPoint("TOPLEFT", roster, "BOTTOMLEFT", 0, -12)
  signHead:SetText("YOUR SIGN-UP")
  local mine = line(R, "GameFontHighlightSmall", IN)
  mine:SetPoint("TOPLEFT", signHead, "BOTTOMLEFT", 0, -4)
  p.role = nil
  local role = dropdown(R, 150, function()
    local out = {}
    local e = p.event
    local main = RC:Choices(e)
    for _, c in ipairs(main) do
      if table.getn(c.specs) == 0 then
        table.insert(out, { text = c.name, value = c.name .. "|", checked = p.role == c.name .. "|" })
      else
        -- the class in its colour; "Protection1" shown as Protection
        local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[string.upper(c.name)]
        table.insert(out, { text = c.name, title = true, color = cc and { cc.r, cc.g, cc.b } or nil })
        for _, sp in ipairs(c.specs) do
          local v = c.name .. "|" .. sp
          table.insert(out, { text = "  " .. string.gsub(sp, "%d+$", ""), value = v, checked = p.role == v })
        end
      end
    end
    if table.getn(out) == 0 then table.insert(out, { text = "This raid has no roles yet", value = false }) end
    return out
  end, function(v)
    if not v then return end
    p.role = v
    p:Refresh()
  end)
  role:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -6)
  local function roleParts()
    if not p.role then return nil end
    local _, _, c, sp = string.find(p.role, "^([^|]*)|(.*)$")
    return c, (sp ~= "" and sp or nil)
  end
  local function doSign(className, specName)
    local okS, why = RC:SignUp(p.event.id, className, specName)
    if not okS then say(why) end
    p:Refresh()
  end
  -- one switch: signed up (as the role on its left), or a status; the
  -- one you're down as is lit
  local signSeg = UI.kit.seg(R, { { "In", "Sign Up" }, { "Late", STATUS.Late }, { "Tentative", STATUS.Tentative },
    { "Bench", STATUS.Bench }, { "Absence", STATUS.Absence } }, function(key)
    if key == "In" then
      local c, sp = roleParts()
      if c then RC:SetRole(p.event, c, sp) RC:DB().lastRole = { className = c, specName = sp } end
      doSign(c, sp)
    else
      doSign(key, nil)
    end
  end, 22)
  signSeg.repick = true
  signSeg:SetPoint("LEFT", role, "RIGHT", 8, 0)
  local sign = signSeg.btns.In
  local statusBtns = {}
  for _, st in ipairs({ "Late", "Tentative", "Bench", "Absence" }) do statusBtns[st] = signSeg.btns[st] end
  p.signSeg = signSeg
  -- not linked: link here
  local linkL = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  linkL:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -4)
  local linkName = editbox(R, 160, nil, function(e) p.doLink() end)
  linkName:SetPoint("TOPLEFT", linkL, "BOTTOMLEFT", 0, -4)
  local link = button(R, "Link Discord", function() p.doLink() end)
  link:SetPoint("LEFT", linkName, "RIGHT", 6, 0)
  function p.doLink()
    local okL, why = RC:FindDiscord(linkName:GetText())
    if not okL then say(why) end
    p:Refresh()
  end

  -- the soft-reserve sheet
  local srHead = UI.AccentText(line(R, "GameFontNormalSmall", IN, 1, 0.72, 0.3))
  srHead:SetText("SOFT-RESERVES")
  local rules = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  rules:SetPoint("TOPLEFT", srHead, "BOTTOMLEFT", 0, -4)
  -- your picks: the item's icon (in a frame of its rarity colour), its link
  local picks = {}
  for i = 1, 3 do
    local fs = line(R, "GameFontHighlightSmall", IN - 24)
    fs:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 24, -6 - (i - 1) * 22)
    local ib = R:CreateTexture(nil, "ARTWORK")
    ib:SetWidth(18) ib:SetHeight(18)
    ib:SetPoint("RIGHT", fs, "LEFT", -6, 0)
    ib:SetTexture(1, 1, 1, 1)
    ib:Hide()
    local ic = R:CreateTexture(nil, "OVERLAY")
    ic:SetWidth(16) ic:SetHeight(16)
    ic:SetPoint("CENTER", ib, "CENTER", 0, 0)
    if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    ic:Hide()
    fs.iconBorder, fs.icon = ib, ic
    picks[i] = fs
  end
  -- the rules and how to reserve (by whisper, without the addon), in raid
  -- chat: the sheet's opener and officers
  p.announce = button(R, "Announce", function()
    if p.sheet then
      local _, chan = SS:Announce(p.sheet)
      say("Announced in " .. string.lower(chan) .. " chat.")
    end
  end)
  p.announce:SetHeight(18)
  p.announce:SetPoint("RIGHT", srHead, "RIGHT", 0, 0)
  p.announce:Hide()
  local choose = button(R, "Choose items", function() p.picking = true p:Refresh() end)
  local apply = button(R, "Use for this raid", function()
    if p.sheet then SS:UseForRaid(p.sheet) say("Soft-reserves for this raid: " .. (p.sheet.title or "?") .. ", " .. SS:Count(p.sheet) .. " raiders.") end
    p:Refresh()
  end)
  apply:SetPoint("LEFT", choose, "RIGHT", 6, 0)
  local lock = button(R, "Lock", function()
    if p.sheet then
      local okE, why = SS:Edit(p.sheet, { locked = not SS:IsLocked(p.sheet), lockAt = SS:IsLocked(p.sheet) and false or p.sheet.lockAt })
      if not okE then say(why) end
    end
    p:Refresh()
  end)
  lock:SetPoint("LEFT", apply, "RIGHT", 6, 0)
  local del = button(R, "Delete", function()
    if p.sheet then SS:Delete(p.sheet) p.sel = nil end
    p:Refresh()
  end, true)
  del:SetPoint("LEFT", lock, "RIGHT", 6, 0)
  -- the Calendar only shows the sheet: reserving is on the Soft-res page,
  -- the one place for it
  local go = button(R, "Soft-reserve", function()
    sepgp_ui:GoSoftRes(p.sheet and ("s:" .. p.sheet.id) or "new", p.event)
  end)
  p.go = go

  -- officers open a sheet: raid, picks each, SR+ step
  p.newRaid, p.newPer, p.newPlus = nil, 1, 10
  local raidDrop = dropdown(R, 170, function()
    local out = {}
    for _, r in ipairs(SS:Raids()) do table.insert(out, { text = r.label, value = r.short, checked = p.newRaid == r.short }) end
    return out
  end, function(v) p.newRaid = v p:Refresh() end)
  local perDrop = dropdown(R, 90, function()
    local out = {}
    for n = 1, 3 do table.insert(out, { text = n .. " each", value = n, checked = p.newPer == n }) end
    return out
  end, function(v) p.newPer = v p:Refresh() end)
  perDrop:SetPoint("LEFT", raidDrop, "RIGHT", 6, 0)
  local plusDrop = dropdown(R, 90, function()
    local out = {}
    for _, n in ipairs({ 0, 5, 10, 20 }) do table.insert(out, { text = n == 0 and "No SR+" or ("SR+ " .. n), value = n, checked = p.newPlus == n }) end
    return out
  end, function(v) p.newPlus = v p:Refresh() end)
  plusDrop:SetPoint("LEFT", perDrop, "RIGHT", 6, 0)
  local open = button(R, "Open", function()
    local e = p.event or p.newEvent
    local s, why = SS:New(p.newRaid, { per = p.newPer, plus = p.newPlus,
      raidAt = e and e.startTime or time(), lockAt = e and tonumber(e.startTime) or nil,
      eventId = e and e.id or nil, title = e and e.title or nil })
    if not s then say(why) else p.sel = e and ("e:" .. e.id) or ("s:" .. s.id) end
    p:Refresh()
  end)
  open:SetPoint("LEFT", plusDrop, "RIGHT", 6, 0)

  -- the picker: the raid's items, click to reserve
  local pickHead = UI.AccentText(line(R, "GameFontNormalSmall", IN - 280, 1, 0.72, 0.3))
  pickHead:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -12)
  local done = button(R, "Done", function() p.picking = false p.viewing = false p:Refresh() end)
  done:SetPoint("TOPRIGHT", R, "TOPRIGHT", -10, -8)
  -- find an item (by its name, or its boss's)
  local find = editbox(R, 150, function() if p.picking then p:Refresh() end end)
  find:SetPoint("RIGHT", done, "LEFT", -8, 0)
  local findL = text(R, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  findL:SetText("Find")
  findL:SetPoint("RIGHT", find, "LEFT", -6, 0)
  -- the sheet's opener and officers: reserve for someone else (a player
  -- without BoW-EPGP); empty is you
  local forL = text(R, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  forL:SetText("Reserve for")
  forL:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -40)
  local forBox = editbox(R, 120, function() if p.picking then p:Refresh() end end)
  forBox:SetPoint("LEFT", forL, "RIGHT", 8, 0)
  local forHint = text(R, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  forHint:SetPoint("LEFT", forBox, "RIGHT", 8, 0)
  forHint:SetWidth(IN - 210) forHint.sepgpTruncates = true
  forHint:SetText("empty: you. For a player without BoW-EPGP.")
  forL:Hide() forBox:Hide() forHint:Hide()
  local P = list(R, { { title = "", width = 16 }, { title = "Item", width = 182 }, { title = "Boss", width = 110 },
    { title = "Reserved by", width = 128 } }, 16, function(row)
    -- the item's icon, in a thin frame of its rarity colour
    local ib = row:CreateTexture(nil, "ARTWORK")
    ib:SetPoint("LEFT", row, "LEFT", 5, 0)
    ib:SetTexture(1, 1, 1, 1)
    row.iconBorder = ib
    local ic = row:CreateTexture(nil, "OVERLAY")
    ic:SetPoint("CENTER", ib, "CENTER", 0, 0)
    if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    row.icon = ic
    -- a boss's heading: its name across the row, a line under it
    row.head = text(row, "GameFontNormalSmall", 1, 0.82, 0, "LEFT")
    row.head:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.headLine = row:CreateTexture(nil, "ARTWORK")
    row.headLine:SetHeight(1)
    row.headLine:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.headLine:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.head:Hide() row.headLine:Hide()
  end)
  P:SetPoint("TOPLEFT", R, "TOPLEFT", 8, -36)
  P:SetPoint("BOTTOMRIGHT", R, "BOTTOMRIGHT", -8, 8)
  for _, row in ipairs(P.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end
  P.renderRow = function(row, item)
    if item.header then
      local c = UI:Accent()
      row.head:SetText(item.header)
      row.headLine:SetTexture(c[1], c[2], c[3], 0.45)
      row.head:Show() row.headLine:Show()
      row.icon:Hide() row.iconBorder:Hide()
      return
    end
    row.head:Hide() row.headLine:Hide()
    if not calPref("calIcons") then row.icon:Hide() row.iconBorder:Hide() return end
    row.icon:Show() row.iconBorder:Show()
    local k = math.max(12, math.min(20, ((row.GetHeight and row:GetHeight()) or 18) - 3))
    row.iconBorder:SetWidth(k) row.iconBorder:SetHeight(k)
    row.icon:SetWidth(k - 2) row.icon:SetHeight(k - 2)
    row.icon:SetTexture(item.icon)
    local q = item.qc
    row.iconBorder:SetVertexColor(q[1], q[2], q[3], 0.9)
    row.icon:SetVertexColor(item.hr and 0.5 or 1, item.hr and 0.5 or 1, item.hr and 0.5 or 1)
  end
  -- items the game hasn't seen yet: asked for (a hidden tooltip), then the
  -- list is drawn again once they're known (their icon and colour)
  local asked = {}
  function P:Ask(ids)
    if not calPref("calLookup") then return end
    if not P.tip then
      P.tip = CreateFrame("GameTooltip", "BoWEPGPSRScanTip", nil, "GameTooltipTemplate")
      if P.tip.SetOwner then P.tip:SetOwner(UIParent, "ANCHOR_NONE") end
    end
    local n = 0
    for _, id in ipairs(ids) do
      if not asked[id] and n < 20 then
        asked[id] = true
        n = n + 1
        pcall(function() P.tip:SetHyperlink("item:" .. id .. ":0:0:0") end)
      end
    end
    self.waiting = ids
    self.wait = 0
  end
  P.waitTick = function()
    if not this.waiting then return end
    this.wait = (this.wait or 0) + (arg1 or 0.1)
    if this.wait < 1 then return end
    local ids = this.waiting
    this.waiting = nil
    for _, id in ipairs(ids) do
      if GetItemInfo(id) then p:Refresh() return end
    end
    -- nothing came yet: the next ones
    local left = {}
    for _, id in ipairs(ids) do if not asked[id] then table.insert(left, id) end end
    if table.getn(left) > 0 then this:Ask(left) end
  end
  P:SetScript("OnUpdate", P.waitTick)
  P.onEnter = function(row, item)
    if item.header then return end
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    if item.hr then GameTooltip:AddLine("Hard-reserved", 1, 0.4, 0.4) end
    if manages(p.sheet) then GameTooltip:AddLine("Shift+click: hard-reserve", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end
  P.onClick = function(row, item)
    local s = p.sheet
    if not s or item.header then return end
    local okT, why
    if IsShiftKeyDown and IsShiftKeyDown() and manages(s) then
      okT, why = SS:ToggleHR(s, item.id)
    else
      okT, why = SS:Toggle(s, item.id, p:PickFor(s))
    end
    if not okT then say(why) end
    p:Refresh()
  end

  -- What is reserved, and by whom (makeReserved): under the sheet when
  -- there's room (no Discord raid), else over the whole card from the
  -- Reservations button
  local SL = makeReserved(R, IN + 8)
  SL.Ask = P.Ask
  SL:SetScript("OnUpdate", P.waitTick)
  SL:Hide()
  local resvHead = UI.AccentText(text(R, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  resvHead:SetWidth(IN)
  resvHead:Hide()
  local resv = button(R, "Reservations", function() p.viewing = true p:Refresh() end)
  resv:Hide()
  p.resList, p.resHead, p.resBtn = SL, resvHead, resv

  local empty = text(R, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  empty:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -12)
  empty:SetWidth(IN)

  p.status, p.list, p.card = status, L, R
  p.title, p.sub, p.roles, p.mine, p.roleDrop, p.sign, p.statusBtns = title, sub, roles, mine, role, sign, statusBtns
  p.linkL, p.linkName, p.link = linkL, linkName, link
  p.srHead, p.rules, p.picks, p.choose, p.apply, p.lock, p.del = srHead, rules, picks, choose, apply, lock, del
  p.raidDrop, p.perDrop, p.plusDrop, p.open = raidDrop, perDrop, plusDrop, open
  p.pickHead, p.done, p.picker, p.empty, p.find, p.findL = pickHead, done, P, empty, find, findL
  p.forL, p.forBox, p.forHint = forL, forBox, forHint
  -- whose picks the picker shows and changes: the name in Reserve for
  -- (the sheet's opener and officers), else mine
  function p:PickFor(sh)
    local n = manages(sh) and SS.NameOf(self.forBox:GetText() or "")
    return n or UnitName("player")
  end

  local signParts = { mine, role, signSeg, linkL, linkName, link, signHead }
  local srParts = { srHead, rules, choose, apply, lock, del, raidDrop, perDrop, plusDrop, open, go }
  for _, fs in ipairs(picks) do
    table.insert(srParts, fs) table.insert(srParts, fs.iconBorder) table.insert(srParts, fs.icon)
  end
  local headParts = { title, sub, roles, roster }
  -- what sits under the sign-up list (FitRoster measures and covers these)
  p.belowParts = {}
  for _, o in ipairs(signParts) do table.insert(p.belowParts, o) end
  for _, o in ipairs(srParts) do table.insert(p.belowParts, o) end
  local function show(t, on) for _, x in ipairs(t) do if on then x:Show() else x:Hide() end end end

  -- the soft-reserve block, under `anchor`
  local function paintSheet(anchor, s, e)
    srHead:ClearAllPoints()
    srHead:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    srHead:Show()
    rules:Show()
    for _, fs in ipairs(picks) do fs:SetText("") fs:Show() fs.icon:Hide() fs.iconBorder:Hide() end
    choose:Hide() apply:Hide() lock:Hide() del:Hide() p.announce:Hide() go:Hide()
    raidDrop:Hide() perDrop:Hide() plusDrop:Hide() open:Hide()
    if not s and not srOnly then
      rules:SetText("No soft-reserve sheet for this raid yet.")
      if IsInGuild and IsInGuild() then
        go:SetLabel("Open a soft-reserve sheet")
        go:ClearAllPoints()
        go:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 0, -8)
        go:Show()
      end
      return
    end
    if not s then
      if not p.newRaid and p.newEvent then p.newRaid = guessRaid(p.newEvent.title) end
      if IsInGuild and IsInGuild() then
        rules:SetText("No soft-reserve sheet for this raid yet. Open one:")
        if not p.newRaid then p.newRaid = guessRaid(e and e.title) end
        local r = p.newRaid and SS:Raid(p.newRaid)
        raidDrop:SetLabel(r and r.label or "Pick a raid")
        perDrop:SetLabel(p.newPer .. " each")
        plusDrop:SetLabel(p.newPlus == 0 and "No SR+" or ("SR+ " .. p.newPlus))
        raidDrop:ClearAllPoints()
        raidDrop:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 0, -6)
        raidDrop:Show() perDrop:Show() plusDrop:Show() open:Show()
        open:SetEnabledState(p.newRaid ~= nil)
      else
        rules:SetText("No soft-reserve sheet for this raid yet. Join the guild to open one.")
      end
      return
    end
    local locked = SS:IsLocked(s)
    local lockText
    if locked and not SS:IsLockedFor(s) then
      lockText = "|cff40ff40locked, but you can still pick (joined late)|r"
    elseif s.locked then lockText = "|cffff6a6alocked|r"
    elseif s.lockAt then lockText = (locked and "|cffff6a6alocked " or "locks ") .. whenText(s.lockAt) .. (locked and "|r" or "")
    else lockText = "open" end
    local nhr = 0
    for _ in pairs(s.hr or {}) do nhr = nhr + 1 end
    rules:SetText(string.format("%s · %d each · %s · %s · %d raiders%s", s.zone or "?", s.per or 1,
      (s.plus or 0) > 0 and ("SR+ " .. s.plus .. " a week") or "no SR+", lockText, SS:Count(s),
      nhr > 0 and (" · " .. nhr .. " hard-reserved") or ""))
    local ids = SS:PicksOf(s, UnitName("player"))
    for i = 1, 3 do
      local id = ids[i]
      if id then
        local plus = SS:Plus(s, UnitName("player"), id)
        picks[i]:SetText(SS:ItemLink(id) .. (plus > 0 and ("  |cff40ff40+" .. plus .. "|r") or ""))
        local _, _, _, _, _, _, _, _, tex = GetItemInfo(id)
        local q = SS:QualityColor(id)
        picks[i].icon:SetTexture(tex or QUESTION)
        picks[i].iconBorder:SetVertexColor(q[1], q[2], q[3], 0.9)
        if calPref("calIcons") then picks[i].icon:Show() picks[i].iconBorder:Show() end
      elseif i <= (s.per or 1) then
        picks[i]:SetText("|cff808080(nothing reserved)|r")
        -- an empty slot
        picks[i].icon:SetTexture(0.05, 0.05, 0.06, 1)
        picks[i].iconBorder:SetVertexColor(0.3, 0.3, 0.32, 0.8)
        if calPref("calIcons") then picks[i].icon:Show() picks[i].iconBorder:Show() end
      end
    end
    local below = picks[math.max(1, math.min(3, s.per or 1))]
    if not srOnly then
      go:SetLabel(locked and "See the soft-reserves" or "Soft-reserve")
      go:ClearAllPoints()
      go:SetPoint("TOPLEFT", below, "BOTTOMLEFT", -24, -10)
      go:Show()
      return
    end
    choose:ClearAllPoints()
    choose:SetPoint("TOPLEFT", below, "BOTTOMLEFT", -24, -10)
    choose:Show()
    choose:SetEnabledState(not SS:IsLockedFor(s))
    if manages(s) then
      apply:Show() lock:Show() del:Show() p.announce:Show()
      lock:SetLabel(locked and "Unlock" or "Lock")
      local applied = SS:Applied()
      apply:SetLabel(applied and applied.id == s.id and "In use (update)" or "Use for this raid")
    end
    p:PaintReserved(s, e, false, manages(s) and del or choose)
  end

  -- The resets, as a board of cards: the raid resets (a countdown, the
  -- share of the lockout gone as a bar, who of yours is saved), this week
  -- (the battleground, the Darkmoon Faire, Edge of Madness), the world buffs
  -- (a head that can drop now glows) and the world bosses (your lockouts).
  -- The countdowns tick every second; the cards fade in one after another.
  local WC = sepgp_worldcal
  local A = sepgp_anim
  local ICONS = "Interface\\Icons\\"
  local PW = W - 28
  local RS = CreateFrame("Frame", nil, p)
  RS:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -42)
  RS:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  RS:Hide()
  p.resets = RS
  local function inText(t, now)
    local d = (t or now) - now
    if d <= 0 then return "now" end
    if d >= 86400 then return string.format("%dd %dh", math.floor(d / 86400), math.floor(math.mod(d, 86400) / 3600)) end
    if d >= 3600 then return string.format("%dh %dm", math.floor(d / 3600), math.floor(math.mod(d, 3600) / 60)) end
    return string.format("%dm %ds", math.floor(d / 60), math.mod(d, 60))
  end
  RS.inText = inText
  -- the first icon the client has (a missing one would show as a green box)
  local function setIcon(tex, names)
    for _, n in ipairs(names) do
      if tex:SetTexture(ICONS .. n) then return end
    end
    tex:SetTexture(ICONS .. names[1])
  end
  local function heading(label, y, x)
    local h = UI.AccentText(text(RS, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    h:SetPoint("TOPLEFT", RS, "TOPLEFT", x or 0, y)
    -- capitals for the heading, not for a coloured note after it ("|cff...")
    local cut = string.find(label, "|c", 1, true)
    h:SetText(cut and (string.upper(string.sub(label, 1, cut - 1)) .. string.sub(label, cut)) or string.upper(label))
    return h
  end
  local tiles = {}
  -- a card: icon, a title, a big line, a small line, a bar at the bottom
  local function tile(x, y, w, h, iconS)
    local t = CreateFrame("Button", nil, RS)
    t:SetWidth(w) t:SetHeight(h)
    t:SetPoint("TOPLEFT", RS, "TOPLEFT", x, y)
    K.flat(t, 0.06, 0.06, 0.07, 0.95, 0.2, 0.2, 0.22)
    t.border = { 0.2, 0.2, 0.22 }
    UI.BlizzDeep(t)
    -- a wash of colour behind (the glow of a head that can drop)
    t.wash = t:CreateTexture(nil, "BORDER")
    t.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    t.wash:SetPoint("TOPLEFT", t, "TOPLEFT", 1, -1)
    t.wash:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -1, 1)
    t.wash:SetVertexColor(0.25, 0.9, 0.3, 0)
    local frame = t:CreateTexture(nil, "BORDER")
    frame:SetTexture(0, 0, 0, 0.9)
    frame:SetWidth(iconS + 2) frame:SetHeight(iconS + 2)
    frame:SetPoint("TOPLEFT", t, "TOPLEFT", 7, -7)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.icon:SetWidth(iconS) t.icon:SetHeight(iconS)
    t.icon:SetPoint("CENTER", frame, "CENTER", 0, 0)
    local tx = 7 + iconS + 8
    t.title = text(t, "GameFontDisableSmall", 0.7, 0.7, 0.7, "LEFT")
    t.title:SetPoint("TOPLEFT", t, "TOPLEFT", tx, -7)
    t.title:SetWidth(w - tx - 8) t.title:SetHeight(12) t.title.sepgpTruncates = true
    t.big = UI.AccentText(text(t, "GameFontNormal", 1, 0.82, 0, "LEFT"))
    t.big:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -2)
    t.big:SetWidth(w - tx - 8) t.big:SetHeight(16) t.big.sepgpTruncates = true
    t.sub = text(t, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
    t.sub:SetWidth(w - 14) t.sub:SetHeight(12) t.sub.sepgpTruncates = true
    t.chip = text(t, "GameFontNormalSmall", 1, 1, 1, "RIGHT")
    t.chip:SetPoint("TOPRIGHT", t, "TOPRIGHT", -7, -7)
    t.track = t:CreateTexture(nil, "ARTWORK")
    t.track:SetTexture(1, 1, 1, 0.08)
    t.track:SetHeight(3)
    t.track:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 7, 6)
    t.track:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -7, 6)
    t.track:Hide()
    t.fill = t:CreateTexture(nil, "OVERLAY")
    t.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    t.fill:SetHeight(3)
    t.fill:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 7, 6)
    t.fill:Hide()
    t.barW = w - 14
    -- (the Blizzard look: the game's status bar, a little taller, on a dark track)
    if UI.Blizz() then
      t.track:SetTexture(0, 0, 0, 0.6)
      t.track:SetHeight(6) t.fill:SetHeight(6)
      t.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    end
    -- hover: the border lights in the accent, the tooltip says more
    t:SetScript("OnEnter", function()
      local a = UI:Accent()
      this.hot = true
      this:SetBackdropBorderColor(a[1], a[2], a[3], 1)
      if this.tip then
        -- at the mouse (another addon moved a tooltip placed by hand to the corner)
        GameTooltip:SetOwner(this, "ANCHOR_CURSOR")
        if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
        for i, l in ipairs(this.tip) do
          if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
        end
        GameTooltip:Show()
      end
    end)
    -- (a tile with choices: they open from it)
    t:SetScript("OnClick", function()
      if this.menuFn then GameTooltip:Hide() UI:OpenMenu(this, this.menuFn(), 170) end
    end)
    t:SetScript("OnLeave", function()
      this.hot = nil
      local b = this.border
      this:SetBackdropBorderColor(b[1], b[2], b[3], 1)
      GameTooltip:Hide()
    end)
    table.insert(tiles, t)
    return t
  end
  -- the bar: share of a span gone (0..1), in a colour; grows in when shown
  local function setBar(t, share, r, g, b)
    if not share then t.track:Hide() t.fill:Hide() return end
    share = math.max(0, math.min(1, share))
    t.track:Show() t.fill:Show()
    t.fill:SetVertexColor(r, g, b, 0.9)
    local to = math.max(1, t.barW * share)
    if t.grow then
      t.grow = nil
      A:Tween(t.fill, "grow", 1, to, A:Dur("tabs", 0.6), function(o, v) o:SetWidth(v) end)
    elseif not A:Busy(t.fill, "grow") then
      t.fill:SetWidth(to)
    end
  end
  local function setBorder(t, r, g, b)
    -- (the Blizzard look: the game's grey border on every card)
    if UI.Blizz() then r, g, b = 0.5, 0.5, 0.5 end
    t.border = { r, g, b }
    -- (the cards refresh every second: a hovered one keeps its highlight)
    if t.hot then return end
    t:SetBackdropBorderColor(r, g, b, 1)
  end

  -- raid resets: five cards across
  local RAID_TILE = {
    raid40 = { short = "40-man raids", icon = { "INV_Misc_Head_Dragon_Black", "INV_Misc_Head_Dragon_01" } },
    ony = { short = "Onyxia's Lair", icon = { "INV_Misc_Head_Dragon_01" } },
    kara = { short = "Lower Karazhan", icon = { "Spell_Arcane_Blink", "Spell_Holy_MindVision" } },
    zg = { short = "ZG and AQ20", icon = { "Ability_Mount_JungleTiger", "INV_Misc_Idol_03" } },
    tmh = { short = "Timbermaw Hold", icon = { "INV_Misc_Pelt_Bear_01", "Ability_Racial_BearForm" } },
  }
  local GAP = 8
  heading("Raid resets", 0)
  local rw = math.floor((PW - 4 * GAP) / 5)
  RS.raids = {}
  for i, g in ipairs(WC.GROUPS) do
    local t = tile((i - 1) * (rw + GAP), -16, rw, 86, 30)
    local m = RAID_TILE[g.key] or { short = g.label, icon = { "INV_Misc_QuestionMark" } }
    setIcon(t.icon, m.icon)
    t.title:SetText(m.short)
    t.big:SetFontObject("GameFontNormalLarge") t.big.fontObject = "GameFontNormalLarge"
    t.big:SetWidth(rw - 45 - 8 - 40)
    t.chip:ClearAllPoints()
    t.chip:SetPoint("TOPRIGHT", t, "TOPRIGHT", -7, -24)
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 7, -50)
    t.group = g
    RS.raids[g.key] = t
  end

  -- this week: three cards
  heading("This week", -110)
  local ww = math.floor((PW - 2 * GAP) / 3)
  RS.bg = tile(0, -126, ww, 62, 34)
  setIcon(RS.bg.icon, { "INV_BannerPVP_01", "INV_BannerPVP_02" })
  RS.bg.title:SetText("Battleground of the day")
  RS.faire = tile(ww + GAP, -126, ww, 62, 34)
  setIcon(RS.faire.icon, { "INV_Misc_Ticket_Darkmoon_01", "INV_Misc_Ticket_Tarot_Madness", "INV_Misc_Bag_10" })
  RS.faire.title:SetText("Darkmoon Faire")
  RS.eom = tile(2 * (ww + GAP), -126, ww, 62, 34)
  setIcon(RS.eom.icon, { "Spell_Shadow_ShadowWordDominate", "Spell_Shadow_Charm" })
  RS.eom.title:SetText("Edge of Madness (Zul'Gurub)")
  for _, t in ipairs({ RS.bg, RS.faire, RS.eom }) do
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 7 + 34 + 8, -38)
    t.sub:SetWidth(ww - 7 - 34 - 16)
  end

  -- world buffs: the two heads of your side
  local BW = 236
  heading("World buffs", -196)
  RS.heads = {}
  for i, boss in ipairs({ "O", "N" }) do
    local t = tile(0, -212 - (i - 1) * 64, BW, 58, 34)
    setIcon(t.icon, boss == "O" and { "INV_Misc_Head_Dragon_01" } or { "INV_Misc_Head_Dragon_Black", "INV_Misc_Head_Dragon_01" })
    t.title:SetText(WC.HEAD[boss])
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 7 + 34 + 8, -38)
    t.sub:SetWidth(BW - 7 - 34 - 16)
    t.boss = boss
    RS.heads[boss] = t
  end
  RS.headsNote = text(RS, "GameFontDisableSmall", 0.55, 0.55, 0.55, "LEFT")
  RS.headsNote:SetPoint("TOPLEFT", RS, "TOPLEFT", 0, -342)
  RS.headsNote:SetWidth(BW) RS.headsNote:SetHeight(24)
  RS.headsNote:SetText("Heard when a head goes up in your capital; shared with the guild.")

  -- world bosses: a grid of small cards
  local BX = BW + 12
  heading("World bosses  |cff8a8a8a(a 7-day lockout each)|r", -196, BX)
  local cols = 3
  local bwid = math.floor((PW - BX - (cols - 1) * 6) / cols)
  local BOSS_ICON = {
    azuregos = { "INV_Misc_Head_Dragon_Blue", "Spell_Frost_FrostShock" },
    kazzak = { "Spell_Shadow_SummonFelGuard", "Spell_Shadow_SummonFelHunter" },
    emeriss = { "INV_Misc_Head_Dragon_Green" }, lethon = { "INV_Misc_Head_Dragon_Green" },
    taerar = { "INV_Misc_Head_Dragon_Green" }, ysondre = { "INV_Misc_Head_Dragon_Green" },
    nerubian = { "Spell_Nature_Web", "Spell_Shadow_Charm" },
    reaver = { "Spell_Shadow_DeathScream", "Spell_Shadow_Charm" },
    ostarius = { "INV_Misc_Head_Dragon_Bronze", "Spell_Holy_SealOfMight" },
    concavius = { "Spell_Shadow_ShadesOfDarkness", "Spell_Shadow_Charm" },
    cowking = { "Ability_Hunter_Pet_Bear", "INV_Misc_QuestionMark" },
  }
  RS.bosses = {}
  for i, b in ipairs(WC.BOSSES) do
    local c, r = math.mod(i - 1, cols), math.floor((i - 1) / cols)
    local t = tile(BX + c * (bwid + 6), -212 - r * 40, bwid, 36, 22)
    setIcon(t.icon, BOSS_ICON[b.key] or { "INV_Misc_QuestionMark" })
    t.title:SetText(b.name)
    t.title:SetFontObject("GameFontHighlightSmall") t.title.fontObject = "GameFontHighlightSmall"
    t.big:SetFontObject("GameFontHighlightSmall") t.big.fontObject = "GameFontHighlightSmall"
    t.big:SetHeight(12)
    t.boss = b
    RS.bosses[b.key] = t
  end

  -- a head that can drop: its card breathes green
  local function breathe(t, on)
    -- (the Blizzard look: no coloured wash; its green text says it)
    if UI.Still() then on = false end
    if on then
      A:Loop(t, "breathe", function(o, tt)
        local v = tt and (0.08 + 0.08 * math.sin(tt * 3)) or 0.12
        o.wash:SetVertexColor(0.25, 0.9, 0.3, v)
      end)
    else
      A:Stop(t, "breathe")
      t.wash:SetVertexColor(0.25, 0.9, 0.3, 0)
    end
  end

  function p:Resets()
    local now = time()
    local mySide = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
    for _, g in ipairs(WC.GROUPS) do
      local t = RS.raids[g.key]
      local nextAt = WC:NextReset(g.key, now)
      local period = (WC.REALMS[WC:Realm()][g.key] or { 7 })[1] * 86400
      local saved = WC:SavedFor(g, now)
      t.big:SetText(nextAt and inText(nextAt, now) or "?")
      t.sub:SetText(nextAt and date("%a %b %d, %H:%M", nextAt) or "")
      if table.getn(saved) > 0 then
        t.chip:SetText("|cffff6a6aSAVED|r")
        setBorder(t, 0.45, 0.16, 0.16)
      else
        t.chip:SetText("|cff40ff40FREE|r")
        setBorder(t, 0.2, 0.2, 0.22)
      end
      -- the time: all the room the chip leaves, a size smaller before it's cut
      t.big:SetWidth(math.max(40, (t:GetWidth() or 120) - 45 - 8 - math.floor((t.chip:GetStringWidth() or 36) + 6)))
      UI.FitText(t.big)
      -- the bar: how much of this lockout is gone
      local ac = UI:Accent()
      setBar(t, nextAt and (1 - (nextAt - now) / period), ac[1], ac[2], ac[3])
      t.tip = { g.label, "Resets " .. (nextAt and date("%A %b %d, %H:%M", nextAt) or "?") .. " (your clock)." }
      local raids = table.concat(g.raids, ", ")
      if raids ~= g.label then table.insert(t.tip, "Raids: " .. raids) end
      table.insert(t.tip, table.getn(saved) > 0 and ("Saved: " .. table.concat(saved, "; ")) or "None of your characters is saved.")
    end
    local bg, nextBg, bgAt = WC:Battleground(now)
    RS.bg.big:SetText(bg)
    RS.bg.sub:SetText("Tomorrow: " .. nextBg .. "  ·  in " .. inText(bgAt, now))
    sepgp_ui.FitText(RS.bg.sub)
    setBar(RS.bg, 1 - (bgAt - now) / 86400, 0.35, 0.6, 1)
    RS.bg.tip = { "Battleground of the day", "Today: " .. bg, "Tomorrow: " .. nextBg, "Changes at midnight (server time)." }
    local place, moves, off = WC:Faire(now)
    RS.faire.big:SetText(off and ("|cff8a8a8a" .. place .. "|r") or place)
    RS.faire.sub:SetText((off and "Closed today (Wednesday)  ·  " or "") .. "moves in " .. inText(moves, now))
    RS.faire.chip:SetText(off and "|cffff6a6aCLOSED|r" or "|cff40ff40OPEN|r")
    setBar(RS.faire, 1 - (moves - now) / (7 * 86400), 0.8, 0.45, 1)
    RS.faire.tip = { "Darkmoon Faire", place .. (off and " (closed on Wednesdays)" or ""),
      "Moves on " .. date("%A %b %d", moves) .. "." }
    local eom, eomAt, eomHow, eomEvery = WC:EdgeOfMadness(now)
    eomEvery = eomEvery or 14 * 86400
    RS.eom.big:SetText(eom)
    RS.eom.sub:SetText("Next boss in " .. inText(eomAt, now))
    RS.eom.chip:SetText(eomHow == "seen" and "|cff40ff40SEEN|r" or eomHow == "set" and "|cffffd100SET|r" or "")
    setBar(RS.eom, 1 - (eomAt - now) / eomEvery, 0.55, 0.9, 0.45)
    local days = math.floor(eomEvery / 86400 + 0.5)
    RS.eom.tip = { "Edge of Madness", "In Zul'Gurub now: " .. eom .. " (each boss " .. days .. " days)",
      "Changes " .. date("%A %b %d, %H:%M", eomAt) .. ".",
      eomHow == "seen" and "Seen in Zul'Gurub lately (by you or a guildie)." or eomHow == "set" and "Set by an officer." or
        "From the rotation; seeing one of the four in Zul'Gurub puts it right.",
      admin() and "|cff8a8a8aClick: say which boss it is now (shared with the guild).|r" or nil }
    RS.eom.menuFn = admin() and function()
      local out = {}
      for _, n in ipairs(WC:EomRule()[3]) do
        local name = n
        table.insert(out, { text = "It's " .. name .. " Now", checked = name == eom, func = function()
          WC:SawEom(name, WC:Now(), "set")
          if sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
        end })
      end
      return out
    end or nil

    -- world buffs: your side's heads
    local heard = {}
    for _, h in ipairs(WC:Heads(now)) do
      if h.side == mySide and not heard[h.boss] then heard[h.boss] = h end
    end
    for boss, t in pairs(RS.heads) do
      local h = heard[boss]
      local city = WC.SIDE[mySide]
      if h and h.ready > now then
        t.big:SetText(UI.AccentHex() .. "Up|r  ·  can drop in " .. inText(h.ready, now))
        t.sub:SetText("Seen " .. date("%H:%M", h.t) .. " by " .. (h.by or "?"))
        t.chip:SetText("")
        local ac = UI:Accent()
        setBar(t, 1 - (h.ready - now) / (2 * 3600), ac[1], ac[2], ac[3])
        breathe(t, false)
      else
        t.big:SetText("|cff40ff40Can drop now|r")
        t.sub:SetText(h and ("Last seen " .. date("%H:%M", h.t) .. " by " .. (h.by or "?")) or ("None seen lately in " .. city))
        t.chip:SetText("|cff40ff40READY|r")
        setBar(t, nil)
        breathe(t, true)
      end
      t.tip = { WC.HEAD[boss] .. " (" .. city .. ")", "The buff can go up once every 2 hours.",
        h and ("Last one: " .. date("%H:%M", h.t) .. ", seen by " .. (h.by or "?") .. ".") or "None heard of in the last hours." }
    end

    -- world bosses: your lockout on each
    for key, t in pairs(RS.bosses) do
      local lock = WC:BossLock(key, nil, now)
      local seen = WC:DB().seen[key]
      if lock then
        t.big:SetText("|cffff6a6aLocked|r " .. inText(lock, now))
        setBorder(t, 0.45, 0.16, 0.16)
        t.icon:SetVertexColor(0.55, 0.55, 0.55)
      else
        t.big:SetText("|cff40ff40You can kill it|r")
        setBorder(t, 0.2, 0.2, 0.22)
        t.icon:SetVertexColor(1, 1, 1)
      end
      t.tip = { t.boss.name, t.boss.zone, lock and ("You can kill it again " .. date("%A %b %d, %H:%M", lock) .. ".") or "No lockout: you can kill it.",
        seen and ("Last kill heard of: " .. date("%b %d %H:%M", seen) .. ".") or "No kill heard of yet." }
    end
  end

  -- shown: the cards fade in one after another, the bars grow in; then the
  -- countdowns tick every second
  function RS:Enter()
    for i, t in ipairs(tiles) do
      t.grow = true
      A:Tween(t, "in", -i * 0.06, 1, A:Dur("tabs", 0.25 + i * 0.012), function(o, v) o:SetAlpha(math.max(0, v)) end)
    end
  end
  RS:SetScript("OnUpdate", function()
    this.tick = (this.tick or 0) - (arg1 or 0)
    if this.tick > 0 then return end
    this.tick = 1
    p:Resets()
  end)
  RS:SetScript("OnHide", function()
    for _, t in pairs(RS.heads) do breathe(t, false) end
  end)

  function p:Refresh()
    if p.view == "resets" then
      L:Hide() R:Hide()
      if not RS:IsShown() then RS:Show() RS:Enter() end
      head:Set("Resets", nil, "Spell_Holy_BorrowedTime")
      status:SetText("Realm: " .. WC:Realm() .. " · times in your clock")
      head:PlaceMore()
      return self:Resets()
    end
    RS:Hide() L:Show() R:Show()
    if srOnly then head:Set("Soft-Res", nil, "Spell_Holy_SealOfMight") else head:Set("Calendar", nil, "INV_Misc_PocketWatch_01") end
    local d = RC:DB()
    local bot = d.bot
    local s
    if srOnly then
      s = "Pick a raid on the left, then Choose items."
    elseif not bot then
      s = "|cffff8a6aNo Discord bot answering.|r Sign-ups need RaidCalendarBot running in the guild."
    elseif not d.discordId then
      s = "Bot: " .. bot .. " · |cffffd100Discord not linked|r"
    else
      s = "Bot: " .. bot .. " · |cff40ff40Discord linked|r"
    end
    if d.lastUpdated and not srOnly then s = s .. " · updated " .. K.ago(d.lastUpdated) end
    status:SetText(s)
    head:PlaceMore()

    -- the list: Discord raids, then sheets of no raid
    local rows = {}
    for _, e in ipairs(srOnly and {} or RC:Upcoming()) do
      table.insert(rows, { key = "e:" .. e.id, eventId = e.id, t = tonumber(e.startTime) or 0, when = tonumber(e.startTime),
        cells = { "", e.title or "?", youText(RC:MySignup(e)) } })
    end
    local now = time()
    for _, sh in ipairs(SS:List()) do
      -- (the Calendar: the raids only; their sheets are on the Soft-res page)
      if srOnly and (sh.raidAt or 0) > now - 2 * 86400 then
        table.insert(rows, { key = "s:" .. sh.id, sheetId = sh.id, t = sh.raidAt or 0, when = sh.raidAt,
          cells = { "", (srOnly and "" or "|cffc08cffSR|r ") .. (sh.title or sh.zone or "?"),
            srOnly and table.getn(SS:PicksOf(sh, UnitName("player"))) > 0 and "|cff40ff40SR|r" or "" } })
      end
    end
    table.sort(rows, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.key < b.key end)
    -- the one chosen isn't listed any more (the raid is over): the next one
    local listed = p.sel == "new"
    for _, r in ipairs(rows) do if r.key == p.sel then listed = true end end
    if not listed then p.sel = rows[1] and rows[1].key or nil end
    for _, r in ipairs(rows) do
      if r.key == p.sel then r.bg = { UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 0.16 } end
    end
    L:SetData(rows)

    -- what's chosen
    local e, sh
    local _, _, kind, id = string.find(p.sel or "", "^(%a):(.*)$")
    if kind == "e" then e = d.events[id] sh = e and SS:ForEvent(e.id)
    elseif kind == "s" then sh = SS:Get(id) end
    if p.sel == "new" then e = nil sh = nil
    elseif kind and not e and not sh and rows[1] then
      -- the raid is gone (ended, or deleted): the next one
      p.sel = rows[1].key
      return self:Refresh()
    end
    p.event, p.sheet = e, sh
    p:OfficerButtons(e and not p.picking and not p.viewing and e or nil)

    show(headParts, false) show(signParts, false) show(srParts, false)
    p.announce:Hide()
    p.rosterAll:Hide()
    pickHead:Hide() done:Hide() P:Hide() empty:Hide()
    -- (hidden only when leaving the picker: hiding an edit box takes its
    -- focus, and the keys typed after the first letter went to the game)
    local picking = p.picking and sh and true or false
    sepgp_ui.ShowIf(p.find, picking) sepgp_ui.ShowIf(p.findL, picking)
    local forOn = picking and manages(sh) and true or false
    sepgp_ui.ShowIf(p.forL, forOn) sepgp_ui.ShowIf(p.forBox, forOn) sepgp_ui.ShowIf(p.forHint, forOn)
    if not forOn and p.forBox.ClearFocus then p.forBox:ClearFocus() end
    if not picking and p.find.ClearFocus then p.find:ClearFocus() end
    p.resList.wasShown = p.resList:IsShown() p.resList:Hide() p.resHead:Hide() p.resBtn:Hide()
    if not sh then p.viewing = false end
    if p.viewing and sh then
      pickHead:SetText(string.format("RESERVATIONS · %s", string.upper(sh.zone or "?")))
      pickHead:Show() done:Show()
      p:PaintReserved(sh, e, true)
      return
    end

    if p.picking and sh then
      local items = SS:Items(sh.raid)
      local tbl = SS:Table(sh)
      local who = p:PickFor(sh)
      local myIds = {}
      for _, x in ipairs(SS:PicksOf(sh, who)) do myIds[x] = true end
      P:ClearAllPoints()
      P:SetPoint("TOPLEFT", R, "TOPLEFT", 8, manages(sh) and -62 or -36)
      P:SetPoint("BOTTOMRIGHT", R, "BOTTOMRIGHT", -8, 8)
      local data = {}
      local q = string.lower(p.find:GetText() or "")
      local unknown = {}
      local lastBoss
      for _, it in ipairs(items) do
        local name = SS:ItemName(it.id)
        if q == "" or string.find(string.lower(name), q, 1, true) or string.find(string.lower(it.boss or ""), q, 1, true) then
          local who = {}
          for _, r in ipairs(tbl[it.id] or {}) do table.insert(who, r.name .. (r.plus and ("+" .. r.plus) or "")) end
          local _, _, iq, _, _, _, _, _, tex = GetItemInfo(it.id)
          if not tex then table.insert(unknown, it.id) end
          local row = { id = it.id, hr = sh.hr and sh.hr[it.id], icon = tex or "Interface\\Icons\\INV_Misc_QuestionMark",
            qc = SS:QualityColor(it.id),
            cells = { "", SS:QualityHex(it.id) .. name .. "|r", it.boss, table.concat(who, ", ") } }
          if row.hr then row.cells[2] = "|cff808080" .. name .. "|r" row.cells[4] = "|cffff6a6aHard-reserved|r" end
          if myIds[it.id] then row.bg = { UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 0.18 } end
          -- (the items come boss by boss: a heading before each boss's)
          if it.boss and it.boss ~= lastBoss then
            lastBoss = it.boss
            local c = UI:Accent()
            table.insert(data, { header = it.boss, key = "boss:" .. it.boss, bg = { c[1], c[2], c[3], 0.10 }, cells = { "", "", "", "" } })
          end
          table.insert(data, row)
        end
      end
      local n = table.getn(SS:PicksOf(sh, who))
      pickHead:SetText(string.format("PICK %d OF %d%s · %s%s", n, sh.per or 1,
        who ~= UnitName("player") and (" FOR " .. string.upper(who)) or "", string.upper(sh.zone or "?"),
        SS:IsLockedFor(sh, who) and " · LOCKED" or ""))
      pickHead:Show() done:Show() P:Show()
      P:SetData(data)
      if table.getn(unknown) > 0 and not P.waiting then P:Ask(unknown) end
      return
    end

    if p.sel == "new" then
      if not (IsInGuild and IsInGuild()) then p.sel = nil return end
      title:SetText("New soft-reserve sheet")
      sub:SetText(p.newEvent and ("For " .. (p.newEvent.title or "?") .. ", " .. date("%A %b %d %H:%M", tonumber(p.newEvent.startTime) or 0) .. ".")
        or "Pick the raid, how many items each, and SR+. Raiders then pick their items here.")
      title:Show() sub:Show()
      paintSheet(sub, nil, p.newEvent)
      return
    end

    if not e and not sh then
      empty:SetText(srOnly and ("No soft-reserve sheet open yet. When the raid's sheet is opened, it shows here: pick it, then Choose items."
          .. ((IsInGuild and IsInGuild()) and "\n\nRunning the raid? New SR sheet opens one." or "")) or bot and "No raids coming up. Click Refresh to ask the bot." or
        "Raids show here from Discord (raid-helper) once RaidCalendarBot answers in the guild.\n\nOfficers can still open soft-reserve sheets: New SR sheet.")
      empty:Show()
      return
    end

    if e then
      title:SetText(e.title or "?")
      local ends = tonumber(e.endTime)
      sub:SetText(string.format("%s %s%s%s", date("%A %b %d", tonumber(e.startTime) or 0),
        date("%H:%M", tonumber(e.startTime) or 0), ends and ("-" .. date("%H:%M", ends)) or "",
        e.leaderName and (" · led by " .. e.leaderName) or ""))
      roles:SetText(self:RosterSummary(e))
      show(headParts, true)
      self:PaintRoster(e, d)
      self:ShowSignup(e, d, bot)
      paintSheet((d.discordId and role) or p.linkName, sh, e)
      self:FitRoster()
    else
      -- (its Discord raid, if any: the specs people signed up with)
      p.whoEvent = sh.eventId and d.events[tostring(sh.eventId)] or nil
      title:SetText((sh.title or sh.zone or "?"))
      sub:SetText(string.format("%s · opened by %s", date("%A %b %d %H:%M", sh.raidAt or 0), sh.by or "?"))
      title:Show() sub:Show()
      paintSheet(sub, sh, nil)
    end
  end
  -- "10/40 signed · Tanks 1 · Healers 3 · Ranged 1 · Melee 5"
  local ROLE_WORD = { Tank = "Tanks", Healer = "Healers", Ranged = "Ranged", Melee = "Melee" }
  function p:RosterSummary(e)
    local n, roles = 0, { Tank = 0, Healer = 0, Ranged = 0, Melee = 0 }
    for _, su in ipairs(e.signUps or {}) do
      if not STATUS[su.className or ""] then
        n = n + 1
        local r = UI.rosterRole(su.className, su.specName)
        if r and roles[r] then roles[r] = roles[r] + 1 end
      end
    end
    local lim = tonumber(e.limit)
    local out = string.format("|cffffffff%d%s|r signed", n, lim and lim > 0 and ("/" .. lim) or "")
    for _, r in ipairs({ "Tank", "Healer", "Ranged", "Melee" }) do
      out = out .. string.format("  ·  %s |cffffffff%d|r", ROLE_WORD[r], roles[r])
    end
    return out
  end
  function p:PaintRoster(e, d)
    local classOf = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
      local n, _, _, _, class = GetGuildRosterInfo(i)
      if n and class then classOf[n] = class end
    end
    if self.rosterFor ~= e.id then
      self.rosterFor = e.id
      self.rosterOpen = nil
      for o in pairs(self.rosterHid or {}) do o:Show() end
      self.rosterHid = nil
    end
    self.roster:Paint(e, d.discordId, classOf, STATUS, STATUS_COLOR)
  end
  -- once everything under the list is drawn: the list gets the card's room
  -- left over; what doesn't fit is behind "Show all", which opens the whole
  -- list over your sign-up and the soft-reserves
  -- a reserver's class (guild roster, else the raid) and spec (their Discord
  -- sign-up: this raid's first, else any other raid's)
  function p:WhoIs(name, e, classOf)
    local ln = string.lower(name)
    local function matches(su)
      local n = string.lower(su.name or "")
      if n == ln then return true end
      for w in string.gfind(n, "%a+") do if w == ln then return true end end
    end
    local found
    local function look(ev)
      for _, su in ipairs((ev and ev.signUps) or {}) do
        if not found and matches(su) and not STATUS[su.className or ""] then found = su end
      end
    end
    look(e)
    if not found then for _, ev in pairs(RC:DB().events or {}) do if not found then look(ev) end end end
    local class = classOf[name]
    if not class and UnitClass then
      for i = 1, (GetNumRaidMembers and GetNumRaidMembers()) or 0 do
        local n, _, _, _, c = GetRaidRosterInfo(i)
        if n == name then class = c end
      end
    end
    -- raid-helper's class can be a role (Tank, Healer): the spec says which
    local spec = found and found.specName and specName(found.specName)
    if not class and found and CLASS_ICON[found.className or ""] and not ROLE_OF_CLASS[found.className] then class = found.className end
    if not class and found and RAID_CLASS_COLORS and RAID_CLASS_COLORS[string.upper(found.className or "")] then class = found.className end
    return class, (spec ~= "" and spec or nil), found and found.className
  end

  -- the reservations list (see SL): under the sheet (full = false: only if
  -- the card has room, i.e. no Discord raid; else the Reservations button,
  -- after the button `after`), or over the card (full = true)
  function p:PaintReserved(s, e, full, after)
    local SL, head, btn = self.resList, self.resHead, self.resBtn
    if not calPref("calReserved") then return end
    local tbl = SS:Table(s)
    local classOf = {}
    for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
      local n, _, _, _, class = GetGuildRosterInfo(i)
      if n and class then classOf[n] = class end
    end
    local data, unknown, people, nItems, n = {}, {}, {}, 0, 0
    for _, it in ipairs((SS:Items(s.raid))) do
      local rs = tbl[it.id]
      if rs and table.getn(rs) > 0 then
        nItems = nItems + 1
        local list = {}
        for _, r in ipairs(rs) do table.insert(list, r) end
        table.sort(list, function(a, b)
          if (a.plus or 0) ~= (b.plus or 0) then return (a.plus or 0) > (b.plus or 0) end
          return a.name < b.name
        end)
        local _, _, _, _, _, _, _, _, tex = GetItemInfo(it.id)
        if not tex then table.insert(unknown, it.id) end
        local who = {}
        for _, r in ipairs(list) do
          if not people[r.name] then people[r.name] = true n = n + 1 end
          local class, spec, role = self:WhoIs(r.name, e or self.whoEvent, classOf)
          local cr, cg, cb = classColor(class)
          table.insert(who, { name = r.name, plus = r.plus, rolls = r.rolls, via = r.via,
            hex = cr and string.format("|cff%02x%02x%02x", cr * 255, cg * 255, cb * 255) or "|cffffffff",
            cc = { cr or 0.5, cg or 0.5, cb or 0.5 },
            icon = spec and specIcon(class or role, spec) or (class and CLASS_ICON[class] and (ICONS .. CLASS_ICON[class])) or QUESTION,
            spec = spec or class })
        end
        table.insert(data, { id = it.id, boss = it.boss, icon = tex or QUESTION, qc = SS:QualityColor(it.id),
          name = SS:QualityHex(it.id) .. SS:ItemName(it.id) .. "|r", who = who })
      end
    end
    if not full and e then
      -- the card is the sign-ups': a button opens the list over it
      btn:ClearAllPoints()
      btn:SetPoint("LEFT", after, "RIGHT", 6, 0)
      btn:SetLabel(n > 0 and string.format("Reservations (%d)", n) or "Reservations")
      btn:Show()
      return
    end
    head:ClearAllPoints()
    if full then
      head:SetPoint("TOPLEFT", self.card, "TOPLEFT", 12, -40)
    else
      head:SetPoint("TOPLEFT", self.choose, "BOTTOMLEFT", 0, -16)
    end
    if n == 0 then
      head:SetText(full and "|cffa8a8a8Nobody has reserved anything yet.|r" or "RESERVED  |cffa8a8a8· nobody yet|r")
      head:Show()
      return
    end
    SL:ClearAllPoints()
    if full then
      SL:SetPoint("TOPLEFT", self.card, "TOPLEFT", 8, -36)
    else
      head:SetText(string.format("RESERVED  |cffa8a8a8· %d item%s · %d raider%s|r", nItems, nItems == 1 and "" or "s", n, n == 1 and "" or "s"))
      head:Show()
      SL:SetPoint("TOPLEFT", head, "BOTTOMLEFT", -4, -6)
    end
    -- (down to the card's bottom: measured, see ViewH)
    SL.bottomTo, SL.bottomPad = self.card, 8
    -- in one after another when it is first shown (or another sheet's)
    local key = (s.id or "") .. (full and ":full" or "")
    local animate = not SL.wasShown or SL.key ~= key
    SL.key = key
    -- the sheet's opener and officers take anyone's pick off; you, yours
    SL.canRemove = function(name) return name == UnitName("player") or manages(s) end
    SL.onRemove = function(id, name)
      local okR, why = SS:RemovePick(s, name, id)
      if not okR then say(why) end
      p:Refresh()
    end
    SL:Show()
    SL:SetData(data, animate)
    if table.getn(unknown) > 0 and not SL.waiting then SL:Ask(unknown) end
  end

  -- the game lays new rows out only when it draws them: what FitRoster
  -- measured right after painting can be the old layout, so it measures
  -- once more on the next frame (and the button under the list stays in)
  local refit = CreateFrame("Frame", nil, p)
  refit:Hide()
  refit:SetScript("OnUpdate", function()
    this:Hide()
    if p.card and p.card:IsVisible() and p.roster:IsShown() then p:FitRoster(true) end
  end)
  function p:FitRoster(again)
    if not again then refit:Show() end
    local V, C = self.roster, self.card
    local ok, top, bottom, under = pcall(function()
      local vTop, vBottom = V:GetTop(), V:GetBottom()
      local low = vBottom
      -- your sign-up and the soft-reserves: what shows, an empty line aside
      for _, o in ipairs(self.belowParts) do
        local blank = o:GetObjectType() == "FontString" and (o:GetText() or "") == ""
        if o:IsShown() and not blank and o:GetBottom() then low = math.min(low, o:GetBottom()) end
      end
      return C:GetTop() - vTop, C:GetBottom(), vBottom - low
    end)
    if not ok or not top or not bottom then V:Fit(nil) self.rosterAll:Hide() return end
    local cardH = C:GetHeight()
    local open = self.rosterOpen
    V.open = open
    local hidden = V:Fit(open and (cardH - top - 10) or math.max(40, cardH - top - under - 4))
    if open then
      -- the rest of the card waits under the list (shown again on "Show less")
      local hid = self.rosterHid or {}
      self.rosterHid = hid
      for _, o in ipairs(self.belowParts) do
        if o:IsShown() then hid[o] = true o:Hide() end
      end
      self.rosterAll.text:SetText("Show less")
      self.rosterAll:Show()
    elseif hidden > 0 then
      self.rosterAll.text:SetText("|cffa8a8a8+" .. hidden .. " more ·|r Show all")
      self.rosterAll:Show()
    else
      self.rosterAll:Hide()
    end
  end
  -- your sign-up to raid e (its own function: the client's Lua allows a
  -- function 32 upvalues)
  function p:ShowSignup(e, d, bot)
      signHead:Show()
      local su = RC:MySignup(e)
      if not d.discordId then
        mine:SetText("Not linked to Discord.")
        mine:Show()
        local lk = RC.linking
        if lk and lk.step == "confirm" then linkL:SetText("|cffffd100Check Discord: the bot sent you a message to confirm.|r")
        elseif lk and lk.step == "find" then linkL:SetText("Looking for " .. (lk.name or "?") .. " on Discord...")
        elseif lk and lk.step == "notfound" then linkL:SetText("|cffff6a6aNo one called " .. (lk.name or "?") .. " on the guild's Discord.|r")
        elseif lk and lk.step == "refused" then linkL:SetText("|cffff6a6aNot confirmed on Discord. Try again.|r")
        else linkL:SetText("Your Discord name (not the display name), to sign up from the game:") end
        linkL:Show() linkName:Show() link:Show()
        link:SetEnabledState(bot ~= nil)
      else
        if su then
          local c = su.className
          if STATUS[c] then mine:SetText("You're down as |cff" .. STATUS_COLOR[c] .. STATUS[c] .. "|r.")
          else mine:SetText("|cff40ff40Signed up|r as " .. tostring(c) .. (su.specName and (" (" .. su.specName .. ")") or "")) end
        else
          mine:SetText("You haven't signed up yet.")
        end
        if RC.pending then mine:SetText(mine:GetText() .. "  |cffffd100Sending...|r") end
        if e.channelId and d.access[tostring(e.channelId)] == false then
          mine:SetText("|cffff6a6aYou can't sign up in this raid's Discord channel.|r")
        end
        if not p.role then
          -- what you signed up as; else what you used for this kind of raid,
          -- else the last one you used
          local c, sp
          if su and not STATUS[su.className or ""] then c, sp = su.className, su.specName end
          if not c then c, sp = RC:Role(e) end
          if not c and d.lastRole then c, sp = d.lastRole.className, d.lastRole.specName end
          if c then p.role = c .. "|" .. (sp or "") end
        end
        local c, sp = roleParts()
        local spShown = sp and string.gsub(sp, "%d+$", "")
        role:SetLabel(c and (sp and (c .. " · " .. spShown) or c) or "Pick your role")
        mine:Show() role:Show() signSeg:Show()
        local signedAs = su and not STATUS[su.className] and (su.className .. "|" .. (su.specName or "")) or nil
        local inLabel = "Sign Up"
        if signedAs then inLabel = (p.role and p.role ~= signedAs) and "Change" or "Signed Up" end
        signSeg:SetText("In", inLabel)
        sign:SetEnabledState(c ~= nil and not RC.pending)
        for _, b in pairs(statusBtns) do b:Show() b:SetEnabledState(not RC.pending) end
        local cur = su and (STATUS[su.className] and su.className or "In") or nil
        if cur then signSeg:Set(cur) else signSeg.current = nil signSeg:Paint(true) end
      end
  end
end

-- GLOBALS: sepgp, sepgp_ui, sepgp_raidcal, sepgp_srsheet, sepgp_worldcal
