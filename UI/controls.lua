-- controls.lua
-- The parts pages are built from: flat boxes, buttons, close buttons, accent
-- colours, edit boxes and tick boxes.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function paintCard(f) return UI.paintCard(f) end
local A = sepgp_anim
local FLAT, accentTex, blizzBox, buttons, cards, checks = shared.FLAT, shared.accentTex, shared.blizzBox, shared.buttons, shared.cards, shared.checks
local headings, round, scaled, text, uname = shared.headings, shared.round, shared.scaled, shared.text, shared.uname

local function flat(frame, r, g, b, a, br, bg, bb)
  if UI.Blizz() and not frame.square then
    blizzBox(frame)
  elseif frame.square then
    frame:SetBackdrop(FLAT)
  else
    round(frame)
  end
  frame:SetBackdropColor(r, g, b, a or 1)
  frame.flatBg = { r, g, b, a or 1 }
  frame:SetBackdropBorderColor(br or 0.18, bg or 0.18, bb or 0.2, 1)
  if scaled[frame] then UI:LookFrame(frame) end
end

-- a button's backdrop colour, eased from the colour it has now
function UI.FadeBg(b, to, dur)
  local from = b.curBg or b.bgColor or to
  A:Tween(b, "bg", { from[1], from[2], from[3] }, { to[1], to[2], to[3] }, A:Dur("hover", dur), function(f, c)
    f.curBg = c
    f:SetBackdropColor(c[1], c[2], c[3], 1)
  end)
end

-- set at once (a tab being selected)
function UI.SetBg(b, c)
  A:Stop(b, "bg")
  b.curBg = { c[1], c[2], c[3] }
  b:SetBackdropColor(c[1], c[2], c[3], 1)
end

-- moves the label's own anchors 1 px right and down, and back: a dropdown's
-- left-aligned text stays left-aligned
function UI.Press(b, down)
  if b.blzUp and not b.pressLock then
    if down and b.enabledState ~= false then b.blzUp:Hide() b.blzDown:Show() else b.blzDown:Hide() b.blzUp:Show() end
  end
  if not b.label or (b.pressed and true or false) == (down and true or false) then return end
  if down and not A:On("press") then return end
  local l = b.label
  if down then
    local pts = {}
    for i = 1, (l.GetNumPoints and l:GetNumPoints() or 1) do
      local p, rel, rp, x, y = l:GetPoint(i)
      if p then table.insert(pts, { p, rel, rp, x or 0, y or 0 }) end
    end
    if table.getn(pts) == 0 then return end
    b.labelPoints = pts
  end
  local pts = b.labelPoints
  if not pts then return end
  b.pressed = down and true or nil
  local dx, dy = down and 1 or 0, down and -1 or 0
  l:ClearAllPoints()
  for _, pt in ipairs(pts) do l:SetPoint(pt[1], pt[2], pt[3], pt[4] + dx, pt[5] + dy) end
end

-- A gold button that is always wide enough for its text (no "..." labels).
-- buttons and headings in the accent colour (Settings > Colours)
local function paintAccent(b)
  local t, bg, bd = UI:Accent()
  -- a button whose colour was set on purpose (a selected choice) keeps it
  if b.bgColor == nil or b.bgColor == b.accentBg then
    b.bgColor = { bg[1], bg[2], bg[3] }
    b.accentBg = b.bgColor
    b.curBg = nil
    b:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
  end
  if b.accentLabel then b.label:SetTextColor(t[1], t[2], t[3]) end
end
-- the accent for any part: a text (UI.AccentText), a texture (UI.AccentTex,
-- with its alpha), or a colour code for a string (UI.AccentHex()); they follow
-- Settings > Colours
function UI.AccentText(fs)
  headings[fs] = true
  local c = UI:Accent()
  fs:SetTextColor(c[1], c[2], c[3])
  return fs
end
function UI.AccentTex(tx, a)
  accentTex[tx] = a or 1
  local c = UI:Accent()
  tx:SetVertexColor(c[1], c[2], c[3], a or 1)
  return tx
end
function UI.UnAccentTex(tx) accentTex[tx] = nil end
function UI.AccentHex()
  local c = UI:Accent()
  return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
