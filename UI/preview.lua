-- preview.lua
-- Live, animated previews for the Settings tab: a panel inside the main
-- window, on the right of the Settings page (the window widens for it), that
-- plays a short loop for the section you are looking at, built
-- from your current choices (and your animation settings, so with them off
-- the loop jumps instead of moving):
--   Windows and text  list rows (height, stripes, text size), dragging a
--                     popup (or not, when locked)
--   Bid window        a whole bid: it pops up (folded?), a sound, PASS asks
--                     first, you bid MS, the last seconds, it closes
--   Docking           the screen: the bid window popping up in its dock, at
--                     its size and side, or floating
--   Colours           a window and a popup over a moving game world
--   Animations        a window opening, tabs, hover / press, a timer bar,
--                     a changed row glowing
--   Alerts            a toast, the "You won" banner (a small real one, from
--                     fx.lua), the minimap glow
-- Nothing here touches the real windows. Loaded after ui.lua.
-- WoW 1.12 / Lua 5.0 compatible.

local P = { scenes = {} }
sepgp_preview = P
local A, UI = sepgp_anim, sepgp_ui
-- a setting as the preview plays it: the option under the mouse in a
-- Settings list (P:Try) wins over the saved one
local function pref(k)
  if P.try and P.try[k] ~= nil then return P.try[k] end
  return A:Pref(k)
end

local PW, PH = 260, 494      -- the panel (as tall as the window's page area)
P.WIDTH = PW
local SW, SH = 240, 280      -- the scene inside it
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
  if sepgp_ui and sepgp_ui.TitleText then sepgp_ui.TitleText(fs) end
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
  -- the Blizzard look: the game's box, as the real windows
  if UI.Blizz() then UI.BlizzBox(f) end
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
  local title = UI.AccentText(UI.text(f, "GameFontNormal"))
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
  -- (no close button of its own: it's part of Settings, hidden or shown
  -- from its "..." menu; kept for old callers)
  close:Hide() close.Show = function() end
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

-- inside the main window, right of the page (UI.PREVIEW_ROOM is kept for it)
function P:Place()
  local f = self.frame
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UI.content, "TOPRIGHT", 10, 0)
  self.side = "inside"
  f:SetHeight(PH)
end

-- show `section`'s preview (none for sections without one)
function P:Show(section)
  self.section = section
  local scene = self.scenes[section]
  -- (always shown: a preview hidden by an older version comes back)
  UI:State().previewHidden = nil
  if not scene then self:Hide() return end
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
  -- shown once the window has made room for it, fading in
  if not f:IsShown() then f:SetAlpha(0) end
  local function come()
    if P.current ~= section then return end
    if f:IsShown() and f:GetAlpha() >= 1 then return end
    f:Show()
    A:Tween(f, "alpha", f:GetAlpha() or 0, 1, A:Dur("windows", 0.18), function(x, v) x:SetAlpha(v) end)
  end
  if UI.Widen then UI:Widen(PW + 10, come) else come() end
end

function P:Hide()
  self.current = nil
  if self.frame then A:Stop(self.frame, "alpha") self.frame:Hide() end
  if UI.Widen then UI:Widen(0) end
end

-- Settings > Alerts: the celebration under the mouse in its list plays in
-- the preview at once (nil: back to the one picked)
function P:TryCelebration(v)
  self.tryExtra = v
end

