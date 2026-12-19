-- kit.lua
-- One pattern for every page (5.8.31): the pieces each page is built from,
-- top to bottom, and how they move.
--   K.head     the page's icon, title and one grey line; Find on the right
--   K.seg      a joined switch for a page's views (Items / Requests / ...):
--              its gold fill stretches across to the one picked
--   K.bar      the filters, above the list, ending with "..." (the page's
--              rare actions; officers' under their own heading; red ones
--              ask "Sure?" in place)
--   K.strip    what's selected on the left, its boxes, and one main button
--   K.primary  the main button: filled with the accent colour, the text
--              dark or white (whichever reads), a shine when it becomes
--              usable, a flash when it has done its job
--   K.armed    a button that asks "Sure? Click again" before it acts
--   K.count    a number that counts to its new value
-- Everything fits its width: gaps close, then menus give up room, then
-- text gets smaller and is cut short; nothing runs into anything else (a
-- bigger Text Size or a wider pfUI font included).
-- Motion goes through anim.lua (Settings > Animations), so it is off when
-- animations are off or the frame rate is low.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local A = sepgp_anim
local K = UI.kit
local text, flat, button = K.text, K.flat, K.button
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TEX = "Interface\\AddOns\\BoW-EPGP\\Textures\\"

---------------------------------------------------------------------------
-- Easing: a soft overshoot for things that land (a switch, a menu)
---------------------------------------------------------------------------
A.ease.back = function(t)
  local s = 1.25
  t = t - 1
  return 1 + (s + 1) * t * t * t + s * t * t
end
-- quick to start, long to settle
A.ease.expo = function(t)
  if t >= 1 then return 1 end
  return 1 - math.pow(2, -10 * t)
end

---------------------------------------------------------------------------
-- Colours
---------------------------------------------------------------------------
local function lum(c)
  local function ch(v) if v <= 0.03928 then return v / 12.92 end return math.pow((v + 0.055) / 1.055, 2.4) end
  return 0.2126 * ch(c[1]) + 0.7152 * ch(c[2]) + 0.0722 * ch(c[3])
end
-- the text on a fill of colour c: dark, or white where dark won't read
-- (the Shaman blue)
function UI.TextOn(c)
  local l = lum(c)
  local dark = (l + 0.05) / (0.0072 + 0.05)
  local white = 1.05 / (l + 0.05)
  if white > dark then return { 1, 1, 1 } end
  return { 0.08, 0.07, 0.05 }
end
local function lighten(c, k)
  return { math.min(1, c[1] + (1 - c[1]) * k), math.min(1, c[2] + (1 - c[2]) * k), math.min(1, c[3] + (1 - c[3]) * k) }
end
local function darken(c, k) return { c[1] * (1 - k), c[2] * (1 - k), c[3] * (1 - k) } end
K.lighten, K.darken = lighten, darken

local function vis(o, on) if not o then return end if on then o:Show() else o:Hide() end end
K.vis = vis
local function sw(fs) return (fs and fs.GetStringWidth and fs:GetStringWidth()) or 0 end
local function wid(o) return (o and o.GetWidth and o:GetWidth()) or 0 end

