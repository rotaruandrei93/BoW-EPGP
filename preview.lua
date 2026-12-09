-- preview.lua
-- Live, animated previews for the Settings tab: a panel beside the main
-- window that plays a short loop for the section you are looking at, built
-- from your current choices (and your animation settings, so with them off
-- the loop jumps instead of moving):
--   Windows and text  list rows (height, stripes, text size), dragging a
--                     popup (or not, when locked)
--   Bid window        a whole bid: it pops up (folded?), a sound, PASS asks
--                     first, you bid MS, the last seconds, it closes
--   Colours           a window and a popup over a moving game world
--   Animations        a window opening, tabs, hover / press, a timer bar,
--                     a changed row glowing
--   Alerts            a toast, the "You won" banner, the minimap glow
-- Nothing here touches the real windows. Loaded after ui.lua.
-- WoW 1.12 / Lua 5.0 compatible.

local P = { scenes = {} }
sepgp_preview = P
local A, UI = sepgp_anim, sepgp_ui

local PW, PH = 260, 330      -- the panel
local SW, SH = 240, 236      -- the scene inside it
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CURSOR = "Interface\\Cursor\\Point"

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local function clamp(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end
-- 0..1 across [a, b]; a step when the animation is off (b == a)
local function seg(t, a, b)
  if b <= a then return (t >= a) and 1 or 0 end
  return clamp((t - a) / (b - a))
end
local function ease(p) return A.ease.out(clamp(p)) end
local function lerp(a, b, p) return a + (b - a) * p end
local function dur(feature, s) return A:Dur(feature, s) end

local function tex(parent, r, g, b, a, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(r, g, b, a or 1)
  return t
end
local function put(region, parent, x, y, w, h)
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  if w then region:SetWidth(w) end
  if h then region:SetHeight(h) end
end
-- a small text, `size` px at the chosen text size
local function mini(parent, size, r, g, b, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs.miniSize = size or 9
  if r then fs:SetTextColor(r, g, b) end
  if justify then fs:SetJustifyH(justify) end
  P.fit(fs)
  return fs
end
function P.fit(fs, k)
  k = k or 1
  if fs.miniK == k then return end
  local path, _, flags = GameFontHighlightSmall:GetFont()
  if path then fs:SetFont(path, fs.miniSize * k, flags) fs.miniK = k end
end
-- a flat box: background, border
local function panel(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, tile = false, edgeSize = 1,
    insets = { left = 0, right = 0, top = 0, bottom = 0 } })
  return f
end
local function theme(f, kind)
  local r, g, b = UI:ThemeColor("bg")
  f:SetBackdropColor(r, g, b, UI:Opacity(kind))
  local br, bg, bb = UI:ThemeColor("border")
  f:SetBackdropBorderColor(br, bg, bb, 1)
end
local function accent() return UI:Accent() end

-- the pointer: moves between points, blinks on a click
local function cursor(parent)
  -- on its own layer above the scene's windows (a frame's own textures draw
  -- under its child frames)
  local top = CreateFrame("Frame", nil, parent)
  top:SetAllPoints(parent)
  top:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
  local c = top:CreateTexture(nil, "OVERLAY")
  c:SetTexture(CURSOR)
  c:SetWidth(16) c:SetHeight(16)
  c:Hide()
  return c
end
-- moves the pointer along { {t, x, y, click}, ... } (nil before the first
-- point and after the last one)
local function drive(c, parent, t, path)
  if t < path[1][1] or t > path[table.getn(path)][1] + 0.4 then c:Hide() return end
  local x, y = path[1][2], path[1][3]
  for i = 1, table.getn(path) - 1 do
    local a, b = path[i], path[i + 1]
    if t >= a[1] then
      local p = A.ease.inout(seg(t, a[1], b[1]))
      x, y = lerp(a[2], b[2], p), lerp(a[3], b[3], p)
    end
  end
  local clicking = false
  for _, pt in ipairs(path) do if pt[4] and t >= pt[1] and t < pt[1] + 0.15 then clicking = true end end
  put(c, parent, x, y)
  c:SetAlpha(clicking and 0.55 or 1)
  c:Show()
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------
function P:Panel()
  if self.frame then return self.frame end
  local main = UI.frame
  local f = CreateFrame("Frame", "BoWEPGPPreview", main)
  f:SetWidth(PW) f:SetHeight(PH)
  UI.flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
  f:SetFrameLevel((main:GetFrameLevel() or 1) + 5)
  local title = UI.text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
  title:SetText("Preview")
  local what = UI.text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66)
  what:SetPoint("LEFT", title, "RIGHT", 6, 0)
  f.what = what
  local close = UI.closeButton(f, function()
    UI:State().previewHidden = true
    P:Hide()
    local prefs = UI.pages.prefs
    if prefs and prefs.Refresh then prefs:Refresh() end
  end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  f.closeBtn = close
  -- the stage: a dark area the scenes play in
  local stage = CreateFrame("Frame", nil, f)
  stage:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -32)
  stage:SetWidth(SW) stage:SetHeight(SH)
  local bg = tex(stage, 0.015, 0.015, 0.02, 1, "BACKGROUND")
  bg:SetAllPoints(stage)
  f.stage = stage
  local caption = UI.text(f, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  caption:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -8)
  caption:SetWidth(SW)
  f.caption = caption
  local hint = UI.text(f, "GameFontDisableSmall", 0.5, 0.5, 0.5, "LEFT")
  hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
  hint:SetWidth(SW)
  hint:SetText("Plays with your settings, as you change them.")
  f.t = 0
  f:SetScript("OnUpdate", function()
    this.t = this.t + (arg1 or 0.03)
    local s = P.current and P.scenes[P.current]
    if s and s.frame then
      local okRun, err = pcall(s.update, s, math.mod(this.t, s.period))
      if not okRun then
        P.current = nil
        if sepgp_diag then sepgp_diag:Record("BoW-EPGP preview: " .. tostring(err)) end
      end
    end
  end)
  f:Hide()
  self.frame = f
  return f