-- any Settings list: the preview plays the option under the mouse (nil:
-- back to the saved one)
function P:Try(key, v)
  if v == nil then
    if self.try then self.try[key] = nil end
    return
  end
  self.try = self.try or {}
  self.try[key] = v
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
  local style = pref("bidStyle")
  local folded0 = style == "slim" or (pref("bidMinimized") and true or false)
  local confirm = pref("confirmPass")
  local auto = pref("bidAutoHide")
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
    local wish = pref("infoWish") ~= false
    w.sub:SetText("Neck" .. (wish and "  ·  |cff7bd88fon your wishlist|r" or ""))
    put(w.sub, w, 32, 37, 136, 10) w.sub:Show()
    y = 52
    if style ~= "compact" then
      for _, l in ipairs(w.info) do
        if pref(l.key) ~= false then put(l.tex, w, 7, y, l.width, 3) l.tex:Show() y = y + 7 end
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
  local snd = pref("bidSound")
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
-- Docking: a small screen, the dock, the bid window popping up in it
---------------------------------------------------------------------------
P.scenes.dock = { title = "Docking", period = 6 }
function P.scenes.dock:build(s)
  local screen = tex(s, 0.13, 0.16, 0.12, 1, "BACKGROUND")
  put(screen, s, 0, 0, SW, 170)
  self.screen = screen
  -- pfUI-ish panels at the bottom corners, a meter in the right one
  self.panels = {}
  for i = 1, 2 do
    local pnl = panel(s)
    pnl:SetBackdropColor(0.05, 0.05, 0.06, 0.9) pnl:SetBackdropBorderColor(0.25, 0.25, 0.27, 1)
    put(pnl, s, i == 1 and 4 or 136, 112, 100, 54)
    self.panels[i] = pnl
  end
  self.meter = {}
  for i = 1, 4 do
    local bar = tex(self.panels[2], ({ 0.78, 0.6, 0.4, 0.9 })[i], ({ 0.6, 0.3, 0.8, 0.5 })[i], ({ 0.4, 0.3, 0.9, 0.3 })[i], 0.85)
    put(bar, self.panels[2], 4, 6 + (i - 1) * 11, ({ 86, 70, 52, 34 })[i], 8)
    self.meter[i] = bar
  end
  -- your own spot
  self.spot = panel(s)
  self.spot:SetBackdropColor(0.1, 0.35, 0.8, 0.3) self.spot:SetBackdropBorderColor(0.4, 0.7, 1, 1)
  put(self.spot, s, 60, 40, 120, 60)
  -- the bid window
  local w = panel(s)
  w.title = mini(w, 8) w.title:SetPoint("TOPLEFT", w, "TOPLEFT", 4, -3)
  w.title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  w.fill = tex(w, 1, 0.82, 0)
  w.icon = tex(w, ITEMQ[1], ITEMQ[2], ITEMQ[3])
  w.btns = {}
  for i = 1, 5 do w.btns[i] = tex(w, SPEC[i][2], SPEC[i][3], SPEC[i][4], 0.8) end
  self.win = w
end
function P.scenes.dock:update(t)
  local s, w = self.frame, self.win
  local where = pref("bidDock") or "off"
  local share = tonumber(pref("bidDockSize")) or 1
  local top = pref("bidDockAlign") == "top"
  local dx, dy, dw, dh
  self.spot:Hide()
  if where == "right" then dx, dy, dw, dh = 136, 112, 100, 54
  elseif where == "left" then dx, dy, dw, dh = 4, 112, 100, 54
  end
  for i, pnl in ipairs(self.panels) do
    local on = (where == "right" and i == 2) or (where == "left" and i == 1)
    pnl:SetBackdropBorderColor(on and 1 or 0.25, on and 0.82 or 0.25, on and 0 or 0.27, 1)
  end
  -- the window: 130 x 70 floating, or a share of the dock's width
  local W, H = 130, 70
  local x, y
  if dx then
    local k = (dw * share - 2) / W
    W, H = W * k, H * k
    x = dx + (dw - W) / 2
    y = top and (dy + 1) or (dy + dh - H - 1)
  else
    x, y = (SW - W) / 2, 18
  end
  -- it pops up, stays, closes
  local a = ease(seg(t, 0.5, 0.5 + dur("bidflash", 0.3))) * (1 - seg(t, 5, 5 + dur("windows", 0.25)))
  if t < 0.5 then a = 0 end
  put(w, s, x, y, W, H)
  theme(w, "popup")
  w:SetAlpha(a)
  local k = W / 130
  w.title:SetAlpha(k > 0.55 and 1 or 0)
  put(w.icon, w, 6 * k, 16 * k, 14 * k, 14 * k)
  put(w.fill, w, 1, 12 * k, (W - 2) * (1 - seg(t, 0.5, 5)), math.max(1, 2 * k))
  for i, b in ipairs(w.btns) do put(b, w, (6 + (i - 1) * 24) * k, 50 * k, 21 * k, 12 * k) end
  if where == "off" then
    P:Caption("Not docked: it pops up where you dragged it.")
  else
    P:Caption(string.format("In pfUI's %s chat panel, over a meter if one is there: %d%% of its width, at its %s.",
      where, share * 100 + 0.5, top and "top" or "bottom"))
  end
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
-- a box cut at the stage's sides (frames don't clip what they hold)
local function clipped(region, parent, x, y, w, h)
  local l, r = math.max(0, x), math.min(SW, x + w)
  if r - l < 1 then region:Hide() return end
  put(region, parent, l, y, r - l, h)
  region:Show()