function UI:ApplyAccent()
  local t = self:Accent()
  for b in pairs(buttons) do paintAccent(b) end
  for h in pairs(headings) do h:SetTextColor(t[1], t[2], t[3]) end
  for c in pairs(checks) do c:PaintAccent() end
  for tx, a in pairs(accentTex) do tx:SetVertexColor(t[1], t[2], t[3], a) end
  -- (what a page paints in the accent as it fills: painted again)
  if self.frame and self.frame:IsShown() and self.RefreshSoon then self:RefreshSoon() end
  if self.underline then self.underline:SetTexture(t[1], t[2], t[3], 1) end
  if self.frame and self.current then self:PaintTabs(self.current) end
  local prefs = self.pages and self.pages.prefs
  if prefs and prefs.PaintSections then prefs:PaintSections() end
end
-- only colours: while the colour wheel turns (once a frame at most)
function UI:ApplyColors()
  for f in pairs(scaled) do self:LookFrame(f) end
  for f in pairs(cards) do paintCard(f) end
  self:ApplyAccent()
end

-- The Blizzard look's button: the game's red panel button (up, pressed,
-- disabled, its glow on hover); the colour calls made on a button do nothing
local BLZ_BTN = "Interface\\Buttons\\UI-Panel-Button-"
local nop = function() end
function UI.BlizzButton(b)
  if b.blzUp then return end
  UI.NoDepth(b)
  b:SetBackdrop(nil)
  b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
  local function tex(layer, name)
    local t = b:CreateTexture(nil, layer)
    t:SetTexture(BLZ_BTN .. name)
    t:SetTexCoord(0, 0.625, 0, 0.6875)
    t:SetAllPoints(b)
    return t
  end
  -- the button's art in three, as UIPanelButtonTemplate: its rounded ends
  -- 12 wide whatever the width, only the middle stretched
  local function slices(layer, name)
    local l, m, r = b:CreateTexture(nil, layer), b:CreateTexture(nil, layer), b:CreateTexture(nil, layer)
    l:SetWidth(12) l:SetTexCoord(0, 0.09375, 0, 0.6875)
    l:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    r:SetWidth(12) r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    local g = { parts = { l, m, r } }
    function g:SetTexture(file) for _, x in ipairs(self.parts) do x:SetTexture(file) end end
    function g:Show() for _, x in ipairs(self.parts) do x:Show() end self.shown = true end
    function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end self.shown = false end
    function g:IsShown() return self.shown end
    function g:SetAlpha(a) for _, x in ipairs(self.parts) do x:SetAlpha(a) end end
    function g:SetVertexColor(r1, g1, b1, a) for _, x in ipairs(self.parts) do x:SetVertexColor(r1, g1, b1, a) end end
    g:SetTexture(BLZ_BTN .. name)
    g.shown = true
    return g
  end
  b.blzUp, b.blzDown = slices("BACKGROUND", "Up"), slices("BACKGROUND", "Down")
  b.blzDown:Hide()
  b.blzHl = tex("HIGHLIGHT", "Highlight")
  if b.blzHl.SetBlendMode then b.blzHl:SetBlendMode("ADD") end