end

-- beside the main window: on its right, or its left if there is no room
function P:Place()
  local f, main = self.frame, UI.frame
  f:ClearAllPoints()
  local right = main:GetRight()
  local eff = main:GetEffectiveScale() or 1
  local screen = UIParent:GetRight()
  local ueff = UIParent:GetEffectiveScale() or 1
  if right and screen and (right + PW + 8) * eff > screen * ueff then
    f:SetPoint("TOPRIGHT", main, "TOPLEFT", -6, -40)
    self.side = "left"
  else
    f:SetPoint("TOPLEFT", main, "TOPRIGHT", 6, -40)
    self.side = "right"
  end
end

-- show `section`'s preview (none for sections without one)
function P:Show(section)
  self.section = section
  local scene = self.scenes[section]
  if not scene or UI:State().previewHidden then self:Hide() return end
  local f = self:Panel()
  for k, s in pairs(self.scenes) do if s.frame and k ~= section then s.frame:Hide() end end
  if not scene.frame then
    scene.frame = CreateFrame("Frame", nil, f.stage)
    scene.frame:SetAllPoints(f.stage)
    scene:build(scene.frame)
  end
  scene.frame:Show()
  f.what:SetText(scene.title)
  self.current = section
  f.t = 0
  self:Place()
  f:Show()
end

function P:Hide()
  self.current = nil
  if self.frame then self.frame:Hide() end
end

function P:Caption(s)
  if self.frame and self.frame.caption:GetText() ~= s then self.frame.caption:SetText(s) end
end

---------------------------------------------------------------------------
-- Bid window: a whole bid
---------------------------------------------------------------------------
local SPEC = { { "MS", 1, 0.35, 0.35 }, { "FLEX", 1, 0.67, 0.2 }, { "OS", 0.27, 0.8, 0.4 },
  { "TM", 0.2, 0.87, 0.87 }, { "PASS", 0.66, 0.66, 0.66 } }
local ITEMQ = { 0.64, 0.21, 0.93 }   -- epic

P.scenes.bid = { title = "Bid window", period = 10.5 }
function P.scenes.bid:build(s)
  local w = panel(s)
  self.win = w
  w.title = mini(w, 9) w.title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  w.timer = mini(w, 9, 1, 0.82, 0, "RIGHT")
  w.min = mini(w, 9, 0.85, 0.85, 0.85) w.close = mini(w, 9, 1, 0.44, 0.44) w.close:SetText("x")
  w.track = tex(w, 0.07, 0.06, 0.03) w.fill = tex(w, 1, 0.82, 0)
  w.icon = tex(w, 0.25, 0.1, 0.3) w.iconEdge = tex(w, ITEMQ[1], ITEMQ[2], ITEMQ[3], 1, "BORDER")
  w.flash = tex(w, ITEMQ[1], ITEMQ[2], ITEMQ[3], 0, "OVERLAY")
  w.name = mini(w, 9, 0.75, 0.55, 1, "LEFT") w.name:SetText("[Choker of the Firelord]")
  w.sub = mini(w, 8, 0.66, 0.66, 0.66, "LEFT")
  w.info = {}
  for i, key in ipairs({ "infoPrio", "infoHistory", "infoWorn", "infoPR" }) do
    local b = tex(w, 0.35, 0.35, 0.38)
    if key == "infoPrio" then b:SetVertexColor(0.6, 0.5, 0.1) end
    w.info[i] = { tex = b, key = key, width = ({ 110, 140, 95, 125 })[i] }
  end
  w.buttons = {}
  for i, sp in ipairs(SPEC) do
    local b = panel(w)
    b.label = mini(b, 8, sp[2], sp[3], sp[4])
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.spec = sp
    w.buttons[i] = b
  end
  w.yours = panel(w)
  w.yours:SetBackdropColor(0.11, 0.09, 0.04, 1) w.yours:SetBackdropBorderColor(0.42, 0.35, 0.12, 1)
  w.yours.text = mini(w.yours, 8, 0.93, 0.93, 0.93, "LEFT")
  w.yours.text:SetPoint("LEFT", w.yours, "LEFT", 5, 0)
  w.list = {}
  for i = 1, 3 do w.list[i] = tex(w, 0.25, 0.25, 0.28) end
  w.status = mini(w, 8, 0.66, 0.66, 0.66, "LEFT")
  self.note = mini(s, 9, 0.48, 0.85, 0.56)
  self.note:SetText("(sound)")
  self.cursor = cursor(s)
end

