-- fx.lua
-- Touches on top of the window (all use anim.lua, all follow its off switch):
--   * Toasts: while the window is open, BoW-EPGP's chat messages ("Award
--     sent", "Price saved", "Undo done"...) also show as a small note in the
--     window's bottom-right corner for a few seconds. The chat line stays.
--   * "You won" banner: when the raid announcement says you won an item, a
--     banner with the item slides in at the top of the screen (with a sound,
--     /bowepgp winsound off or the Settings tab mutes it). Click to close.
--   * Minimap icon glow: the icon glows while something needs you (pending
--     trades for officers, a bid window you haven't answered, a new error).
--     Its tooltip says what.
-- Loaded after ui.lua. WoW 1.12 / Lua 5.0 compatible.

local F = { toasts = {}, pool = {} }
sepgp_fx = F
local A, UI = sepgp_anim, sepgp_ui

F.TOAST_SECONDS = 4
F.MAX_TOASTS = 3
F.TOAST_W = 340
F.BANNER_SECONDS = 6

---------------------------------------------------------------------------
-- Toasts
---------------------------------------------------------------------------
local function newToast()
  local t = table.remove(F.pool)
  if t then return t end
  t = CreateFrame("Frame", nil, UI.frame)
  UI.flat(t, 0.07, 0.07, 0.08, 0.97, 0.42, 0.35, 0.12)
  local bar = t:CreateTexture(nil, "ARTWORK")
  bar:SetTexture(1, 1, 1, 1)
  UI.AccentTex(bar)
  bar:SetWidth(2)
  bar:SetPoint("TOPLEFT", t, "TOPLEFT", 1, -1)
  bar:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 1, 1)
  t.text = UI.text(t, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  t.text:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -6)
  t.text:SetWidth(F.TOAST_W - 20)
  t:SetWidth(F.TOAST_W)
  -- the Blizzard look: the game's tooltip, no stripe, its colours its own
  if UI.Blizz() then
    bar:Hide()
    UI.NoDepth(t)
    t.SetBackdropColor, t.SetBackdropBorderColor = nil, nil
    t:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 16, insets = { left = 5, right = 5, top = 5, bottom = 5 } })
    t:SetBackdropColor(0, 0, 0, 0.9)
    if UI.Forever and UI.Forever() then t:SetBackdropBorderColor(UI.forever.Rim(1, 1, 1)) else t:SetBackdropBorderColor(1, 1, 1, 1) end
    local nopf = function() end
    t.SetBackdropColor, t.SetBackdropBorderColor = nopf, nopf
    t.text:ClearAllPoints()
    t.text:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -8)
    t.blzToast = true
  end
  return t
end

-- toasts tick on their own (not with the animations): they go away even
-- with animations off
local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function() F:Tick() end)

-- force: show it even with toasts turned off (the Settings preview)
function F:Toast(msg, force)
  if not force and not A:Pref("toasts") then return end
  if not (UI.frame and UI.frame:IsShown() and not UI.frame.animClosing) then return end
  msg = tostring(msg or "")
  if msg == "" then return end
  local t = newToast()
  t:SetParent(UI.frame)
  t:SetFrameLevel((UI.frame:GetFrameLevel() or 1) + 20)
  t.text:SetText(msg)
  -- (its edge in the accent, as it is now)
  local _, _, bd = UI:Accent()
  t:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
  t:SetHeight(math.max(14, t.text:GetHeight() or 14) + (t.blzToast and 16 or 12))
  t.born, t.y = GetTime(), nil
  t:Hide()
  table.insert(self.toasts, t)
  while table.getn(self.toasts) > self.MAX_TOASTS do self:Drop(self.toasts[1], true) end
  self:Layout()
  A:Open(t, 0)
  ticker:Show()
  return t
end

-- newest at the bottom; the others slide up to make room
function F:Layout()
  local y = 34
  for i = table.getn(self.toasts), 1, -1 do
    local t = self.toasts[i]
    local to = y
    local put = function(f, v)
      f.y = v
      f:ClearAllPoints()
      f:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -UI.PadX(), v + (UI.Blizz() and 8 or 0))
    end
    local d = A:Dur("windows", 0.15)
    if t.y then A:Tween(t, "y", t.y, to, d, put) else A:Stop(t, "y") put(t, to - 6) A:Tween(t, "y", to - 6, to, d, put) end
    y = y + (t:GetHeight() or 20) + 4
  end
end

function F:Drop(t, now)
  for i, x in ipairs(self.toasts) do if x == t then table.remove(self.toasts, i) break end end
  local function back(f) f:Hide() f:SetAlpha(1) f.y = nil table.insert(F.pool, f) end
  if now then
    A:Stop(t, "alpha") A:Stop(t, "y")
    t.animClosing = nil
    back(t)
  else
    A:Close(t, back)
  end
  self:Layout()
end

function F:Tick()
  local now = GetTime()
  local open = UI.frame and UI.frame:IsShown()
  for i = table.getn(self.toasts), 1, -1 do
    local t = self.toasts[i]
    if not open then self:Drop(t, true)
    elseif now - t.born >= (A:Pref("toastSeconds") or self.TOAST_SECONDS) and not t.animClosing then self:Drop(t) end
  end
  if table.getn(self.toasts) == 0 then ticker:Hide() end
end

-- every BoW-EPGP chat message also toasts while the window is open
local print0 = sepgp.defaultPrint
function sepgp:defaultPrint(msg)
  print0(self, msg)
  if not F.printing then
    F.printing = true
    pcall(F.Toast, F, msg)
    F.printing = nil
  end
end

---------------------------------------------------------------------------
-- "You won" banner
---------------------------------------------------------------------------
-- Styles (Settings > Alerts > Banner style):
--   classic  a dark box, a gold border that turns the item's colour, a
--            light sweeping across it; slides down
--   glory    no box: a dark band fading out at both ends, lines in the
--            item's colour above and below, light rays turning behind the
--            icon, a ring and sparks off it, twinkling stars; pops in
--   minimal  one slim line, the item's colour drawn in under it; fades in
--   center   Center stage: a band across the whole screen, a big icon in
--            light rays, "YOU WON!" in big letters; zooms in (and with
--            confetti, it rains from the top of the screen)
--   guild    Blades of Wrynn: a royal blue war banner across the screen
--            (gold trim, forked tails, tassels), the guild's logo rising out
--            of it in turning gold light, "YOU WON!" embroidered in gold,
--            gold dust; slides down
--   warning  like a raid warning: big outlined text, no box; pops
-- Confetti (any style): paper strips, discs, curls and stars, shot up from
-- the banner's corners, turning over as they flutter down.
-- The textures are BoW-EPGP's own (Textures\, made by
-- tests/make_textures.py). Every banner is built by F:NewBanner, so the
-- Settings preview plays a small real one.
F.BANNER_STYLES = {
  { "classic", "Classic" }, { "glory", "Glory" }, { "minimal", "Minimal" },
  { "center", "Center stage" }, { "guild", "Blades of Wrynn" }, { "warning", "Raid warning" },
}
F.TEXTURES = "Interface\\AddOns\\BoW-EPGP\\Textures\\"
local TEX = F.TEXTURES
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- where the logo's embers rise from (Blades of Wrynn), from its middle
local EMBER_AT = { { -72, 4 }, { 72, 4 }, { 0, -46 } }
local CONFETTI = { { 1, 0.82, 0.1 }, { 0.25, 0.6, 1 }, { 1, 0.38, 0.42 }, { 0.4, 0.9, 0.55 },
  { 0.78, 0.5, 1 }, { 1, 1, 1 }, { 1, 0.6, 0.2 } }
local GOLD = { { 1, 0.82, 0.2 }, { 1, 0.93, 0.6 }, { 0.88, 0.66, 0.16 }, { 0.35, 0.55, 1 }, { 1, 1, 1 } }
local FLAT = { bgFile = WHITE, edgeFile = WHITE, tile = false, edgeSize = 1,
  insets = { left = 0, right = 0, top = 0, bottom = 0 } }
-- a banner's box: flat, or in the Blizzard look the game's tooltip box
local function boxOf(b)
  local UI = sepgp_ui
  if UI and UI.Blizz and UI.Blizz() then
    b:SetBackdrop(UI.BLZ_BOX)
    if UI.Forever() then b:SetBackdropBorderColor(UI.forever.Rim(1, 1, 1)) end
  else b:SetBackdrop(FLAT) end
end

-- a size and an outline for a text (the banner keeps its own sizes)
local function font(fs, size, outline)
  local path = GameFontNormal:GetFont()
  if path then fs:SetFont(path, size, outline and "OUTLINE" or "") end
end

-- overshoots a little, then settles (a "pop")
local function back(p)
  local c1 = 1.70158
  local q = p - 1
  return 1 + (c1 + 1) * q * q * q + c1 * q * q
end

-- turns texture `t` by `a` radians about its middle (the 8-value
-- SetTexCoord; the corners outside the picture are see-through)
local function rotate(t, a)
  local c, s = math.cos(a), math.sin(a)
  local function pt(x, y) return 0.5 + x * c - y * s, 0.5 + x * s + y * c end
  local ulx, uly = pt(-0.5, -0.5)
  local llx, lly = pt(-0.5, 0.5)
  local urx, ury = pt(0.5, -0.5)
  local lrx, lry = pt(0.5, 0.5)
  pcall(t.SetTexCoord, t, ulx, uly, llx, lly, urx, ury, lrx, lry)
end

local function lighter(qc, k)
  k = k or 0.4
  return { qc.r + (1 - qc.r) * k, qc.g + (1 - qc.g) * k, qc.b + (1 - qc.b) * k }
end

-- a strip that fades out at both ends: two halves meeting in the middle
local function strip(b, layer, blend)
  local s = {}
  for i = 1, 2 do
    local t = b:CreateTexture(nil, layer)
    t:SetTexture(WHITE)
    if blend then t:SetBlendMode(blend) end
    t:Hide()
    s[i] = t
  end
  return s