end
local function button(parent, label, onClick, danger)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(22)
  -- the resting colour (a tab changes it when selected); hover lightens it
  local fs = UI.TitleText(text(b, "GameFontNormalSmall"))
  b.label = fs
  if danger then
    b.bgColor = { 0.16, 0.07, 0.07 }
    flat(b, 0.16, 0.07, 0.07, 1, 0.42, 0.16, 0.16)
    fs:SetTextColor(1, 0.55, 0.55)
  else
    flat(b, 0.16, 0.14, 0.06, 1, 0.42, 0.35, 0.12)
    b.accentLabel = true
    buttons[b] = true
    paintAccent(b)
  end
  if UI.Blizz() then UI.BlizzButton(b) end
  fs:SetPoint("CENTER", b, "CENTER", 0, 0)
  -- as wide as its text, unless given a width (then it keeps it when the
  -- text size changes)
  local setWidth = b.SetWidth
  function b:SetWidth(w) self.fixedWidth = true setWidth(self, w) end
  function b:SetLabel(t)
    fs:SetText(t)
    -- (the Blizzard look: room for the button's rounded ends)
    if not self.fixedWidth then setWidth(self, math.max(40, (fs:GetStringWidth() or 60) + (self.blzUp and 32 or 20))) end
  end
  function b:SetEnabledState(on)
    self.enabledState = on
    if on then self:Enable() fs:SetAlpha(1) else self:Disable() fs:SetAlpha(0.4) end
    if self.blzUp then self.blzUp:SetTexture(BLZ_BTN .. (on == false and "Disabled" or "Up")) end
  end
  -- hover eases the colour in and out; a press sinks the text 1 px
  b:SetScript("OnEnter", function()
    if this.enabledState == false then return end
    -- (lighter toward the accent: a fixed warm tint read brown on a blue one)
    local c, t = this.bgColor, UI:Accent()
    UI.FadeBg(this, { math.min(1, c[1] + 0.04 + t[1] * 0.07), math.min(1, c[2] + 0.04 + t[2] * 0.07), math.min(1, c[3] + 0.04 + t[3] * 0.07) }, 0.12)
  end)
  b:SetScript("OnLeave", function()
    UI.FadeBg(this, this.bgColor, 0.2)
    UI.Press(this, false)
  end)
  b:SetScript("OnMouseDown", function() if this.enabledState ~= false then UI.Press(this, true) end end)
  b:SetScript("OnMouseUp", function() UI.Press(this, false) end)
  b:SetScript("OnClick", function() if onClick then onClick(this) end end)
  b:SetLabel(label)
  return b
end

-- The small red X in the top-right corner (same as the bid window's), drawn
-- by hand so it looks the same with or without pfUI.
local function closeButton(parent, onClick)
  local c = CreateFrame("Button", nil, parent)
  c:SetWidth(18) c:SetHeight(18)
  flat(c, 0.16, 0.07, 0.07, 1, 0.35, 0.16, 0.16)
  local x = text(c, "GameFontNormalSmall", 1, 0.44, 0.44)
  x:SetPoint("CENTER", c, "CENTER", 0, 0)
  x:SetText("X")
  c:SetScript("OnClick", function() if onClick then onClick(this) else A:Close(parent) end end)
  c:SetScript("OnEnter", function() this:SetBackdropColor(0.3, 0.1, 0.1, 1) end)
  c:SetScript("OnLeave", function() this:SetBackdropColor(0.16, 0.07, 0.07, 1) end)
  if UI.Blizz() then UI.BlizzClose(c, x) end
  return c
end
-- the Blizzard look: the game's own close button (x: the "X" text it had)
-- the game's close button, in a small iron frame (the window's own, thinner)
UI.BLZ_RIM = { bgFile = "Interface\\Buttons\\WHITE8X8", tile = false,
  insets = { left = 2, right = 2, top = 2, bottom = 2 } }
function UI.BlizzClose(c, x)
  c.blzClose = true
  UI.NoDepth(c)
  c.SetBackdropColor, c.SetBackdropBorderColor = nil, nil
  c:SetBackdrop(UI.BLZ_RIM)
  c:SetBackdropColor(0, 0, 0, 1)
  c:SetBackdropBorderColor(1, 1, 1, 1)
  c.SetBackdropColor, c.SetBackdropBorderColor = nop, nop
  if not UI.GameArt() then UI.MetalFrame(c, 4) end
  if x then x:Hide() end
  c:SetWidth(30) c:SetHeight(30)
  c:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
  c:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
  c:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
  -- (the X a little larger than the rim's opening, its clear margin hidden)
  for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
    local t = c[g] and c[g](c)
    if t and t.SetTexCoord then t:SetTexCoord(0.14, 0.86, 0.14, 0.86) end
    if t and t.ClearAllPoints then
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", c, "TOPLEFT", 4, -4) t:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -4, 4)
    end
  end
  if UI.Forever() then UI.forever.Close(c) end
end

-- A countdown bar that glows: a gold gradient (dark on the left, bright at
-- the leading edge), a gloss on top, a spark at the edge, a soft pulse and a
-- sheen running along it. bar:SetProgress(0..1), bar:SetColor(r, g, b).
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function glowBar(parent, height)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(height or 8)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints(bar)
  track:SetTexture(0.07, 0.06, 0.03, 1)
  local fill = bar:CreateTexture(nil, "BORDER")
  fill:SetTexture(WHITE)
  fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
  fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
  local gloss = bar:CreateTexture(nil, "ARTWORK")
  gloss:SetTexture(WHITE)
  gloss:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
  gloss:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
  gloss:SetHeight(math.max(1, math.floor((height or 8) / 2)))
  gloss:SetGradientAlpha("VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.3)
  local pulse = bar:CreateTexture(nil, "ARTWORK")
  pulse:SetTexture(WHITE)
  pulse:SetAllPoints(fill)
  pulse:SetBlendMode("ADD")
  -- the sheen: two halves fading in and out
  local sheenL = bar:CreateTexture(nil, "OVERLAY")
  sheenL:SetTexture(WHITE) sheenL:SetBlendMode("ADD")
  sheenL:SetWidth(14) sheenL:SetHeight(height or 8)
  sheenL:SetGradientAlpha("HORIZONTAL", 1, 1, 1, 0, 1, 1, 1, 0.45)
  local sheenR = bar:CreateTexture(nil, "OVERLAY")
  sheenR:SetTexture(WHITE) sheenR:SetBlendMode("ADD")
  sheenR:SetWidth(14) sheenR:SetHeight(height or 8)
  sheenR:SetGradientAlpha("HORIZONTAL", 1, 1, 1, 0.45, 1, 1, 1, 0)
  sheenR:SetPoint("LEFT", sheenL, "RIGHT", 0, 0)
  local spark = bar:CreateTexture(nil, "OVERLAY")
  spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
  spark:SetBlendMode("ADD")
  spark:SetWidth(18) spark:SetHeight((height or 8) * 3)
  spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
  bar.fill, bar.gloss, bar.pulse, bar.spark, bar.sheenL, bar.sheenR = fill, gloss, pulse, spark, sheenL, sheenR
  bar.progress, bar.t = 1, 0
  -- the Blizzard look: the game's status bar (as a cast bar), no gloss
  local blz = UI.Blizz()
  if blz then
    fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    track:SetTexture(0, 0, 0, 0.6)
    gloss:Hide() sheenL:Hide() sheenR:Hide()
  end

  if blz then pulse:SetAlpha(0) end
  if UI.Still() then pulse:Hide() end

  -- its width: a bar stretched across its window by two anchors goes by
  -- the window's own width (set, in the window's units). The game can give
  -- such a bar's width in other units on a scaled window (Windows > Bid
  -- window at 150%): the fill then ran out of the window.
  function bar:FitTo(win, inset)
    self.fitWin, self.fitInset = win, inset or 0
  end
  function bar:BarWidth()
    local win = self.fitWin
    local w = win and win.GetWidth and win:GetWidth()
    if w and w > 0 then return math.max(1, w - self.fitInset) end
    return self:GetWidth() or 1
  end

  function bar:SetColor(r, g, b)
    self.color = { r, g, b }
    if blz then fill:SetVertexColor(r, g, b) pulse:SetVertexColor(r, g, b) return end
    fill:SetGradient("HORIZONTAL", r * 0.35, g * 0.35, b * 0.35, r, g, b)
    pulse:SetVertexColor(r, g, b)
  end
  function bar:SetProgress(p)
    p = math.max(0, math.min(1, p or 0))
    self.progress = p
    local w = math.max(1, self:BarWidth() * p)
    fill:SetWidth(w)
    if p <= 0 then spark:Hide() else spark:Show() end
  end
  bar:SetScript("OnUpdate", function()
    this.t = this.t + (arg1 or 0.03)
    -- shine off: a still bar
    if not A:On("shine") then
      pulse:SetAlpha(0) spark:SetAlpha(1) sheenL:Hide() sheenR:Hide()
      return
    end
    local w = this:BarWidth() * this.progress
    -- pulse, faster near the end, fastest and brightest in the last seconds
    local speed = this.urgent and 14 or ((this.progress < 0.25) and 9 or 4)
    local amp = this.urgent and 0.22 or 0.12
    pulse:SetAlpha(amp + amp * math.sin(this.t * speed))
    spark:SetAlpha(0.7 + 0.3 * math.sin(this.t * speed))
    -- sheen runs left to right once a second and a half
    local x = math.mod(this.t * 120, w + 60) - 28
    if w > 30 and x > 0 and x + 28 < w then
      sheenL:ClearAllPoints()
      sheenL:SetPoint("LEFT", this, "LEFT", x, 0)
      sheenL:Show() sheenR:Show()
    else
      sheenL:Hide() sheenR:Hide()
    end
  end)
  function bar:SetUrgent(on) self.urgent = on and true or nil end
  if UI.Forever() then UI.forever.CastBar(bar, track) end
  bar:SetColor(1, 0.82, 0)
  return bar
end

-- shared with the bid window (bidpopup.lua, awardwindow.lua)
UI.text, UI.flat, UI.button, UI.closeButton, UI.glowBar = text, flat, button, closeButton, glowBar
-- show or hide f only when that changes: a window that refreshes while you
-- click (a loot or roll window, several times a second) loses the click if
-- the button is hidden and shown again between mouse down and up
function UI.ShowIf(f, on)
  if not f then return end
  if on then
    if not f:IsShown() then f:Show() end
  elseif f:IsShown() then
    f:Hide()
  end
end

local function editbox(parent, width, onChange, onEnter)
  local e = CreateFrame("EditBox", uname("Edit"), parent)
  e:SetWidth(width) e:SetHeight(22)
  e:SetAutoFocus(false)
  e:SetFontObject(GameFontHighlightSmall)
  e:SetTextInsets(6, 6, 0, 0)
  flat(e, 0.02, 0.02, 0.03, 1, 0.27, 0.27, 0.29)
  if UI.Forever() then UI.forever.Edit(e) end
  e:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  e:SetScript("OnEnterPressed", function() this:ClearFocus() if onEnter then onEnter(this) end end)
  e:SetScript("OnTextChanged", function() if onChange then onChange(this) end end)
  return e
end

-- Hand-built (no UICheckButtonTemplate: some clients strip UI templates, and a
-- missing one makes CreateFrame throw). The kit's tick, as on Rankings'
-- Wipes: a small amber square, a gold tick in it. c:Boxed() puts it in a
-- box like the pickers' (on a page's bar or head).
local TICK = "Interface\\AddOns\\BoW-EPGP\\Textures\\tick"
local function checkbox(parent, label, onClick)
  local c = CreateFrame("CheckButton", uname("Check"), parent)
  c:SetWidth(22) c:SetHeight(22)
  local rim = c:CreateTexture(nil, "ARTWORK")
  rim:SetTexture("Interface\\Buttons\\WHITE8X8")
  rim:SetVertexColor(1, 0.78, 0.35, 0.9)
  rim:SetWidth(12) rim:SetHeight(12)
  rim:SetPoint("LEFT", c, "LEFT", 5, 0)
  local inner = c:CreateTexture(nil, "OVERLAY")
  inner:SetTexture("Interface\\Buttons\\WHITE8X8")
  inner:SetVertexColor(0.1, 0.09, 0.05, 1)
  inner:SetWidth(10) inner:SetHeight(10)
  inner:SetPoint("CENTER", rim, "CENTER", 0, 0)
  local tick = c:CreateTexture(nil, "OVERLAY")
  tick:SetTexture(TICK)
  tick:SetVertexColor(1, 0.82, 0)
  tick:SetWidth(12) tick:SetHeight(12)
  tick:SetPoint("CENTER", rim, "CENTER", 0, 0)
  tick:Hide()
  -- the Blizzard look: the game's tick box and tick
  local blz = UI.Blizz()
  if blz then
    rim:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    rim:SetWidth(22) rim:SetHeight(22)
    rim:ClearAllPoints() rim:SetPoint("LEFT", c, "LEFT", 0, 0)
    inner:Hide()
    tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tick:SetWidth(22) tick:SetHeight(22)
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    hl:SetAllPoints(rim)
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    if UI.Forever() then UI.forever.Set(rim, "check") UI.forever.Set(tick, "tick") end
  end
  c.rim, c.inner, c.tick = rim, inner, tick
  local t = UI.TitleText(text(c, "GameFontHighlightSmall"))
  t:SetPoint("LEFT", c, "RIGHT", 2, 0)
  t:SetText(label)
  c.labelText = t
  -- (its label clicks it too: the click area reaches over the text)
  function c:FitHit()
    if self.SetHitRectInsets and not self.boxed then
      self:SetHitRectInsets(0, -math.floor((t:GetStringWidth() or 0) + 4), 0, 0)
    end
  end
  c:FitHit()
  -- the tick follows the button's own checked state
  local function paint(self)
    if self:GetChecked() then tick:Show() else tick:Hide() end
    local on = self.enabledState ~= false and (not self.IsEnabled or self:IsEnabled() ~= 0)
    rim:SetAlpha(on and 1 or 0.4) tick:SetAlpha(on and 1 or 0.4)
  end
  local set = c.SetChecked
  function c:SetChecked(v) set(self, v) paint(self) end
  local en, dis = c.Enable, c.Disable
  function c:Enable() en(self) paint(self) end
  function c:Disable() dis(self) paint(self) end
  c:SetScript("OnClick", function()
    paint(this)
    -- ticked: it pops in
    if this:GetChecked() and A and A.Tween and not UI.Still() then
      local size = blz and 22 or 12
      A:Tween(this.tick, "pop", size + 7, size, A:Dur("hover", 0.22), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
    end
    if onClick then onClick(this, this:GetChecked() and true or false) end
  end)
  -- the accent's colours (Settings > Look): the square a shade lighter,
  -- the tick the colour itself; hover: the square lights up
  function c:PaintAccent()
    local ac, bg, br = UI:Accent()
    if blz then
      rim:SetVertexColor(1, 1, 1, 1) tick:SetVertexColor(1, 1, 1)
      if self.boxed then self:SetBackdropColor(0, 0, 0, 0.6) self:SetBackdropBorderColor(0.5, 0.5, 0.5, 1) end
      return
    end
    local function mix(k) return { ac[1] + (1 - ac[1]) * k, ac[2] + (1 - ac[2]) * k, ac[3] + (1 - ac[3]) * k } end
    local m = mix(self.hover and 0.45 or 0.2)
    rim:SetVertexColor(m[1], m[2], m[3], self.hover and 1 or 0.9)
    inner:SetVertexColor(bg[1] * 0.6, bg[2] * 0.6, bg[3] * 0.6, 1)
    tick:SetVertexColor(ac[1], ac[2], ac[3])
    if self.boxed then
      self:SetBackdropColor(bg[1], bg[2], bg[3], 1)
      self.flatBg = { bg[1], bg[2], bg[3], 1 }
      self:SetBackdropBorderColor(br[1], br[2], br[3], 1)
    end
  end
  checks[c] = true
  c:SetScript("OnEnter", function() this.hover = true this:PaintAccent() end)
  c:SetScript("OnLeave", function() this.hover = nil this:PaintAccent() end)
  -- in a box like the pickers': the label inside
  function c:Boxed()
    -- (the Blizzard look: the game's own tick box and its label beside it,
    -- as in its options; no box round them, the label inside its click
    -- area so a control placed by its right side clears the label)
    if blz then
      if not self.boxed then
        self.boxed = true
        t:ClearAllPoints() t:SetPoint("LEFT", self, "LEFT", 24, 0)
        self:SetWidth(math.floor((t:GetStringWidth() or 60) + 28))
        if self.SetHitRectInsets then self:SetHitRectInsets(0, 0, 0, 0) end
      end
      return self
    end
    if self.boxed then return self end
    self.boxed = true
    flat(self, 0.16, 0.14, 0.06, 1, 0.42, 0.35, 0.12)
    local ins = blz and 4 or 0
    rim:ClearAllPoints() rim:SetPoint("LEFT", self, "LEFT", 7 - (blz and 4 or 0), 0)
    t:ClearAllPoints() t:SetPoint("LEFT", self, "LEFT", 25 + ins, 0)
    t:SetTextColor(0.93, 0.93, 0.93)
    self:SetWidth(math.floor((t:GetStringWidth() or 60) + 34 + ins))
    self:PaintAccent()
    return self
  end
  c:PaintAccent()
  paint(c)
  return c
end

-- for the files after this one
shared.TICK = TICK
shared.WHITE = WHITE
shared.button = button
shared.checkbox = checkbox
shared.closeButton = closeButton
shared.editbox = editbox
shared.flat = flat
shared.nop = nop