function P.scenes.bid:update(t)
  local s, w = self.frame, self.win
  local style = A:Pref("bidStyle")
  local folded0 = style == "slim" or (A:Pref("bidMinimized") and true or false)
  local confirm = A:Pref("confirmPass")
  local auto = A:Pref("bidAutoHide")
  -- the story's times
  local OPEN, END = 0.3, 7.6
  local unfoldAt = (folded0 and style ~= "slim") and 2.0 or nil
  local passAt = confirm and 3.0 or nil
  local bidAt = confirm and 4.0 or 3.2
  local hideAt = (auto == "bid" and bidAt + 2.6) or (auto == "closed" and END + 1.0) or 9.6
  local folded = folded0 and not (unfoldAt and t >= unfoldAt)
  local bid = t >= bidAt
  local closed = t >= END
  -- open and close: fade and slide (bidflash), fade out (windows)
  local fin = dur("bidflash", 0.3)
  local fout = dur("windows", 0.25)
  local alpha = ease(seg(t, OPEN, OPEN + fin)) * (1 - seg(t, hideAt, hideAt + fout))
  if t < OPEN then alpha = 0 end
  local slide = A:On("bidflash") and (1 - ease(seg(t, OPEN, OPEN + fin))) * 12 or 0
  -- layout
  local W, y
  for _, b in ipairs(w.buttons) do b:Hide() end
  for _, l in ipairs(w.info) do l.tex:Hide() end
  for _, l in ipairs(w.list) do l:Hide() end
  w.yours:Hide() w.sub:Hide() w.status:Hide() w.title:Hide()
  local bx, by, bw, bh, gap
  if folded then
    W, y = 232, 30
    put(w.icon, w, 5, 5, 18, 18) put(w.iconEdge, w, 4, 4, 20, 20) put(w.flash, w, 5, 5, 18, 18)
    put(w.name, w, 27, 5, 66, 10)
    put(w.status, w, 27, 16, 66, 10) w.status:Show()
    w.status:SetText(bid and "|cffff5a5aMS|r · 1st" or (closed and "closed" or "MS 50 · OS 12"))
    bx, by, bw, bh, gap = 96, 6, 19, 16, 2
    put(w.timer, w, 203, 3, 26, 10)
    put(w.min, w, 214, 13, 8, 10) put(w.close, w, 224, 13, 8, 10)
    put(w.track, w, 1, 27, W - 2, 2) put(w.fill, w, 1, 27, 1, 2)
  else
    W = 176
    w.title:Show() put(w.title, w, 6, 4)
    put(w.timer, w, 132, 4, 24, 10)
    put(w.min, w, 158, 4, 8, 10) put(w.close, w, 167, 4, 8, 10)
    put(w.track, w, 1, 17, W - 2, 3) put(w.fill, w, 1, 17, 1, 3)
    put(w.icon, w, 7, 25, 20, 20) put(w.iconEdge, w, 6, 24, 22, 22) put(w.flash, w, 7, 25, 20, 20)
    put(w.name, w, 32, 25, 136, 10)
    local wish = A:Pref("infoWish") ~= false
    w.sub:SetText("Neck" .. (wish and "  ·  |cff7bd88fon your wishlist|r" or ""))
    put(w.sub, w, 32, 37, 136, 10) w.sub:Show()
    y = 52
    if style ~= "compact" then
      for _, l in ipairs(w.info) do
        if A:Pref(l.key) ~= false then put(l.tex, w, 7, y, l.width, 3) l.tex:Show() y = y + 7 end
      end
    end
    y = y + 3
    if bid then
      put(w.yours, w, 6, y, W - 12, 18) w.yours:Show()
      w.yours.text:SetText(closed and "Your bid: |cffff5a5aMS|r · closed" or "Your bid: |cffff5a5aMS|r · 1st in line")
      y = y + 24
    else
      bx, by, bw, bh, gap = 6, y, 31, 18, 2
      y = y + 24
    end
    if style ~= "compact" then
      for i, l in ipairs(w.list) do put(l, w, 10, y + (i - 1) * 6, ({ 120, 100, 80 })[i], 3) l:Show() end
      y = y + 20
    end
    if not (style == "compact") then
      put(w.status, w, 7, y, W - 14, 10) w.status:Show()
      w.status:SetText(closed and "Bidding closed." or "MS, then FLEX, then OS, highest PR first.")
      y = y + 14
    end
    y = y + 2
  end
  if bx then
    for i, b in ipairs(w.buttons) do
      put(b, w, bx + (i - 1) * (bw + gap), by, bw, bh)
      local sp = b.spec
      local label = folded and ({ "MS", "FL", "OS", "TM", "P" })[i] or sp[1]
      if i == 5 and passAt and t >= passAt and t < bidAt then label = "Sure?" end
      b.label:SetText(label)
      local lit = bid and i == 1
      b:SetBackdropColor(lit and sp[2] * 0.3 or 0.06, lit and sp[3] * 0.3 or 0.06, lit and sp[4] * 0.3 or 0.07, 1)
      b:SetBackdropBorderColor(sp[2], sp[3], sp[4], 1)
      b:SetAlpha(closed and 0.4 or 1)
      b:Show()
    end
  end
  w:SetWidth(W) w:SetHeight(y)
  put(w, s, (SW - W) / 2, 34 - slide)
  w:SetAlpha(alpha)
  w.min:SetText(folded and "+" or "-")
  -- the countdown: 30 s shown in 7
  local left = clamp((END - t) / (END - OPEN))
  local fw = math.max(1, (W - 2) * left)
  w.fill:SetWidth(fw)
  local last = t >= END - 1.3 and t < END
  if last then w.fill:SetVertexColor(1, 0.3, 0.3) else w.fill:SetVertexColor(1, 0.82, 0) end
  w.timer:SetText(closed and "" or (math.ceil(left * 30) .. " s"))
  -- the border: the item's colour fading out; red pulse in the last seconds
  theme(w, "popup")
  local br, bg, bb = UI:ThemeColor("border")
  local fl = 1 - seg(t, OPEN, OPEN + dur("bidflash", 1.0))
  if t >= OPEN and fl > 0 then
    w:SetBackdropBorderColor(lerp(br, ITEMQ[1], fl), lerp(bg, ITEMQ[2], fl), lerp(bb, ITEMQ[3], fl), 1)
  end
  if last and A:On("urgent") then
    local k = 0.5 + 0.5 * math.sin(t * 8)
    w:SetBackdropBorderColor(lerp(br, 1, k), lerp(bg, 0.3, k), lerp(bb, 0.3, k), 1)
  end
  w.flash:SetAlpha((t >= OPEN) and 0.8 * (1 - seg(t, OPEN, OPEN + dur("bidflash", 0.7))) or 0)
  -- the sound note
  local snd = A:Pref("bidSound")
  if snd and snd ~= "off" and t >= OPEN and t < OPEN + 1.2 then
    put(self.note, s, SW / 2 + 40, 18) self.note:Show()
  else
    self.note:Hide()
  end
  -- the pointer: + (if folded), PASS (if it asks), MS
  local path = {}
  local function bpos(i)
    if folded then return (SW - W) / 2 + 96 + (i - 1) * 21 + 5, 34 + 10 end
    return (SW - W) / 2 + 6 + (i - 1) * 33 + 10, 34 + (by or 70) + 6
  end
  if unfoldAt then
    table.insert(path, { unfoldAt - 0.6, SW - 20, SH - 20 })
    table.insert(path, { unfoldAt, (SW - 232) / 2 + 214, 34 + 13, true })
  end
  if passAt then
    local px, py = bpos(5)
    if table.getn(path) == 0 then table.insert(path, { passAt - 0.6, SW - 20, SH - 20 }) end
    table.insert(path, { passAt, px, py, true })
  end
  if not bid or t < bidAt + 0.4 then
    local mx, my = bpos(1)
    if table.getn(path) == 0 then table.insert(path, { bidAt - 0.6, SW - 20, SH - 20 }) end
    table.insert(path, { bidAt, mx, my, true })
  end
  if table.getn(path) > 0 then drive(self.cursor, s, t, path) else self.cursor:Hide() end
  -- what is happening
  local c
  if t < OPEN then c = ""
  elseif t < (unfoldAt or passAt or bidAt) - 0.6 then
    c = "A bid starts" .. ((snd and snd ~= "off") and ", with a sound." or ".")
      .. (folded0 and style ~= "slim" and " It opens folded as the bar." or "")
  elseif unfoldAt and t < unfoldAt + 0.6 then c = "+ shows the whole window."
  elseif passAt and t < bidAt then c = "Ask before PASS: the first click asks \"Sure?\". Here you bid MS instead."
  elseif t < END - 1.3 then c = "You bid MS: " .. (folded and "the button stays lit." or "the buttons fold into Your bid.")
  elseif t < END then c = "The last seconds" .. (A:On("urgent") and ": the border pulses red." or ".")
  elseif t < hideAt then c = "Bidding closed."
  else
    c = (auto == "bid" and "It closes by itself 5 s after you bid.") or (auto == "closed" and "It closes by itself after bidding closes.")
      or "Closed with the X (it doesn't close by itself)."
  end
  if auto == "bid" and t >= hideAt then c = "It closes by itself 5 s after you bid." end
  P:Caption(c)