-- a small grey label in capitals (the bar's SHOW, WHERE)
function K.lbl(parent, s)
  local fs = text(parent, "GameFontDisableSmall", 0.55, 0.55, 0.55)
  fs:SetText(string.upper(s or ""))
  -- the Blizzard look: a gold heading, as the game's category lists
  if sepgp_ui.Blizz() then fs:SetFontObject(GameFontNormalSmall) fs:SetTextColor(1, 0.82, 0) fs:SetText(s or "") end
  fs.kitLabel = true
  return fs
end

---------------------------------------------------------------------------
-- The shine: a soft light that sweeps across a button
---------------------------------------------------------------------------
local function shine(b, strength)
  if not A:On("hover") then return end
  local s = b.kitShine
  if not s then
    s = b:CreateTexture(nil, "OVERLAY")
    s:SetTexture(WHITE)
    s:SetBlendMode("ADD")
    s:SetGradientAlpha("HORIZONTAL", 1, 1, 1, 0, 1, 1, 1, 0.5)
    b.kitShine = s
    local s2 = b:CreateTexture(nil, "OVERLAY")
    s2:SetTexture(WHITE)
    s2:SetBlendMode("ADD")
    s2:SetGradientAlpha("HORIZONTAL", 1, 1, 1, 0.5, 1, 1, 1, 0)
    b.kitShine2 = s2
  end
  local s2 = b.kitShine2
  local w = math.max(20, wid(b))
  local band = math.min(26, w / 3)
  s:Show() s2:Show()
  A:Tween(b, "shine", -band * 2, w, A:Dur("hover", 0.55), function(o, x)
    -- the band, kept inside the button
    local l1, r1 = math.max(0, x), math.min(w, x + band)
    local l2, r2 = math.max(0, x + band), math.min(w, x + band * 2)
    local a = strength or 1
    if r1 > l1 then
      s:ClearAllPoints()
      s:SetPoint("TOPLEFT", o, "TOPLEFT", l1, -1) s:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", l1, 1)
      s:SetWidth(r1 - l1) s:SetAlpha(a) s:Show()
    else s:Hide() end
    if r2 > l2 then
      s2:ClearAllPoints()
      s2:SetPoint("TOPLEFT", o, "TOPLEFT", l2, -1) s2:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", l2, 1)
      s2:SetWidth(r2 - l2) s2:SetAlpha(a) s2:Show()
    else s2:Hide() end
  end, function() s:Hide() s2:Hide() end, A.ease.inout)
end
K.shine = shine

-- a flash: the whole button lights up and fades, the label pops
local function flash(b)
  if not A:On("press") then return end
  local f = b.kitFlash
  if not f then
    f = b:CreateTexture(nil, "OVERLAY")
    f:SetTexture(WHITE)
    f:SetBlendMode("ADD")
    f:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    f:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.kitFlash = f
  end
  f:Show()
  A:Tween(f, "flash", 0.55, 0, A:Dur("press", 0.45), function(o, v) o:SetAlpha(v) end, function(o) o:Hide() end, A.ease.out)
  shine(b, 0.8)
end
K.flash = flash

---------------------------------------------------------------------------
-- The main button
---------------------------------------------------------------------------
local primaries = {}
local function paintPrimary(b)
  local t = UI:Accent()
  local on = b.enabledState ~= false
  -- a warm dark fill in the accent, its text in the accent (black text
  -- on a bright fill read badly); off: dimmer all round
  local fill = on and { t[1] * 0.3, t[2] * 0.3, t[3] * 0.3 } or { t[1] * 0.13, t[2] * 0.13, t[3] * 0.13 }
  b.bgColor = fill
  b.curBg = nil
  A:Stop(b, "bg")
  b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
  local edge = on and { t[1] * 0.85, t[2] * 0.85, t[3] * 0.85 } or { t[1] * 0.35, t[2] * 0.35, t[3] * 0.35 }
  b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
  local tc = on and lighten(t, 0.15) or { t[1] * 0.5, t[2] * 0.5, t[3] * 0.5 }
  b.label:SetTextColor(tc[1], tc[2], tc[3])
  b.label:SetAlpha(1)
end
function K.primary(parent, label, onClick)
  local b = button(parent, label, onClick)
  b.accentLabel = nil
  b.primary = true
  b:SetHeight(22)
  -- a little more room around its text than a plain button
  local set = b.SetLabel
  function b:SetLabel(t)
    set(self, t)
    if not self.fixedWidth then
      self:SetWidth(math.max(56, sw(self.label) + 24))
      self.fixedWidth = nil
    end
  end
  local en = b.SetEnabledState
  function b:SetEnabledState(on)
    on = on and true or false
    local was = self.enabledState
    en(self, on)
    paintPrimary(self)
    -- it just became usable: a shine across it
    if on and was == false and self:IsVisible() then shine(self) end
  end
  -- hover: a little brighter; the light follows the colour
  b:SetScript("OnEnter", function()
    if this.enabledState == false then return end
    UI.FadeBg(this, lighten(this.bgColor, 0.18), 0.12)
  end)
  b.Flash = flash
  primaries[b] = true
  b:SetLabel(label)
  paintPrimary(b)
  return b
end
-- (the accent can change in Settings)
local applyAccent = UI.ApplyAccent
function UI:ApplyAccent()
  applyAccent(self)
  for b in pairs(primaries) do paintPrimary(b) end
  if UI.kitSegs then for s in pairs(UI.kitSegs) do s:Paint(true) end end
end

---------------------------------------------------------------------------
-- K.after(seconds, fn): a small timer (it sleeps while nothing waits)
---------------------------------------------------------------------------
local waits = {}
local clock = CreateFrame("Frame")
clock:Hide()
clock:SetScript("OnUpdate", function()
  local now, i = GetTime(), 1
  while i <= table.getn(waits) do
    local w = waits[i]
    if now >= w.at then table.remove(waits, i) w.fn() else i = i + 1 end
  end
  if table.getn(waits) == 0 then this:Hide() end
end)
function K.after(sec, fn)
  table.insert(waits, { at = GetTime() + sec, fn = fn })
  clock:Show()
end

---------------------------------------------------------------------------
-- "Sure? Click again": a button that asks before it acts. A thin bar
-- under its label runs out; when it has, the button is as it was.
---------------------------------------------------------------------------
local SURE = 3
function K.armed(b, onConfirm, sure)
  sure = sure or "Sure? Click Again"
  local bar = b:CreateTexture(nil, "OVERLAY")
  bar:SetTexture(WHITE)
  bar:SetVertexColor(1, 0.45, 0.45, 0.9)
  bar:SetHeight(2)
  bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
  bar:Hide()
  local function disarm(o)
    if not o.armedAt then return end
    o.armedAt = nil
    A:Stop(bar, "sure")
    bar:Hide()
    o:SetLabel(o.restLabel or "")
    if o.primary then paintPrimary(o) elseif o.restColor then o.label:SetTextColor(o.restColor[1], o.restColor[2], o.restColor[3]) end
  end
  b.Disarm = disarm
  b:SetScript("OnClick", function()
    if this.enabledState == false then return end
    if this.armedAt and GetTime() - this.armedAt < SURE then
      disarm(this)
      onConfirm(this)
      return
    end
    this.armedAt = GetTime()
    this.restLabel = this.label:GetText()
    local r, g, bl = this.label:GetTextColor()
    this.restColor = { r or 1, g or 1, bl or 1 }
    this:SetLabel(sure)
    this.label:SetTextColor(1, 0.45, 0.45)
    if this.primary then this:SetBackdropColor(0.3, 0.08, 0.08, 1) this.bgColor = { 0.3, 0.08, 0.08 } end
    bar:Show()
    local w = wid(this) - 2
    local me, at = this, this.armedAt
    bar:SetWidth(w)
    if A:On("press") then
      A:Tween(bar, "sure", w, 1, SURE, function(o, v) o:SetWidth(math.max(1, v)) end, nil, A.ease.linear)
    end
    -- (the time counts with animations off too)
    K.after(SURE, function() if me.armedAt == at then disarm(me) end end)
  end)
  return b
end

---------------------------------------------------------------------------
-- A number that counts to its new value: fs:SetText(fmt(v)) every frame
---------------------------------------------------------------------------
function K.count(fs, to, fmt)
  fmt = fmt or function(v) return tostring(v) end
  local from = fs.kitCount
  fs.kitCount = to
  if not from or from == to or not A:On("changes") then
    A:Stop(fs, "count")
    fs:SetText(fmt(to))
    return
  end
  A:Tween(fs, "count", from, to, A:Dur("changes", 0.45), function(o, v)
    o:SetText(fmt(math.floor(v + (to > from and 0.5 or 0.49))))
  end, function(o) o:SetText(fmt(to)) end, A.ease.out)
end

---------------------------------------------------------------------------
-- The head: icon, title, a grey line; Find on the right
---------------------------------------------------------------------------
function K.head(parent, icon, title)
  local h = CreateFrame("Frame", nil, parent)
  h.kitStatic = true
  h:SetHeight(34)
  h:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
  h:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  local box = CreateFrame("Frame", nil, h)
  box:SetWidth(34) box:SetHeight(34)
  box:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
  flat(box, 0, 0, 0, 0.8, 0.42, 0.35, 0.12)
  local ic = box:CreateTexture(nil, "ARTWORK")
  ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ic:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2)
  ic:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
  local t = UI.AccentText(text(h, "GameFontNormalLarge", 1, 0.82, 0, "LEFT"))
  t:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, -1)
  local sub = text(h, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  -- (a sentence: as written, not in Title Case)
  sub.SetText = nil
  sub:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, -21)
  sub:SetPoint("RIGHT", h, "RIGHT", -4, 0)
  sub:SetHeight(12)
  -- the Blizzard look: the icon in the game's action-button slot
  if UI.Blizz() then UI.BlizzSlot(box, ic, 30) end
  h.box, h.icon, h.title, h.sub = box, ic, t, sub
  function h:Set(tt, s, i)
    if i then
      local path = string.find(i, "\\", 1, true) and i or ("Interface\\Icons\\" .. i)
      if self.iconPath ~= path then
        self.iconPath = path
        self.icon:SetTexture(path)
        -- a new page's icon settles in
        if A:On("tabs") and self:IsVisible() then
          A:Tween(self.icon, "pop", 0.55, 1, A:Dur("tabs", 0.3), function(o, v) o:SetAlpha(v) end, nil, A.ease.out)
        end
      end
    end
    if tt then self.title:SetText(tt) end
    if s then
      if self.subText ~= s then
        local first = self.subText == nil
        self.subText = s
        self.sub:SetText(s)
        UI.FitText(self.sub)
        if not first and A:On("tabs") then
          A:Tween(self.sub, "fade", 0.25, 1, A:Dur("tabs", 0.25), function(o, v) o:SetAlpha(v) end, nil, A.ease.out)
        end
      end
    end
    self:Fit()
  end
  -- what sits on the head line (the views, Find) leaves the grey line room
  function h:Fit()
    local right = self.rightmost
    self.sub:ClearAllPoints()
    self.sub:SetPoint("TOPLEFT", self.box, "TOPRIGHT", 10, -21)
    -- (the views sit on the title's row: the line runs under them)
    if self.seg and self.seg:IsShown() then
      self.sub:ClearAllPoints()
      self.sub:SetPoint("TOPLEFT", self.box, "TOPRIGHT", 10, -23)
    end
    if right and right:IsShown() then
      self.sub:SetPoint("RIGHT", right, "LEFT", -12, 0)
    else
      self.sub:SetPoint("RIGHT", self, "RIGHT", -4, 0)
    end
    UI.FitText(self.sub)
  end
  if title or icon then h:Set(title, nil, icon) end
  return h
end

-- Find, on the head's right: onChange() as you type
function K.find(h, width, onChange, label)
  local box = K.editbox(h, width or 140, onChange)
  -- (on the title's row, level with the views' switch)
  box:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, 2)
  local l = text(h, "GameFontNormalSmall", 0.7, 0.7, 0.7)
  l:SetText(label or "Find")
  l:SetPoint("RIGHT", box, "LEFT", -6, 0)
  h.find, h.findLabel, h.rightmost = box, l, l
  return box