end
-- centred on (x, y) from b's middle, w x h, colour c at alpha a in the
-- middle and 0 at the ends (vertical: at the top and bottom instead)
local function layStrip(s, b, w, h, x, y, c, a, vertical)
  local one, two = s[1], s[2]
  one:ClearAllPoints() two:ClearAllPoints()
  if vertical then
    one:SetWidth(w) one:SetHeight(h / 2) two:SetWidth(w) two:SetHeight(h / 2)
    one:SetPoint("BOTTOM", b, "CENTER", x, y)
    two:SetPoint("TOP", b, "CENTER", x, y)
    -- (VERTICAL: the first colour is the bottom one)
    one:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], a, c[1], c[2], c[3], 0)
    two:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], a)
  else
    one:SetWidth(w / 2) one:SetHeight(h) two:SetWidth(w / 2) two:SetHeight(h)
    one:SetPoint("RIGHT", b, "CENTER", x, y)
    two:SetPoint("LEFT", b, "CENTER", x, y)
    one:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], a)
    two:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], a, c[1], c[2], c[3], 0)
  end
  one:Show() two:Show()
end

---------------------------------------------------------------------------
-- Particles: confetti, sparks, stars. They live on the banner's fx frame,
-- placed from the banner's middle (sparks: from the icon's), and are gone
-- once they leave the banner's parent (the screen, or the preview).
---------------------------------------------------------------------------
-- at most this many on one banner: a texture made is kept for good, and a
-- big celebration on Heavy stays smooth
F.MAX_PARTICLES = 260
local function particle(b, behind)
  behind = behind and true or false
  for _, p in ipairs(b.particles) do if not p.alive and p.behind == behind then return p end end
  if table.getn(b.particles) >= F.MAX_PARTICLES then return nil end
  local t = (behind and b.back or b.fx):CreateTexture(nil, "OVERLAY")
  local p = { tex = t, behind = behind }
  table.insert(b.particles, p)
  return p
end

-- the parent's edges, from the banner's middle, in the banner's units
local function edges(b)
  local par = b:GetParent()
  if not (par and par.GetTop) then return end
  local cx, cy = b:GetCenter()
  local top, bottom, left, right = par:GetTop(), par:GetBottom(), par:GetLeft(), par:GetRight()
  if not (cx and cy and top and bottom and left and right) then return end
  local k = (par:GetEffectiveScale() or 1) / (b:GetEffectiveScale() or 1)
  return top * k - cy, bottom * k - cy, left * k - cx, right * k - cx
end

-- The celebration that comes with the banner (Settings > Alerts), if on
F.EXTRAS = {
  { "confetti", "Confetti" }, { "coins", "Gold coins" }, { "fireworks", "Fireworks" },
  { "stardust", "Stardust" }, { "snow", "Snow" }, { "blades", "Crossed blades" },
  { "bluefire", "Blue fire burst" }, { "roar", "Lion's roar" }, { "items", "Item rain" },
  { "gems", "Gem shower" }, { "lootbag", "Loot bag pop" }, { "petals", "Rose petals" },
  { "balloons", "Balloons" }, { "comets", "Shooting stars" }, { "lightning", "Lightning" },
  { "lanterns", "Lanterns" }, { "random", "Random" },
}
-- the list in Settings, grouped, in two columns
local GROUPS = {
  { "Party", { "confetti", "coins", "fireworks", "stardust", "snow", "petals", "balloons", "lanterns" } },
  { "Sky", { "comets", "lightning" } },
  { "Guild", { "blades", "bluefire", "roar" }, true },
  { "Loot", { "items", "gems", "lootbag" } },
  { "Surprise", { "random" } },
}
function F:ExtrasMenu()
  local name = {}
  for _, e in ipairs(self.EXTRAS) do name[e[1]] = e[2] end
  local out = {}
  for _, g in ipairs(GROUPS) do
    table.insert(out, { title = g[1], newColumn = g[3] })
    for _, k in ipairs(g[2]) do table.insert(out, { k, name[k] }) end
  end
  return out
end
-- how much of it (Settings > Alerts)
F.AMOUNTS = { { "light", "Light" }, { "normal", "Normal" }, { "heavy", "Heavy" } }
local AMOUNT = { light = 0.5, normal = 1, heavy = 1.6 }
local BALLOONS = { { 0.95, 0.2, 0.25 }, { 0.25, 0.55, 1 }, { 1, 0.85, 0.2 }, { 0.3, 0.85, 0.4 }, { 0.7, 0.35, 0.95 }, { 1, 0.5, 0.75 } }
local PETALS = { { 0.85, 0.1, 0.15 }, { 0.95, 0.25, 0.3 }, { 0.7, 0.05, 0.12 }, { 1, 0.45, 0.5 } }
local BLUE = { { 0.35, 0.65, 1 }, { 0.6, 0.85, 1 }, { 0.25, 0.5, 1 } }
local FIREWORK = { { 1, 0.35, 0.3 }, { 0.35, 0.7, 1 }, { 1, 0.85, 0.3 }, { 0.5, 1, 0.5 }, { 0.85, 0.5, 1 }, { 1, 1, 1 } }
local STARDUST = { { 1, 0.85, 0.4 }, { 1, 0.95, 0.75 }, { 1, 1, 1 }, { 0.7, 0.85, 1 } }