end

---------------------------------------------------------------------------
-- Colours: a window and a popup over a moving world
---------------------------------------------------------------------------
P.scenes.colors = { title = "Colours", period = 12 }
function P.scenes.colors:build(s)
  -- the "game": sky, hills, clouds drifting, a campfire glow
  local sky = tex(s, 1, 1, 1, 1, "BACKGROUND")
  sky:SetAllPoints(s)
  sky:SetGradient("VERTICAL", 0.35, 0.45, 0.3, 0.25, 0.45, 0.75)
  self.hills = {}
  for i = 1, 3 do
    local h = tex(s, 0.12 + i * 0.05, 0.25 + i * 0.04, 0.12, 1, "BORDER")
    self.hills[i] = h
  end
  self.clouds = {}
  for i = 1, 4 do self.clouds[i] = tex(s, 1, 1, 1, 0.55, "BORDER") end
  self.fire = tex(s, 1, 0.55, 0.1, 0.8, "BORDER")
  -- the window
  local w = panel(s)
  put(w, s, 14, 16, 170, 120)
  w.title = mini(w, 10) put(w.title, w, 7, 6)
  w.title:SetText("BoW-EPGP")
  w.tabs = {}
  for i = 1, 3 do
    local tb = panel(w)
    put(tb, w, 6 + (i - 1) * 52, 22, 48, 14)
    tb.label = mini(tb, 8) tb.label:SetPoint("CENTER", tb, "CENTER", 0, 0)
    tb.label:SetText(({ "Standings", "Log", "Settings" })[i])
    w.tabs[i] = tb
  end
  w.under = tex(w, 1, 0.82, 0) put(w.under, w, 6, 37, 48, 2)
  w.rows = {}
  for i = 1, 4 do
    local r = mini(w, 8, 0.93, 0.93, 0.93, "LEFT")
    put(r, w, 9, 44 + (i - 1) * 12)
    r:SetText(({ "Brannoc      3.15", "Grumli        2.00", "Thalrin       1.62", "Veyra          1.40" })[i])
    w.rows[i] = r
  end
  w.btn = panel(w)
  put(w.btn, w, 100, 98, 62, 16)
  w.btn.label = mini(w.btn, 8) w.btn.label:SetPoint("CENTER", w.btn, "CENTER", 0, 0)
  w.btn.label:SetText("Award")
  self.win = w
  -- the popup
  local pop = panel(s)
  put(pop, s, 120, 140, 106, 56)
  pop.title = mini(pop, 9) put(pop.title, pop, 6, 5)
  pop.title:SetText("|cffffd100Loot bid|r")
  pop.name = mini(pop, 8, 0.75, 0.55, 1, "LEFT") put(pop.name, pop, 6, 20)
  pop.name:SetText("[Choker of the Firelord]")
  pop.bar = tex(pop, 1, 0.82, 0) put(pop.bar, pop, 6, 36, 70, 3)
  self.pop = pop