end
function P.scenes.colors:update(t)
  local s = self.frame
  for i, h in ipairs(self.hills) do
    local x = math.mod(t * (4 + i * 3), SW + 120) - 60
    clipped(h, s, x - 40 * i, SH - 40 - i * 18, 160, 40 + i * 18)
  end
  for i, c in ipairs(self.clouds) do
    local x = math.mod(t * (10 + i * 5) + i * 70, SW + 60) - 40
    clipped(c, s, x, 10 + i * 28, 40 + i * 6, 8)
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
    (pf and UI:IsDefaultColor("bg") and UI:IsDefaultColor("border")) and " With pfUI: pfUI's colours." or ""))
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
  local k = tonumber(pref("textSize")) or 1
  local rh = tonumber(pref("listRowH")) or 18
  local stripes = pref("listStripes")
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
  local locked = pref("bidLock")
  local p = A.ease.inout(seg(t, 2.6, 3.8)) * (1 - A.ease.inout(seg(t, 4.8, 5.6)))
  local x = 30 + (locked and 0 or p * 110)
  if locked and t >= 2.6 and t < 3.8 then x = x + math.sin(t * 50) * 2 end
  put(self.pop, s, x, 182, 76, 22)
  theme(self.pop, "popup")
  drive(self.cursor, s, t, { { 2.0, SW - 20, SH - 10 }, { 2.6, 66, 192, true }, { 3.8, locked and 176 or 176, 192 }, { 4.2, locked and 176 or 176, 192 } })
  P:Caption(string.format("%d px rows%s, text %d%%. %s", rh,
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
  -- (the accent's button colours, lighter toward the accent on hover)
  local at, abg, abd = sepgp_ui:Accent()
  b:SetBackdropColor(abg[1] + (0.04 + at[1] * 0.07) * hov, abg[2] + (0.04 + at[2] * 0.07) * hov, abg[3] + (0.04 + at[3] * 0.07) * hov, 1)
  b:SetBackdropBorderColor(abd[1], abd[2], abd[3], 1)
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
  local speed = ({ [1.6] = "slow", [1] = "normal", [0.6] = "fast" })[pref("speed")] or "normal"
  if not on then P:Caption("Animations are off: everything jumps into place.")
  elseif table.getn(kinds) == 0 then P:Caption("Every kind is off: everything jumps.")
  else P:Caption("Speed " .. speed .. ". Moving: " .. table.concat(kinds, ", ") .. ".") end
end

---------------------------------------------------------------------------
-- Alerts: toast, banner, minimap glow
---------------------------------------------------------------------------
P.scenes.alerts = { title = "Alerts", period = 9 }
local BANNER_K = 0.42
local SAMPLE = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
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
  -- the "You won" banner: a real one (fx.lua), made small: it plays on a
  -- stand-in "screen" the size of the stage
  local holder = CreateFrame("Frame", nil, s)
  holder:SetScale(BANNER_K)
  holder:SetWidth(SW / BANNER_K) holder:SetHeight(SH / BANNER_K)
  holder:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
  holder:SetFrameLevel((s:GetFrameLevel() or 1) + 10)
  self.holder = holder
  self.banner = sepgp_fx:NewBanner(holder)
  -- the minimap and our icon on it
  local map = tex(s, 0.2, 0.28, 0.2, 1, "BORDER") put(map, s, 196, 8, 38, 38)
  self.glow = tex(s, 1, 0.82, 0, 0, "ARTWORK") put(self.glow, s, 214, 34, 20, 20)
  self.glow:SetBlendMode("ADD")
  local icon = tex(s, 0.15, 0.35, 0.8, 1, "OVERLAY") put(icon, s, 218, 38, 12, 12)
  self.note = mini(s, 8, 0.48, 0.85, 0.56) put(self.note, s, 120, 36)
  self.note:SetText("(sound)")
end
function P.scenes.alerts:update(t)
  local s = self.frame
  -- toast: slides up into the window's corner, stays, fades
  local stay = math.min(pref("toastSeconds") or 4, 6) * 0.5
  local tin = dur("windows", 0.25)
  if pref("toasts") and t >= 0.6 and t < 0.6 + tin + stay + 0.3 then
    local p = ease(seg(t, 0.6, 0.6 + tin))
    put(self.toast, self.win, 46, 150 - 26 - 6 + (1 - p) * 10, 128, 20)
    self.toast:SetAlpha(p * (1 - seg(t, 0.6 + tin + stay, 0.6 + tin + stay + 0.3)))
    self.toast:Show()
  else
    self.toast:Hide()
  end
  -- banner: the real one in its style, played again on each loop (and at
  -- once when the style or confetti changes)
  local b = self.banner
  local style = pref("bannerStyle") or "classic"
  -- (P.tryExtra: the celebration under the mouse in its list, played at once)
  local trying = P.tryExtra
  -- a style or celebration under the mouse plays at once
  local now = trying or (P.try and P.try.bannerStyle ~= nil)
  local conf = (trying or pref("bannerConfetti")) and ((trying or pref("bannerExtra") or "confetti")
    .. (pref("bannerAmount") or "") .. tostring(pref("bannerExtraItem"))) or "none"
  if self.lastT and t < self.lastT then self.played = nil b:Hide() end
  self.lastT = t
  if not pref("banner") then
    b:Hide() self.played = nil
  elseif (t >= 3.4 or now) and (not self.played or self.played ~= style .. conf) then
    self.played = style .. conf
    sepgp_fx:Play(b, SAMPLE, "MS  ·  50 GP", style, { silent = true, extra = trying,
      seconds = now and 5 or math.max(0.5, 8.6 - t) })
  end
  if pref("banner") and pref("sound") and t >= 3.4 and t < 3.4 + 1.2 then self.note:Show() else self.note:Hide() end
  -- minimap icon: glows while something needs you
  self.glow:SetAlpha(pref("glow") and (0.35 + 0.3 * math.sin(t * 4)) or 0)
  local function extraName()
    for _, e in ipairs(sepgp_fx.EXTRAS) do if e[1] == pref("bannerExtra") then return e[2] end end
    return "Confetti"
  end
  local parts = {}
  if pref("toasts") then table.insert(parts, string.format("toasts (%d s)", pref("toastSeconds") or 4)) end
  if pref("banner") then
    local style = "Classic"
    for _, st in ipairs(sepgp_fx.BANNER_STYLES) do if st[1] == pref("bannerStyle") then style = st[2] end end
    table.insert(parts, string.format("the %s \"You won\" banner (%d s%s%s)", style, pref("bannerSeconds") or 6,
      pref("bannerConfetti") and (", " .. string.lower(extraName())) or "", pref("sound") and ", a sound" or ""))
  end
  if pref("glow") then table.insert(parts, "the minimap glow") end
  P:Caption(table.getn(parts) > 0 and ("Shown: " .. table.concat(parts, ", ") .. ".") or "All alerts are off.")
end

---------------------------------------------------------------------------
-- Rankings: live threat in a boss fight, recorded at the kill
---------------------------------------------------------------------------
P.scenes.rankings = { title = "Live threat", period = 10 }
-- the meter's rows: name, class colour, a tank
local THREAT = { { "Brannoc", 0.78, 0.61, 0.43, true }, { "Grumli", 0.96, 0.55, 0.73, true },
  { "Veyra", 0.25, 0.78, 0.92 }, { "Kael", 1, 0.96, 0.41 } }
function P.scenes.rankings:build(s)
  -- the boss
  local boss = mini(s, 9, 1, 0.82, 0, "LEFT") put(boss, s, 8, 8) boss:SetText("Princess Huhuran")
  self.hpBg = tex(s, 0.15, 0.03, 0.03, 1, "BORDER") put(self.hpBg, s, 8, 24, 224, 8)
  self.hp = tex(s, 0.75, 0.12, 0.12, 1) put(self.hp, s, 8, 24, 224, 8)
  -- the meter
  local w = panel(s)
  put(w, s, 6, 44, 228, 104)
  w:SetBackdropColor(0.05, 0.05, 0.06, 1) w:SetBackdropBorderColor(0.18, 0.18, 0.2, 1)
  local head = mini(w, 8, 1, 0.72, 0.3, "LEFT") put(head, w, 8, 5) head:SetText("THREAT")
  self.bars = {}
  for i, who in ipairs(THREAT) do
    local bg = tex(w, 1, 1, 1, 0.04, "BORDER") put(bg, w, 6, 20 + (i - 1) * 20, 216, 16)
    local bar = tex(w, who[2], who[3], who[4], 0.55) put(bar, w, 6, 20 + (i - 1) * 20, 10, 16)
    local name = mini(w, 9, 0.95, 0.95, 0.95, "LEFT") name:SetPoint("LEFT", bg, "LEFT", 4, 0)
    name:SetText(who[1] .. (who[5] and "  |cff999999(tank)|r" or ""))
    local pct = mini(w, 9, 0.95, 0.95, 0.95, "RIGHT") pct:SetPoint("RIGHT", bg, "RIGHT", -4, 0)
    self.bars[i] = { bar = bar, pct = pct }
  end
  -- what happens: aggro taken, the kill
  self.note = mini(s, 9, 1, 0.4, 0.4, "LEFT") put(self.note, s, 8, 156)
  -- the tank's tooltip on the Tanks page, after the kill
  local tip = panel(s)
  tip:SetBackdropColor(0.04, 0.04, 0.06, 0.97) tip:SetBackdropBorderColor(0.4, 0.6, 0.8, 1)
  put(tip, s, 6, 176, 228, 72)
  tip.a = mini(tip, 9, 1, 1, 1, "LEFT") put(tip.a, tip, 6, 6) tip.a:SetText("Brannoc")
  tip.b = mini(tip, 9, 0.27, 1, 0.27, "LEFT") put(tip.b, tip, 6, 20) tip.b:SetText("Tank score 74  ·  Deep Prot")
  tip.c = mini(tip, 8, 0.4, 0.8, 1, "LEFT") put(tip.c, tip, 6, 36) tip.c:SetWidth(216)
  tip.c:SetText("Live threat (from the server): 412 a second, 128% of the top other's  ·  others took the boss 1x")
  self.tip = tip
end
function P.scenes.rankings:update(t)
  local fight = seg(t, 0.3, 6)                 -- the fight, then the kill
  self.hp:SetWidth(math.max(1, 224 * (1 - fight)))
  -- threat climbs; the off-tank pulls ahead for a moment around 3 s
  local peak = 0
  local vals = {}
  for i, who in ipairs(THREAT) do
    local v = fight * (i == 1 and 1 or (i == 2 and 0.62 or (i == 3 and 0.78 or 0.55)))
    if i == 2 then v = v + 0.5 * math.max(0, 1 - math.abs(t - 3) / 0.6) * fight end
    vals[i] = v
    peak = math.max(peak, v)
  end
  for i, b in ipairs(self.bars) do
    local share = peak > 0 and vals[i] / peak or 0
    b.bar:SetWidth(math.max(1, 216 * share))
    b.pct:SetText(peak > 0 and (math.floor(share * 100 + 0.5) .. "%") or "")
  end
  if t >= 2.7 and t < 3.4 then
    self.note:SetTextColor(1, 0.4, 0.4) self.note:SetText("Grumli took the boss (counted)")
  elseif t >= 6 then
    self.note:SetTextColor(0.4, 1, 0.4) self.note:SetText("Killed: the threat goes to the guild")
  else
    self.note:SetText("")
  end
  local tp = seg(t, 6.6, 6.6 + dur("windows", 0.25))
  self.tip:SetAlpha(tp)
  if tp > 0 then self.tip:Show() else self.tip:Hide() end
  local LL = sepgp_livelog
  P:Caption(LL and LL.answered and "This server shares threat: your boss kills are recorded like this."
    or LL and LL.supported == false and "This server doesn't share threat: the tank score uses WrynnPost's estimate."
    or "Not checked yet: target a boss in a raid, and the addon asks the server for threat.")
end

---------------------------------------------------------------------------
-- Shared bits for the scenes below: a small window and its rows
---------------------------------------------------------------------------
local function win(s, x, y, w, h, title)
  local f = panel(s)
  put(f, s, x, y, w, h)
  f:SetBackdropColor(0.05, 0.05, 0.06, 1) f:SetBackdropBorderColor(0.22, 0.22, 0.25, 1)
  if title then
    f.title = mini(f, 8, 1, 0.82, 0, "LEFT") put(f.title, f, 6, 4) f.title:SetText(title)
  end
  return f
end
local function row(f, y, text, r, g, b)
  local fs = mini(f, 9, r or 0.93, g or 0.93, b or 0.93, "LEFT") put(fs, f, 8, y) fs:SetText(text)
  return fs
end
local function soundName(v)
  if not v or v == "off" then return "off" end
  for _, snd in ipairs(sepgp_fx and sepgp_fx.SOUNDS or {}) do if snd[1] == v then return snd[2] end end
  return tostring(v)
end

---------------------------------------------------------------------------
-- Sounds: when each one plays
---------------------------------------------------------------------------
P.scenes.sounds = { title = "Sounds", period = 9 }
function P.scenes.sounds:build(s)
  local w = win(s, 20, 30, 200, 90, "Bid window")
  w.item = row(w, 22, "|cffa335ee[Choker of the Firelord]|r")
  w.barBg = tex(w, 1, 1, 1, 0.06, "BORDER") put(w.barBg, w, 8, 44, 184, 8)
  w.bar = tex(w, 1, 0.82, 0) put(w.bar, w, 8, 44, 184, 8)
  w.secs = row(w, 60, "")
  self.w = w
  self.note = mini(s, 10, 0.48, 0.85, 0.56, "CENTER") put(self.note, s, 0, 140, SW)
  self.won = mini(s, 12, 1, 0.82, 0, "CENTER") put(self.won, s, 0, 190, SW) self.won:SetText("You won!")
end
function P.scenes.sounds:update(t)
  local w = self.w
  local open = t >= 0.5 and t < 6
  w:SetAlpha(open and 1 or 0.25)
  local left = math.max(0, 20 - (t - 0.5) * 3.6)
  w.bar:SetWidth(math.max(1, 184 * left / 20))
  local urgent = open and left <= 5
  w.bar:SetVertexColor(urgent and 1 or 1, urgent and 0.3 or 0.82, urgent and 0.3 or 0)
  w.secs:SetText(open and (math.floor(left + 0.5) .. " s left") or "")
  local bid, urg, winS = soundName(pref("bidSound")), soundName(pref("urgentSound")),
    (pref("banner") and pref("sound")) and soundName(pref("winSound")) or "off"
  local note = ""
  if t >= 0.5 and t < 1.6 and bid ~= "off" then note = "(" .. bid .. ")"
  elseif urgent and t < 6 and urg ~= "off" then note = "(" .. urg .. ")"
  elseif t >= 6.5 and t < 8 and winS ~= "off" then note = "(" .. winS .. ")" end
  self.note:SetText(note)
  self.won:SetAlpha(seg(t, 6.3, 6.6) * (1 - seg(t, 8.3, 8.8)))
  P:Caption(string.format("The bid window: %s. Last 5 seconds, if you haven't bid: %s. \"You won\": %s.", bid, urg, winS))
end

---------------------------------------------------------------------------
-- Loot: the master looter's loot window, giving an item out
---------------------------------------------------------------------------
P.scenes.loot = { title = "Loot", period = 9 }
local LOOT = { "|cffa335ee[Choker of the Firelord]|r", "|cffa335ee[Onslaught Girdle]|r", "|cff0070dd[Lava Core]|r" }
function P.scenes.loot:build(s)
  local w = win(s, 8, 8, 224, 84, "Loot")
  w.rows = {}
  for i, it in ipairs(LOOT) do
    w.rows[i] = { hl = tex(w, 1, 0.82, 0, 0, "BORDER"), text = row(w, 4 + i * 18, it) }
    put(w.rows[i].hl, w, 2, 2 + i * 18, 220, 16)
  end
  self.w = w
  local r = win(s, 8, 96, 224, 66, "Rolls")
  row(r, 20, "Brannoc   |cffff5959MS|r   PR 3.10")
  row(r, 38, "Grumli    |cffffab33FLEX|r PR 2.40")
  self.r = r
  self.roles = mini(s, 8, 0.7, 0.7, 0.7, "LEFT") put(self.roles, s, 10, 168) self.roles:SetText("D/E: Kael  ·  Bank: Mirelle")
  self.menu = win(s, 120, 40, 104, 40)
  self.menu.text = row(self.menu, 6, "")
  self.menu.text2 = row(self.menu, 22, "|cff999999Grumli|r")
  self.cursor = cursor(s)
end
function P.scenes.loot:update(t)
  local s, w = self.frame, self.w
  local mode = pref("awardMode") or "give"
  local attach = pref("rollAttach")
  put(self.r, s, attach and 8 or 30, attach and 96 or 104)
  self.roles:SetAlpha(pref("lootRoles") and 1 or 0)
  local given = t >= 4
  w.rows[1].hl:SetAlpha((t >= 2 and t < 4) and 0.15 or 0)
  w.rows[1].text:SetAlpha(given and 0.3 or 1)
  local menuOn = mode == "give" and t >= 2.6 and t < 4
  self.menu.text:SetText("Brannoc")
  if menuOn then self.menu:Show() else self.menu:Hide() end
  if mode == "give" then
    drive(self.cursor, s, t, { { 1.4, 200, 150 }, { 2.2, 60, 30, true }, { 3.2, 150, 50, true }, { 3.8, 150, 50 } })
  else
    drive(self.cursor, s, t, { { 1.4, 200, 150 }, { 2.2, 60, 30, true }, { 3.8, 60, 30, true } })
  end
  P:Caption((mode == "give" and "Click an item, pick who from the menu." or "Click an item: it goes to the top roll.")
    .. (attach and " The roll window sits under the loot window." or ""))
end

---------------------------------------------------------------------------
-- Calendar: a soft-reserve sheet
---------------------------------------------------------------------------
P.scenes.calendar = { title = "Soft-reserves", period = 8 }
local SR = { { "|cffa335ee[Choker of the Firelord]|r", "Brannoc, Veyra" }, { "|cffa335ee[Onslaught Girdle]|r", "Grumli" },
  { "|cffa335ee[Core Hound Tooth]|r", "Kael" } }
function P.scenes.calendar:build(s)
  local w = win(s, 8, 8, 224, 150, "Molten Core  ·  soft-reserves")
  w.rows = {}
  for i, e in ipairs(SR) do
    local y = 20 + (i - 1) * 40
    local ic = tex(w, 0.5, 0.3, 0.7, 1) put(ic, w, 8, y + 2, 14, 14)
    local it = mini(w, 9, 1, 1, 1, "LEFT") put(it, w, 26, y + 3) it:SetText(e[1])
    local who = mini(w, 8, 0.7, 0.7, 0.7, "LEFT") put(who, w, 26, y + 18) who:SetText(e[2])
    w.rows[i] = { ic = ic, it = it, who = who }
  end
  w.lock = mini(w, 8, 1, 0.4, 0.4, "RIGHT") w.lock:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, -4) w.lock:SetText("Locked")
  self.w = w
  self.toast = win(s, 8, 170, 224, 40)
  self.toast.text = row(self.toast, 6, "You haven't soft-reserved yet.")
  self.toast.text2 = row(self.toast, 21, "|cffffd100Choose items|r", 1, 0.82, 0)
end
function P.scenes.calendar:update(t)
  local w = self.w
  for _, r in ipairs(w.rows) do
    if pref("calIcons") then r.ic:Show() put(r.it, w, 26, 0) else r.ic:Hide() end
    r.who:SetAlpha(pref("calReserved") and 1 or 0)
  end
  for i, r in ipairs(w.rows) do
    local y = 20 + (i - 1) * 40
    put(r.it, w, pref("calIcons") and 26 or 8, y + 3) put(r.who, w, pref("calIcons") and 26 or 8, y + 18)
  end
  local lockOn = pref("srAutoLock") and t >= 5
  w.lock:SetAlpha(lockOn and seg(t, 5, 5.3) or 0)
  local remind = pref("srRemind") and t >= 1 and t < 4.5
  if remind then self.toast:Show() self.toast:SetAlpha(seg(t, 1, 1.3)) else self.toast:Hide() end
  P:Caption((pref("srRemind") and "A reminder in a raid when you haven't reserved. " or "")
    .. (pref("calReserved") and "Who reserved what, under each item. " or "")
    .. (pref("srAutoLock") and "The sheet locks at the first pull." or ""))
end

---------------------------------------------------------------------------
-- Share: settings copied to another character, or as text
---------------------------------------------------------------------------
P.scenes.share = { title = "Share", period = 7 }
function P.scenes.share:build(s)
  self.a = win(s, 8, 20, 96, 60, "Brannoc") row(self.a, 22, "Your settings", 0.7, 0.7, 0.7)
  self.b = win(s, 136, 20, 96, 60, "Grumli") self.b.got = row(self.b, 22, "", 0.4, 1, 0.4)
  self.dots = {}
  for i = 1, 4 do self.dots[i] = tex(s, 1, 0.82, 0, 1) self.dots[i]:SetWidth(5) self.dots[i]:SetHeight(5) end
  self.box = win(s, 8, 120, 224, 26)
  self.box.text = row(self.box, 7, "", 0.85, 0.85, 0.85)
  self.lbl = mini(s, 8, 0.7, 0.7, 0.7, "LEFT") put(self.lbl, s, 8, 106) self.lbl:SetText("As text, for a guildie:")
end
function P.scenes.share:update(t)
  local s = self.frame
  for i, d in ipairs(self.dots) do
    local p = seg(t, 0.6 + i * 0.25, 1.6 + i * 0.25)
    if p > 0 and p < 1 then put(d, s, 104 + 30 * p, 48) d:Show() else d:Hide() end
  end
  self.b.got:SetText(t >= 2.6 and "Copied" or "")
  local code = "BoWEPGP:5:toasts=1,banner=1,textSize=1.0,listRowH=18,..."
  local n = math.floor(seg(t, 3.5, 5.5) * string.len(code))
  self.box.text:SetText(string.sub(code, 1, n))
  P:Caption("Copy another character's settings, or Export them as text and Import someone else's.")
end

---------------------------------------------------------------------------
-- Raid tools: inviting the sign-ups
---------------------------------------------------------------------------
P.scenes.raidtools = { title = "Inviting sign-ups", period = 9 }
local SIGNUPS = { { "Brannoc", "Accepted" }, { "Grumli", "Accepted" }, { "Veyra", "Late" }, { "Kael", "Maybe" },
  { "Mirelle", "Accepted", true } }
function P.scenes.raidtools:build(s)
  local w = win(s, 8, 8, 224, 120, "Sign-ups")
  w.rows = {}
  for i, e in ipairs(SIGNUPS) do
    local name = row(w, 6 + i * 20, e[1] .. "  |cff999999" .. e[2] .. (e[3] and ", offline" or "") .. "|r")
    local st = mini(w, 9, 0.4, 1, 0.4, "RIGHT") st:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -(6 + i * 20))
    w.rows[i] = { name = name, st = st }
  end
  self.w = w
  self.wh = win(s, 8, 140, 224, 40)
  self.wh.text = row(self.wh, 6, "|cffff80ffTo Veyra: there's room in the raid. Want an invite? Reply \"inv\".|r")
  self.wh.text:SetWidth(208)
end
function P.scenes.raidtools:update(t)
  local w = self.w
  local whisper, offline = pref("inviteWhisper"), pref("inviteOffline")
  for i, e in ipairs(SIGNUPS) do
    local st = ""
    if e[2] == "Accepted" and not e[3] and t >= 0.5 + i * 0.4 then st = "Invited"
    elseif e[3] and offline and t >= 6 then st = "Logged in: invited"
    elseif e[3] then st = "|cff999999Offline|r"
    elseif e[2] ~= "Accepted" and whisper and t >= 3 then st = "|cffff80ffWhispered|r" end
    w.rows[i].st:SetText(st)
  end
  local wOn = whisper and t >= 3 and t < 5.5
  if wOn then self.wh:Show() self.wh:SetAlpha(seg(t, 3, 3.3)) else self.wh:Hide() end
  P:Caption("Invite sign-ups invites who accepted."
    .. (whisper and " Late and Maybe get a whisper when there's room." or "")
    .. (offline and " Offline sign-ups get invited when they log in." or ""))
end