end

-- the views, on the head line after the title (or anywhere: parent, point)
function K.headSeg(h, items, onPick)
  local s = K.seg(h, items, onPick, 22)
  h.seg = s
  s.head = h
  function s:Place()
    self:ClearAllPoints()
    -- (the Blizzard look: standing on its list, as the Friends list's tabs)
    -- (on a list: its box's edge under them; free: a ledge of their own)
    if self.dockTo then self:NoGround() else self:Ground() end
    if self.dockTo then
      -- (clear of the column heads' own tabs, which stand 3 above the list)
      self:SetPoint("BOTTOMLEFT", self.dockTo, "TOPLEFT", 8, 10)
      if self.SetFrameLevel and self.dockTo.GetFrameLevel then self:SetFrameLevel((self.dockTo:GetFrameLevel() or 1) + 2) end
      h:Fit()
      return
    end
    local tw = math.max(sw(h.title), 60)
    -- (the Blizzard look: the game's tabs reach below their button; up a
    -- little, their ledge clear of the line under the title)
    self:SetPoint("TOPLEFT", h.box, "TOPRIGHT", 10 + tw + 12, UI.Blizz() and 9 or 2)
    h:Fit()
  end
  s:Place()
  return s
end

---------------------------------------------------------------------------
-- The joined switch. items: { { key, label }, ... }. onPick(key).
-- s:Set(key) moves the fill there; s:SetText(key, label); s:Only(key, on)
-- hides or shows one (an officer's view).
---------------------------------------------------------------------------
UI.kitSegs = {}
function K.seg(parent, items, onPick, height)
  local s = CreateFrame("Frame", nil, parent)
  height = height or 24
  s:SetHeight(height)
  flat(s, 0.06, 0.06, 0.07, 1, 0.42, 0.35, 0.12)
  local fill = s:CreateTexture(nil, "BORDER")
  fill:SetTexture(WHITE)
  -- the Blizzard look: the game's small tabs, no box of our own
  local blz = UI.Blizz()
  if blz then
    UI.NoDepth(s)
    s.SetBackdropColor, s.SetBackdropBorderColor = nil, nil
    s:SetBackdrop(nil)
    s.SetBackdropColor, s.SetBackdropBorderColor = function() end, function() end
  end
  -- (the Blizzard look: a solid gold bar, lighter at the top, under the
  -- game's highlight glow)
  local shine
  if blz then
    shine = s:CreateTexture(nil, "ARTWORK")
    shine:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    shine:SetBlendMode("ADD")
    shine:SetVertexColor(1, 0.82, 0, 0.6)
    shine:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    shine:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
  end
  -- (the Blizzard look: a free-standing row of tabs stands on a ledge,
  -- a grey metal line under their feet; tabs on a panel's top hide it)
  if blz then
    local ground = s:CreateTexture(nil, "BACKGROUND")
    ground:SetTexture(WHITE)
    ground:SetVertexColor(0.45, 0.45, 0.45, 1)
    ground:SetHeight(2)
    ground:SetPoint("TOPLEFT", s, "BOTTOMLEFT", -4, -2)
    ground:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 4, -2)
    local shade = s:CreateTexture(nil, "BACKGROUND")
    shade:SetTexture(0, 0, 0, 0.6)
    shade:SetHeight(2)
    shade:SetPoint("TOPLEFT", ground, "BOTTOMLEFT", 0, 0)
    shade:SetPoint("TOPRIGHT", ground, "BOTTOMRIGHT", 0, 0)
    s.ground, s.groundShade = ground, shade
    function s:NoGround() ground:Hide() shade:Hide() end
    function s:Ground() ground:Show() shade:Show() end
  else
    function s:NoGround() end
    function s:Ground() end
  end
  local glow = s:CreateTexture(nil, "BORDER")
  glow:SetTexture(WHITE)
  glow:SetBlendMode("ADD")
  glow:SetGradientAlpha("VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.07)
  s.fill, s.glow = fill, glow
  s.btns, s.order, s.hidden = {}, {}, {}
  for i, it in ipairs(items) do
    local key = it[1]
    local b = CreateFrame("Button", nil, s)
    b:SetHeight(height)
    local fs = UI.TitleText(text(b, height >= 24 and "GameFontHighlight" or "GameFontHighlightSmall", 0.8, 0.8, 0.8))
    fs:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label, b.key = fs, key
    -- (the Blizzard look: the auction house's filter buttons, as the side
    -- menus; the picked one on the gold bar)
    if blz then UI.BlizzToggle(b) end
    function b:SetEnabledState(on)
      on = on and true or false
      self.enabledState = on
      if on then self:Enable() self.label:SetAlpha(1) else self:Disable() self.label:SetAlpha(0.4) end
    end
    b:SetScript("OnClick", function()
      if this.enabledState == false then return end
      if s.current == this.key and not s.repick then return end
      UI.kitReveal = GetTime()
      s:Set(this.key)
      if onPick then onPick(this.key) end
    end)
    b:SetScript("OnEnter", function()
      if s.current ~= this.key then this.label:SetTextColor(1, 1, 1) end
      if this.tip then
        GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
        GameTooltip:SetText(this.tip, 1, 1, 1, 1, 1)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() s:Paint(true) GameTooltip:Hide() end)
    b:SetScript("OnMouseDown", function() UI.Press(this, true) end)
    b:SetScript("OnMouseUp", function() UI.Press(this, false) end)
    local div = s:CreateTexture(nil, "ARTWORK")
    div:SetTexture(WHITE)
    div:SetVertexColor(0.42, 0.35, 0.12, 0.8)
    div:SetWidth(1)
    b.div = div
    s.btns[key] = b
    table.insert(s.order, key)
    fs:SetText(it[2])
  end
  UI.kitSegs[s] = true
  -- widths from the labels; the dividers between
  function s:Layout()
    local x, prev = 0, nil
    for _, key in ipairs(self.order) do
      local b = self.btns[key]
      if self.hidden[key] then
        b:Hide() b.div:Hide()
      else
        b:Show()
        local w = math.floor(sw(b.label) + ((self:GetHeight() or 0) >= 24 and 32 or 26))
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
        b.x, b.w = x, w
        if prev then
          b.div:ClearAllPoints()
          b.div:SetPoint("TOPLEFT", self, "TOPLEFT", x, -3)
          b.div:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", x, 3)
          b.div:Show()
        else
          b.div:Hide()
        end
        x = x + w + (blz and 2 or 0)
        prev = b
      end
    end
    self:SetWidth(math.max(1, x))
    self:Paint(true)
  end
  local function put(o, v)
    o.at = v
    fill:ClearAllPoints()
    -- (the Blizzard look: inside the box's border, not over it)
    local e = blz and 4 or 1
    fill:SetPoint("TOPLEFT", o, "TOPLEFT", v[1] + e, -e)
    fill:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", v[1] + e, e)
    fill:SetWidth(math.max(1, v[2] - v[1] - 2 * e))
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
  end
  -- the fill: its two edges move on their own, the leading one first, so
  -- it stretches toward the one picked and catches up (with a little give)
  function s:Paint(instant)
    -- the Blizzard look: the game's tabs, the picked one active
    if blz then
      fill:Hide() glow:Hide() if shine then shine:Hide() end
      for key, b in pairs(self.btns) do b.div:Hide() b:SetTabActive(key == self.current) end
      return
    end
    local t, bg, bd = UI:Accent()
    local fc = { bg[1] * 1.25 + 0.02, bg[2] * 1.25 + 0.02, bg[3] * 1.25 + 0.02 }
    if blz then fc = { 1, 0.82, 0 } glow:Hide() end
    if blz then
      fill:SetGradientAlpha("VERTICAL", 0.36, 0.26, 0.02, 1, 0.62, 0.47, 0.08, 1)
    else
      fill:SetVertexColor(fc[1], fc[2], fc[3], 1)
    end
    self:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
    for _, b in pairs(self.btns) do b.div:SetVertexColor(bd[1], bd[2], bd[3], 0.8) end
    for key, b in pairs(self.btns) do
      if blz then
        if key == self.current then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(1, 0.82, 0) end
      elseif key == self.current then b.label:SetTextColor(t[1], t[2], t[3]) else b.label:SetTextColor(0.78, 0.78, 0.78) end
    end
    local b = self.current and self.btns[self.current]
    if not (b and b.x) then fill:Hide() glow:Hide() if shine then shine:Hide() end return end
    if shine then shine:Show() end
    fill:Show() if blz then glow:Hide() else glow:Show() end
    local to = { b.x, b.x + b.w }
    -- (already sliding to this very spot: a repaint lets it finish; a hover
    -- ending, a refresh or a re-layout mid-slide used to snap it there)
    local sliding = A:Busy(self, "left") or A:Busy(self, "right")
    if sliding and self.to and self.to[1] == to[1] and self.to[2] == to[2] and self:IsVisible() then return end
    self.to = to
    if instant or not self.at or not self:IsVisible() or not A:On("tabs") then
      A:Stop(self, "left") A:Stop(self, "right")
      self.L, self.R = to[1], to[2]
      put(self, to)
      return
    end
    local goingRight = to[1] > (self.L or to[1])
    local fast, slow = A:Dur("tabs", 0.2), A:Dur("tabs", 0.34)
    local me = self
    local function edge(key, from, target, d, ease)
      A:Tween(me, key, from, target, d, function(o, v)
        if key == "left" then o.L = v else o.R = v end
        put(o, { o.L or v, o.R or v })
      end, nil, ease)
    end
    edge("left", self.L or to[1], to[1], goingRight and slow or fast, goingRight and A.ease.back or A.ease.out)
    edge("right", self.R or to[2], to[2], goingRight and fast or slow, goingRight and A.ease.out or A.ease.back)
  end
  function s:Set(key, instant)
    if self.btns[key] == nil then return end
    self.current = key
    self:Paint(instant)
  end
  function s:SetText(key, label)
    local b = self.btns[key]
    if not b or b.label:GetText() == label then return end
    b.label:SetText(label)
    self:Layout()
  end
  function s:Only(key, on)
    on = on and true or false
    if (not self.hidden[key]) == on then return end
    self.hidden[key] = (not on) or nil
    self:Layout()
  end
  function s:SetTip(key, tip) if self.btns[key] then self.btns[key].tip = tip end end
  s:SetScript("OnShow", function() this:Paint(true) end)
  s:Layout()
  return s
end

---------------------------------------------------------------------------
-- The bar: the filters, left to right, and "..." at its right end.
-- bar:Set({ widget, ... }) places them; a widget's .gap is the room before
-- it (default 8). bar:Actions(fn): fn() -> the "..." items:
--   { text=, func=, officer=true, danger=true (red, asks first) }
---------------------------------------------------------------------------
-- the Blizzard look: a frame's box taken away (its colour calls do nothing)
function K.unbox(f)
  local nopf = function() end
  UI.NoDepth(f)
  f.SetBackdropColor, f.SetBackdropBorderColor = nil, nil
  f:SetBackdrop(nil)
  f.SetBackdropColor, f.SetBackdropBorderColor = nopf, nopf
end
-- "..." on the game's red button: a little wider, the dots (which sit on
-- the text's baseline) raised to its middle
function K.dots(b)
  if not UI.Blizz() then return end
  b:SetWidth(34)
  b.label:ClearAllPoints()
  b.label:SetPoint("CENTER", b, "CENTER", 0, 3)
end
function K.bar(parent, y)
  local bar = CreateFrame("Frame", nil, parent)
  bar.kitStatic = true
  bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y or -42)
  bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y or -42)
  bar:SetHeight(28)
  flat(bar, 0.075, 0.07, 0.06, 1, 0.17, 0.16, 0.14)
  -- the Blizzard look: the filters stand on the window's stone, as the
  -- auction house's, with no box round them
  if UI.Blizz() then K.unbox(bar) end
  if parent.GetFrameLevel then bar:SetFrameLevel(parent:GetFrameLevel()) end
  local more = button(bar, "...", function(this)
    local items = bar:MenuItems()
    if table.getn(items) > 0 then UI:OpenMenu(this, items, 170) end
  end)
  more:SetWidth(30)
  K.dots(more)
  more:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
  more.tip = "More"
  bar.more, bar.parts = more, {}
  function bar:Actions(fn) self.actionsFn = fn self:Place() end
  function bar:MenuItems()
    local raw = self.actionsFn and self.actionsFn() or {}
    return K.menuItems(raw)
  end
  function bar:Set(parts) self.parts = parts or {} self:Place() end
  function bar:Place()
    local hasMore = table.getn(self:MenuItems()) > 0
    vis(more, hasMore)
    K.fitLine(self, self.parts, hasMore and more or nil, 4)
  end
  return bar
end

-- "..." items, the officers' after their own heading, the risky ones last
-- in red (they ask first)
function K.menuItems(raw)
  local plain, officer, danger = {}, {}, {}
  for _, it in ipairs(raw) do
    if it.text then
      if it.danger then table.insert(danger, it)
      elseif it.officer then table.insert(officer, it)
      else table.insert(plain, it) end
    end
  end
  local out = {}
  for _, it in ipairs(plain) do table.insert(out, { text = it.text, func = it.func, checked = it.checked }) end
  if table.getn(officer) > 0 then
    if table.getn(out) > 0 then table.insert(out, { title = true, text = "Officers" }) end
    for _, it in ipairs(officer) do table.insert(out, { text = it.text, func = it.func, checked = it.checked }) end
  end
  if table.getn(danger) > 0 then
    if table.getn(out) > 0 then table.insert(out, { divider = true }) end
    for _, it in ipairs(danger) do
      table.insert(out, { text = it.text, func = it.func, color = { 1, 0.45, 0.45 }, confirm = it.sure or "Sure? Click Again" })
    end
  end
  return out
end

-- Lay parts out from the left of `box`, up to `stop` (a frame on the
-- right, or the box's own edge). Too long: the gaps close, then menus and
-- boxes that can give up room do (dd.most / .squeeze), then the rest is
-- the parts' own business (texts are cut short where they have a width).
function K.fitLine(box, parts, stop, pad)
  pad = pad or 4
  local shown = {}
  for _, p in ipairs(parts) do if p and p:IsShown() then table.insert(shown, p) end end
  local room = wid(box) - pad * 2 - (stop and (wid(stop) + 8) or 0)
  -- (a squeezable one remembers its own width, so it can grow back)
  local function natural(p)
    if p.kitLabel then return sw(p) end
    if p.most then
      p.cap = nil
      if p.SetLabel and p.label then p:SetLabel(p.label:GetText() or "") end
    elseif p.squeeze then
      p.natW = p.natW or wid(p)
      if wid(p) ~= p.natW then p:SetWidth(p.natW) end
      return p.natW
    end
    return wid(p)
  end
  local widths, total = {}, 0
  for i, p in ipairs(shown) do widths[i] = natural(p) total = total + widths[i] end
  local gaps, gapK = 0, 1
  for i, p in ipairs(shown) do if i > 1 then gaps = gaps + (p.gap or 8) end end
  if room > 0 and total + gaps > room then
    gapK = math.max(0.5, (room - total) / math.max(1, gaps))
    if gapK > 1 then gapK = 1 end
  end
  local over = total + gaps * gapK - room
  if room > 0 and over > 0 then
    -- the ones that can shrink share it
    local give = 0
    for i, p in ipairs(shown) do if p.most or p.squeeze then give = give + math.max(0, widths[i] - (p.least or 70)) end end
    if give > 0 then
      local k = math.min(1, over / give)
      for i, p in ipairs(shown) do
        if p.most or p.squeeze then
          local w = math.floor(widths[i] - math.max(0, widths[i] - (p.least or 70)) * k)
          if p.most then p.cap = w if p.SetLabel and p.label then p:SetLabel(p.label:GetText() or "") end
          else p:SetWidth(w) end
          widths[i] = w
        end
      end
    end
  end
  local prev
  for i, p in ipairs(shown) do
    p:ClearAllPoints()
    if prev then
      p:SetPoint("LEFT", prev, "RIGHT", math.floor((p.gap or 8) * gapK + 0.5), 0)
    else
      p:SetPoint("LEFT", box, "LEFT", pad, 0)
    end
    prev = p
  end
  return prev
end

---------------------------------------------------------------------------
-- The action strip: what's selected (left), then its parts, the main
-- button last on the right. strip:Set(leftParts, rightParts).
---------------------------------------------------------------------------
function K.strip(parent, y)
  local st = CreateFrame("Frame", nil, parent)
  st.kitStatic = true
  st:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, y or 0)
  st:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, y or 0)
  st:SetHeight(26)
  local line = st:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.2, 0.19, 0.16, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", st, "TOPLEFT", 0, 4)
  line:SetPoint("TOPRIGHT", st, "TOPRIGHT", 0, 4)
  local sel = text(st, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  sel.SetText = nil
  sel:SetHeight(24)
  st.sel, st.line = sel, line
  st.left, st.right = {}, {}
  function st:Set(left, right) self.left, self.right = left or {}, right or {} self:Place() end
  function st:Place()
    -- the right side, from the right edge inward
    local prev
    for i = table.getn(self.right), 1, -1 do
      local p = self.right[i]
      if p and p:IsShown() then
        p:ClearAllPoints()
        if prev then p:SetPoint("RIGHT", prev, "LEFT", -(prev.gap or 6), 0) else p:SetPoint("RIGHT", self, "RIGHT", 0, 0) end
        prev = p
      end
    end
    -- then the left side after the selection's text
    local lprev
    sel:ClearAllPoints()
    sel:SetPoint("LEFT", self, "LEFT", 0, 0)
    for _, p in ipairs(self.left) do
      if p and p:IsShown() then
        p:ClearAllPoints()
        if lprev then p:SetPoint("LEFT", lprev, "RIGHT", p.gap or 6, 0)
        else p:SetPoint("RIGHT", prev or self, prev and "LEFT" or "RIGHT", 0, 0) end
        lprev = p
      end
    end
    -- the left parts sit just before the right ones: lay them out again
    -- from the end, so they hug the main button
    if lprev then
      local list = {}
      for _, p in ipairs(self.left) do if p and p:IsShown() then table.insert(list, p) end end
      local after = prev
      for i = table.getn(list), 1, -1 do
        local p = list[i]
        p:ClearAllPoints()
        if after then p:SetPoint("RIGHT", after, "LEFT", -((after.gap or 6) + (after == prev and 8 or 0)), 0)
        else p:SetPoint("RIGHT", self, "RIGHT", 0, 0) end
        after = p
      end
      prev = after
    end
    if prev then sel:SetPoint("RIGHT", prev, "LEFT", -12, 0) else sel:SetPoint("RIGHT", self, "RIGHT", 0, 0) end
    UI.FitText(sel)
  end
  -- the selection's line, fading to the new one
  function st:Say(s)
    s = s or ""
    if self.said == s then return end
    local first = self.said == nil
    self.said = s
    sel:SetText(s)
    UI.FitText(sel)
    if not first and A:On("hover") then
      A:Tween(sel, "say", 0.2, 1, A:Dur("hover", 0.22), function(o, v) o:SetAlpha(v) end, nil, A.ease.out)
    end
  end
  return st
end

---------------------------------------------------------------------------
-- Cards (Points, Raid Night): a titled box with one grey line under it
---------------------------------------------------------------------------
function K.panel(parent, title, line)
  local c = K.card(parent, title)
  if line then
    local l = text(c, "GameFontHighlightSmall", 0.62, 0.62, 0.62, "LEFT")
    l:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -28)
    l:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    l:SetText(line)
    c.line = l
  end
  return c
end

-- GLOBALS: sepgp_ui, sepgp_anim, GameTooltip, GetTime

-- 1st, 2nd, 3rd, 11th, 22nd
function UI.Ordinal(n)
  local t, h = math.mod(n, 10), math.mod(n, 100)
  local suf = "th"
  if h < 11 or h > 13 then
    if t == 1 then suf = "st" elseif t == 2 then suf = "nd" elseif t == 3 then suf = "rd" end
  end
  return n .. suf
end

-- a picked row's colour: the accent, faint
function UI.SelBg() local a = UI:Accent() return { a[1], a[2], a[3], 0.16 } end

-- "..." on the head's right (a page with no filter bar): fn() -> items as
-- for K.bar; hidden while there is nothing in it
function K.headMore(h, fn)
  local more = button(h, "...", function(this)
    local items = K.menuItems(fn())
    if table.getn(items) > 0 then UI:OpenMenu(this, items, 170) end
  end)
  more:SetWidth(30)
  K.dots(more)
  local anchor = h.rightmost
  if anchor then
    -- (left of Find)
    more:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
  else
    more:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, 2)
  end
  h.rightmost, h.more, h.moreFn = more, more, fn
  function h:PlaceMore()
    local n = 0
    for _, it in ipairs(fn()) do if it.text then n = n + 1 end end
    vis(more, n > 0)
    self:Fit()
  end
  return more
end

-- a head for two pages that are one (Raid Night: Before / After): its
-- switch goes to the other page. items: { { entryKey, label }, ... }
-- A switch shown on a page of its own for each of its views (Raid Night's
-- Before / After, Guild Config, Soft-Res): it arrives on the view it was
-- left on, then its fill slides to this one, as if it were the same switch.
K.segLast = {}
function K.segArrive(s, group, key)
  if not s then return end
  local from = K.segLast[group]
  K.segLast[group] = key
  if from and from ~= key and s.btns[from] and s:IsVisible() then
    s:Set(from, true)
    s:Set(key)
  else
    s:Set(key, true)
  end
end
function K.pairHead(p, icon, title, items, current)
  local h = K.head(p, icon, title)
  local s = K.headSeg(h, items, function(key) UI:ShowTab(key) end)
  s:Set(current, true)
  p.kitArrive = function() K.segArrive(s, title, current) end
  p:SetScript("OnShow", p.kitArrive)
  h.seg = s
  return h
end

-- something that takes any call and does nothing (a part a page no longer
-- shows, still named by its code)
local nothing = function() end
K.null = setmetatable({}, { __index = function() return nothing end })
