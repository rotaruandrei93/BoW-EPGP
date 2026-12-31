-- rankingsui.lua
-- The Rankings page (Raid > Rankings): the guild's raids from Chronicle
-- (chronicle.lua, brought in by the guild's bot).
--   Last raids: a podium (gold, silver, bronze) and every player's bar for
--               a raid, or one boss of it; damage or healing
--   Guild:      the best average DPS / HPS of the last 30 days
--   You:        your average score, its trend raid by raid, your best fights
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local A = sepgp_anim
local text, button, dropdown, card = K.text, K.button, K.dropdown, K.card
local CH = sepgp_chronicle

local W = K.W - 28            -- 752
local fitRows -- (below: the top row and the bar, fitted to the page)
local LEFT_W = 300
local MINI_H = 54
local RIGHT_W = W - LEFT_W - 8 -- 444
local ROW = 19
-- the cards were laid out for a 500-tall window: they grow with it, and
-- their lists get the rows that fit (the footer keeps two lines under them)
local GROW = math.max(0, (K.H or 500) - 500 - 14)
local MORE = math.floor(GROW / ROW)
local ICONS = "Interface\\Icons\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BIG_FONT = "Fonts\\FRIZQT__.TTF"

local CLASS_ICON = {
  Warrior = "INV_Sword_27", Druid = "Ability_Druid_Maul", Paladin = "Spell_Holy_SealOfMight",
  Rogue = "INV_ThrowingKnife_04", Hunter = "INV_Weapon_Bow_07", Mage = "INV_Staff_13",
  Priest = "INV_Staff_30", Warlock = "Spell_Shadow_DeathCoil", Shaman = "Spell_Nature_BloodLust",
}
local function classIcon(class) return ICONS .. (CLASS_ICON[class or ""] or "INV_Misc_QuestionMark") end

-- gold, silver, bronze (fx.lua's banner uses the same)
local PLACE = { { 1, 0.78, 0.2 }, { 0.78, 0.8, 0.86 }, { 0.8, 0.5, 0.25 } }
local METRIC = { dps = "DPS", hps = "HPS" }

local function scoreText(s)
  if not s then return "|cff777777-|r" end
  return "|cff" .. CH.hex(s) .. s .. "|r"
end

local function ord(n)
  local t = math.mod(n, 100)
  if t >= 11 and t <= 13 then return n .. "th" end
  local u = math.mod(n, 10)
  return n .. ((u == 1 and "st") or (u == 2 and "nd") or (u == 3 and "rd") or "th")
end

local function raidLabel(r)
  return string.format("%s  ·  %s  ·  %d boss%s", r.n, date("%a %d %b", r.t), table.getn(r.b),
    table.getn(r.b) == 1 and "" or "es")
end

local function tex(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
  return t
end

-- the addon's own soft shapes (Textures\, made by tests/make_textures.py),
-- drawn as added light
local TEX = "Interface\\AddOns\\BoW-EPGP\\Textures\\"
local GLOW, RAYS, STAR, SHINE = TEX .. "glow", TEX .. "rays", TEX .. "star", TEX .. "shine"
local function soft(parent, file, w, h, layer)
  local t = parent:CreateTexture(nil, layer or "OVERLAY")
  t:SetTexture(file)
  if t.SetBlendMode then t:SetBlendMode("ADD") end
  t:SetWidth(w) t:SetHeight(h)
  return t
end
-- turns texture t by a radians about its middle (as fx.lua's rays)
local function rotate(t, a)
  local c, sn = math.cos(a), math.sin(a)
  local function pt(x, y) return 0.5 + x * c - y * sn, 0.5 + x * sn + y * c end
  local ulx, uly = pt(-0.5, -0.5)
  local llx, lly = pt(-0.5, 0.5)
  local urx, ury = pt(0.5, -0.5)
  local lrx, lry = pt(0.5, 0.5)
  pcall(t.SetTexCoord, t, ulx, uly, llx, lly, urx, ury, lrx, lry)
end

-- an icon in a thin dark frame
local function iconBox(parent, size)
  local fr = parent:CreateTexture(nil, "BORDER")
  fr:SetTexture(0, 0, 0, 0.9)
  fr:SetWidth(size + 2) fr:SetHeight(size + 2)
  local ic = parent:CreateTexture(nil, "ARTWORK")
  ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ic:SetWidth(size) ic:SetHeight(size)
  ic:SetPoint("CENTER", fr, "CENTER", 0, 0)
  ic.frame = fr
  return ic
end

-- a class's colour (r, g, b), from the class colours the addon uses elsewhere
local BC = AceLibrary and AceLibrary("Babble-Class-2.2")
local function classRGB(class)
  local hex = class and BC and BC:GetHexColor(class)
  if type(hex) ~= "string" or string.len(hex) < 6 then return 0.62, 0.62, 0.62 end
  return tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255,
    tonumber(string.sub(hex, 5, 6), 16) / 255
end

-- a bar in a colour: darker on the left, full on the right
local function paintFill(t, r, g, b)
  -- (the Blizzard look: the game's status bar in the class's colour, flat)
  if UI.Blizz() then t:SetVertexColor(r, g, b, 1) return end
  t:SetVertexColor(r, g, b, 0.95)
  if t.SetGradientAlpha then t:SetGradientAlpha("HORIZONTAL", r * 0.45, g * 0.45, b * 0.45, 0.95, r, g, b, 1) end
end

-- an animation that starts after `delay`: apply(obj, p) with p eased 0..1
-- (all at once, p = 1, when animations are off)
local function play(obj, key, delay, dur, apply)
  if not (A and A.Tween) then apply(obj, 1) return end
  local d, dl = A:Dur("tabs", dur), A:Dur("tabs", delay)
  if d <= 0 then A:Stop(obj, key) apply(obj, 1) return end
  local total = d + dl
  A:Tween(obj, key, 0, total, total, function(o, v)
    local q = (v - dl) / d
    if q < 0 then q = 0 elseif q > 1 then q = 1 end
    apply(o, A.ease.out(q))
  end, nil, A.ease.linear)
end
local function settle(obj, key, apply)
  if A and A.Stop then A:Stop(obj, key) end
  apply(obj, 1)
end

---------------------------------------------------------------------------
-- A list of bars: place, class icon, name, bar, value, score
---------------------------------------------------------------------------
local function barList(parent, width, n, y, nameW)
  nameW = nameW or 96
  local rows = {}
  for i = 1, n do
    local r = CreateFrame("Button", nil, parent)
    -- (the Blizzard look: a little narrower, clear of the scroll bar)
    local inner = width - 20 - (UI.Blizz() and 6 or 0)
    r:SetHeight(ROW - 1) r:SetWidth(inner)
    r:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y - (i - 1) * ROW)
    -- the hover band: across the whole card, edge to edge
    r.hl = tex(r, "BACKGROUND", 1, 1, 1, 0)
    r.hl:SetPoint("TOPLEFT", r, "TOPLEFT", -8, 0)
    r.hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 8, 0)
    r.place = text(r, "GameFontNormalSmall", 0.7, 0.7, 0.7, "RIGHT")
    r.place:SetPoint("LEFT", r, "LEFT", 0, 0) r.place:SetWidth(18)
    r.icon = iconBox(r, 14)
    r.icon.frame:SetPoint("LEFT", r, "LEFT", 22, 0)
    r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    r.name:SetPoint("LEFT", r, "LEFT", 42, 0) r.name:SetWidth(nameW) r.name:SetHeight(14)
    r.name.sepgpTruncates = true
    r.barX = 46 + nameW
    r.barW = inner - r.barX - 92
    r.track = tex(r, "BACKGROUND", 1, 1, 1, 0.05)
    r.track:SetPoint("LEFT", r, "LEFT", r.barX, 0)
    r.track:SetWidth(r.barW) r.track:SetHeight(12)
    r.fill = tex(r, "ARTWORK", 1, 1, 1, 0.95)
    r.fill:SetPoint("LEFT", r, "LEFT", r.barX, 0)
    r.fill:SetHeight(12) r.fill:SetWidth(1)
    -- a gloss on the bar's top, and a bright tip at its end
    r.gloss = tex(r, "OVERLAY", 1, 1, 1, 0.16)
    r.gloss:SetPoint("TOPLEFT", r.fill, "TOPLEFT", 0, 0)
    r.gloss:SetPoint("TOPRIGHT", r.fill, "TOPRIGHT", 0, 0)
    r.gloss:SetHeight(4)
    r.cap = tex(r, "OVERLAY", 1, 1, 1, 0.75)
    r.cap:SetWidth(2) r.cap:SetHeight(12)
    r.cap:SetPoint("RIGHT", r.fill, "RIGHT", 0, 0)
    -- the best bars: a soft glow at their tip, breathing
    r.ember = soft(r, GLOW, 30, 30)
    r.ember:SetPoint("CENTER", r.fill, "RIGHT", 0, 0)
    r.ember:Hide()
    -- the Blizzard look: the game's status bar (the unit frames' health
    -- bar) on a dark track, no gloss, tip or glow
    if UI.Blizz() then
      r.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
      r.fill:SetHeight(11)
      r.track:SetVertexColor(0, 0, 0, 0.5) r.track:SetHeight(13)
      local nopf = function() end
      for _, x in ipairs({ r.gloss, r.cap, r.ember }) do
        -- (the ForeverUI look keeps the best bars' glow)
        if x ~= r.ember or UI.Still() then x:Hide() x.Show = nopf end
      end
    end
    r.value = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -38, 0) r.value:SetWidth(52)
    r.score = text(r, "GameFontNormalSmall", 1, 1, 1, "RIGHT")
    r.score:SetPoint("RIGHT", r, "RIGHT", 0, 0) r.score:SetWidth(32)
    r:SetScript("OnClick", function() if this.item and this.item.go then this.item.go() end end)
    r:SetScript("OnEnter", function()
      this.hl:SetVertexColor(1, 1, 1, 0.07)
      if this.item and this.item.r and UI.Blizz() then
        local it = this.item
        this.fill:SetVertexColor(math.min(1, it.r * 1.2), math.min(1, it.g * 1.2), math.min(1, it.b * 1.2), 1)
      elseif this.item and this.item.r then
        local it = this.item
        this.fill:SetVertexColor(math.min(1, it.r * 1.25), math.min(1, it.g * 1.25), math.min(1, it.b * 1.25), 1)
        if this.fill.SetGradientAlpha then this.fill:SetGradientAlpha("HORIZONTAL", it.r * 0.6, it.g * 0.6, it.b * 0.6, 1,
          math.min(1, it.r * 1.25), math.min(1, it.g * 1.25), math.min(1, it.b * 1.25), 1) end
      end
      -- a richer card (rankingsui2.lua), or the plain lines
      if this.item and this.item.onTip then this.item.onTip(this) return end
      if not this.tipLines then return end
      GameTooltip:SetOwner(this, "ANCHOR_CURSOR")
      for k, l in ipairs(this.tipLines) do
        if k == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function()
      this.hl:SetVertexColor(1, 1, 1, 0)
      local it = this.item
      if it and it.r then paintFill(this.fill, it.r, it.g, it.b) end
      if it and it.offTip then it.offTip(this) end
      GameTooltip:Hide()
    end)
    rows[i] = r
  end
  return rows
end

local function valueText(it, n)
  if not it.num then return it.label or "" end
  return n .. " " .. ((n == 1 and it.unit1) or it.unit or "")
end

-- one row's look at p (0..1) of its entrance: fades in, its bar grows, its
-- numbers count up
local function rowAt(r, q)
  local it = r.item
  if not it then return end
  r:SetAlpha(math.min(1, 0.1 + q * 1.6))
  r.fill:SetWidth(math.max(1, r.fillW * q))
  r.value:SetText(valueText(it, q >= 1 and it.num or math.floor((it.num or 0) * q + 0.5)))
  if it.noScore then
    r.score:SetText(it.scoreLabel or "")
  elseif it.score then
    local sc = q >= 1 and it.score or math.floor(it.score * q + 0.5)
    r.score:SetText("|cff" .. CH.hex(it.score) .. sc .. "|r")
  else
    r.score:SetText(scoreText(nil))
  end
end

-- fill a bar list: items { name, class, barClass, num, unit, score, share (0..1), tip }
local function paintRows(rows, items, offset, grow)
  for i, r in ipairs(rows) do
    local it = items[i + (offset or 0)]
    r.item = it
    if not it then r:Hide() else
      r:Show()
      local place = i + (offset or 0)
      local pc = PLACE[place]
      r.place:SetText(place)
      if pc then r.place:SetTextColor(pc[1], pc[2], pc[3]) else r.place:SetTextColor(0.6, 0.6, 0.6) end
      if it.iconPath then r.icon:SetTexture(it.iconPath)
      elseif it.icon then r.icon:SetTexture(ICONS .. it.icon) else r.icon:SetTexture(classIcon(it.class or it.barClass)) end
      r.name:SetText(it.class and K.classText(it.name, it.class) or it.name)
      it.r, it.g, it.b = classRGB(it.barClass or it.class)
      paintFill(r.fill, it.r, it.g, it.b)
      r.fillW = r.barW * math.max(0, math.min(1, it.share or 0))
      r.tipLines = it.tip
      if grow then play(r, "in", math.min(i - 1, 12) * 0.03, 0.45, rowAt) else settle(r, "in", rowAt) end
    end
  end
  if rows.bar then rows.bar:Update(offset or 0, table.getn(items), table.getn(rows)) end
end

-- the living part, every frame while the page is open: the best bars'
-- tips breathe; on the podium the light turns behind the winner, the glows
-- breathe, sparks drift up off the steps, a shine glides over each step
-- and the winner floats. t = nil: animations off, all still.
local function lighter(r, g, b, k) return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k end

local function sparks(p, P, t, dt)
  local pool = P.sparks
  for _, sp in ipairs(pool) do
    if sp.born then
      local q = (t - sp.born) / sp.life
      if q >= 1 or not P[sp.place].row then
        sp.born = nil sp.tex:Hide()
      else
        sp.tex:ClearAllPoints()
        sp.tex:SetPoint("CENTER", P[sp.place].step, "TOPLEFT", sp.x + sp.drift * q, -4 + sp.rise * q)
        sp.tex:SetAlpha(math.sin(q * 3.14159) * sp.a)
        sp.tex:Show()
      end
    end
  end
  -- new ones: more off the gold step
  P.spawn = (P.spawn or 0) + dt
  if P.spawn < 0.16 then return end
  P.spawn = 0
  local roll = math.random(1, 6)
  local place = (roll <= 3 and 1) or (roll <= 5 and 2) or 3
  if not P[place].row then return end
  for _, sp in ipairs(pool) do
    if not sp.born then
      local c = PLACE[place]
      local size = math.random(5, 10)
      sp.born, sp.life, sp.place = t, 1.4 + math.random() * 1.2, place
      sp.x, sp.drift, sp.rise = math.random(8, 78), math.random(-10, 10), 26 + math.random(0, 34)
      sp.a = 0.55 + math.random() * 0.4
      sp.tex:SetWidth(size) sp.tex:SetHeight(size)
      sp.tex:SetVertexColor(lighter(c[1], c[2], c[3], 0.35))
      return
    end
  end
end

local podiumLife
local function podiumsLife(p, t, dt)
  podiumLife(p, p.podium, p.left, t, dt)
  -- the Tanks card's podium (rankingsui3.lua)
  podiumLife(p, p.tkPodium, p.tLeft, t, dt)
end

podiumLife = function(p, P, card, t, dt)
  if not (P and card and card:IsVisible()) then return end
  for place = 1, 3 do
    local s = P[place]
    local d = s.d or 1
    if s.row then
      local k = (place == 1) and 1 or 0.6
      s.halo:SetAlpha(d * k * (t and (0.55 + 0.25 * math.sin(t * 2 + place)) or 0.6))
      if s.rays then
        if t then rotate(s.rays, t * 0.25) end
        s.rays:SetAlpha(d * (t and (0.45 + 0.15 * math.sin(t * 1.3)) or 0.45))
      end
      -- the winner floats
      if place == 1 and t and d >= 1 then
        s.icon.frame:ClearAllPoints()
        s.icon.frame:SetPoint("BOTTOM", s.step, "TOP", 0, 36 + 2.5 * math.sin(t * 1.8))
      end
      -- a shine glides over the step every few seconds, one step after another
      local cycle = t and math.mod(t + (3 - place) * 0.5, 5.5)
      if cycle and cycle < 1.4 and d >= 1 then
        local q = cycle / 1.4
        local u0 = 1 - 2 * q
        s.gleam:SetTexCoord(u0, u0 + 1, 0, 1)
        s.gleam:SetAlpha(math.sin(q * 3.14159) * 0.55)
        s.gleam:Show()
      else
        s.gleam:Hide()
      end
    end
  end
  if t then sparks(p, P, t, dt) else for _, sp in ipairs(P.sparks) do sp.born = nil sp.tex:Hide() end end
end

local function sparkle(p, t)
  local dt = (t and p.lastT) and math.max(0, t - p.lastT) or 0
  p.lastT = t
  for k, r in ipairs(p.sheenRows or {}) do
    local it = r.item
    if it and it.r and r:IsShown() and r.fillW and r.fillW > 8 then
      r.ember:SetVertexColor(lighter(it.r, it.g, it.b, 0.3))
      r.ember:SetAlpha(t and (0.45 + 0.3 * math.sin(t * 2.2 - k * 0.7)) or 0.5)
      r.ember:Show()
    else
      r.ember:Hide()
    end
  end
  podiumsLife(p, t, dt)
end

-- the Blizzard look keeps its windows still, but the light behind the
-- winner on the podium turns (and only that), unless animations are off
local raysDriver = CreateFrame("Frame")
raysDriver:Hide()
raysDriver:SetScript("OnUpdate", function()
  local p = this.page
  if not (p and p:IsVisible()) or sepgp_anim_off or (A and A.Pref and A:Pref("shine") == false) then this:Hide() return end
  local t = GetTime()
  for _, P in ipairs({ p.podium, p.tkPodium }) do
    local s = P and P[1]
    if s and s.row and s.rays and s.rays:IsVisible() then
      rotate(s.rays, t * 0.25)
      s.rays:SetAlpha((s.d or 1) * (0.45 + 0.15 * math.sin(t * 1.3)))
    end
  end
end)

local function startSparkle(p, rows)
  for _, r in ipairs(p.sheenRows or {}) do r.ember:Hide() end
  p.sheenRows = {}
  for _, list in ipairs(rows) do
    for i = 1, 3 do if list[i] then table.insert(p.sheenRows, list[i]) end end
  end
  if A and A.Loop and A:On("shine") then
    A:Loop(p, "sparkle", function(o, t) sparkle(o, t) end)
  else
    sparkle(p, nil)
    if UI.Still() then raysDriver.page = p raysDriver:Show() end
  end
end

---------------------------------------------------------------------------
-- The podium: 2nd, 1st, 3rd on their steps
---------------------------------------------------------------------------
local STEP = { 96, 70, 52 }
local function lighterC(c, k) return c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k end
local STEP_X = { 0, -92, 92 }
local function podium(parent)
  local P = {}
  for place = 1, 3 do
    local s = {}
    local c = PLACE[place]
    s.step = tex(parent, "BORDER", c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 0.95)
    s.step:SetWidth(86) s.step:SetHeight(STEP[place])
    s.step:SetPoint("BOTTOM", parent, "TOPLEFT", LEFT_W / 2 + STEP_X[place], -238)
    -- a shine on the step's top half
    s.shine = tex(parent, "ARTWORK", c[1], c[2], c[3], 0.35)
    s.shine:SetPoint("TOPLEFT", s.step, "TOPLEFT", 0, 0)
    s.shine:SetPoint("TOPRIGHT", s.step, "TOPRIGHT", 0, 0)
    s.shine:SetHeight(4)
    if s.shine.SetGradientAlpha then s.step:SetGradientAlpha("VERTICAL", c[1] * 0.3, c[2] * 0.3, c[3] * 0.3, 0.95, c[1] * 0.8, c[2] * 0.8, c[3] * 0.8, 0.95) end
    s.num = text(parent, "GameFontNormalHuge", c[1], c[2], c[3], "CENTER")
    s.num:SetFont(BIG_FONT, place == 1 and 30 or 24, "OUTLINE")
    s.num:SetPoint("TOP", s.step, "TOP", 0, -8)
    s.num:SetText(place)
    -- the score on a dark chip (its colour reads on any step)
    s.chip = tex(parent, "OVERLAY", 0, 0, 0, 0.7)
    s.chip:SetWidth(36) s.chip:SetHeight(16)
    s.chip:SetPoint("BOTTOM", s.step, "BOTTOM", 0, 5)
    s.score = text(parent, "GameFontNormalSmall", 1, 1, 1, "CENTER")
    s.score:SetPoint("CENTER", s.chip, "CENTER", 0, 0)
    s.icon = iconBox(parent, place == 1 and 36 or 30)
    s.icon.frame:SetPoint("BOTTOM", s.step, "TOP", 0, 36)
    -- the winner's icon has a gold ring
    s.ring = tex(parent, "BACKGROUND", c[1], c[2], c[3], place == 1 and 0.9 or 0.6)
    s.ring:SetWidth((place == 1 and 36 or 30) + 6) s.ring:SetHeight((place == 1 and 36 or 30) + 6)
    s.ring:SetPoint("CENTER", s.icon, "CENTER", 0, 0)
    -- light behind them: a glow in their place's colour; behind the
    -- winner also rays, turning
    if place == 1 then
      s.rays = soft(parent, RAYS, 150, 150, "BACKGROUND")
      s.rays:SetVertexColor(1, 0.78, 0.3)
      s.rays:SetPoint("CENTER", s.icon, "CENTER", 0, 0)
    end
    s.halo = soft(parent, GLOW, place == 1 and 96 or 70, place == 1 and 96 or 70, "BACKGROUND")
    s.halo:SetVertexColor(c[1], c[2], c[3])
    s.halo:SetPoint("CENTER", s.icon, "CENTER", 0, 0)
    -- a shine that glides over the step's face
    s.gleam = soft(parent, SHINE, 86, STEP[place], "ARTWORK")
    s.gleam:SetVertexColor(lighterC(c, 0.5))
    s.gleam:SetPoint("TOPLEFT", s.step, "TOPLEFT", 0, 0)
    s.gleam:SetPoint("BOTTOMRIGHT", s.step, "BOTTOMRIGHT", 0, 0)
    s.gleam:Hide()
    s.name = text(parent, "GameFontHighlightSmall", 1, 1, 1, "CENTER")
    s.name:SetPoint("BOTTOM", s.step, "TOP", 0, 20) s.name:SetWidth(90) s.name:SetHeight(14)
    s.name.sepgpTruncates = true
    s.value = text(parent, "GameFontNormalSmall", 0.93, 0.93, 0.93, "CENTER")
    s.value:SetPoint("BOTTOM", s.step, "TOP", 0, 6)
    P[place] = s
  end
  -- sparks drifting up off the steps
  P.sparks = {}
  for i = 1, 14 do
    local t = soft(parent, STAR, 8, 8, "OVERLAY")
    t:Hide()
    P.sparks[i] = { tex = t }
  end
  return P
end

-- a podium place at p (0..1) of its entrance: the step rises, then the
-- player drops onto it and the numbers count up
local function placeAt(s, q)
  local r = s.row
  if not r then return end
  s.step:SetHeight(math.max(4, s.h * math.min(1, q * 1.4)))
  local d = math.max(0, (q - 0.45) / 0.55)
  s.icon.frame:ClearAllPoints()
  s.icon.frame:SetPoint("BOTTOM", s.step, "TOP", 0, 36 + 40 * (1 - d))
  for _, o in ipairs({ s.icon, s.icon.frame, s.ring, s.name, s.value }) do o:SetAlpha(d) end
  s.d = d
  s.halo:SetAlpha(d * 0.6)
  if s.rays then s.rays:SetAlpha(d * 0.45) end
  s.value:SetText(math.floor(r.value * d + 0.5) .. (s.unit == "%" and "" or " ") .. s.unit)
  if r.score then s.score:SetText("|cff" .. CH.hex(r.score) .. math.floor(r.score * d + 0.5) .. "|r") end
end

local function paintPodium(P, rows, metric, grow)
  for place = 1, 3 do
    local s, r = P[place], rows[place]
    s.row, s.h, s.unit = r, STEP[place], METRIC[metric] or metric
    local parts = { s.step, s.shine, s.num, s.chip, s.score, s.icon, s.icon.frame, s.ring, s.name, s.value }
    table.insert(parts, s.halo)
    if s.rays then table.insert(parts, s.rays) end
    if not r then s.gleam:Hide() end
    for _, o in ipairs(parts) do if r then o:Show() else o:Hide() end end
    if r then
      s.icon:SetTexture(classIcon(r.class))
      s.name:SetText(K.classText(r.name, r.class))
      s.score:SetText("")
      if not r.score then s.chip:Hide() end
      -- third first, the winner last
      if grow then play(s, "enter", (3 - place) * 0.14, 0.55, placeAt) else settle(s, "enter", placeAt) end
    end
  end
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
-- a tab that is only its text, underlined when picked (what the page
-- measures: Damage, Healing, Tanks, Consumes, Records)
local function lineTab(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(24)
  -- (the Blizzard look: the same small tabs as the page's other ones)
  local fs = UI.TitleText(text(b, UI.Blizz() and "GameFontHighlightSmall" or "GameFontHighlight"))
  fs:SetPoint("CENTER", b, "CENTER", 0, 1)
  fs:SetText(label)
  b.label = fs
  b:SetWidth(math.floor((fs:GetStringWidth() or 50) + 16))
  local line = b:CreateTexture(nil, "OVERLAY")
  line:SetTexture(WHITE)
  UI.AccentTex(line)
  line:SetHeight(2)
  line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  b.line = line
  -- the Blizzard look: the game's tabs, not a line under the text
  local blz = UI.Blizz()
  if blz then
    line:Hide() line.Show = function() end
    UI.BlizzToggle(b)
    -- (red buttons: the bar under them is its own box, not a tab's panel)
    b:AsButton(true)
    b:SetHeight(22)
    b:SetWidth(math.floor((fs:GetStringWidth() or 50) + 30))
  end
  function b:Paint(on)
    self.on = on and true or nil
    if blz then self:SetTabActive(on) return end
    -- (the page's sliding line stands in for this one when it can)
    local slides = parent.uline and parent.uline:IsShown()
    if on then local ac = UI:Accent() fs:SetTextColor(ac[1], ac[2], ac[3]) if slides then line:Hide() else line:Show() end
    else fs:SetTextColor(0.72, 0.72, 0.72) line:Hide() end
  end
  b:SetScript("OnClick", function() if onClick then onClick(this) end end)
  b:SetScript("OnEnter", function() if not this.on and not blz then this.label:SetTextColor(1, 1, 1) end end)
  b:SetScript("OnLeave", function() this:Paint(this.on) end)
  b:Paint(false)
  return b
end

local function viewTabs(p)
  -- where you are: Last raids, the guild's 30 days, you (joined, as one control)
  local views = { { "raids", "Last raids" }, { "guild", "Guild  ·  30 days" }, { "you", "You" } }
  -- (the kit's switch, as on Standings: its fill slides to the one picked)
  local seg = K.seg(p, views, function(key)
    p.view = key UI:State().rankView = key p.grow = true p:Refresh()
  end, 22)
  -- (the Blizzard look: red buttons, 2 up, clear of the bar under them)
  seg:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and 2 or 0)
  seg.kitStatic = true
  p.viewSeg = seg
  p.views = {}
  for _, v in ipairs(views) do
    local b = seg.btns[v[1]]
    -- (fitRows shortens Guild's label when the row is short of room)
    function b:SetLabel(t) self.label:SetText(t) seg:Layout() end
    p.views[v[1]] = b
  end
  seg:Layout()
  -- what the page measures: Damage, Healing, Tanks, Consumes or Records,
  -- tabs on the right (Last raids: that raid; Guild: the guild; You: yours)
  p.metrics = {}
  -- one gold line under the tab picked: it slides to the next one picked
  local uline = p:CreateTexture(nil, "OVERLAY")
  uline:SetTexture(WHITE)
  UI.AccentTex(uline)
  uline:SetHeight(2)
  uline:Hide()
  p.uline = uline
  local function put(o, x, w)
    o.ux, o.uw = x, w
    uline:ClearAllPoints()
    uline:SetPoint("TOPLEFT", p, "TOPLEFT", x, -22)
    uline:SetWidth(math.max(1, w))
  end
  -- (once there, it's tied to the tab itself: it moves with it)
  local function pin(o, b)
    o.ux, o.uw = b:GetLeft() and (b:GetLeft() - o:GetLeft()) or o.ux, b:GetWidth() or o.uw
    uline:ClearAllPoints()
    uline:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    uline:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  end
  function p:SlideLine(b)
    if UI.Blizz() then uline:Hide() return end
    if not (b and b:IsShown()) then uline:Hide() return end
    local okL, bx = pcall(function() return b:GetLeft() - self:GetLeft() end)
    local x, w = okL and bx or nil, b:GetWidth() or 40
    if not x then uline:Hide() if b.line then b.line:Show() end return end
    if b.line then b.line:Hide() end
    uline:Show()
    local from = self.ux and { self.ux, self.uw } or nil
    if not from or not self:IsVisible() or not (A and A.On and A:On("tabs")) then
      if A then A:Stop(self, "uline") end
      pcall(pin, self, b)
      return
    end
    A:Tween(self, "uline", 0, 1, A:Dur("tabs", 0.28), function(o, q)
      put(o, from[1] + (x - from[1]) * q, from[2] + (w - from[2]) * q)
    end, function(o) pcall(pin, o, b) end, A.ease.back or A.ease.out)
  end
  local prev
  for _, m in ipairs({ { "records", "Records" }, { "consumes", "Consumes" }, { "tanks", "Tanks" }, { "hps", "Healing" }, { "dps", "Damage" } }) do
    local key = m[1]
    local b = lineTab(p, m[2], function() p.metric = key UI:State().rankMetric = key p.grow = true p:Refresh() end)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", UI.Blizz() and -4 or -14, 0) else b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -2, UI.Blizz() and 2 or 0) end
    p.metrics[key] = b
    prev = b
  end
end

-- what the raid view shows, as the details' number (chronicle.lua: CH:Picked):
-- a boss (p.boss), the bosses with or without the trash (p.scope), with the
-- wipes (the Wipes tick), a boss wiped on and never killed (p.wipeK), one
-- pull on its own (p.attempt: -1 the kill, m the m-th wipe)
local function pickedB(p, raid)
  if p.wipeK and raid.wp and raid.wp[p.wipeK] then
    if p.attempt and p.attempt > 0 then return CH.AttemptB(p.wipeK, p.attempt) end
    return CH.WIPES_B + CH.WIPED_B + p.wipeK
  end
  local boss = p.boss and raid.b[p.boss] and p.boss
  local scope = (not boss and raid.tr) and p.scope or nil
  local k = boss and CH:WipeK(raid, boss)
  if k and p.attempt and p.attempt > 0 then return CH.AttemptB(k, p.attempt) end
  local wipes = p.wipes and raid.wp and scope ~= "trash" and not (p.attempt == -1) and CH:Wipes(raid, boss) > 0 or nil
  return CH.ScopeB(scope, boss, wipes)
end

-- the same for the tanks: the scope, the wipes and the boss picked (CH:TankBoard's pick)
local function tankPick(p, raid)
  local w = p.wipeK and raid.wp and raid.wp[p.wipeK]
  local boss = p.boss and raid.b[p.boss]
  local name = (w and w.n) or (boss and boss.n)
  if not name then
    local scope = CH:TrashBoss(raid) and p.scope or nil
    return scope, (p.wipes and raid.wp and scope ~= "trash") and true or nil, nil
  end
  local wipes = (w or p.wipes) and raid.wp and true or nil
  if p.attempt and p.attempt > 0 then return nil, true, name .. "#" .. p.attempt end
  if p.attempt == -1 then return nil, nil, name .. "#0" end
  return nil, wipes, name
end

local function mmss(secs)
  secs = math.floor((secs or 0) + 0.5)
  return string.format("%d:%02d", math.floor(secs / 60), math.mod(secs, 60))
end

-- a picker as wide as what it says (up to most)
-- (fitRows can lower that, dd.cap, when the bar is short of room)
local function fitting(dd, most)
  local set = dd.SetLabel
  dd.most = most
  function dd:SetLabel(t)
    set(self, t)
    self:SetWidth(math.min(self.cap or most, math.floor((self.label:GetStringWidth() or 100) + (UI.Blizz() and 40 or 32))))
  end
end

-- the path's step mark: Raid > Fight > Pull
local function stepMark(p)
  -- (on the bar, above its fill)
  local t = text(p.bar, "GameFontHighlightSmall", 0.55, 0.55, 0.55)
  t:SetText(">")
  return t
end

-- Wipes, a box like the pickers: a tick box, then its label
local function wipeBox(p, onClick)
  local b = button(p, "Wipes", function(this)
    this:SetChecked(not this:GetChecked())
    onClick(this, this:GetChecked() and true or false)
  end)
  b.accentLabel = nil
  b.label:ClearAllPoints()
  b.label:SetPoint("LEFT", b, "LEFT", 25, 0)
  b.label:SetTextColor(0.93, 0.93, 0.93)
  b.labelText = b.label
  local rim = b:CreateTexture(nil, "ARTWORK")
  rim:SetTexture(WHITE) rim:SetVertexColor(1, 0.78, 0.35, 0.9)
  rim:SetWidth(12) rim:SetHeight(12)
  rim:SetPoint("LEFT", b, "LEFT", 7, 0)
  local inner = b:CreateTexture(nil, "OVERLAY")
  inner:SetTexture(WHITE) inner:SetVertexColor(0.1, 0.09, 0.05, 1)
  inner:SetWidth(10) inner:SetHeight(10)
  inner:SetPoint("CENTER", rim, "CENTER", 0, 0)
  local tick = b:CreateTexture(nil, "OVERLAY")
  tick:SetTexture(TEX .. "tick")
  UI.AccentTex(tick)
  tick:SetWidth(12) tick:SetHeight(12)
  tick:SetPoint("CENTER", rim, "CENTER", 0, 0)
  tick:Hide()
  -- the Blizzard look: the game's tick box and its label, no button behind
  if UI.Blizz() then
    for _, g in ipairs({ b.blzUp, b.blzDown, b.blzHl }) do if g then g:Hide() g.Show = function() end end end
    rim:SetTexture("Interface\\Buttons\\UI-CheckBox-Up") rim:SetVertexColor(1, 1, 1, 1)
    rim:SetWidth(22) rim:SetHeight(22)
    rim:ClearAllPoints() rim:SetPoint("LEFT", b, "LEFT", 2, 0)
    inner:Hide()
    tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check") tick:SetVertexColor(1, 1, 1, 1)
    tick:SetWidth(22) tick:SetHeight(22)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    hl:SetAllPoints(rim)
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    if UI.Forever() then UI.forever.Set(rim, "check") UI.forever.Set(tick, "tick") end
    b.label:SetTextColor(1, 0.82, 0)
  end
  b.rim, b.tick = rim, tick
  function b:SetChecked(on) self.checked = on and 1 or nil if on then tick:Show() else tick:Hide() end end
  function b:GetChecked() return self.checked end
  function b:SetLabel(t)
    self.label:SetText(t)
    self:SetWidth(math.floor((self.label:GetStringWidth() or 60) + 34))
  end
  function b:SetOn(on)
    self:SetEnabledState(on)
    rim:SetAlpha(on and 1 or 0.4) tick:SetAlpha(on and 1 or 0.4)
  end
  return b
end

local function pickers(p)
  -- the bar under the tabs: what you look at, as a path (Raid > Fight >
  -- Pull, then Wipes); the class and "..." (the actions) on its right
  local bar = CreateFrame("Frame", nil, p)
  -- (the Blizzard look: a little taller, its menus clear of its edges)
  bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and -24 or -29)
  bar:SetWidth(W) bar:SetHeight(UI.Blizz() and 34 or 26)
  K.flat(bar, 0.075, 0.07, 0.06, 1, 0.17, 0.16, 0.14)
  bar:SetFrameLevel(p:GetFrameLevel())
  p.bar = bar
  p.raidDrop = dropdown(p, 222, function()
    local out = {}
    for _, r in ipairs(CH:Raids()) do table.insert(out, { text = raidLabel(r), value = r.id }) end
    return out
  end, function(v) p.raidId = v p.boss = nil p.wipeK = nil p.attempt = nil p.offset = 0 p.grow = true p:Refresh() end)
  p.raidDrop:SetPoint("LEFT", bar, "LEFT", UI.Blizz() and 6 or 2, 0)
  fitting(p.raidDrop, UI.Blizz() and 272 or 260)
  p.step1 = stepMark(p)
  p.step1:SetPoint("LEFT", p.raidDrop, "RIGHT", 6, 0)
  p.bossDrop = dropdown(p, 156, function()
    local out = {}
    local r = CH:Raid(p.raidId)
    -- the trash, when WrynnPost sent it (5.8.26 and later; its tanks 5.8.27)
    local tanks = p.metric == "tanks"
    local trash = r and r.tr and (not tanks or CH:TrashBoss(r))
    if trash then table.insert(out, { text = "Bosses + Trash", value = -1 }) end
    table.insert(out, { text = "Bosses", value = 0 })
    if trash then table.insert(out, { text = "Trash", value = -2 }) end
    if r then
      table.insert(out, { divider = true })
      for i, b in ipairs(r.b) do table.insert(out, { text = b.n, value = i }) end
      -- the bosses wiped on and never killed (WrynnPost 5.8.29 and later)
      for _, w in ipairs(CH:WipedOnly(r)) do
        table.insert(out, { text = w.n .. " |cff999999(not killed)|r", value = CH.WIPED_B + w.k })
      end
    end
    return out
  end, function(v)
    p.wipeK = (v > CH.WIPED_B) and (v - CH.WIPED_B) or nil
    p.boss = (v > 0 and v < CH.WIPED_B) and v or nil
    p.scope = (v == -1 and "all") or (v == -2 and "trash") or nil
    p.attempt = nil
    p.offset = 0 p.grow = true p:Refresh()
  end)
  p.bossDrop:SetPoint("LEFT", p.step1, "RIGHT", 6, 0)
  fitting(p.bossDrop, 210)
  -- with the wipes or not (WrynnPost 5.8.29 and later; the trash has none):
  -- the count is the boss's on a boss, the raid's on the bosses
  p.wipeCheck = wipeBox(p, function(_, on)
    p.wipes = on or nil
    UI:State().rankWipes = p.wipes
    p.offset = 0 p.grow = true p:Refresh()
  end)
  -- one pull on its own: the kill, or a wipe (on a boss with wipes)
  p.step2 = stepMark(p)
  p.tryDrop = dropdown(p, 104, function()
    local out = {}
    local r = CH:Raid(p.raidId)
    local k = r and (p.wipeK or CH:WipeK(r, p.boss))
    local w = k and r.wp and r.wp[k]
    if not w then return out end
    local b = p.boss and r.b[p.boss]
    table.insert(out, { text = b and "All Pulls" or "All Wipes", value = 0 })
    if b then table.insert(out, { text = "Kill  ·  " .. mmss(b.s), value = -1 }) end
    for m = 1, math.min(w.c or 1, 49) do
      local secs = w.a and w.a[m]
      table.insert(out, { text = "Wipe " .. m .. (secs and ("  ·  " .. mmss(secs)) or ""), value = m })
    end
    return out
  end, function(v)
    p.attempt = (v ~= 0) and v or nil
    p.offset = 0 p.grow = true p:Refresh()
  end)
  fitting(p.tryDrop, 140)
  -- the actions, in a menu: Chronicle Link, Check EP, the consumes check
  p.moreBtn = button(p, "...", function(this)
    local items = {}
    for _, a in ipairs(p.actions or {}) do table.insert(items, { text = a[1], func = a[2] }) end
    UI:OpenMenu(this, items, 150)
  end)
  p.moreBtn:SetWidth(28)
  if K.dots then K.dots(p.moreBtn) end
  p.moreBtn:SetPoint("RIGHT", bar, "RIGHT", UI.Blizz() and -6 or -2, 0)
  p.moreBtn:Hide()
end

-- the Wipes tick and the pull picker, as the raid view stands
local function placeWipes(p, raid, show)
  local function vis(o, on) if on then o:Show() else o:Hide() end end
  local boss = raid and p.boss and raid.b[p.boss]
  local k = raid and (p.wipeK or (boss and CH:WipeK(raid, p.boss)))
  local scope = raid and not boss and not p.wipeK and raid.tr and p.scope or nil
  local n = 0
  if raid and raid.wp and scope ~= "trash" then
    n = p.wipeK and (raid.wp[p.wipeK] and raid.wp[p.wipeK].c or 0) or CH:Wipes(raid, boss and p.boss or nil)
  end
  local tick = show and raid and raid.wp and scope ~= "trash" and true or false
  vis(p.wipeCheck, tick)
  p.wipeCheck:SetLabel("Wipes (" .. n .. ")")
  -- (wiped on only: always with them; one pull: the tick doesn't apply)
  local on = p.wipeK and true or (p.attempt and p.attempt > 0) or (p.attempt ~= -1 and p.wipes and n > 0)
  p.wipeCheck:SetChecked(on and true or nil)
  p.wipeCheck:SetOn(not (p.wipeK or p.attempt or n == 0))
  -- Fight > Pull: the pull only on a boss with wipes
  local tries = show and k and true or false
  vis(p.tryDrop, tries) vis(p.step2, tries)
  p.step2:ClearAllPoints()
  p.step2:SetPoint("LEFT", p.bossDrop, "RIGHT", 6, 0)
  p.tryDrop:ClearAllPoints()
  p.tryDrop:SetPoint("LEFT", p.step2, "RIGHT", 6, 0)
  if tries then
    local w = raid.wp[k]
    p.tryDrop:SetLabel((p.attempt == -1 and "Kill") or (p.attempt and ("Wipe " .. p.attempt .. " of " .. (w.c or 1)))
      or (boss and "All Pulls") or "All Wipes")
  end
  p.wipeCheck:ClearAllPoints()
  p.wipeCheck:SetPoint("LEFT", tries and p.tryDrop or p.bossDrop, "RIGHT", 10, 0)
end

-- the top row and the bar must fit the page's width whatever the text's
-- size (Settings: Text Size) or font (pfUI and the like set wider ones):
-- else the class menu lands on the Damage tab and the tabs on the views
local function tabFont(b, k)
  local fs = b.label
  if k == 1 and not fs.tabK then return end
  local obj = getglobal(fs.fontObject or "")
  if type(obj) ~= "table" or not obj.GetFont then return end
  local path, size, flags = obj:GetFont()
  if not (path and size) then return end
  fs:SetFont(path, size * (tonumber(sepgp_anim and sepgp_anim:Pref("textSize")) or 1) * k, flags)
  fs.tabK = k ~= 1 or nil
  fs.resized = true
  local t = fs:GetText()
  if t and t ~= "" then fs:SetText("") fs:SetText(t) end
end

local METRIC_ORDER = { "records", "consumes", "tanks", "hps", "dps" } -- right to left
local GUILD_LABEL = "Guild  ·  30 days"

fitRows = function(p)
  if not (p.views and p.metrics) then return end
  local function shown(o) return o and o:IsShown() end
  local function wid(o) return (o and o:GetWidth()) or 0 end
  local function sw(fs) return (fs and fs:GetStringWidth()) or 0 end
  -- the top row: the views (and the class, on Guild) on the left, the tabs on the right
  local tabs = {}
  for _, key in ipairs(METRIC_ORDER) do table.insert(tabs, p.metrics[key]) end
  local n = table.getn(tabs)
  local guild = p.views.guild
  if guild.short then guild:SetLabel(GUILD_LABEL) guild.short = nil end
  local function left()
    local w = wid(p.views.raids) + wid(guild) + wid(p.views.you) - 2
    if shown(p.classDrop) and not p.barOn then w = w + 10 + wid(p.classDrop) end
    return w
  end
  for _, b in ipairs(tabs) do tabFont(b, 1) end
  local function need(pad, gap)
    local w = gap * (n - 1) + 2
    for _, b in ipairs(tabs) do w = w + sw(b.label) + pad end
    return w
  end
  -- (the Blizzard look's tabs: room for their ends, side by side)
  local blz = UI.Blizz()
  local pad, gap, room = blz and 28 or 16, blz and 4 or 14, W - left() - 12
  if need(pad, gap) > room then gap = blz and 1 or 6 end
  if need(pad, gap) > room then pad = blz and 16 or 8 end
  if need(pad, gap) > room then guild:SetLabel("Guild") guild.short = true room = W - left() - 12 end
  if need(pad, gap) > room then
    local k = math.max(0.7, (room - need(pad, gap) + need(0, 0) - gap * (n - 1) - 2) / (need(0, 0) - gap * (n - 1) - 2))
    k = math.floor(k * 100) / 100
    for _, b in ipairs(tabs) do tabFont(b, k) end
  end
  local prev
  for _, b in ipairs(tabs) do
    b:SetWidth(math.floor(sw(b.label) + pad))
    b:ClearAllPoints()
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -gap, 0) else b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -2, UI.Blizz() and 2 or 0) end
    prev = b
  end
  -- the bar: Raid > Fight > Pull, Wipes, the class and "..." share its width;
  -- the menus give up room (their text cut short) when it's not enough
  if not (p.bar and p.bar:IsShown()) then return end
  local drops = {}
  for _, d in ipairs({ p.raidDrop, p.bossDrop, p.tryDrop }) do
    d.cap = nil
    if shown(d) then table.insert(drops, d) end
  end
  local fixed = UI.Blizz() and 20 or 4
  if shown(p.step1) then fixed = fixed + 12 + sw(p.step1) end
  if shown(p.step2) then fixed = fixed + 12 + sw(p.step2) end
  if shown(p.wipeCheck) then fixed = fixed + 10 + wid(p.wipeCheck) end
  if shown(p.moreBtn) then fixed = fixed + 6 + wid(p.moreBtn) end
  if shown(p.classDrop) and p.barOn then fixed = fixed + 10 + wid(p.classDrop) end
  local want = 0
  for _, d in ipairs(drops) do
    d:SetLabel(d.label:GetText() or "")
    want = want + wid(d)
  end
  local roomB = W - fixed
  if want <= roomB or want <= 0 then return end
  local k = roomB / want
  for _, d in ipairs(drops) do
    d.cap = math.max(70, math.floor(wid(d) * k))
    d:SetLabel(d.label:GetText() or "")
  end
end

local function raidCards(p)
  local L = card(p, "Podium")
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -58)
  L:SetWidth(LEFT_W) L:SetHeight(310 + GROW)
  p.podium = podium(L)
  -- under the podium, side by side: the best of the other kind (top
  -- healer on Damage, top damage on Healing) and the top tank
  local half = math.floor((LEFT_W - 20 - 6) / 2)
  local function mini(k)
    local c = CreateFrame("Frame", nil, L)
    c:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", 10 + (k - 1) * (half + 6), 10)
    c:SetWidth(half) c:SetHeight(MINI_H)
    K.flat(c, 0.08, 0.08, 0.09, 0.95, 0.22, 0.22, 0.24)
    c.icon = iconBox(c, 28)
    c.icon.frame:SetPoint("LEFT", c, "LEFT", 9, 0)
    c.head = UI.AccentText(text(c, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    c.head:SetPoint("TOPLEFT", c, "TOPLEFT", 46, -7)
    c.head:SetWidth(half - 52)
    c.name = text(c, "GameFontHighlight", 1, 1, 1, "LEFT")
    c.name:SetPoint("TOPLEFT", c.head, "BOTTOMLEFT", 0, -2)
    c.name:SetWidth(half - 52)
    -- three lines, each the card's whole width: the head, the name, the number
    c.value = text(c, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT")
    c.value:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
    c.value:SetWidth(half - 52)
    return c
  end
  p.other = mini(1)
  p.otherHead, p.otherIcon, p.otherName = p.other.head, p.other.icon, p.other.name
  p.topTank = mini(2)
  p.left = L

  local R = card(p, "Damage")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT_W + 8, -58)
  R:SetWidth(RIGHT_W) R:SetHeight(310 + GROW)
  -- (10 px kept free on the right for the scroll bar)
  p.rows = barList(R, RIGHT_W - 10, 14 + MORE, -34)
  local function scrollTo(v)
    local most = math.max(0, table.getn(p.items or {}) - table.getn(p.rows))
    p.offset = math.max(0, math.min(most, v))
    paintRows(p.rows, p.items or {}, p.offset)
  end
  p.rows.bar = UI.ScrollBar(R, scrollTo)
  R:EnableMouseWheel(true)
  R:SetScript("OnMouseWheel", function() scrollTo((p.offset or 0) - arg1 * 3) end)
  p.right = R
  -- the time in combat, on the card's head, right
  p.length = text(R, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
  p.length:SetPoint("TOPRIGHT", R, "TOPRIGHT", -14, -14)
end

local GX_ROW = 17
local function guildCards(p)
  p.board = {}
  local w = (W - 8) / 2
  -- the board picked (Damage or Healing) on the left, one at a time
  for _, metric in ipairs({ "dps", "hps", "tanks" }) do
    local c = card(p, metric == "dps" and "Damage  ·  average DPS" or metric == "hps" and "Healing  ·  average HPS"
      or "Tanks  ·  average tank score")
    c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -30)
    c:SetWidth(w) c:SetHeight(338 + GROW)
    c.rows = barList(c, w, 15 + MORE, -34)
    c.none = text(c, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
    c.none:SetPoint("CENTER", c, "CENTER", 0, 0)
    c.none:SetWidth(w - 30)
    p.board[metric] = c
  end
  -- and beside it, more of the same kind: the guild's numbers, the best of
  -- each class, each boss's best fight
  local g = card(p, "Damage  ·  Last 30 Days")
  g:SetPoint("TOPLEFT", p, "TOPLEFT", w + 8, -30)
  g:SetWidth(w) g:SetHeight(338 + GROW)
  p.gx = g
  local tw = math.floor((w - 20 - 12) / 3)
  g.tiles = {}
  for k = 1, 3 do
    local t = CreateFrame("Frame", nil, g)
    t:SetPoint("TOPLEFT", g, "TOPLEFT", 10 + (k - 1) * (tw + 6), -32)
    t:SetWidth(tw) t:SetHeight(52)
    K.flat(t, 0.08, 0.08, 0.09, 0.95, 0.22, 0.22, 0.24)
    t.head = UI.AccentText(text(t, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    t.head:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -6) t.head:SetWidth(tw - 16) t.head:SetHeight(12)
    t.head.sepgpTruncates = true
    t.val = text(t, "GameFontHighlightLarge", 1, 1, 1, "LEFT")
    t.val:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -20) t.val:SetWidth(tw - 16)
    t.sub = text(t, "GameFontDisableSmall", 0.65, 0.65, 0.65, "LEFT")
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -37) t.sub:SetWidth(tw - 16) t.sub:SetHeight(12)
    t.sub.sepgpTruncates = true
    g.tiles[k] = t
  end
  g.classHead = UI.AccentText(text(g, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  g.classHead:SetPoint("TOPLEFT", g, "TOPLEFT", 12, -94)
  g.classHead:SetText("BEST OF EACH CLASS")
  local cw = math.floor((w - 20 - 10) / 2)
  g.classes = {}
  for k = 1, 10 do
    local col, row = math.mod(k - 1, 2), math.floor((k - 1) / 2)
    local r = CreateFrame("Frame", nil, g)
    r:SetPoint("TOPLEFT", g, "TOPLEFT", 10 + col * (cw + 10), -110 - row * 18)
    r:SetWidth(cw) r:SetHeight(16)
    r.icon = iconBox(r, 14)
    r.icon.frame:SetPoint("LEFT", r, "LEFT", 1, 0)
    r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    r.name:SetPoint("LEFT", r, "LEFT", 22, 0) r.name:SetWidth(cw - 92) r.name:SetHeight(14)
    r.name.sepgpTruncates = true
    r.value = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -2, 0) r.value:SetWidth(68)
    r:Hide()
    g.classes[k] = r
  end
  g.bossHead = UI.AccentText(text(g, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  g.bossHead:SetText("EACH BOSS  ·  BEST FIGHT")
  g.bosses = {}
  -- (the bosses start under the classes shown: as many rows as fit when
  -- there's one row of classes; fewer are shown under more)
  g.H = 338 + GROW
  for k = 1, math.max(3, math.floor((g.H - 154 - 10) / GX_ROW)) do
    local r = CreateFrame("Button", nil, g)
    r:SetWidth(w - 20) r:SetHeight(GX_ROW - 1)
    r.hl = tex(r, "BACKGROUND", 1, 1, 1, 0)
    r.hl:SetPoint("TOPLEFT", r, "TOPLEFT", -8, 0)
    r.hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 8, 0)
    r.boss = text(r, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
    r.boss:SetPoint("LEFT", r, "LEFT", 2, 0) r.boss:SetWidth(math.floor((w - 20) * 0.45)) r.boss:SetHeight(14)
    r.boss.sepgpTruncates = true
    r.icon = iconBox(r, 12)
    r.icon.frame:SetPoint("LEFT", r, "LEFT", math.floor((w - 20) * 0.45) + 6, 0)
    r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    r.name:SetPoint("LEFT", r.icon.frame, "RIGHT", 5, 0) r.name:SetWidth(math.floor((w - 20) * 0.55) - 96) r.name:SetHeight(14)
    r.name.sepgpTruncates = true
    r.value = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -2, 0) r.value:SetWidth(68)
    r:SetScript("OnEnter", function() this.hl:SetVertexColor(1, 1, 1, 0.07) end)
    r:SetScript("OnLeave", function() this.hl:SetVertexColor(1, 1, 1, 0) end)
    r:SetScript("OnClick", function() if this.go then this.go() end end)
    r:Hide()
    g.bosses[k] = r
  end
  g.more = text(g, "GameFontDisableSmall", 0.55, 0.55, 0.55, "RIGHT")
  g:EnableMouseWheel(true)
  g:SetScript("OnMouseWheel", function()
    p.gxOff = math.max(0, (p.gxOff or 0) - arg1)
    p:Refresh()
  end)
  g.none = text(g, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  g.none:SetPoint("CENTER", g, "CENTER", 0, 0)
  g.none:SetWidth(w - 30)
end

-- the card beside the guild board: the picked kind's numbers
-- the tanks' kind of CH:BossTops: each boss's best tanking (by tank score)
-- over the last 30 days; fights = the boss kills that had tanks read
local function tankTops(class)
  local best, order, kills = {}, {}, {}
  local fights = 0
  for _, e in ipairs(CH:TankEntries()) do
   if not e.trash and not e.wipe then -- (boss kills only)
    local key = e.raid.id .. ":" .. e.bi
    if not kills[key] then kills[key] = true fights = fights + 1 end
    if not class or e.t.class == class then
      local bn = e.boss.n
      local b = best[bn]
      if not b then table.insert(order, bn) end
      if not b or (e.score or 0) > b.value then
        best[bn] = { boss = bn, name = e.t.name, class = e.t.class, value = e.score or 0, raid = e.raid.id, b = e.bi }
      end
    end
   end
  end
  local out = {}
  for _, bn in ipairs(order) do table.insert(out, best[bn]) end
  out.fights = fights
  return out
end

local function paintGuildExtra(p, metric, rows)
  local g, unit = p.gx, METRIC[metric]
  local tanks = metric == "tanks"
  -- (a tank's number is its score: "Score 64")
  local function num(v) if tanks then return "Score " .. v end return v .. " " .. unit end
  g.title:SetText((metric == "hps" and "Healing" or tanks and "Tanks" or "Damage") .. "  ·  Last " .. CH.BOARD_DAYS .. " Days")
  local tops = tanks and tankTops(p.classFilter) or CH:BossTops(metric, p.classFilter)
  local sum, best = 0, nil
  for _, r in ipairs(rows) do sum = sum + r.value end
  for _, t in ipairs(tops) do if not best or t.value > best.value then best = t end end
  local n = table.getn(rows)
  local tiles = {
    { metric == "hps" and "AVERAGE HPS" or tanks and "AVERAGE SCORE" or "AVERAGE DPS",
      n > 0 and num(math.floor(sum / n + 0.5)) or "-",
      n .. (tanks and (n == 1 and " tank" or " tanks") or (n == 1 and " player" or " players")) },
    { "BEST FIGHT", best and num(best.value) or "-",
      best and (K.classText(best.name, best.class) .. "|cffa0a0a0 · " .. best.boss .. "|r") or "" },
    { tanks and "KILLS TANKED" or "BOSS KILLS", tops.fights or 0, table.getn(tops) .. (table.getn(tops) == 1 and " boss" or " bosses") },
  }
  for k, t in ipairs(g.tiles) do
    t.head:SetText(tiles[k][1]) t.val:SetText(tiles[k][2]) t.sub:SetText(tiles[k][3])
    if UI.FitText then UI.FitText(t.head) UI.FitText(t.sub) end
  end
  -- the best of each class: the board's first of each
  local seen, classes = {}, {}
  for _, r in ipairs(rows) do
    if r.class and not seen[r.class] then seen[r.class] = true table.insert(classes, r) end
  end
  for k, r in ipairs(g.classes) do
    local c = classes[k]
    if c then
      r.icon:SetTexture(classIcon(c.class))
      r.name:SetText(K.classText(c.name, c.class))
      r.value:SetText(num(c.value))
      r:Show()
    else
      r:Hide()
    end
  end
  -- each boss's best fight, newest raids first, under the classes; the
  -- wheel scrolls
  local head = -110 - math.max(1, math.ceil(table.getn(classes) / 2)) * 18 - 8
  g.bossHead:ClearAllPoints() g.bossHead:SetPoint("TOPLEFT", g, "TOPLEFT", 12, head)
  g.more:ClearAllPoints() g.more:SetPoint("TOPRIGHT", g, "TOPRIGHT", -12, head)
  local shown = math.min(table.getn(g.bosses), math.floor((g.H + head - 16 - 10) / GX_ROW))
  for k, r in ipairs(g.bosses) do
    r:ClearAllPoints() r:SetPoint("TOPLEFT", g, "TOPLEFT", 10, head - 16 - (k - 1) * GX_ROW)
  end
  local off = math.max(0, math.min(p.gxOff or 0, table.getn(tops) - shown))
  p.gxOff = off
  for k, r in ipairs(g.bosses) do
    local t = k <= shown and tops[k + off]
    if t then
      r.boss:SetText(t.boss)
      r.icon:SetTexture(classIcon(t.class))
      r.name:SetText(K.classText(t.name, t.class))
      r.value:SetText(num(t.value))
      local id, b = t.raid, t.b
      r.go = function() p:Go(id, b, metric) end
      r:Show()
    else
      r.go = nil
      r:Hide()
    end
  end
  g.more:SetText(table.getn(tops) > shown and ((off + 1) .. "-" .. math.min(off + shown, table.getn(tops)) .. " of " .. table.getn(tops)) or "")
  if table.getn(tops) == 0 then
    g.none:SetText("No boss kills in the last " .. CH.BOARD_DAYS .. " days.")
    g.none:Show()
  else
    g.none:Hide()
  end
end

local function youCards(p)
  local L = card(p, "Your average score")
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -30)
  L:SetWidth(LEFT_W) L:SetHeight(338 + GROW)
  p.big = text(L, "GameFontNormalHuge", 1, 1, 1, "LEFT")
  p.big:SetFont(BIG_FONT, 44, "OUTLINE")
  p.big:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -34)
  p.bigSub = text(L, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
  p.bigSub:SetPoint("TOPLEFT", L, "TOPLEFT", 112, -42)
  p.bigSub:SetWidth(LEFT_W - 124)
  p.bigNote = text(L, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
  p.bigNote:SetPoint("TOPLEFT", L, "TOPLEFT", 112, -58)
  p.bigNote:SetWidth(LEFT_W - 124)
  p.bestHead = UI.AccentText(text(L, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  p.bestHead:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -96)
  p.bestHead:SetText("YOUR BEST FIGHT")
  p.bestIcon = iconBox(L, 28)
  p.bestIcon.frame:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -112)
  p.bestIcon:SetTexture(ICONS .. "Ability_Warrior_BattleShout")
  p.bestName = text(L, "GameFontHighlight", 1, 1, 1, "LEFT")
  p.bestName:SetPoint("TOPLEFT", L, "TOPLEFT", 52, -113)
  p.bestName:SetWidth(LEFT_W - 66) p.bestName:SetHeight(14) p.bestName.sepgpTruncates = true
  p.bestVal = text(L, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  p.bestVal:SetPoint("TOPLEFT", L, "TOPLEFT", 52, -129)
  p.trendHead = UI.AccentText(text(L, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  p.trendHead:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -160)
  p.trendHead:SetText("RAID BY RAID")
  -- up to 10 columns, oldest on the left
  p.cols = {}
  local base = -310
  for i = 1, 10 do
    local c = {}
    c.track = tex(L, "BACKGROUND", 1, 1, 1, 0.05)
    c.track:SetWidth(20) c.track:SetHeight(110)
    c.track:SetPoint("BOTTOMLEFT", L, "TOPLEFT", 14 + (i - 1) * 27, base)
    c.bar = tex(L, "ARTWORK", 1, 1, 1, 0.9)
    c.bar:SetWidth(20) c.bar:SetHeight(1)
    c.bar:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 0, 0)
    c.num = text(L, "GameFontHighlightSmall", 1, 1, 1, "CENTER")
    c.num:SetPoint("BOTTOM", c.bar, "TOP", 0, 2)
    c.lab = text(L, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
    c.lab:SetPoint("TOP", c.track, "BOTTOM", 0, -3)
    p.cols[i] = c
  end
  p.youLeft = L

  local R = card(p, "Your best per boss")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT_W + 8, -30)
  R:SetWidth(RIGHT_W) R:SetHeight(338 + GROW)
  p.bossRows = barList(R, RIGHT_W, 15 + MORE, -34)
  p.youRight = R
end

local function emptyState(p)
  local e = CreateFrame("Frame", nil, p)
  e:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -30)
  e:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 22)
  K.flat(e, 0.05, 0.05, 0.06, 0.9, 0.18, 0.18, 0.2)
  e.icon = iconBox(e, 48)
  e.icon.frame:SetPoint("CENTER", e, "CENTER", 0, 50)
  e.icon:SetTexture(ICONS .. "Ability_Warrior_BattleShout")
  e.head = text(e, "GameFontNormalLarge", 1, 0.82, 0, "CENTER")
  e.head:SetPoint("CENTER", e, "CENTER", 0, 4)
  e.head:SetText("No rankings yet")
  e.sub = text(e, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "CENTER")
  e.sub:SetPoint("TOP", e.head, "BOTTOM", 0, -8)
  e.sub:SetWidth(460)
  p.empty = e
end

local function footer(p)
  p.foot = text(p, "GameFontDisableSmall", 0.6, 0.6, 0.6, "LEFT")
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 2, 4)
  p.foot:SetWidth(W) p.foot:SetHeight(26)
  p.foot:SetJustifyV("BOTTOM")
  -- Refresh: a turning arrow after "updated ... ago", while the bot is asked
  local rb = button(p, "", function() p:Fetch(true) end)
  rb:SetWidth(22)
  rb.icon = rb:CreateTexture(nil, "OVERLAY")
  rb.icon:SetTexture(TEX .. "refresh")
  rb.icon:SetWidth(14) rb.icon:SetHeight(14)
  rb.icon:SetPoint("CENTER", rb, "CENTER", 0, 0)
  UI.AccentTex(rb.icon)
  -- (the Blizzard look: the arrow alone, gold, beside the line of text)
  if UI.Blizz() then
    for _, g in ipairs({ rb.blzUp, rb.blzDown }) do if g then g:Hide() g.Show = function() end end end
    rb.icon:SetVertexColor(1, 0.82, 0)
  end
  -- (its middle level with the line of text, which sits at the foot's bottom)
  rb:SetPoint("LEFT", p.foot, "BOTTOMRIGHT", 6, 4)
  -- (its name on hover)
  local enter, leave = rb:GetScript("OnEnter"), rb:GetScript("OnLeave")
  rb:SetScript("OnEnter", function()
    if enter then enter() end
    GameTooltip:SetOwner(this, "ANCHOR_TOP")
    GameTooltip:SetText("Refresh")
    GameTooltip:AddLine("Ask WrynnPost for the newest raids", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  rb:SetScript("OnLeave", function() if leave then leave() end GameTooltip:Hide() end)
  p.refresh = rb
end

-- ask the bot for the newest raids: by hand (Refresh), or by itself when the
-- page opens (at once when there's nothing yet, else at most every 5 minutes)
local function fetch(p, byHand)
  local empty = table.getn(CH:Raids()) == 0
  if not byHand and not empty and CH.askedAt and GetTime() - CH.askedAt < CH.ASK_GAP then return end
  if not byHand and CH.askedAt and GetTime() - CH.askedAt < 20 then return end
  p.fetchAt = GetTime()
  local since = CH:DB().got or 0
  if not CH:Ask(true) then
    -- the bot isn't known yet: find it, and ask as soon as it answers
    local RC = sepgp_raidcal
    if RC and RC.AskBot and not (RC.askedBot and GetTime() - RC.askedBot < 10) then RC:AskBot() end
    CH.askAt = GetTime() + 3
    if CH.frame then CH.frame:Show() end
  end
  -- the arrow turns until the raids come in (at least a moment, at most 10 s)
  local icon = p.refresh.icon
  if A and A.Loop then
    A:Loop(icon, "spin", function(o, t)
      if not t then rotate(o, 0) return end
      local done = GetTime() - p.fetchAt
      -- (after 21 s the footer says whether WrynnPost answered)
      if done > 21 then A:Stop(o, "spin") rotate(o, 0) p:Refresh() return end
      local heard = (CH:DB().got or 0) > since or (CH.okAt and CH.askT and CH.okAt >= CH.askT)
      if done > 10 or (done > 1 and heard) then rotate(o, 0) return end
      rotate(o, -done * 5)
    end)
  end
  p:Refresh()
end

---------------------------------------------------------------------------
-- Painting each view
---------------------------------------------------------------------------
local function paintRaid(p, grow)
  local raid = CH:Raid(p.raidId)
  local metric = (p.metric == "hps") and "hps" or "dps"
  p.raidDrop:SetLabel(raidLabel(raid))
  if p.boss and not raid.b[p.boss] then p.boss = nil end
  if p.wipeK and not (raid.wp and raid.wp[p.wipeK]) then p.wipeK = nil end
  local b = pickedB(p, raid)
  local v = CH:Picked(raid, b)
  local boss = v.boss and raid.b[v.boss]
  local scope, wipes = v.scope, v.wipes
  local SCOPE = { all = "Bosses + Trash", trash = "Trash" }
  -- (the picker names the boss; the tick and the pull picker the rest)
  local name = (v.k and raid.wp[v.k].n) or (boss and boss.n)
  p.bossDrop:SetLabel(name or SCOPE[scope or ""] or "Bosses")
  placeWipes(p, raid, true)
  local shown = v.label
  local secs = CH:PickedSecs(raid, b)
  p.length:SetText(mmss(secs) .. " in combat")
  local rows = CH:PickedRows(raid, b, metric)
  local waiting = not rows
  if waiting then CH:AskDetails(raid, b) rows = {} end
  paintPodium(p.podium, rows, metric, grow)
  local what = (metric == "hps") and "Healing" or "Damage"
  p.right.title:SetText(what .. "  ·  " .. shown .. (waiting and ("  |cff999999" ..
    (CH:Bot() and "(asking WrynnPost...)" or "(WrynnPost is offline)") .. "|r") or ""))
  local how = scope == "trash" and " (trash, by their time in it)" or scope == "all" and " (bosses and trash, by time)"
    or " (the bosses, by fight length)"
  if wipes then how = scope == "all" and " (bosses with their wipes and trash, by time)" or " (with the wipes, by time)" end
  if v.m then how = " (this wipe, from the log)" elseif v.k and not boss then how = " (over the wipes, from the log)" end
  local plain = boss and not wipes and not v.m
  local most = (rows[1] and rows[1].value) or 1
  local items = {}
  for i, r in ipairs(rows) do
    table.insert(items, { name = r.name, class = r.class, score = r.score, share = r.value / math.max(1, most),
      num = r.value, unit = METRIC[metric], row = r,
      tip = { r.name, string.format("%d %s%s", r.value, METRIC[metric], plain and "" or how),
        r.score and ("Score " .. r.score .. (boss and "" or " (average of the bosses)"))
          or (scope and "No score: Chronicle scores bosses only" or (wipes or v.k) and "No score: Chronicle scores kills only" or "No score") } })
  end
  if p.ext then p.ext:RaidItems(p, raid, items, metric, b) end
  p.items = items
  paintRows(p.rows, items, p.offset, grow)
  startSparkle(p, { p.rows })
  -- the best of the other kind
  local other = (metric == "hps") and "dps" or "hps"
  local top = (CH:PickedRows(raid, b, other) or {})[1]
  if top then
    p.other:Show()
    p.otherHead:SetText(other == "hps" and "TOP HEALER" or "TOP DAMAGE")
    p.other.value:SetText(top.value .. " " .. METRIC[other])
    p.otherIcon:SetTexture(classIcon(top.class))
    p.otherName:SetText(K.classText(top.name, top.class))
  else
    p.other:Hide()
  end
  -- the top tank: on a boss, the best tank score there; on the whole raid,
  -- the raid's tank podium's first
  local tank
  local tScope, tWipes, tPick = tankPick(p, raid)
  if tPick then
    -- one boss: the best tank score on what's picked (the kill, its wipes)
    for _, e in ipairs(CH:TankEntries(CH:TankDays(raid))) do
      if e.raid == raid and CH.TankFits(e, nil, tWipes, tPick) and e.score and (not tank or e.score > tank.score) then
        tank = { name = e.t.name, class = e.t.class, score = e.score }
      end
    end
  else
    tank = CH:TankBoard(nil, raid, tScope, tWipes)[1]
  end
  if tank then
    p.topTank:Show()
    p.topTank.head:SetText("TOP TANK")
    p.topTank.value:SetText("Score " .. tank.score)
    p.topTank.icon:SetTexture(classIcon(tank.class))
    p.topTank.name:SetText(K.classText(tank.name, tank.class))
  else
    p.topTank:Hide()
  end
end

local function pickedBoard(p) return (p.metric == "hps" or p.metric == "tanks") and p.metric or "dps" end

local function paintGuild(p, grow)
  local picked = pickedBoard(p)
  for metric, c in pairs(p.board) do
   if metric == picked and metric == "tanks" then
    -- the tank board: each tank's average tank score; their threat a second beside
    local rows = CH:TankBoard()
    local most = rows[1] and rows[1].score or 1
    local items = {}
    for _, r in ipairs(rows) do
      local go = r.bestRaid and function() p:Go(r.bestRaid, r.bestBoss, "tanks") end or nil
      table.insert(items, { name = r.name, class = r.class, score = r.score, share = r.score / math.max(1, most),
        num = r.tps, unit = "TPS", label = r.tps and nil or ("Score " .. r.score),
        tip = r.tps and { r.name, "Average tank score " .. r.score .. " over " .. r.n .. " boss kills tanked",
            "Threat: " .. r.tps .. " a second", "|cff999999Click: open their best fight|r" }
          or { r.name, "Average tank score " .. r.score .. " over " .. r.n .. " boss kills tanked",
            "|cff999999Click: open their best fight|r" },
        row = r, go = go })
    end
    if sepgp_rank3 then sepgp_rank3:Filter(p, items) end
    paintRows(c.rows, items, 0, grow)
    if table.getn(items) == 0 then
      c.none:SetText(p.classFilter and ("No " .. p.classFilter .. " tanks on the board.")
        or ("Nobody yet: tanking " .. CH.TANK_MIN .. " boss kills in the last " .. CH.BOARD_DAYS .. " days puts you here."))
      c.none:Show()
    else
      c.none:Hide()
    end
    local mine = rows
    if p.classFilter then
      mine = {}
      for _, r in ipairs(rows) do if r.class == p.classFilter then table.insert(mine, r) end end
    end
    paintGuildExtra(p, "tanks", mine)
   elseif metric == picked then
    local rows = CH:Board(metric)
    local most = rows[1] and rows[1].value or 1
    local items = {}
    for _, r in ipairs(rows) do
      table.insert(items, { name = r.name, class = r.class, score = r.score, share = r.value / math.max(1, most),
        num = r.value, unit = METRIC[metric],
        tip = { r.name, "Average " .. r.value .. " " .. METRIC[metric] .. " over " .. r.n .. " boss kills",
          "Average score: " .. (r.score or "none"), "Best: " .. r.best .. " " .. METRIC[metric] } , row = r })
    end
    if p.ext then p.ext:BoardItems(p, c, items, metric) end
    paintRows(c.rows, items, 0, grow)
    if grow then
      -- the board fades in, the healing side a moment later
      play(c.none, "in", 0, 0.4, function(o, q) o:SetAlpha(q) end)
    end
    if table.getn(items) == 0 then
      c.none:SetText("Nobody yet: " .. CH.BOARD_MIN .. " boss kills in the last " .. CH.BOARD_DAYS .. " days put you here.")
      c.none:Show()
    else
      c.none:Hide()
    end
    local mine = rows
    if p.classFilter then
      mine = {}
      for _, r in ipairs(rows) do if r.class == p.classFilter then table.insert(mine, r) end end
    end
    paintGuildExtra(p, metric, mine)
   end
  end
  startSparkle(p, { p.board[picked].rows })
end

local function paintYou(p, grow)
  local metric = (p.metric == "hps") and "hps" or "dps"
  local me = UnitName("player")
  local P = CH:Player(me, metric)
  local what = (metric == "hps") and "healing" or "damage"
  p.youLeft.title:SetText("Your " .. what .. "  ·  30 days")
  if P.score then
    local score = P.score
    -- the number counts up, its colour climbing through the score colours
    local function bigAt(o, q)
      local n = math.floor(score * q + 0.5)
      o:SetText(n)
      o:SetTextColor(CH.color(n))
    end
    if grow then play(p.big, "count", 0.05, 0.7, bigAt) else settle(p.big, "count", bigAt) end
    p.bigSub:SetText("average score")
    -- my place on the guild board
    local place
    for i, row in ipairs(CH:Board(metric)) do if row.name == me then place = i end end
    p.bigNote:SetText(P.n .. " boss kills" .. (place and ("  ·  " .. ord(place) .. " in the guild") or ""))
  else
    if A and A.Stop then A:Stop(p.big, "count") end
    p.big:SetText("-")
    p.big:SetTextColor(0.5, 0.5, 0.5)
    p.bigSub:SetText("no ranked " .. what .. " yet")
    p.bigNote:SetText("Raid with a logger on: Chronicle does the rest.")
  end
  local t = P.top
  if t then
    p.bestName:SetText(t.boss .. "  |cff999999(" .. CH.short(t.raid) .. ")|r")
    p.bestVal:SetText(t.value .. " " .. METRIC[metric] .. "  ·  score " .. scoreText(t.score))
  else
    p.bestName:SetText("|cff999999None yet|r") p.bestVal:SetText("")
  end
  -- oldest on the left
  local list = {}
  for i = math.min(10, table.getn(P.raids)), 1, -1 do table.insert(list, P.raids[i]) end
  for i, c in ipairs(p.cols) do
    local rr = list[i]
    if rr then
      for _, o in pairs(c) do if type(o) == "table" then o:Show() end end
      local r, g, b = CH.color(rr.score)
      c.bar:SetVertexColor(r, g, b, 0.95)
      if UI.Blizz() then c.bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar") c.bar:SetVertexColor(r, g, b, 1)
      elseif c.bar.SetGradientAlpha then c.bar:SetGradientAlpha("VERTICAL", r * 0.4, g * 0.4, b * 0.4, 0.95, r, g, b, 1) end
      c.h, c.score = math.max(2, 110 * rr.score / 100), rr.score
      -- the columns rise one after another, left to right, counting up
      local function colAt(o, q)
        o.bar:SetHeight(math.max(1, o.h * q))
        o.num:SetText(math.floor(o.score * q + 0.5))
        o.num:SetAlpha(math.min(1, q * 2))
      end
      if grow then play(c, "rise", 0.1 + math.min(i - 1, 10) * 0.04, 0.45, colAt) else settle(c, "rise", colAt) end
      c.lab:SetText(CH.short(rr.raid) .. "\n" .. date("%d/%m", rr.t))
    else
      for _, o in pairs(c) do if type(o) == "table" then o:Hide() end end
    end
  end
  local items = {}
  local _, myClass = UnitClass("player")
  myClass = myClass and (string.upper(string.sub(myClass, 1, 1)) .. string.lower(string.sub(myClass, 2)))
  for _, b in ipairs(P.bosses) do
    table.insert(items, { name = b.boss, icon = not myClass and "Ability_Warrior_BattleShout" or nil, score = b.score, share = (b.score or 0) / 100,
      num = b.value, unit = METRIC[metric], barClass = myClass,
      tip = { b.boss, b.raid .. ", " .. date("%a %d %b", b.t), b.value .. " " .. METRIC[metric] .. ", score " .. (b.score or "-") },
      row = b })
  end
  if p.ext then p.ext:YouItems(p, items, metric) end
  paintRows(p.bossRows, items, 0, grow)
  startSparkle(p, { p.bossRows })
end

local function showOnly(p, view)
  local function vis(o, on) if on then o:Show() else o:Hide() end end
  vis(p.raidDrop, view == "raids" or (view == "consumes" and p.cScope == "raid") or (view == "tanks" and p.view ~= "guild")) vis(p.bossDrop, view == "raids" or view == "tanks") vis(p.length, view == "raids")
  -- (the wipes: the raid view's; the Tanks view's scores are kills only)
  local raid = CH:Raid(p.raidId)
  placeWipes(p, raid, (view == "raids" or (view == "tanks" and p.view == "raids")) and raid and true or false)
  vis(p.step1, p.bossDrop:IsShown())
  -- the bar: on the pages with pickers (their cards start under it)
  -- (Consumes on Guild or You has nothing to pick: no bar, the cards move up)
  p.barOn = view == "raids" or view == "tanks" or view == "youtanks" or (view == "consumes" and p.cScope == "raid")
  vis(p.bar, p.barOn)
  vis(p.left, view == "raids") vis(p.right, view == "raids")
  local picked = pickedBoard(p)
  for m, c in pairs(p.board) do vis(c, view == "guild" and m == picked) end
  vis(p.gx, view == "guild")
  vis(p.youLeft, view == "you") vis(p.youRight, view == "you")
  for _, b in pairs(p.metrics) do vis(b, view ~= "empty") end
  if view == "empty" and p.uline then p.uline:Hide() end
  if view == "empty" then vis(p.moreBtn, false) end
  vis(p.empty, view == "empty")
  if p.ext then p.ext:ShowOnly(p, view) end
end

function UI.builders.rankings(p)
  local st = UI:State()
  p.view = st.rankView or "raids"
  p.metric = st.rankMetric or "dps"
  p.wipes = st.rankWipes or nil -- (with the wipes: kept)
  p.scope = "all" -- opens on the bosses and trash (just the bosses where a raid has no trash)
  -- (Tanks, Records and Consumes were tabs of their own before)
  if p.view ~= "raids" and p.view ~= "guild" and p.view ~= "you" then
    p.metric = (p.view == "tanks" or p.view == "records" or p.view == "consumes") and p.view or "dps"
    p.view = "raids"
    st.rankView, st.rankMetric = p.view, p.metric
  end
  p.offset = 0
  p.grow = true
  viewTabs(p)
  pickers(p)
  raidCards(p)
  guildCards(p)
  youCards(p)
  emptyState(p)
  footer(p)
  function p:Fetch(byHand) fetch(self, byHand) end
  -- open a raid on a boss (from the boards, records, your bests)
  function p:Go(raidId, boss, metric)
    if not CH:Raid(raidId) then return end
    self.view, self.raidId, self.boss, self.scope, self.offset = "raids", raidId, boss, (not boss) and "all" or nil, 0
    self.wipeK, self.attempt = nil, nil
    -- (a fight opens on its damage or healing)
    if not metric and self.metric ~= "dps" and self.metric ~= "hps" then metric = "dps" end
    if metric then self.metric = metric UI:State().rankMetric = metric end
    UI:State().rankView = "raids"
    self.grow = true
    self:Refresh()
  end
  -- the second half: records, consumables, the details (rankingsui2.lua)
  if sepgp_rank2 then p.ext = sepgp_rank2 p.ext:Build(p) end

  function p:Refresh()
    local grow = self.grow
    self.grow = nil
    self.viewSeg:Set(self.view, not self:IsVisible())
    -- the page shown: the tab and the button together
    local view, m = self.view, self.metric
    if m == "tanks" then view = (view == "you") and "youtanks" or (view == "guild") and "guild" or "tanks"
    elseif m == "consumes" then self.cScope = (view == "raids") and "raid" or view view = "consumes"
    elseif m == "records" then view = "records" end
    for k, b in pairs(self.metrics) do b:Paint(k == m) end
    local raids = CH:Raids()
    if not CH:Raid(self.raidId) then self.raidId = raids[1] and raids[1].id self.boss = nil end
    local d = CH:DB()
    local raid = CH:Raid(self.raidId)
    self.foot:SetText("Data: Chronicle" .. (raid and raid.site and (" (" .. string.gsub(raid.site, "^https?://", "") .. ")") or "")
      .. ", through WrynnPost  ·  " .. table.getn(raids) .. " raid" .. (table.getn(raids) == 1 and "" or "s")
      .. (d.got and ("  ·  updated " .. K.ago(d.got)) or "")
      .. (CH:BotNote() and ("\n|cffff8866" .. CH:BotNote() .. "|r") or ""))
    -- (Refresh sits right after it)
    self.foot:SetWidth(math.min(W - 40, math.floor((self.foot:GetStringWidth() or 300) + 4)))
    if not raid then
      showOnly(self, "empty")
      local asking = self.fetchAt and GetTime() - self.fetchAt < 10
      self.empty.sub:SetText(asking and "Getting the newest raids from the guild's bot, WrynnPost..."
        or CH:Bot() and "They come from Chronicle through the guild's bot, WrynnPost, a few minutes after a raid is logged. Press Refresh to look again."
        or "They come from Chronicle through the guild's bot, WrynnPost. It isn't online right now: press Refresh once it is.")
      return
    end
    self.shown = view
    showOnly(self, view)
    if view == "guild" then paintGuild(self, grow)
    elseif view == "you" then paintYou(self, grow)
    elseif self.ext and self.ext:Paints(view) then self.ext:Paint(self, view, grow)
    else paintRaid(self, grow) end
    if self.ext then self.ext:After(self) end
    fitRows(self)
    -- (after fitRows: the tabs are where they'll stay, so the line goes to the right one)
    self:SlideLine(self.metrics[m])
    -- another view: its cards fade in, top down (the bars grow on their own)
    if grow and view ~= self.lastShown and UI.IsCard then UI:Entrance(self, true, UI.IsCard) end
    self.lastShown = view
  end
  -- a fresh look each time the page is opened
  -- and the newest raids asked for (at once the first time, when it's empty)
  p:SetScript("OnShow", function() this.grow = true this:Fetch(false) end)
  -- the shine stops when the page is closed
  p:SetScript("OnHide", function()
    if A and A.Stop then A:Stop(this, "sparkle") A:Stop(this.refresh.icon, "spin") rotate(this.refresh.icon, 0) end
  end)
end

-- a raid's short name, for narrow columns: "AQ20", "BWL" (others as they are)
local SHORT = { ["Ruins of Ahn'Qiraj"] = "AQ20", ["Temple of Ahn'Qiraj"] = "AQ40", ["Blackwing Lair"] = "BWL",
  ["Molten Core"] = "MC", ["Zul'Gurub"] = "ZG", ["Onyxia's Lair"] = "Onyxia", ["Naxxramas"] = "Naxx",
  ["Emerald Sanctum"] = "ES", ["Lower Karazhan Halls"] = "Kara10", ["Upper Karazhan Halls"] = "Kara40" }
local function shortName(n) return SHORT[n or ""] or n or "" end

-- a bar list's columns: the name's width, and whether the score column is
-- used (without it, the value goes to the row's end and the bar is longer)
local function layoutRows(rows, nameW, noScore)
  for _, r in ipairs(rows) do
    local width = (r:GetWidth() or 200) + 20
    r.name:SetWidth(nameW)
    r.barX = 46 + nameW
    r.barW = math.max(10, width - 20 - r.barX - (noScore and 58 or 92))
    r.track:ClearAllPoints() r.track:SetPoint("LEFT", r, "LEFT", r.barX, 0) r.track:SetWidth(r.barW)
    r.fill:ClearAllPoints() r.fill:SetPoint("LEFT", r, "LEFT", r.barX, 0)
    r.value:ClearAllPoints() r.value:SetPoint("RIGHT", r, "RIGHT", noScore and 0 or -38, 0)
  end
end

-- what rankingsui2.lua builds with
sepgp_rankkit = { tex = tex, soft = soft, iconBox = iconBox, classIcon = classIcon, classRGB = classRGB,
  barList = barList, paintRows = paintRows, play = play, settle = settle, scoreText = scoreText,
  raidLabel = raidLabel, ord = ord, pickedB = pickedB, mmss = mmss, tankPick = tankPick, placeWipes = placeWipes, METRIC = METRIC, W = W, LEFT_W = LEFT_W, RIGHT_W = RIGHT_W, ROW = ROW, GROW = GROW, MORE = MORE,
  ICONS = ICONS, TEX = TEX, WHITE = WHITE, PLACE = PLACE, podium = podium, paintPodium = paintPodium,
  shortName = shortName, layoutRows = layoutRows }

-- GLOBALS: sepgp_ui, sepgp_anim, sepgp_chronicle, sepgp_rank2, sepgp_rankkit, GameTooltip, AceLibrary