-- kind: "confetti" (shot up from the corners), "rain" (falls from the top
-- of the parent), "spark" (flies off the icon), "star" (twinkles in place,
-- somewhere in b.twinkleRect); palette: { {r, g, b}, ... }
-- (mult: more or fewer, Settings > Alerts > amount; b.burstAt: where a
-- burst, a spill or a glint starts)
function F:Burst(b, kind, palette, qc, mult)
  if not A:On("windows") then return end
  local given = palette
  palette = palette or CONFETTI
  local w, h = b:GetWidth() or 300, b:GetHeight() or 60
  local top, _, left, right = edges(b)
  local n = ({ confetti = 60, rain = 90, spark = 18, star = 1, ember = 1, coins = 40, fireworks = 6,
    stardust = 70, snow = 70, burst = 28, blade = 2, blueflame = 34, blueember = 50, wave = 3, mote = 40,
    items = 24, gems = 34, bag = 1, petals = 50, balloons = 14, comet = 7, glint = 1, bolt = 14, zap = 1,
    lanterns = 16 })[kind] or 10
  if mult and n > 2 then n = math.max(1, math.floor(n * mult + 0.5)) end
  local np = table.getn(palette)
  local at = b.burstAt
  for i = 1, n do
    local p = particle(b, kind == "blade")
    if not p then break end
    local t = p.tex
    p.alive, p.kind, p.age, p.delay, p.anchor, p.bursts = true, kind, 0, 0, nil, nil
    p.hit, p.nextGlint, p.spin, p.rot = nil, nil, nil, nil
    p.color = palette[math.mod(i + math.random(np), np) + 1]
    if kind == "confetti" or kind == "rain" then
      t:SetTexture(TEX .. "confetti")
      t:SetBlendMode("BLEND")
      -- mostly strips and discs, some curls, a few stars
      local cell = math.mod(i, 9) == 0 and 3 or (math.mod(i, 4) == 0 and 2 or math.mod(i, 2))
      t:SetTexCoord(cell * 0.25, cell * 0.25 + 0.25, 0, 1)
      p.cell = cell
      p.size = 8 + math.random() * 6
      p.spin, p.phase = 3 + math.random() * 7, math.random() * 6.28
      if kind == "confetti" then
        local side = (math.mod(i, 2) == 0) and -1 or 1
        p.x, p.y = side * (w / 2 - 12), -h / 2 + 8
        p.vx = -side * (30 + math.random() * 150)
        p.vy = 170 + math.random() * 190
        p.life = 2.6 + math.random() * 1.4
        p.delay = math.random() * 0.2
      else
        local span = (left and right) and (right - left) or math.max(w, 600)
        p.x = (left or -span / 2) + math.random() * span
        p.y = (top or h) + 12
        p.vx, p.vy = (math.random() - 0.5) * 40, -(35 + math.random() * 55)
        p.life = 4 + math.random() * 1.5
        p.delay = math.random() * 2
      end
    elseif kind == "coins" then
      -- shot up from the corners, spinning, falling back
      t:SetTexture(TEX .. "coin")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      local side = (math.mod(i, 2) == 0) and -1 or 1
      if at then
        p.x, p.y = at[1], at[2]
        p.vx, p.vy = (math.random() - 0.5) * 300, 120 + math.random() * 200
      else
        p.x, p.y = side * (w / 2 - 14) + (math.random() - 0.5) * 30, -h / 2 + 10
        p.vx = -side * (20 + math.random() * 130)
        p.vy = 230 + math.random() * 170
      end
      p.size = 12 + math.random() * 6
      p.spin, p.phase = 5 + math.random() * 7, math.random() * 6.28
      p.life = 2.6 + math.random() * 1.2
      p.delay = at and math.random() * 0.15 or math.random() * 0.5
      p.color = { 1, 1, 1 }
    elseif kind == "fireworks" then
      -- rockets that go up from under the banner and burst
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = (math.random() - 0.5) * w * 0.9, -h / 2
      p.vx, p.vy = (math.random() - 0.5) * 40, 260 + math.random() * 80
      p.size = 7
      p.life = 0.55 + math.random() * 0.25           -- then it bursts
      p.delay = (i - 1) * 0.45 + math.random() * 0.25
      local fw = given or FIREWORK
      p.color = fw[math.random(table.getn(fw))]
      p.bursts = true
    elseif kind == "burst" then
      -- (a rocket's sparks: F:Burst(b, "burst", { colour }) with b.burstAt)
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      local at = b.burstAt or { 0, 0 }
      local ang = (i / n) * 6.283 + math.random() * 0.2
      local sp = 80 + math.random() * 70
      p.x, p.y = at[1], at[2]
      p.vx, p.vy = math.cos(ang) * sp, math.sin(ang) * sp
      p.size = 7 + math.random() * 4
      p.life = 1 + math.random() * 0.5
      p.color = (math.mod(i, 5) == 0) and { 1, 1, 1 } or palette[1]
    elseif kind == "stardust" then
      -- glitter drifting down over the banner
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = (math.random() - 0.5) * w * 1.2, h / 2 + 20 + math.random() * 60
      p.vx, p.vy = (math.random() - 0.5) * 10, -(22 + math.random() * 25)
      p.phase = math.random() * 6.28
      p.size = 5 + math.random() * 7
      p.life = 3 + math.random() * 1.5
      p.delay = math.random() * 2.5
      local sd = given or STARDUST
      p.color = sd[math.random(table.getn(sd))]
    elseif kind == "snow" then
      -- flakes falling from the top of the screen, swaying and turning
      t:SetTexture(TEX .. "snowflake")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      local span = (left and right) and (right - left) or math.max(w, 600)
      p.x = (left or -span / 2) + math.random() * span
      p.y = (top or h) + 12
      p.vx, p.vy = (math.random() - 0.5) * 16, -(30 + math.random() * 30)
      p.phase, p.spin = math.random() * 6.28, (math.random() - 0.5) * 1.6
      p.size = 7 + math.random() * 9
      p.life = 7 + math.random() * 2
      p.delay = math.random() * 3
      p.color = { 1, 1, 1 }
    elseif kind == "ember" then
      -- a blue spark rising off the logo's fire
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      local at = EMBER_AT[math.random(table.getn(EMBER_AT))]
      p.x, p.y, p.anchor = at[1] + (math.random() - 0.5) * 16, at[2], b.logo
      p.vx, p.vy = (math.random() - 0.5) * 12, 22 + math.random() * 20
      p.phase = math.random() * 6.28
      p.size = 4 + math.random() * 3
      p.life = 0.9 + math.random() * 0.6
      p.color = (math.mod(i, 3) == 0) and { 0.8, 0.9, 1 } or { 0.5, 0.75, 1 }
    elseif kind == "blade" then
      -- two swords swing in and cross above the banner, behind it
      t:SetTexture(TEX .. "sword")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      p.side = (i == 1) and -1 or 1
      p.size = math.max(150, h * 1.5)
      p.cx, p.cy = 0, h / 2 + 18
      -- the guild's banner: big, crossed behind the lion logo like a crest
      if b.style == "guild" then p.size, p.cy = 300, h / 2 + 120 end
      p.life = 4
      p.color = { 1, 1, 1 }
    elseif kind == "blueflame" then
      -- a wall of blue fire licking up the banner
      t:SetTexture(TEX .. "flame")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = (math.random() - 0.5) * w, -h / 2 + 2
      p.size = 40 + math.random() * 50
      p.phase = math.random() * 6.28
      p.life = 0.7 + math.random() * 0.4
      p.delay = (i / n) * 0.5 * math.random()
      p.color = BLUE[math.random(3)]
    elseif kind == "blueember" then
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = (math.random() - 0.5) * w * 1.2, h / 2 + 20 + math.random() * 70
      p.vx, p.vy = (math.random() - 0.5) * 30, -(30 + math.random() * 50)
      p.phase = math.random() * 6.28
      p.size = 4 + math.random() * 5
      p.life = 2 + math.random()
      p.delay = 0.5 + math.random() * 1.2
      p.color = BLUE[math.random(3)]
    elseif kind == "wave" then
      -- the roar: rings rushing out from the banner
      t:SetTexture(TEX .. "ring")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = 0, 0
      p.size = w * 1.7
      p.life = 0.9
      p.delay = 0.15 + (i - 1) * 0.18
      p.color = (i == 2) and { 1, 0.95, 0.7 } or { 1, 0.8, 0.25 }
    elseif kind == "mote" then
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      local ang = math.random() * 6.283
      local sp = 160 + math.random() * 220
      p.x, p.y = math.cos(ang) * w * 0.2, math.sin(ang) * h * 0.3
      p.vx, p.vy = math.cos(ang) * sp * 1.6, math.sin(ang) * sp
      p.size = 6 + math.random() * 8
      p.life = 0.8 + math.random() * 0.5
      p.delay = 0.15 + math.random() * 0.2
      p.color = given and given[math.random(table.getn(given))] or GOLD[math.random(3)]
    elseif kind == "items" then
      -- the item's own icon, raining down and turning over
      t:SetTexture(b.icon:GetTexture() or "Interface\\Icons\\INV_Misc_QuestionMark")
      t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      t:SetBlendMode("BLEND")
      local span = (left and right) and (right - left) or math.max(w, 600)
      p.x = (left or -span / 2) + math.random() * span
      p.y = (top or h) + 20
      p.vx, p.vy = (math.random() - 0.5) * 20, -(70 + math.random() * 60)
      p.spin, p.phase = 1.5 + math.random() * 3, math.random() * 6.28
      p.size = 22 + math.random() * 10
      p.life = 7
      p.delay = math.random() * 2.5
      p.color = { 1, 1, 1 }
    elseif kind == "gems" then
      -- gems in the item's colours, thrown up and tumbling
      t:SetTexture(TEX .. "gem")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      local side = (math.mod(i, 2) == 0) and -1 or 1
      if at then
        p.x, p.y = at[1], at[2]
        p.vx, p.vy = (math.random() - 0.5) * 300, 120 + math.random() * 200
        p.delay = math.random() * 0.15
      else
        p.x, p.y = side * (w / 2 - 14) + (math.random() - 0.5) * 30, -h / 2 + 10
        p.vx, p.vy = -side * (20 + math.random() * 140), 220 + math.random() * 180
        p.delay = math.random() * 0.6
      end
      p.spin, p.phase = (math.random() - 0.5) * 9, math.random() * 6.28
      p.size = 12 + math.random() * 7
      p.life = 2.8 + math.random()
      p.color = (math.mod(i, 6) == 0) and { 1, 1, 1 } or palette[math.random(np)]
    elseif kind == "bag" then
      -- a loot sack pops up above the banner, shakes, and bursts open
      t:SetTexture(TEX .. "sack")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      p.x, p.y = 0, h / 2 + 34
      p.size = 58
      p.life = 1.1
      p.delay = 0.2
      p.bursts = true
      p.color = { 1, 1, 1 }
    elseif kind == "petals" then
      t:SetTexture(TEX .. "petal")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      local span = (left and right) and (right - left) or math.max(w, 600)
      p.x = (left or -span / 2) + math.random() * span
      p.y = (top or h) + 12
      p.vx, p.vy = (math.random() - 0.5) * 30, -(35 + math.random() * 30)
      p.phase, p.spin, p.rot = math.random() * 6.28, 2 + math.random() * 4, (math.random() - 0.5) * 2
      p.size = 10 + math.random() * 7
      p.life = 8 + math.random() * 2
      p.delay = math.random() * 3
      local pp = given or PETALS
      p.color = pp[math.random(table.getn(pp))]
    elseif kind == "balloons" then
      t:SetTexture(TEX .. "balloon")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("BLEND")
      p.x, p.y = (math.random() - 0.5) * w * 1.3, -h / 2 - 30 - math.random() * 60
      p.vx, p.vy = (math.random() - 0.5) * 10, 45 + math.random() * 30
      p.phase = math.random() * 6.28
      p.size = 34 + math.random() * 12
      p.life = 9
      p.delay = math.random() * 1.6
      local bp = given or BALLOONS
      p.color = bp[math.random(table.getn(bp))]
    elseif kind == "comet" then
      -- shooting stars across the banner, from either side, leaving glitter
      t:SetTexture(TEX .. "comet")
      t:SetBlendMode("ADD")
      local side = (math.mod(i, 2) == 0) and -1 or 1
      local ang = 0.25 + math.random() * 0.3
      local sp = 420 + math.random() * 160
      p.x, p.y = -side * (w / 2 + 60 + math.random() * 100), h / 2 + 10 + math.random() * 110
      p.vx, p.vy = side * math.cos(ang) * sp, -math.sin(ang) * sp
      rotate(t, side == 1 and -ang or (3.1416 + ang))
      p.size = 120
      p.life = 1.5
      p.delay = (i - 1) * 0.45 + math.random() * 0.3
      local cp = given or STARDUST
      p.color = cp[math.random(table.getn(cp))]
    elseif kind == "glint" then
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      at = at or { 0, 0 }
      p.x, p.y = at[1] + (math.random() - 0.5) * 6, at[2] + (math.random() - 0.5) * 6
      p.vx, p.vy = 0, -15 - math.random() * 15
      p.size = 4 + math.random() * 4
      p.life = 0.5 + math.random() * 0.4
      p.color = palette[math.random(np)]
    elseif kind == "bolt" then
      -- lightning striking the banner from above (and a few from below)
      t:SetTexture(TEX .. "bolt")
      t:SetBlendMode("ADD")
      local cell = math.random(4) - 1
      local up = math.mod(i, 4) == 0
      if up then t:SetTexCoord(cell * 0.25, cell * 0.25 + 0.25, 1, 0)
      else t:SetTexCoord(cell * 0.25, cell * 0.25 + 0.25, 0, 1) end
      p.len = 80 + math.random() * 60
      p.x = (math.random() - 0.5) * w * 0.9
      p.y = up and (-h / 2 - p.len / 2 + 6) or (h / 2 + p.len / 2 - 6)
      p.hitY = up and -h / 2 or h / 2
      p.life = 0.35
      p.delay = math.random() * 3
      p.color = (math.mod(i, 3) == 0) and { 0.85, 0.75, 1 } or { 0.75, 0.88, 1 }
    elseif kind == "zap" then
      t:SetTexture(TEX .. "glow")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      at = at or { 0, 0 }
      p.x, p.y = at[1], at[2]
      p.size = 70
      p.life = 0.35
      p.color = given and given[1] or { 0.7, 0.85, 1 }
    elseif kind == "lanterns" then
      t:SetTexture(TEX .. "lantern")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      p.x, p.y = (math.random() - 0.5) * w * 1.4, -h / 2 - 20 - math.random() * 60
      p.vx, p.vy = (math.random() - 0.5) * 8, 22 + math.random() * 16
      p.phase = math.random() * 6.28
      p.size = 28 + math.random() * 10
      p.life = 10
      p.delay = math.random() * 3
      p.color = { 1, 1, 1 }
    elseif kind == "spark" then
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      local c = lighter(qc or { r = 1, g = 0.82, b = 0 }, 0.35)
      p.color = (math.mod(i, 3) == 0) and { 1, 1, 1 } or c
      local ang = (i / n) * 6.283 + math.random() * 0.35
      local sp = 110 + math.random() * 120
      p.x, p.y, p.anchor = 0, 0, b.iconFrame
      p.vx, p.vy = math.cos(ang) * sp, math.sin(ang) * sp
      p.size = 10 + math.random() * 10
      p.life = 0.6 + math.random() * 0.45
    else
      t:SetTexture(TEX .. "star")
      t:SetTexCoord(0, 1, 0, 1)
      t:SetBlendMode("ADD")
      local r = b.twinkleRect or { -w / 2, w / 2, -h / 2, h / 2 }
      p.x = r[1] + math.random() * (r[2] - r[1])
      p.y = r[3] + math.random() * (r[4] - r[3])
      p.vx, p.vy = 0, 0
      p.size = 9 + math.random() * 12
      p.life = 0.9 + math.random() * 0.6
    end
    t:Hide()
  end
  b.fx:Show()
  if kind == "blade" then b.back:Show() end
end

local function stepParticles(b, dt)
  local any = false
  local top, bottom, left, right = edges(b)
  for _, p in ipairs(b.particles) do
    if p.alive then
      p.age = p.age + dt
      local age = p.age - p.delay
      local t = p.tex
      if age >= p.life then
        p.alive = nil
        t:Hide()
        -- a rocket at its height bursts; the loot bag spills out
        if p.bursts then
          b.queue = b.queue or {}
          if p.kind == "bag" then
            table.insert(b.queue, { "coins", p.x, p.y })
            table.insert(b.queue, { "gems", p.x, p.y, b.itemPal })
            table.insert(b.queue, { "burst", p.x, p.y, { { 1, 0.85, 0.35 } } })
          else
            table.insert(b.queue, { "burst", p.x, p.y, { p.color } })
          end
        end
      elseif age < 0 then
        any = true
      else
        any = true
        local c, a, w, h = p.color, 1, p.size, p.size
        local oy = 0
        if p.kind == "confetti" or p.kind == "rain" then
          -- up, slowed by the air, then fluttering down and turning over
          p.vy = p.vy - (p.kind == "rain" and 60 or 320) * dt
          p.vx = p.vx * (1 - 1.5 * dt)
          local fall = (p.kind == "rain") and -95 or -75
          if p.vy < fall then p.vy = fall end
          p.x = p.x + (p.vx + math.sin(age * 2.6 + p.phase) * 30) * dt
          p.y = p.y + p.vy * dt
          local flip = math.abs(math.cos(age * p.spin + p.phase))
          if p.cell == 1 then h = p.size * 0.75 w = h * (0.25 + 0.75 * flip)
          else w = p.size * (0.2 + 0.8 * flip) end
          local sh = 0.55 + 0.45 * flip
          c = { c[1] * sh, c[2] * sh, c[3] * sh }
          a = 1 - math.max(0, (age - (p.life - 0.6)) / 0.6)
          if bottom and (p.y < bottom - 8 or p.x < left - 8 or p.x > right + 8) then
            p.alive = nil
          end
        elseif p.kind == "coins" then
          p.vy = p.vy - 420 * dt
          if p.vy < -170 then p.vy = -170 end
          p.vx = p.vx * (1 - 1.2 * dt)
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          local flip = math.abs(math.cos(age * p.spin + p.phase))
          w = p.size * (0.12 + 0.88 * flip)
          local sh = 0.65 + 0.35 * flip
          c = { sh, sh, sh }
          a = 1 - math.max(0, (age - (p.life - 0.5)) / 0.5)
          if bottom and p.y < bottom - 10 then p.alive = nil end
        elseif p.kind == "fireworks" then
          p.vy = p.vy - 220 * dt
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          w, h = 5, 9
        elseif p.kind == "burst" then
          p.vx, p.vy = p.vx * (1 - 1.4 * dt), p.vy * (1 - 1.4 * dt) - 60 * dt
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          local k = 1 - age / p.life
          -- a crackle as they fade
          local tw = (k < 0.5) and (0.6 + 0.4 * math.sin(age * 40 + p.x)) or 1
          w, h, a = p.size * (0.4 + 0.6 * k), p.size * (0.4 + 0.6 * k), k * tw
        elseif p.kind == "stardust" then
          p.x = p.x + (p.vx + math.sin(age * 1.8 + p.phase) * 8) * dt
          p.y = p.y + p.vy * dt
          local k = 0.55 + 0.45 * math.sin(age * 7 + p.phase)
          w, h = p.size * k, p.size * k
          a = math.min(1, age * 2) * (1 - math.max(0, (age - (p.life - 0.8)) / 0.8)) * (0.5 + 0.5 * k)
          if bottom and p.y < bottom - 8 then p.alive = nil end
        elseif p.kind == "snow" then
          p.x = p.x + (p.vx + math.sin(age * 1.3 + p.phase) * 18) * dt
          p.y = p.y + p.vy * dt
          rotate(t, age * p.spin + p.phase)
          a = 0.9 * math.min(1, age * 2) * (1 - math.max(0, (age - (p.life - 1)) / 1))
          if bottom and p.y < bottom - 8 then p.alive = nil end
        elseif p.kind == "ember" then
          p.x = p.x + (p.vx + math.sin(age * 5 + p.phase) * 10) * dt
          p.y = p.y + p.vy * dt
          local k = 1 - age / p.life
          w, h, a = p.size * (0.5 + 0.5 * k), p.size * (0.5 + 0.5 * k), k
        elseif p.kind == "blade" then
          -- swings in (overshooting a little), crosses, stays, fades
          local k = math.min(1, age / 0.5)
          local e = back(k)
          local s = p.side
          local d = 0.2 * p.size * 0.7071
          p.x = p.cx + s * d + s * (1 - e) * 220
          p.y = p.cy - d - (1 - e) * 30
          rotate(t, s * 0.7854 + s * (1 - e) * 1.4)
          a = math.min(1, age / 0.15) * (1 - math.max(0, (age - (p.life - 0.6)) / 0.6))
          if k >= 1 and not p.hit then
            p.hit = true
            if s == 1 then
              b.queue = b.queue or {}
              table.insert(b.queue, { "burst", p.cx, p.cy, { { 1, 0.92, 0.6 } } })
              table.insert(b.queue, { "zap", p.cx, p.cy, { { 1, 0.85, 0.45 } } })
            end
          end
        elseif p.kind == "blueflame" then
          local k = age / p.life
          local tall = p.size * math.sin(3.1416 * k) * (0.85 + 0.15 * math.sin(age * 23 + p.phase))
          w, h = p.size * 0.42, math.max(1, tall)
          oy = h / 2
          p.x = p.x + math.sin(age * 9 + p.phase) * 12 * dt
          a = 0.9 * math.min(1, (1 - k) * 3)
        elseif p.kind == "blueember" then
          p.vy = p.vy - 20 * dt
          p.x = p.x + (p.vx + math.sin(age * 4 + p.phase) * 14) * dt
          p.y = p.y + p.vy * dt
          a = (1 - age / p.life) * (0.6 + 0.4 * math.sin(age * 20 + p.phase))
          if bottom and p.y < bottom - 8 then p.alive = nil end
        elseif p.kind == "wave" then
          local k = age / p.life
          local sz = 30 + (p.size - 30) * (1 - (1 - k) * (1 - k))
          w, h, a = sz, sz * 0.6, 0.9 * (1 - k)
        elseif p.kind == "mote" then
          p.vx, p.vy = p.vx * (1 - 2.5 * dt), p.vy * (1 - 2.5 * dt)
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          local k = 1 - age / p.life
          w, h, a = p.size * (0.4 + 0.6 * k), p.size * (0.4 + 0.6 * k), k
        elseif p.kind == "items" then
          p.x = p.x + (p.vx + math.sin(age * 1.5 + p.phase) * 15) * dt
          p.y = p.y + p.vy * dt
          local flip = math.abs(math.cos(age * p.spin + p.phase))
          w = p.size * (0.15 + 0.85 * flip)
          local sh = 0.6 + 0.4 * flip
          c = { sh, sh, sh }
          a = math.min(1, age * 3)
          if bottom and p.y < bottom - 20 then p.alive = nil end
        elseif p.kind == "gems" then
          p.vy = p.vy - 420 * dt
          if p.vy < -170 then p.vy = -170 end
          p.vx = p.vx * (1 - 1.2 * dt)
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          rotate(t, age * p.spin + p.phase)
          a = 1 - math.max(0, (age - (p.life - 0.5)) / 0.5)
          if bottom and p.y < bottom - 10 then p.alive = nil end
        elseif p.kind == "bag" then
          -- pops up, shakes harder and harder, swells, bursts
          local sc = back(math.min(1, age / 0.3))
          local amp = math.max(0, (age - 0.3) / (p.life - 0.3))
          rotate(t, math.sin(age * 32) * (0.04 + 0.28 * amp))
          sc = sc * (1 + 0.18 * math.max(0, (age - 0.8) / (p.life - 0.8)))
          w, h = p.size * sc, p.size * sc
        elseif p.kind == "petals" then
          p.x = p.x + (p.vx + math.sin(age * 1.5 + p.phase) * 28) * dt
          p.y = p.y + p.vy * dt
          local flip = math.abs(math.cos(age * p.spin + p.phase))
          w = p.size * (0.3 + 0.7 * flip)
          rotate(t, age * p.rot + p.phase)
          local sh = 0.7 + 0.3 * flip
          c = { c[1] * sh, c[2] * sh, c[3] * sh }
          a = math.min(1, age * 2) * (1 - math.max(0, (age - (p.life - 1)) / 1))
          if bottom and p.y < bottom - 8 then p.alive = nil end
        elseif p.kind == "balloons" then
          p.vy = p.vy + 4 * dt
          p.x = p.x + (p.vx + math.sin(age * 1.2 + p.phase) * 12) * dt
          p.y = p.y + p.vy * dt
          a = math.min(1, age * 3)
          if top and p.y > top + p.size then p.alive = nil end
        elseif p.kind == "comet" then
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          a = math.min(1, age * 5) * (1 - math.max(0, (age - (p.life - 0.4)) / 0.4))
          if age >= (p.nextGlint or 0) then
            p.nextGlint = age + 0.07
            local sp = math.sqrt(p.vx * p.vx + p.vy * p.vy)
            b.queue = b.queue or {}
            table.insert(b.queue, { "glint", p.x + p.vx / sp * p.size * 0.3, p.y + p.vy / sp * p.size * 0.3, { c } })
          end
        elseif p.kind == "glint" then
          p.y = p.y + p.vy * dt
          local k = 1 - age / p.life
          w, h, a = p.size * k, p.size * k, k
        elseif p.kind == "bolt" then
          -- a flash, a flicker, gone; a glow where it strikes
          w, h = p.len / 4, p.len
          a = ((age < 0.06) or (age > 0.12 and age < 0.2)) and 1 or 0.35
          a = a * (1 - age / p.life)
          if not p.hit then
            p.hit = true
            b.queue = b.queue or {}
            table.insert(b.queue, { "zap", p.x, p.hitY })
          end
        elseif p.kind == "zap" then
          local k = 1 - age / p.life
          w, h, a = p.size * (0.6 + 0.4 * k), p.size * (0.6 + 0.4 * k) * 0.6, k
        elseif p.kind == "lanterns" then
          p.x = p.x + (p.vx + math.sin(age * 0.8 + p.phase) * 10) * dt
          p.y = p.y + p.vy * dt
          a = math.min(1, age) * (0.8 + 0.2 * math.sin(age * 6 + p.phase))
            * (1 - math.max(0, (age - (p.life - 1.5)) / 1.5))
          if top and p.y > top + p.size then p.alive = nil end
        elseif p.kind == "spark" then
          p.vx, p.vy = p.vx * (1 - 3.2 * dt), p.vy * (1 - 3.2 * dt)
          p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
          local k = 1 - age / p.life
          w, h, a = p.size * (0.4 + 0.6 * k), p.size * (0.4 + 0.6 * k), k
        else
          local k = math.sin(3.1416 * age / p.life)
          w, h, a = p.size * (0.5 + 0.5 * k), p.size * (0.5 + 0.5 * k), k
        end
        if p.alive then
          t:SetVertexColor(c[1], c[2], c[3], 1)
          t:SetAlpha(math.max(0, a))
          t:SetWidth(math.max(1, w)) t:SetHeight(math.max(1, h))
          t:ClearAllPoints()
          t:SetPoint("CENTER", p.anchor or b, "CENTER", p.x, p.y + oy)
          t:Show()
        else
          t:Hide()
        end
      end
    end
  end
  -- what the others set off: a rocket's sparks, the loot bag's spill, a
  -- shooting star's glitter, a strike's glow
  if b.queue then
    local list = b.queue
    b.queue = nil
    for _, q in ipairs(list) do
      b.burstAt = { q[2], q[3] }
      F:Burst(b, q[1], q[4], nil, (q[1] == "coins" or q[1] == "gems") and b.mult or nil)
    end
    b.burstAt = nil
    any = true
  end
  if not any then b.fx:Hide() b.back:Hide() end
end

-- a light sweeping across the box: once just after it comes, then every
-- 3.5 s; cut at the box's edges
local function sweep(b)
  local s = b.sweep
  local w, h, inset = (b:GetWidth() or 0) - 2 * b.inset, (b:GetHeight() or 0) - 2 * b.inset, b.inset
  local ph = math.mod(math.max(0, b.t - 0.3), 3.5)
  local sw = h * 1.2
  if b.t < 0.3 or ph > 1 or w <= 0 then s:Hide() return end
  local x = -sw + ph * (w + sw)
  local l, r = math.max(0, x), math.min(w, x + sw)
  if r - l < 1 then s:Hide() return end
  s:SetTexCoord((l - x) / sw, (r - x) / sw, 0, 1)
  s:SetWidth(r - l) s:SetHeight(h)
  s:ClearAllPoints()
  s:SetPoint("TOPLEFT", b, "TOPLEFT", inset + l, -inset)
  s:Show()
end

-- Blades of Wrynn: the cloth (Textures\banner, 640x160) in strips, a wave
-- of wind running through them, and the whole banner at GUILD_SCALE
F.STRIPS = 40
-- flame tongues on the logo's side flames: root x, y from the logo's middle
-- (its 184 px), width, height, phase
F.TONGUES = { { -70, -22, 16, 40, 0 }, { -78, -10, 13, 32, 1.7 }, { -62, -30, 12, 30, 3.1 },
  { 70, -22, 16, 40, 0.9 }, { 78, -10, 13, 32, 2.5 }, { 62, -30, 12, 30, 4.2 } }
local function logoFire(b, t, moving)
  if not moving then
    b.logoFire:SetAlpha(0.45)
    for _, f in ipairs(b.tongues) do f:SetAlpha(0.6) end
  else
    b.logoFire:SetAlpha(math.max(0, 0.45 + 0.2 * math.sin(t * 7.3) + 0.12 * math.sin(t * 13.1 + 1) + 0.08 * math.sin(t * 23.7)))
  end
  for i, f in ipairs(b.tongues) do
    local d = F.TONGUES[i]
    local ph = d[5]
    local k = moving and (0.8 + 0.14 * math.sin(t * 9 + ph) + 0.06 * math.sin(t * 17.3 + ph * 2)) or 0.9
    f:SetWidth(d[3]) f:SetHeight(d[4] * k)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", b.logo, "CENTER", d[1] + (moving and 2 * math.sin(t * 5 + ph) or 0), d[2])
    if moving then f:SetAlpha(math.max(0, 0.55 + 0.3 * math.sin(t * 11 + ph * 1.3))) end
  end
end
F.GUILD_SCALE = 0.75
local STRIP_W = 640 / F.STRIPS
local function wind(b, t)
  local amp = 2.4 * (0.65 + 0.35 * math.sin(t * 0.8))   -- gusts
  for i, s in ipairs(b.strips) do
    local x = (i - 0.5) * STRIP_W
    local ph = x / 260 * 6.283 - t * 3.2
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", b, "TOPLEFT", -20 + (i - 1) * STRIP_W, 6 + amp * math.sin(ph))
    -- the folds catch the light as the wave passes: shaded smoothly across
    -- each strip, so the strips don't show
    local w = STRIP_W / 260 * 6.283
    local k1 = 0.88 + 0.12 * math.cos(ph - w / 2 + 0.9)
    local k2 = 0.88 + 0.12 * math.cos(ph + w / 2 + 0.9)
    s:SetGradient("HORIZONTAL", k1, k1, k1, k2, k2, k2)
  end
end

-- every frame while shown: closing on time, the rays turning, the glow
-- breathing, the sweep, the stars
function F:BannerTick(b, dt)
  b.t = b.t + dt
  if b.hideAt and GetTime() >= b.hideAt then b.hideAt = nil A:Close(b) end
  local moving = A:On("windows")
  if b.back:IsShown() then b.back:SetScale(b:GetScale() or 1) b.back:SetAlpha(b:GetAlpha() or 1) end
  -- the lion's roar shakes the banner, once it has come in
  if b.shake and b.at and not b.animClosing and not A:Busy(b, "slide") and not A:Busy(b, "zoom") then
    if b.shake == true then b.shake = b.t + 0.5 end
    local left = b.shake - b.t
    local dx, dy = 0, 0
    if left > 0 then
      dx, dy = math.sin(b.t * 70) * 6 * left * 2, math.cos(b.t * 55) * 3 * left * 2
    else
      b.shake = nil
    end
    b:ClearAllPoints()
    b:SetPoint(b.at[1], b.atPar, b.at[1], b.at[2] + dx, b.at[3] + dy)
  end
  if b.rays:IsShown() then
    if moving then rotate(b.rays, b.t * 0.3) end
    b.rays:SetAlpha(b.raysA * (moving and (0.8 + 0.2 * math.sin(b.t * 2.2)) or 1))
  end
  if b.glow:IsShown() then
    b.glow:SetAlpha(b.glowA * (A:On("shine") and (0.75 + 0.25 * math.sin(b.t * 3)) or 1))
  end
  if b.sweepOn and moving then sweep(b) else b.sweep:Hide() end
  if b.gRays:IsShown() then
    -- Blades of Wrynn: the light turning, the cloth in the wind
    if moving then rotate(b.gRays, b.t * 0.15) wind(b, b.t) end
    logoFire(b, b.t, moving)
    if moving and not b.animClosing and b.t >= (b.nextEmber or 0) then
      b.nextEmber = b.t + 0.12
      self:Burst(b, "ember")
    end
    b.gGlow:SetAlpha(0.6 * (A:On("shine") and (0.8 + 0.2 * math.sin(b.t * 2.4)) or 1))
  end
  if b.twinkle and moving and b.t >= (b.nextStar or 0) and not b.animClosing then
    b.nextStar = b.t + 0.16
    self:Burst(b, "star", b.twinkle)
  end
end

-- a banner on `parent` (the screen; the Settings preview makes its own)
function F:NewBanner(parent, name)
  local b = CreateFrame("Button", name, parent)
  b:SetWidth(380) b:SetHeight(64)
  -- above the BoW-EPGP window (HIGH), below tooltips
  if parent == UIParent then b:SetFrameStrata("FULLSCREEN_DIALOG") end
  b:SetFrameLevel((b:GetFrameLevel() or 1) + 2)
  boxOf(b)
  local function tex(file, layer, blend)
    local t = b:CreateTexture(nil, layer)
    t:SetTexture(file)
    if blend then t:SetBlendMode(blend) end
    t:Hide()
    return t
  end
  b.band = strip(b, "BACKGROUND")            -- a dark band (Glory, Center stage)
  b.wash = strip(b, "BORDER", "ADD")         -- the item's colour, softly
  b.lineT = strip(b, "BORDER", "ADD")        -- lines above and below
  b.lineB = strip(b, "BORDER", "ADD")
  b.tint = tex(WHITE, "BORDER")              -- a gradient over the box
  b.rays = tex(TEX .. "rays", "ARTWORK", "ADD")
  b.glow = tex(TEX .. "glow", "ARTWORK", "ADD")
  -- Blades of Wrynn: light behind the cloth, the cloth, the logo, the words
  b.gRays = tex(TEX .. "rays", "BACKGROUND", "ADD")
  b.gGlow = tex(TEX .. "glow", "BACKGROUND", "ADD")
  -- the cloth in narrow strips, so the wind can ripple it
  b.strips = {}
  for i = 1, F.STRIPS do
    local t = tex(TEX .. "banner", "BORDER")
    t:SetTexCoord((i - 1) / F.STRIPS, i / F.STRIPS, 0, 1)
    b.strips[i] = t
  end
  b.logo = tex(TEX .. "bowlogo", "ARTWORK")
  -- the logo's blue fire: a glow over its blue parts and flame tongues
  b.logoFire = tex(TEX .. "bowfire", "OVERLAY", "ADD")
  b.tongues = {}
  for i = 1, table.getn(F.TONGUES) do b.tongues[i] = tex(TEX .. "flame", "OVERLAY", "ADD") end
  b.under = tex(WHITE, "ARTWORK")            -- Minimal's line
  b.sweep = tex(TEX .. "shine", "OVERLAY", "ADD")
  b.ring = tex(TEX .. "ring", "OVERLAY", "ADD")
  local iconFrame = CreateFrame("Frame", nil, b)
  iconFrame:SetWidth(44) iconFrame:SetHeight(44)
  iconFrame:SetBackdrop(FLAT)
  iconFrame:SetBackdropColor(0, 0, 0, 1)
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local flash = iconFrame:CreateTexture(nil, "OVERLAY")
  flash:SetAllPoints(icon)
  flash:SetTexture(WHITE)
  flash:SetBlendMode("ADD")
  flash:SetAlpha(0)
  b.ring:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
  b.rays:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
  b.glow:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
  local title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  local item = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  for _, fs in ipairs({ title, item, sub }) do
    if sepgp_ui and sepgp_ui.TitleText then sepgp_ui.TitleText(fs) end
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
  end
  b.icon, b.iconFrame, b.shine, b.title, b.item, b.sub = icon, iconFrame, flash, title, item, sub
  -- particles on their own frame, above the banner
  local fx = CreateFrame("Frame", nil, b)
  fx:SetAllPoints(b)
  fx:SetFrameLevel((b:GetFrameLevel() or 1) + 5)
  fx:SetScript("OnUpdate", function() stepParticles(b, arg1 or 0.03) end)
  fx:Hide()
  -- and behind it (the crossed blades): a frame under the banner, on the
  -- same parent, kept at its scale and alpha
  local behind = CreateFrame("Frame", nil, parent)
  behind:SetAllPoints(b)
  behind:SetFrameStrata(b:GetFrameStrata())
  behind:SetFrameLevel(math.max(0, (b:GetFrameLevel() or 1) - 1))
  behind:Hide()
  b:SetScript("OnHide", function()
    this.back:Hide()
    if A.bannerFree == this then A.bannerFree = nil end
  end)
  b.fx, b.back, b.particles = fx, behind, {}
  b.t, b.inset, b.raysA, b.glowA = 0, 1, 0.5, 0.7
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function() A:Close(this) end)
  b:SetScript("OnUpdate", function() F:BannerTick(this, arg1 or 0.03) end)
  b:Hide()
  return b