end
function P.scenes.colors:update(t)
  local s = self.frame
  for i, h in ipairs(self.hills) do
    local x = math.mod(t * (4 + i * 3), SW + 120) - 60
    put(h, s, x - 40 * i, SH - 40 - i * 18, 160, 40 + i * 18)
  end
  for i, c in ipairs(self.clouds) do
    local x = math.mod(t * (10 + i * 5) + i * 70, SW + 60) - 40
    put(c, s, x, 10 + i * 28, 40 + i * 6, 8)
  end
  self.fire:SetAlpha(0.5 + 0.3 * math.sin(t * 9))
  put(self.fire, s, 60, SH - 30, 14, 14)
  local w, pop = self.win, self.pop
  theme(w, "ui") theme(pop, "popup")
  local a, bgc, bd = accent()
  w.title:SetTextColor(a[1], a[2], a[3])
  for i, tb in ipairs(w.tabs) do
    if i == 1 then
      tb:SetBackdropColor(bgc[1], bgc[2], bgc[3], 1) tb:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
      tb.label:SetTextColor(a[1], a[2], a[3])
    else
      tb:SetBackdropColor(0.08, 0.08, 0.09, 1) tb:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
      tb.label:SetTextColor(0.8, 0.8, 0.8)
    end
  end
  w.under:SetVertexColor(a[1], a[2], a[3])
  w.btn:SetBackdropColor(bgc[1], bgc[2], bgc[3], 1) w.btn:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
  w.btn.label:SetTextColor(a[1], a[2], a[3])
  local pf = sepgp_pfui and sepgp_pfui.IsEnabled and sepgp_pfui.IsEnabled()
  P:Caption(string.format("Windows %d%% and popups %d%% opaque, over the game.%s",
    UI:Opacity("ui") * 100 + 0.5, UI:Opacity("popup") * 100 + 0.5,
    pf and " With pfUI, its colours stay." or ""))
end

---------------------------------------------------------------------------
-- Windows and text: list rows, text size, dragging (or locked)
---------------------------------------------------------------------------
P.scenes.windows = { title = "Windows and text", period = 6 }
local NAMES = { "Brannoc", "Grumli", "Thalrin", "Veyra", "Ashra", "Dolgrim", "Kael", "Mirelle", "Torvin" }
function P.scenes.windows:build(s)
  local w = panel(s)
  put(w, s, 6, 6, 228, 160)
  w:SetBackdropColor(0.05, 0.05, 0.06, 1) w:SetBackdropBorderColor(0.18, 0.18, 0.2, 1)
  w.head = mini(w, 8, 1, 0.72, 0.3, "LEFT") put(w.head, w, 8, 4)
  w.head:SetText("NAME                         EP      GP      PR")
  w.rows = {}
  for i = 1, 9 do
    local r = CreateFrame("Frame", nil, w)
    r.bg = tex(r, 1, 1, 1, 0, "BACKGROUND") r.bg:SetAllPoints(r)
    r.name = mini(r, 9, 0.93, 0.93, 0.93, "LEFT") r.name:SetPoint("LEFT", r, "LEFT", 6, 0)
    r.pr = mini(r, 9, 1, 0.82, 0, "RIGHT") r.pr:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r.name:SetText(NAMES[i]) r.pr:SetText(string.format("%.2f", 3.2 - i * 0.21))
    w.rows[i] = r
  end
  self.list = w
  -- a popup to drag
  local pop = panel(s)
  pop.label = mini(pop, 8, 1, 0.82, 0) pop.label:SetPoint("CENTER", pop, "CENTER", 0, 0)
  pop.label:SetText("Bid window")
  self.pop = pop
  self.cursor = cursor(s)
end
function P.scenes.windows:update(t)
  local s, w = self.frame, self.list
  local k = tonumber(A:Pref("textSize")) or 1
  local rh = tonumber(A:Pref("listRowH")) or 18
  local stripes = A:Pref("listStripes")
  local n = 0
  for i, r in ipairs(w.rows) do
    local y = 16 + (i - 1) * rh
    if y + rh <= 156 then
      put(r, w, 2, y, 224, rh)
      P.fit(r.name, k) P.fit(r.pr, k)
      -- the pointer's row eases its highlight (hover)
      local hov = math.mod(math.floor(t * 1.2), 6) + 1
      local base = (stripes and math.mod(i, 2) == 0) and 0.035 or 0
      local into = seg(math.mod(t * 1.2, 1), 0, dur("hover", 0.12) * 1.2)
      r.bg:SetVertexColor(1, 1, 1, base + ((i == hov) and 0.07 * into or 0))
      r:Show()
      n = n + 1
    else
      r:Hide()
    end
  end
  -- drag the popup: it follows the pointer, or shakes when locked
  local locked = A:Pref("bidLock")
  local p = A.ease.inout(seg(t, 2.6, 3.8)) * (1 - A.ease.inout(seg(t, 4.8, 5.6)))
  local x = 30 + (locked and 0 or p * 110)
  if locked and t >= 2.6 and t < 3.8 then x = x + math.sin(t * 50) * 2 end
  put(self.pop, s, x, 182, 76, 22)
  theme(self.pop, "popup")
  drive(self.cursor, s, t, { { 2.0, SW - 20, SH - 10 }, { 2.6, 66, 192, true }, { 3.8, locked and 176 or 176, 192 }, { 4.2, locked and 176 or 176, 192 } })
  P:Caption(string.format("%s rows%s, text %d%%. %s", ({ [16] = "Compact", [18] = "Normal", [22] = "Comfortable" })[rh] or "Normal",
    stripes and " with stripes" or "", k * 100 + 0.5,
    locked and "Locked: the popup stays put." or "Drag a popup: it stays where you put it, next time too."))
end

---------------------------------------------------------------------------
-- Animations: each kind, with your speed
---------------------------------------------------------------------------
P.scenes.anim = { title = "Animations", period = 5 }
function P.scenes.anim:build(s)
  local w = panel(s)
  w:SetBackdropColor(0.03, 0.03, 0.04, 0.95) w:SetBackdropBorderColor(0.29, 0.29, 0.32, 1)
  w.tabs = {}
  for i = 1, 3 do
    local tb = panel(w)
    tb:SetBackdropColor(0.08, 0.08, 0.09, 1) tb:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
    put(tb, w, 6 + (i - 1) * 46, 6, 42, 14)
    tb.label = mini(tb, 8, 0.8, 0.8, 0.8) tb.label:SetPoint("CENTER", tb, "CENTER", 0, 0)
    tb.label:SetText(({ "One", "Two", "Three" })[i])
    w.tabs[i] = tb
  end
  w.under = tex(w, 1, 0.82, 0)
  w.page = mini(w, 9, 0.85, 0.85, 0.85, "LEFT")
  w.rows = {}
  for i = 1, 3 do
    local r = CreateFrame("Frame", nil, w)
    r.bg = tex(r, 1, 0.82, 0, 0, "BACKGROUND") r.bg:SetAllPoints(r)
    r.text = mini(r, 8, 0.93, 0.93, 0.93, "LEFT") r.text:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.text:SetText(({ "Brannoc  +50 EP", "Grumli", "Veyra" })[i])
    w.rows[i] = r
  end
  self.win = w
  local b = panel(s)
  b.label = mini(b, 9, 1, 0.82, 0) b.label:SetText("Button")
  self.btn = b
  self.bar = UI.glowBar(s, 6)
  self.cursor = cursor(s)
end
function P.scenes.anim:update(t)
  local s, w = self.frame, self.win
  local on = A:Enabled()
  -- the window: fades (and slides) in, out at the end
  local fin, fout = dur("windows", 0.25), dur("windows", 0.25)
  local slide = (A:On("windows") and A:On("slide")) and (1 - ease(seg(t, 0.1, 0.1 + fin))) * 10 or 0
  put(w, s, 8, 8 + slide, 150, 100)
  w:SetAlpha(ease(seg(t, 0.1, 0.1 + fin)) * (1 - seg(t, 4.6, 4.6 + fout)))
  -- tabs: the line slides to the next one, the page fades in
  local stops = { 0, 1.0, 2.2, 3.4 }
  local from, to, at = 1, 1, 0
  for i = 2, 4 do if t >= stops[i] then from, to, at = to, math.mod(i - 1, 3) + 1, stops[i] end end
  local d = dur("tabs", 0.18)
  local p = A.ease.inout(seg(t, at, at + d))
  local x = lerp(6 + (from - 1) * 46, 6 + (to - 1) * 46, p)
  put(w.under, w, x, 21, 42, 2)
  for i, tb in ipairs(w.tabs) do
    if i == to then tb.label:SetTextColor(1, 0.82, 0) else tb.label:SetTextColor(0.8, 0.8, 0.8) end
  end
  w.page:SetText("Page " .. ({ "one", "two", "three" })[to])
  put(w.page, w, 8, 30)
  w.page:SetAlpha(seg(t, at, at + dur("tabs", 0.15)))
  -- a changed row glows, then settles (Standings)
  for i, r in ipairs(w.rows) do
    put(r, w, 6, 48 + (i - 1) * 14, 138, 13)
    local g = (i == 1) and (1 - seg(t, 1.6, 1.6 + dur("changes", 1.2))) or 0
    if t < 1.6 then g = 0 end
    r.bg:SetVertexColor(1, 0.82, 0, 0.35 * g)
  end
  -- a button: hover eases in, a press sinks the label
  local b = self.btn
  put(b, s, 168, 30, 62, 20)
  local hov = seg(t, 2.0, 2.0 + dur("hover", 0.12)) * (1 - seg(t, 3.2, 3.2 + dur("hover", 0.2)))
  b:SetBackdropColor(0.16 + 0.08 * hov, 0.14 + 0.06 * hov, 0.06 + 0.03 * hov, 1)
  b:SetBackdropBorderColor(0.42, 0.35, 0.12, 1)
  local pressed = A:On("press") and t >= 2.5 and t < 2.7
  b.label:ClearAllPoints()
  b.label:SetPoint("CENTER", b, "CENTER", pressed and 1 or 0, pressed and -1 or 0)
  drive(self.cursor, s, t, { { 1.6, SW - 20, SH - 20 }, { 2.0, 196, 38 }, { 2.5, 196, 38, true }, { 3.2, 196, 38 } })
  -- a timer bar (shine)
  self.bar:ClearAllPoints()
  self.bar:SetPoint("TOPLEFT", s, "TOPLEFT", 8, -122)
  self.bar:SetWidth(222)
  self.bar:SetProgress(1 - t / 5)
  self.bar:SetUrgent(t > 4)
  local kinds = {}
  for _, k in ipairs({ { "windows", "windows" }, { "tabs", "tabs" }, { "hover", "hover" }, { "press", "press" },
      { "shine", "bar" }, { "changes", "row glow" } }) do
    if A:On(k[1]) then table.insert(kinds, k[2]) end
  end
  local speed = ({ [1.6] = "slow", [1] = "normal", [0.6] = "fast" })[A:Pref("speed")] or "normal"
  if not on then P:Caption("Animations are off: everything jumps into place.")
  elseif table.getn(kinds) == 0 then P:Caption("Every kind is off: everything jumps.")
  else P:Caption("Speed " .. speed .. ". Moving: " .. table.concat(kinds, ", ") .. ".") end