end

-- Lays the banner out in a style. qc: the item's quality colour. Returns
-- where it goes on its parent ({ point, x, y }) and how it comes in
-- ("slide", "fade", "pop" or "zoom").
function F:StyleBanner(b, style, qc, link, detail)
  local function place(fs, ...) fs:ClearAllPoints() fs:SetPoint(unpack(arg)) end
  -- also what a fade-in puts back at its end (anim.lua)
  local function bg(r, g, bl, a) b:SetBackdropColor(r, g, bl, a) b.flatBg = { r, g, bl, a } end
  local function iconAt(size, ...)
    b.iconFrame:SetWidth(size) b.iconFrame:SetHeight(size)
    place(b.iconFrame, unpack(arg))
  end
  local function textW()
    return math.max(b.title:IsShown() and b.title:GetStringWidth() or 0, b.item:GetStringWidth() or 0, b.sub:GetStringWidth() or 0)
  end
  for _, s in ipairs({ b.band, b.wash, b.lineT, b.lineB }) do s[1]:Hide() s[2]:Hide() end
  for _, t in ipairs({ b.tint, b.rays, b.glow, b.under, b.sweep, b.ring, b.gRays, b.gGlow, b.logo, b.logoFire }) do t:Hide() end
  for _, t in ipairs(b.tongues) do t:Hide() end
  for _, t in ipairs(b.strips) do t:Hide() end
  b.style, b.sweepOn, b.twinkle, b.twinkleRect, b.ringTo = style, nil, nil, nil, nil
  b.inset = 1
  b.title:Show() b.sub:Show() b.item:Show() b.iconFrame:Show()
  b.item:SetText(link or "?")
  b.sub:SetText(detail or "")
  b.title:SetTextColor(1, 0.82, 0)
  b.sub:SetTextColor(0.7, 0.7, 0.7)
  for _, fs in ipairs({ b.title, b.item, b.sub }) do fs:SetJustifyH("LEFT") end
  font(b.title, 16) font(b.item, 13) font(b.sub, 10)
  b.title:SetShadowOffset(1, -1)
  b.iconFrame:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
  b.glow:ClearAllPoints()
  b.glow:SetPoint("CENTER", b.iconFrame, "CENTER", 0, 0)
  local light = lighter(qc)
  b.rays:SetVertexColor(light[1], light[2], light[3])
  b.glow:SetVertexColor(qc.r, qc.g, qc.b)
  b.ring:SetVertexColor(light[1], light[2], light[3])
  b.sweep:SetVertexColor(1, 1, 1)
  b.sweep:SetAlpha(0.3)
  boxOf(b)

  if style == "minimal" then
    b.title:Hide() b.sub:Hide()
    b.item:SetText((b.head or "You won") .. (b.join or " ") .. (link or "?") .. ((detail and detail ~= "") and ("  |cffa8a8a8" .. detail .. "|r") or ""))
    font(b.item, 12)
    iconAt(22, "LEFT", b, "LEFT", 5, 0)
    place(b.item, "LEFT", b.iconFrame, "RIGHT", 8, 0)
    b:SetHeight(32)
    b:SetWidth(math.max(200, (b.item:GetStringWidth() or 0) + 46))
    bg(0.04, 0.04, 0.05, 0.9)
    b:SetBackdropBorderColor(0.2, 0.2, 0.22, 1)
    b.under:SetVertexColor(qc.r, qc.g, qc.b, 1)
    b.under:SetHeight(2)
    place(b.under, "BOTTOM", b, "BOTTOM", 0, 1)
    b.underW = (b:GetWidth() or 200) - 2
    return { "TOP", 0, -130 }, "fade"

  elseif style == "warning" then
    -- big outlined text, like a raid warning
    b.title:Hide()
    b.item:SetText((b.head or "You won") .. (b.join or " ") .. (link or "?") .. "!")
    font(b.item, 24, true) font(b.sub, 13, true)
    b.sub:SetTextColor(0.85, 0.85, 0.85)
    iconAt(40, "TOPLEFT", b, "TOPLEFT", 0, 0)
    place(b.item, "LEFT", b.iconFrame, "RIGHT", 12, 0)
    place(b.sub, "TOP", b, "TOP", 0, -46)
    b.sub:SetJustifyH("CENTER")
    b:SetWidth(52 + (b.item:GetStringWidth() or 200))
    b:SetHeight(64)
    bg(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
    b.glow:SetWidth(90) b.glow:SetHeight(90) b.glowA = 0.6 b.glow:Show()
    return { "TOP", 0, -210 }, "pop"

  elseif style == "center" then
    -- across the whole screen, in the middle
    local pw = b:GetParent() and b:GetParent():GetWidth() or 0
    local W = math.max(520, pw or 0)
    b.title:SetText(string.upper(b.head or "You won") .. "!")
    font(b.title, 34, true) font(b.item, 18, true) font(b.sub, 12, true)
    b.title:SetTextColor(light[1], light[2], light[3])
    for _, fs in ipairs({ b.title, b.item, b.sub }) do fs:SetJustifyH("CENTER") end
    b:SetWidth(W) b:SetHeight(200)
    iconAt(60, "CENTER", b, "CENTER", 0, 46)
    place(b.title, "TOP", b.iconFrame, "BOTTOM", 0, -12)
    place(b.item, "TOP", b.title, "BOTTOM", 0, -6)
    place(b.sub, "TOP", b.item, "BOTTOM", 0, -4)
    bg(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
    layStrip(b.band, b, W, 200, 0, 0, { 0, 0, 0 }, 0.8, true)
    layStrip(b.lineT, b, W * 0.8, 2, 0, 92, light, 0.9)
    layStrip(b.lineB, b, W * 0.8, 2, 0, -92, light, 0.9)
    layStrip(b.wash, b, W * 0.6, 120, 0, 10, { qc.r, qc.g, qc.b }, 0.16)
    b.rays:SetWidth(280) b.rays:SetHeight(280) b.raysA = 0.55 b.rays:Show()
    b.glow:SetWidth(170) b.glow:SetHeight(170) b.glowA = 0.8 b.glow:Show()
    b.ringTo = 220
    b.twinkle = { { light[1], light[2], light[3] }, { 1, 1, 1 } }
    b.twinkleRect = { -W * 0.3, W * 0.3, -80, 80 }
    return { "CENTER", 0, 120 }, "zoom"

  elseif style == "glory" then
    b.title:SetText(string.upper(b.head or "You won") .. "!")
    font(b.title, 24, true) font(b.item, 14) font(b.sub, 11)
    b.title:SetTextColor(light[1], light[2], light[3])
    b.sub:SetTextColor(0.8, 0.8, 0.8)
    local tw = textW()
    local W, H = math.max(520, tw + 260), 92
    b:SetWidth(W) b:SetHeight(H)
    local x0 = -(56 + 16 + tw) / 2
    iconAt(56, "CENTER", b, "CENTER", x0 + 28, 0)
    place(b.title, "TOPLEFT", b.iconFrame, "TOPRIGHT", 16, 6)
    place(b.item, "TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
    place(b.sub, "TOPLEFT", b.item, "BOTTOMLEFT", 0, -3)
    bg(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
    layStrip(b.band, b, W, H, 0, 0, { 0.01, 0.01, 0.02 }, 0.9)
    layStrip(b.wash, b, W * 0.75, H - 6, 0, 0, { qc.r, qc.g, qc.b }, 0.25)
    layStrip(b.lineT, b, W, 2, 0, H / 2 - 1, light, 1)
    layStrip(b.lineB, b, W, 2, 0, -H / 2 + 1, light, 1)
    b.rays:SetWidth(210) b.rays:SetHeight(210) b.raysA = 0.5 b.rays:Show()
    b.glow:SetWidth(140) b.glow:SetHeight(140) b.glowA = 0.75 b.glow:Show()
    b.ringTo = 170
    b.twinkle = { { light[1], light[2], light[3] }, { 1, 1, 1 }, { 1, 0.85, 0.3 } }
    b.twinkleRect = { -W * 0.4, W * 0.4, -H / 2 + 6, H / 2 - 6 }
    return { "TOP", 0, -100 }, "pop"

  elseif style == "guild" then
    -- a war banner (Textures\banner: 640x160 with the cloth at 20, 6) and
    -- the logo rising out of it; the icon and the words centred below it
    local W, H = 600, 130
    b:SetWidth(W) b:SetHeight(H)
    bg(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
    for i, t in ipairs(b.strips) do
      t:SetWidth(STRIP_W) t:SetHeight(160)
      t:Show()
    end
    wind(b, 0)
    b:SetScale(F.GUILD_SCALE)
    b.logo:ClearAllPoints()
    b.logo:SetPoint("CENTER", b, "TOP", 0, 50)
    b.logo:SetWidth(184) b.logo:SetHeight(184)
    b.logo:Show()
    b.logoFire:ClearAllPoints()
    b.logoFire:SetAllPoints(b.logo)
    b.logoFire:Show()
    for _, f in ipairs(b.tongues) do f:SetVertexColor(0.35, 0.65, 1) f:Show() end
    logoFire(b, 0, false)
    b.nextEmber = 0.3
    b.gRays:ClearAllPoints()
    b.gRays:SetPoint("CENTER", b, "TOP", 0, 34)
    b.gRays:SetWidth(440) b.gRays:SetHeight(440)
    b.gRays:SetVertexColor(1, 0.85, 0.5)
    b.gRays:SetAlpha(0.45)
    b.gRays:Show()
    b.gGlow:ClearAllPoints()
    b.gGlow:SetPoint("CENTER", b, "TOP", 0, 34)
    b.gGlow:SetWidth(320) b.gGlow:SetHeight(260)
    b.gGlow:SetVertexColor(0.3, 0.55, 1)
    b.gGlow:SetAlpha(0.6)
    b.gGlow:Show()
    -- "YOU WON!" in the game's decorative font (sharp at any size)
    b.title:SetText(string.upper(b.head or "You won") .. "!")
    if not pcall(b.title.SetFont, b.title, "Fonts\\MORPHEUS.TTF", 30, "OUTLINE") then font(b.title, 26, true) end
    b.title:SetText(string.upper(b.head or "You won") .. "!")
    b.title:SetTextColor(1, 0.83, 0.32)
    b.title:SetShadowOffset(2, -2)
    font(b.item, 14) font(b.sub, 11)
    b.sub:SetTextColor(0.75, 0.82, 0.94)
    local tw = textW()
    -- between the logo's foot (34 px down) and the stitching (14 px up)
    iconAt(50, "CENTER", b, "CENTER", -(50 + 14 + tw) / 2 + 25, -7)
    b.iconFrame:SetBackdropBorderColor(1, 0.8, 0.35, 1)
    place(b.title, "TOPLEFT", b.iconFrame, "TOPRIGHT", 14, 6)
    place(b.item, "TOPLEFT", b.title, "BOTTOMLEFT", 0, -1)
    place(b.sub, "TOPLEFT", b.item, "BOTTOMLEFT", 0, -3)
    b.ringTo = 120
    b.twinkle = { { 1, 0.84, 0.4 }, { 1, 0.95, 0.75 }, { 0.5, 0.75, 1 } }
    b.twinkleRect = { -W / 2 + 20, W / 2 - 20, -H / 2 + 12, H / 2 + 70 }
    return { "TOP", 0, -190 }, "slide"
  end

  -- classic: a dark box, three lines next to the icon
  b.title:SetText((b.head or "You won") .. "!")
  iconAt(44, "LEFT", b, "LEFT", 10, 0)
  place(b.title, "TOPLEFT", b.iconFrame, "TOPRIGHT", 10, -1)
  place(b.item, "TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
  place(b.sub, "TOPLEFT", b.item, "BOTTOMLEFT", 0, -2)
  b:SetHeight(64)
  b:SetWidth(math.max(300, textW() + 84))
  bg(0.05, 0.05, 0.06, 0.96)
  b:SetBackdropBorderColor(1, 0.82, 0, 1)
  b.tint:ClearAllPoints()
  b.tint:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
  b.tint:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
  b.tint:SetWidth((b:GetWidth() or 300) * 0.6)
  b.tint:SetGradientAlpha("HORIZONTAL", qc.r, qc.g, qc.b, 0.22, qc.r, qc.g, qc.b, 0)
  b.tint:Show()
  b.sweepOn = true
  b.ringTo = 100
  return { "TOP", 0, -120 }, "slide"
end

-- Shows banner `b` for `link` (detail: e.g. "MS · 50 GP"). opts: silent
-- (no sound), seconds (how long it stays).
function F:Play(b, link, detail, style, opts)
  opts = opts or {}
  -- (the Blizzard look keeps its animations still, but not this one's)
  A.bannerFree = b
  local _, _, ref = string.find(link or "", "(item:[%-%d:]+)")
  local quality, texture
  if ref then
    local _n, _l, _m, _t, _s, _st, _e
    _n, _l, quality, _m, _t, _s, _st, _e, texture = GetItemInfo(ref)
  end
  b.icon:SetTexture(opts.icon or texture or "Interface\\Icons\\INV_Misc_QuestionMark")
  local qc = opts.qc or quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] or { r = 0.64, g = 0.21, b = 0.93 }
  b.head, b.join = opts.head, opts.join
  style = style or A:Pref("bannerStyle") or "classic"
  if b:IsShown() and not b.animClosing then b:Hide() end
  A:Stop(b, "zoom") A:Stop(b, "border") A:Stop(b.under, "grow") A:Stop(b.ring, "ring")
  for _, p in ipairs(b.particles) do p.alive = nil p.tex:Hide() end
  b:SetScale(1)
  b.t, b.nextStar = 0, 0.4
  local at, entry = self:StyleBanner(b, style, qc, link, detail)
  b.hideAt = GetTime() + (opts.seconds or A:Pref("bannerSeconds") or self.BANNER_SECONDS)
  local par = b:GetParent() or UIParent
  b:ClearAllPoints()
  b:SetPoint(at[1], par, at[1], at[2], at[3])
  b.at, b.atPar, b.shake = at, par, nil
  if entry == "slide" then
    A:Open(b, -24)
  else
    A:Open(b, entry == "fade" and -6 or 0)
    if entry ~= "fade" then
      -- grows from its anchor point: the offset is scaled along with it
      local from = (entry == "zoom") and 1.6 or 0.6
      A:Tween(b, "zoom", from, 1, A:Dur("windows", entry == "zoom" and 0.4 or 0.5), function(f, v)
        f:SetScale(v)
        f:ClearAllPoints()
        f:SetPoint(at[1], par, at[1], at[2] / v, at[3] / v)
      end, nil, entry == "pop" and back or A.ease.out)
    end
  end
  b.shine:SetVertexColor(qc.r, qc.g, qc.b)
  A:Tween(b.shine, "alpha", 0.9, 0, A:Dur("windows", 0.9), function(t, v) t:SetAlpha(v) end)
  if style == "classic" then
    A:Tween(b, "border", { 1, 0.82, 0 }, { qc.r, qc.g, qc.b }, A:Dur("windows", 1.2), function(f, c) f:SetBackdropBorderColor(c[1], c[2], c[3], 1) end)
  elseif style == "minimal" then
    A:Tween(b.under, "grow", 1, b.underW or 200, A:Dur("windows", 0.7), function(t, v) t:SetWidth(v) end)
    b.under:Show()
  end
  -- a ring off the icon
  if b.ringTo and A:On("windows") then
    local to = b.ringTo
    b.ring:Show()
    A:Tween(b.ring, "ring", 0, 1, 0.75, function(t, v)
      t:SetWidth(30 + (to - 30) * v) t:SetHeight(30 + (to - 30) * v)
      t:SetAlpha(0.9 * (1 - v))
    end, function(t) t:Hide() end)
  end
  if style == "glory" or style == "center" or style == "guild" then self:Burst(b, "spark", nil, qc) end
  b.extra = nil
  if opts.extra then self:Celebrate(b, opts.extra, style, qc)
  elseif A:Pref("bannerConfetti") then self:Celebrate(b, A:Pref("bannerExtra") or "confetti", style, qc) end
  if not opts.silent and A:Pref("sound") then self:PlayWinSound() end
  return b
end

-- the celebration with the banner (one of F.EXTRAS; "random": any of
-- them), as much as Settings say, in the item's colours if asked
function F:Celebrate(b, extra, style, qc)
  if extra == "random" then
    local n = table.getn(self.EXTRAS) - 1
    extra = self.EXTRAS[math.random(n)][1]
  end
  b.extra = extra
  qc = qc or { r = 0.64, g = 0.21, b = 0.93 }
  local mine = { { qc.r, qc.g, qc.b }, lighter(qc, 0.35), lighter(qc, 0.65), { 1, 1, 1 } }
  b.itemPal = mine
  local mult = AMOUNT[A:Pref("bannerAmount") or "normal"] or 1
  b.mult = mult
  local pal = A:Pref("bannerExtraItem") and mine or nil
  local function go(kind, p) self:Burst(b, kind, p, qc, mult) end
  if extra == "confetti" then
    go(style == "center" and "rain" or "confetti", pal or (style == "guild" and GOLD or nil))
  elseif extra == "blades" then go("blade")
  elseif extra == "bluefire" then go("blueflame") go("blueember")
  elseif extra == "roar" then go("wave") go("mote", pal) b.shake = A:On("windows") and true or nil
  elseif extra == "gems" then go("gems", mine)
  elseif extra == "lootbag" then go("bag")
  elseif extra == "comets" then go("comet", pal)
  elseif extra == "lightning" then go("bolt")
  else go(extra, pal) end
end

-- link: the item; detail: e.g. "MS · 50 GP" (also the Settings preview);
-- style: one of F.BANNER_STYLES (default: the chosen one)
function F:Won(link, detail, style)
  if not self.banner then self.banner = self:NewBanner(UIParent, "BoWEPGPWonBanner") end
  return self:Play(self.banner, link, detail, style)
end

-- Chronicle rankings (chronicle.lua): you placed on a boss in a new raid.
-- The same banner as "You won", with its own headline, in gold, silver or
-- bronze
F.PLACE_COLORS = { { r = 1, g = 0.82, b = 0.2 }, { r = 0.8, g = 0.83, b = 0.88 }, { r = 0.85, g = 0.52, b = 0.25 } }
function F:Ranked(head, boss, detail, place)
  if not self.rankBanner then self.rankBanner = self:NewBanner(UIParent, "BoWEPGPRankBanner") end
  local qc = self.PLACE_COLORS[place or 1] or self.PLACE_COLORS[1]
  local hex = string.format("%02x%02x%02x", qc.r * 255, qc.g * 255, qc.b * 255)
  return self:Play(self.rankBanner, "|cff" .. hex .. (boss or "?") .. "|r", detail, nil,
    { head = head, join = " on ", qc = qc, icon = "Interface\\Icons\\Ability_Warrior_BattleShout", silent = place ~= 1 })
end

-- "[EPGP] Name won [Item] (MS) - Awarded 50 GP - PR: ..." (an alt: Main(Alt))
function F:OnRaidMessage(msg)
  local _, _, who, link, spec, rest = string.find(msg or "", "^%[EPGP%] (%S+) won (.-) %(([%a ]+)%)(.*)$")
  if not who or not A:Pref("banner") then return end
  local me = UnitName("player")
  local _, _, alt = string.find(who, "%((.-)%)$")
  if who ~= me and alt ~= me then return end
  -- the same announcement twice (two officers' addons): once
  if self.lastWon == msg and self.lastWonAt and GetTime() - self.lastWonAt < 10 then return end
  self.lastWon, self.lastWonAt = msg, GetTime()
  local _, _, gp = string.find(rest or "", "Awarded (%d+) GP")
  local detail = spec .. (gp and ("  ·  " .. gp .. " GP") or "")
  return self:Won(link, detail)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_RAID")
ev:RegisterEvent("CHAT_MSG_RAID_LEADER")
ev:SetScript("OnEvent", function() F:OnRaidMessage(arg1) end)

-- the sounds the banner can play: BoW-EPGP's own (Sounds\), the game's
-- coin sounds (kit = a PlaySound name the game's own windows use), Jackpot
-- (several of them in a row), or a file the player puts in Sounds\win.wav
local DIR = "Interface\\AddOns\\BoW-EPGP\\Sounds\\"
F.OWN_FILE = DIR .. "win.wav"
F.SOUNDS = {
  { "legendary", "Legendary", file = DIR .. "win_legendary.wav" },
  { "lootdrop", "Loot drop", file = DIR .. "win_lootdrop.wav" },
  { "coins", "Loot coins", kit = "LOOTWINDOWCOINSOUND" },
  { "jackpot", "Jackpot", seq = {
    { 0, "LOOTWINDOWCOINSOUND" }, { 0.12, "igBackPackCoinSelect" }, { 0.24, "LOOTWINDOWCOINSOUND" },
    { 0.38, "igBackPackCoinOK" }, { 0.55, "LOOTWINDOWCOINSOUND" }, { 0.75, "MONEYFRAMEOPEN" } } },
  { "purse", "Coin purse", kit = "igBackPackCoinSelect" },
  { "counted", "Coins counted", kit = "igBackPackCoinOK" },
  { "money", "Money window", kit = "MONEYFRAMEOPEN" },
  { "raidwarning", "Raid warning", kit = "RaidWarning" },
  { "readycheck", "Ready check", kit = "ReadyCheck" },
  { "own", "Your own file", file = F.OWN_FILE },
}

function F:Sound(key)
  for _, s in ipairs(self.SOUNDS) do if s[1] == key then return s end end
  return self.SOUNDS[1]
end

-- plays a sequence's later sounds on time (on its own: not an animation)
local queue = CreateFrame("Frame")
queue:Hide()
queue:SetScript("OnUpdate", function()
  local now, left = GetTime(), false
  for i = table.getn(F.queued or {}), 1, -1 do
    local q = F.queued[i]
    if now >= q[1] then PlaySound(q[2]) table.remove(F.queued, i) else left = true end
  end
  if not left then this:Hide() end
end)

-- key: which one (default: the chosen one)
function F:PlayWinSound(key)
  local s = self:Sound(key or A:Pref("winSound"))
  if s.seq then
    self.queued = {}
    for _, step in ipairs(s.seq) do
      if step[1] <= 0 then PlaySound(step[2]) else table.insert(self.queued, { GetTime() + step[1], step[2] }) end
    end
    if table.getn(self.queued) > 0 then queue:Show() end
  elseif s.kit then
    PlaySound(s.kit)
  else
    PlaySoundFile(s.file)
  end
  return s
end

-- /bowepgp winsound on | off | <name>
function F:SoundCommand(v)
  v = string.lower(v or "")
  local named
  for _, s in ipairs(self.SOUNDS) do if s[1] == v then named = s end end
  if named then
    A:SetPref("winSound", named[1])
    A:SetPref("sound", true)
    self:PlayWinSound()
  elseif v == "on" then A:SetPref("sound", true)
  elseif v == "off" then A:SetPref("sound", false)
  else A:SetPref("sound", not A:Pref("sound")) end
  if A:Pref("sound") then
    local names = {}
    for _, s in ipairs(self.SOUNDS) do table.insert(names, s[1]) end
    sepgp:defaultPrint(string.format("Win sound: %s. Others: /bowepgp winsound <%s>.", self:Sound(A:Pref("winSound"))[2], table.concat(names, " | ")))
  else
    sepgp:defaultPrint("No sound when you win an item.")
  end
  if UI.Refresh then UI:Refresh("prefs") end
end

---------------------------------------------------------------------------
-- Minimap icon glow
---------------------------------------------------------------------------
-- what needs you now: { "2 pending trades", ... }
function F:Attention()
  local out = {}
  if sepgp._isAdmin and sepgp._isAdmin() then
    local n = table.getn(sepgp._pendingTrades or {})
    if n > 0 then table.insert(out, string.format("%d pending trade%s", n, n == 1 and "" or "s")) end
  end
  local bid = sepgp_bid_popup
  if bid and bid:IsShown() and not bid.closed and not bid.currentBid then
    table.insert(out, "a bid window you haven't answered")
  end
  local D = sepgp_diag
  if D then
    local n = D:Count()
    if self.errorsSeen == nil or n < self.errorsSeen then self.errorsSeen = n end
    if n > self.errorsSeen then
      table.insert(out, string.format("%d new error%s (/bowepgp errors)", n - self.errorsSeen, n - self.errorsSeen == 1 and "" or "s"))
    end
  end
  return out
end

function F:SeenErrors()
  self.errorsSeen = sepgp_diag and sepgp_diag:Count() or 0
end

local function glowFor(owner)
  if owner.bowGlow then return owner.bowGlow end
  local g = owner:CreateTexture(nil, "OVERLAY")
  g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  g:SetBlendMode("ADD")
  g:SetVertexColor(1, 0.82, 0)
  g:SetWidth(58) g:SetHeight(58)
  g:SetPoint("CENTER", owner, "CENTER", 0, 0)
  g:Hide()
  owner.bowGlow = g
  return g
end

function F:UpdateGlow()
  local owner = sepgp.minimapFrame
  if not (owner and owner.CreateTexture) then return end
  local g = glowFor(owner)
  local need = A:Pref("glow") and table.getn(self:Attention()) > 0
  if need and not g:IsShown() then
    g:Show()
    A:Loop(g, "pulse", function(t, tm)
      t:SetAlpha(tm and (0.45 + 0.4 * math.sin(tm * 3.5)) or 0.7)
    end)
  elseif not need and g:IsShown() then
    A:Stop(g, "pulse")
    g:Hide()
  end
  self.glowing = need
end

local check = CreateFrame("Frame")
check:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t > 0 then return end
  this.t = 1
  F:UpdateGlow()
end)

-- opening the Errors window counts them as seen
local errors0 = UI.Errors
function UI:Errors()
  local f = errors0(self)
  F:SeenErrors()
  return f
end

-- GLOBALS: sepgp, sepgp_fx, sepgp_anim, sepgp_ui, sepgp_diag, sepgp_bid_popup