end

---------------------------------------------------------------------------
-- Alerts: toast, banner, minimap glow
---------------------------------------------------------------------------
P.scenes.alerts = { title = "Alerts", period = 9 }
function P.scenes.alerts:build(s)
  local w = panel(s)
  w:SetBackdropColor(0.03, 0.03, 0.04, 0.95) w:SetBackdropBorderColor(0.29, 0.29, 0.32, 1)
  put(w, s, 6, 60, 180, 150)
  w.title = mini(w, 9) put(w.title, w, 6, 5) w.title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  self.win = w
  local toast = panel(w)
  toast:SetBackdropColor(0.07, 0.07, 0.08, 0.97) toast:SetBackdropBorderColor(0.42, 0.35, 0.12, 1)
  toast.text = mini(toast, 8, 0.93, 0.93, 0.93, "LEFT") toast.text:SetPoint("LEFT", toast, "LEFT", 5, 0)
  toast.text:SetText("Award sent: Brannoc")
  self.toast = toast
  -- the "You won" banner, in the chosen style
  local banner = panel(s)
  banner.grad = tex(banner, 1, 1, 1, 0, "BORDER")
  banner.glow = tex(banner, ITEMQ[1], ITEMQ[2], ITEMQ[3], 0, "ARTWORK")
  banner.glow:SetBlendMode("ADD")
  banner.edge = tex(banner, ITEMQ[1], ITEMQ[2], ITEMQ[3], 1, "ARTWORK")
  banner.icon = tex(banner, 0.25, 0.1, 0.3, 1, "OVERLAY")
  banner.text = mini(banner, 9, 1, 0.82, 0, "LEFT")
  banner.item = mini(banner, 8, 0.75, 0.55, 1, "LEFT")
  banner.item:SetText("[Choker of the Firelord]")
  self.banner = banner
  -- sparks and confetti, above everything
  local top = CreateFrame("Frame", nil, s)
  top:SetAllPoints(s)
  top:SetFrameLevel((s:GetFrameLevel() or 1) + 15)
  self.bits = {}
  for i = 1, 16 do self.bits[i] = tex(top, 1, 1, 1, 0, "OVERLAY") end
  -- the minimap and our icon on it
  local map = tex(s, 0.2, 0.28, 0.2, 1, "BORDER") put(map, s, 196, 8, 38, 38)
  self.glow = tex(s, 1, 0.82, 0, 0, "ARTWORK") put(self.glow, s, 214, 34, 20, 20)
  self.glow:SetBlendMode("ADD")
  local icon = tex(s, 0.15, 0.35, 0.8, 1, "OVERLAY") put(icon, s, 218, 38, 12, 12)
  self.note = mini(s, 8, 0.48, 0.85, 0.56) put(self.note, s, 120, 36)
  self.note:SetText("(sound)")
end
-- the mini banner, `t` seconds after it starts (bin: its entry time)
function P.scenes.alerts:Banner(t, bin)
  local s, b = self.frame, self.banner
  local style = A:Pref("bannerStyle") or "classic"
  local p = ease(seg(t, 0, bin))
  b.grad:SetVertexColor(1, 1, 1, 0) b.glow:SetAlpha(0)
  b.text:SetJustifyH("LEFT") b.item:SetJustifyH("LEFT")
  b:SetScale(1)
  if style == "minimal" then
    put(b, s, 30, 8, 150, 18)
    b:SetBackdropColor(0.05, 0.05, 0.06, 0.88) b:SetBackdropBorderColor(ITEMQ[1], ITEMQ[2], ITEMQ[3], 1)
    put(b.edge, b, 3, 3, 12, 12) put(b.icon, b, 4, 4, 10, 10)
    b.text:SetText("You won |cffa335ee[Choker]|r") put(b.text, b, 19, 4)
    b.item:Hide()
  elseif style == "center" then
    -- no box; zooms in over the middle
    local z = lerp(1.5, 1, ease(seg(t, 0, bin)))
    b:SetScale(z)
    put(b, s, (SW / 2 - 80) / z, (64) / z, 160, 70)
    b:SetBackdropColor(0, 0, 0, 0) b:SetBackdropBorderColor(0, 0, 0, 0)
    put(b.glow, b, 62, 0, 36, 36) b.glow:SetAlpha(0.6 + 0.3 * math.sin(t * 3))
    put(b.edge, b, 70, 8, 20, 20) put(b.icon, b, 72, 10, 16, 16)
    b.text:SetText("YOU WON!") b.text:SetJustifyH("CENTER")
    put(b.text, b, 0, 32, 160, 14)
    b.item:SetJustifyH("CENTER") put(b.item, b, 0, 48, 160, 10) b.item:Show()
  else
    local glory, guild = style == "glory", style == "guild"
    local h = glory and 34 or 28
    -- Glory pops in a little bigger first; the others slide down
    local y = 6
    if glory then
      local z = lerp(0.7, 1, p) + (p < 1 and 0.08 * math.sin(p * 3.14) or 0)
      b:SetScale(z)
      put(b, s, (SW / 2 - 92) / z, y / z, 184, h)
    else
      put(b, s, 28, y - (1 - p) * 14, 176, h)
    end
    if glory then
      b:SetBackdropColor(0.03, 0.03, 0.04, 0.97) b:SetBackdropBorderColor(ITEMQ[1], ITEMQ[2], ITEMQ[3], 1)
      b.grad:SetVertexColor(ITEMQ[1], ITEMQ[2], ITEMQ[3], 0.3)
      put(b.grad, b, 1, 1, 90, h - 2)
      put(b.glow, b, 0, 0, 34, 34) b.glow:SetAlpha(0.5 + 0.3 * math.sin(t * 3))
    elseif guild then
      b:SetBackdropColor(0.03, 0.07, 0.17, 0.97) b:SetBackdropBorderColor(1, 0.82, 0, 1)
      b.grad:SetVertexColor(0.15, 0.35, 0.75, 0.35) put(b.grad, b, 1, 1, 174, (h - 2) / 2)
    else
      b:SetBackdropColor(0.05, 0.05, 0.06, 0.96)
      local k = seg(t, 0, dur("windows", 1.2))
      b:SetBackdropBorderColor(lerp(1, ITEMQ[1], k), lerp(0.82, ITEMQ[2], k), lerp(0, ITEMQ[3], k), 1)
    end
    put(b.edge, b, 6, (h - 20) / 2, 20, 20) put(b.icon, b, 7, (h - 18) / 2, 18, 18)
    b.text:SetText(glory and "YOU WON!" or (guild and "Blades of Wrynn · You won!" or "You won!"))
    if glory then b.text:SetTextColor(0.9, 0.7, 1) else b.text:SetTextColor(1, 0.82, 0) end
    put(b.text, b, 32, glory and 4 or 3)
    put(b.item, b, 32, glory and 19 or 15) b.item:Show()
  end
end

-- sparks off the icon (Glory, Center stage) and confetti (if ticked);
-- t: seconds since the banner came, nil when it is gone
local BITS = { { 1, 0.82, 0 }, { 0.2, 0.55, 1 }, { 1, 0.35, 0.35 }, { 0.45, 0.9, 0.5 }, { 0.8, 0.5, 1 }, { 1, 1, 1 } }
function P.scenes.alerts:Bits(t)
  local s = self.frame
  local style = A:Pref("bannerStyle")
  local sparks = (style == "glory" or style == "center") and t and t < 0.9 and A:On("windows")
  local confetti = A:Pref("bannerConfetti") and t and t < 3 and A:On("windows")
  local cx, cy = (style == "center") and SW / 2 or 46, (style == "center") and 82 or 22
  for i, bit in ipairs(self.bits) do
    if sparks and i <= 8 then
      local a = (i / 8) * 6.283
      local r = 8 + ease(t / 0.9) * 30
      put(bit, s, cx + math.cos(a) * r, cy + math.sin(a) * r, 3, 3)
      bit:SetVertexColor(ITEMQ[1], ITEMQ[2], ITEMQ[3], 1 - t / 0.9)
      bit:SetBlendMode("ADD")
    elseif confetti and (i > 8 or not sparks) then
      local c = BITS[math.mod(i, 6) + 1]
      local x = 20 + math.mod(i * 37, 200) + math.sin(t * 4 + i) * 6
      local y = 30 + t * (35 + math.mod(i * 13, 30)) + t * t * 12
      put(bit, s, x, y, 3 + math.mod(i, 3), 4)
      bit:SetBlendMode("BLEND")
      bit:SetVertexColor(c[1], c[2], c[3], 1 - math.max(0, (t - 2) / 1))
    else
      bit:SetVertexColor(1, 1, 1, 0)
    end
  end
end

function P.scenes.alerts:update(t)
  local s = self.frame
  -- toast: slides up into the window's corner, stays, fades
  local stay = math.min(A:Pref("toastSeconds") or 4, 6) * 0.5
  local tin = dur("windows", 0.25)
  if A:Pref("toasts") and t >= 0.6 and t < 0.6 + tin + stay + 0.3 then
    local p = ease(seg(t, 0.6, 0.6 + tin))
    put(self.toast, self.win, 46, 150 - 26 - 6 + (1 - p) * 10, 128, 20)
    self.toast:SetAlpha(p * (1 - seg(t, 0.6 + tin + stay, 0.6 + tin + stay + 0.3)))
    self.toast:Show()
  else
    self.toast:Hide()
  end
  -- banner: in its style, stays, fades
  local bstay = math.min(A:Pref("bannerSeconds") or 6, 8) * 0.4
  local bin = dur("windows", 0.3)
  local shown = A:Pref("banner") and t >= 3.4 and t < 3.4 + bin + bstay + 0.3
  if shown then
    self:Banner(t - 3.4, bin)
    self.banner:SetAlpha(ease(seg(t, 3.4, 3.4 + bin)) * (1 - seg(t, 3.4 + bin + bstay, 3.4 + bin + bstay + 0.3)))
    self.banner:Show()
    if A:Pref("sound") and t < 3.4 + 1.2 then self.note:Show() else self.note:Hide() end
  else
    self.banner:Hide()
    self.note:Hide()
  end
  self:Bits(shown and (t - 3.4) or nil)
  -- minimap icon: glows while something needs you
  self.glow:SetAlpha(A:Pref("glow") and (0.35 + 0.3 * math.sin(t * 4)) or 0)
  local parts = {}
  if A:Pref("toasts") then table.insert(parts, string.format("toasts (%d s)", A:Pref("toastSeconds") or 4)) end
  if A:Pref("banner") then
    local style = "Classic"
    for _, st in ipairs(sepgp_fx.BANNER_STYLES) do if st[1] == A:Pref("bannerStyle") then style = st[2] end end
    table.insert(parts, string.format("the %s \"You won\" banner (%d s%s%s)", style, A:Pref("bannerSeconds") or 6,
      A:Pref("bannerConfetti") and ", confetti" or "", A:Pref("sound") and ", a sound" or ""))
  end
  if A:Pref("glow") then table.insert(parts, "the minimap glow") end
  P:Caption(table.getn(parts) > 0 and ("Shown: " .. table.concat(parts, ", ") .. ".") or "All alerts are off.")
end
