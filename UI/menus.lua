-- menus.lua
-- Drop-down and right-click menus, sliders and the colour wheel.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local TICK, button, flat, nop, text = shared.TICK, shared.button, shared.flat, shared.nop, shared.text

---------------------------------------------------------------------------
-- Pop-up menu for dropdowns and right-click menus, in the window's own flat
-- style (with or without pfUI). Clicking the dropdown again, picking an
-- entry, clicking anywhere else or Escape closes it.
-- items = { {text=, checked=, title=, func=} , ... }
---------------------------------------------------------------------------
local MENU_ROW = 18
-- (the Blizzard look: the game's own menus' 16)
local function menuRow() return UI.Blizz() and 16 or MENU_ROW end
local MENU_DIV = 7 -- a divider's row
local menu
local function menuFrame()
  if menu then return menu end
  -- an invisible layer under the menu: a click outside closes it
  local catcher = CreateFrame("Button", "BoWEPGPMenuCatcher", UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN")
  catcher:EnableMouse(true)
  catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  catcher:SetScript("OnClick", function() UI:CloseMenu() end)
  catcher:Hide()
  local m = CreateFrame("Frame", "BoWEPGPMenu", UIParent)
  if sepgp_scale then sepgp_scale(m, "ui", true) end
  -- above everything else of ours, the bid window and roll popup included
  -- (they are FULLSCREEN_DIALOG)
  m:SetFrameStrata("TOOLTIP")
  m.blzMenu = true
  flat(m, 0.05, 0.05, 0.06, 0.98, 0.42, 0.35, 0.12)
  m:EnableMouse(true)
  m:Hide()
  m:SetScript("OnHide", function()
    catcher:Hide() m.owner = nil
    if m.onClose then local f = m.onClose m.onClose = nil f() end
  end)
  m.catcher, m.rows = catcher, {}
  table.insert(UISpecialFrames, "BoWEPGPMenu")
  menu = m
  return m
end

function UI:CloseMenu()
  if menu and menu:IsShown() then menu:Hide() end
end

function UI:MenuOpen(owner)
  return menu and menu:IsShown() and (owner == nil or menu.owner == owner) or false
end

-- owner: the dropdown it hangs under (nil = at the mouse); width: at least this wide
-- an item: { text=, checked=, func=, title= (a heading), newColumn=,
-- hover= (called when the mouse is on it) }; onClose: called once it shuts
local MENU_MAX = 16 -- rows in a column before a long menu takes another
function UI:OpenMenu(owner, items, width, atCursor, onClose)
  local m = menuFrame()
  if m:IsShown() and m.owner == owner then self:CloseMenu() return end
  if m:IsShown() then m:Hide() end
  m.owner, m.onClose = owner, onClose
  -- (its edge in the accent, as it is now)
  local _, _, mbd = self:Accent()
  m:SetBackdropBorderColor(mbd[1], mbd[2], mbd[3], 1)
  local widest = width or 0
  for i, it in ipairs(items) do
    local r = m.rows[i]
    if not r then
      r = CreateFrame("Button", nil, m)
      r:SetHeight(menuRow())
      local hl = r:CreateTexture(nil, "BACKGROUND")
      hl:SetAllPoints(r)
      hl:SetTexture(1, 1, 1, 0)
      r.hl = hl
      local check = r:CreateTexture(nil, "ARTWORK")
      check:SetWidth(14) check:SetHeight(14)
      check:SetPoint("LEFT", r, "LEFT", 4, 0)
      check:SetTexture(TICK)
      UI.AccentTex(check)
      r.check = check
      r.label = UI.TitleText(text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT"))
      r.label:SetPoint("LEFT", r, "LEFT", 22, 0)
      r:SetScript("OnEnter", function()
        if this.isTitle then return end
        if UI.Blizz() then
          -- (the game's menus' glow)
          this.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
          this.hl:SetBlendMode("ADD")
          this.hl:SetVertexColor(1, 1, 1, 1)
        else
          local ac = UI:Accent()
          this.hl:SetTexture(ac[1], ac[2], ac[3], 0.12)
        end
        if this.hover then this.hover() end
      end)
      r:SetScript("OnLeave", function()
        if this.hl.SetBlendMode then this.hl:SetBlendMode("BLEND") end
        this.hl:SetTexture(1, 1, 1, 0)
      end)
      r:SetScript("OnClick", function()
        -- a risky one asks first, in place: "Sure? Click again"
        if this.confirm and not (this.armedAt and GetTime() - this.armedAt < 3) then
          this.armedAt = GetTime()
          this.label:SetText(this.confirm)
          this.label:SetTextColor(1, 0.3, 0.3)
          this.hl:SetTexture(1, 0.2, 0.2, 0.18)
          if A:On("press") then
            A:Tween(this.label, "sure", 1.25, 1, A:Dur("press", 0.25), function(o, v) o:SetAlpha(math.min(1, 2 - v)) end, nil, A.ease.out)
          end
          return
        end
        local fn = this.func
        UI:CloseMenu()
        if fn then fn() end
      end)
      m.rows[i] = r
    end
    r.func, r.isTitle, r.hover = it.func, it.title or it.divider, it.hover
    r.confirm, r.armedAt = it.confirm, nil
    -- a divider: a thin line across, a short row
    if it.divider and not r.line then
      r.line = r:CreateTexture(nil, "ARTWORK")
      r.line:SetTexture(1, 1, 1, 1)
      r.line:SetHeight(1)
      r.line:SetPoint("LEFT", r, "LEFT", 6, 0)
      r.line:SetPoint("RIGHT", r, "RIGHT", -6, 0)
      -- the Blizzard look: a groove, a dark line over a faint light one
      if UI.Blizz() then
        r.line2 = r:CreateTexture(nil, "ARTWORK")
        r.line2:SetTexture(1, 1, 1, 1)
        r.line2:SetHeight(1)
        r.line2:SetPoint("TOPLEFT", r.line, "BOTTOMLEFT", 0, 0)
        r.line2:SetPoint("TOPRIGHT", r.line, "BOTTOMRIGHT", 0, 0)
      end
    end
    if r.line then
      if it.divider then
        local _, _, bd = UI:Accent()
        r.line:SetVertexColor(bd[1], bd[2], bd[3], 0.9)
        r.line:Show()
        if r.line2 then
          r.line:SetVertexColor(0, 0, 0, 0.9)
          r.line2:SetVertexColor(0.45, 0.45, 0.45, 0.6)
          r.line2:Show()
        end
      else r.line:Hide() if r.line2 then r.line2:Hide() end end
    end
    r:SetHeight(it.divider and MENU_DIV or menuRow())
    r.label:SetText(it.divider and "" or it.text or "")
    local tc = it.color or (it.title and UI:Accent()) or { 0.93, 0.93, 0.93 }
    r.label:SetTextColor(tc[1], tc[2], tc[3])
    if it.checked then
      local ac = UI:Accent()
      r.check:SetVertexColor(ac[1], ac[2], ac[3])
      r.check:Show()
    else r.check:Hide() end
    if it.title or it.divider then r:Disable() else r:Enable() end
    r:Show()
  end
  for i = table.getn(items) + 1, table.getn(m.rows) do m.rows[i]:Hide() end
  -- one column; a long menu shows MENU_MAX rows and scrolls (the mouse
  -- wheel; a thin bar on the right says where it is), opening on the
  -- entry ticked
  local nItems = table.getn(items)
  local w = widest or 0
  for i = 1, nItems do w = math.max(w, (m.rows[i].label:GetStringWidth() or 60) + 34) end
  local long = nItems > MENU_MAX
  if long then w = w + 8 end
  m.nItems, m.items, m.rowW = nItems, items, w - 2
  -- (the Blizzard look: room for the game's knob beside the rows)
  if long and UI.Blizz() then w = w + 8 m.rowW = w - 2 - 16 end
  m.first = 1
  if long then
    for i, it in ipairs(items) do
      if it.checked then m.first = math.max(1, math.min(i - math.floor(MENU_MAX / 2), nItems - MENU_MAX + 1)) break end
    end
  end
  if not m.placeSet then
    m.placeSet = true
    function m:Place()
      local y, shownN = 0, 0
      for i = 1, self.nItems do
        local r = self.rows[i]
        local it = self.items[i]
        local h = it.divider and MENU_DIV or menuRow()
        if i < self.first or shownN >= MENU_MAX then
          r:Hide()
        else
          r:ClearAllPoints()
          r:SetPoint("TOPLEFT", self, "TOPLEFT", 1 + UI.MenuInset(), -3 - UI.MenuInset() - y)
          r:SetWidth(self.rowW)
          r:Show()
          y = y + h
          shownN = shownN + 1
        end
      end
      self:SetHeight(y + 6 + 2 * UI.MenuInset())
      -- the bar: where the rows shown are in the whole list
      local sb = self.sbar
      if self.nItems > MENU_MAX then
        if not sb then
          sb = self:CreateTexture(nil, "OVERLAY")
          sb:SetTexture(1, 0.78, 0.35, 0.55)
          sb:SetWidth(3)
          local tr = self:CreateTexture(nil, "ARTWORK")
          tr:SetTexture(1, 1, 1, 0.06)
          tr:SetWidth(3)
          tr:SetPoint("TOPRIGHT", self, "TOPRIGHT", -3 - UI.MenuInset(), -3 - UI.MenuInset())
          tr:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -3 - UI.MenuInset(), 3 + UI.MenuInset())
          -- the Blizzard look: the game's scroll knob on a dark track
          if UI.Blizz() then
            sb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
            sb:SetTexCoord(0.2, 0.8, 0.125, 0.875)
            sb:SetWidth(12)
            tr:SetTexture(0, 0, 0, 0.45) tr:SetWidth(10)
            tr:ClearAllPoints()
            tr:SetPoint("TOPRIGHT", self, "TOPRIGHT", -4 - UI.MenuInset(), -4 - UI.MenuInset())
            tr:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -4 - UI.MenuInset(), 4 + UI.MenuInset())
            if UI.Forever() then
              sb.caps = { UI.forever.Thumb(self, sb) }
              UI.forever.Track(tr)
            end
            sb.blz = true
          end
          self.sbar, self.strack = sb, tr
        end
        local track = y
        local th = math.max(12, track * MENU_MAX / self.nItems)
        -- (the game's knob keeps its own size)
        if sb.blz then th = 18 track = track - 2 end
        local top = (track - th) * (self.first - 1) / math.max(1, self.nItems - MENU_MAX)
        sb:SetHeight(th)
        sb:ClearAllPoints()
        if sb.blz then sb:SetPoint("TOP", self.strack, "TOP", 0, -top)
        else sb:SetPoint("TOPRIGHT", self, "TOPRIGHT", -3 - UI.MenuInset(), -3 - UI.MenuInset() - top) end
        sb:Show() self.strack:Show()
        for _, c in ipairs(sb.caps or {}) do c:Show() end
      elseif sb then
        sb:Hide() self.strack:Hide()
        for _, c in ipairs(sb.caps or {}) do c:Hide() end
      end
    end
    if m.EnableMouseWheel then m:EnableMouseWheel(true) end
    m:SetScript("OnMouseWheel", function()
      if this.nItems <= MENU_MAX then return end
      this.first = math.max(1, math.min(this.nItems - MENU_MAX + 1, this.first - (arg1 or 0) * 3))
      this:Place()
    end)
  end
  -- (a menu set out in its own columns, newColumn: as it asks)
  local given = false
  for _, it in ipairs(items) do if it.newColumn then given = true end end
  if given then
    m.nItems = 0
    if m.sbar then m.sbar:Hide() m.strack:Hide() for _, c in ipairs(m.sbar.caps or {}) do c:Hide() end end
    local colOf, yOf, colW, tallest = {}, {}, {}, 0
    local col, y = 1, 0
    for i, it in ipairs(items) do
      if it.newColumn and i > 1 then col, y = col + 1, 0 end
      colOf[i], yOf[i] = col, y
      y = y + (it.divider and MENU_DIV or MENU_ROW)
      tallest = math.max(tallest, y)
      colW[col] = math.max(colW[col] or 0, (m.rows[i].label:GetStringWidth() or 60) + 34)
    end
    local MI = UI.MenuInset()
    local x, colX = 1 + MI, {}
    for c = 1, col do colX[c] = x x = x + colW[c] end
    for i = 1, nItems do
      local r = m.rows[i]
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", m, "TOPLEFT", colX[colOf[i]], -3 - MI - yOf[i])
      r:SetWidth(colW[colOf[i]])
    end
    m:SetWidth(x + 1 + MI)
    m:SetHeight(tallest + 6 + 2 * MI)
  else
    m:SetWidth(w + 1 + 2 * UI.MenuInset())
    m:Place()
  end
  m:ClearAllPoints()
  if owner and not atCursor then
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  else
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale() or 1
    m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc, y / sc)
  end
  m.catcher:Show()
  m:Show()
  -- it drops open: fades in and slides the last few pixels down, its rows
  -- following one after another
  if A:On("windows") then
    local n = table.getn(items)
    A:Tween(m, "drop", 0, 1, A:Dur("windows", 0.16), function(o, v) o:SetAlpha(v) end, nil, A.ease.out)
    for i = 1, n do
      local r = m.rows[i]
      local delay = math.min(i - 1, 10) * 0.018
      r:SetAlpha(0)
      A:Tween(r, "drop", -delay / 0.14, 1, A:Dur("windows", 0.14 + delay), function(o, v) o:SetAlpha(math.max(0, v)) end, nil, A.ease.out)
    end
  else
    m:SetAlpha(1)
    for i = 1, table.getn(items) do m.rows[i]:SetAlpha(1) end
  end
  return m
end

-- A button that opens a small menu. choices() -> { {text=, value=, checked=}, ... }
local function dropdown(parent, width, choices, onPick, onHover, onClose)
  local b = button(parent, "", nil)
  b:SetWidth(width)
  b.label:ClearAllPoints()
  b.label:SetPoint("LEFT", b, "LEFT", 8, 0)
  b.label:SetPoint("RIGHT", b, "RIGHT", -16, 0)
  b.label:SetJustifyH("LEFT")
  b.accentLabel = nil
  b.label:SetTextColor(0.93, 0.93, 0.93)
  local arrow = b:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\caret")
  arrow:SetWidth(14) arrow:SetHeight(14)
  UI.AccentTex(arrow)
  arrow:SetPoint("RIGHT", b, "RIGHT", -3, 0)
  b.arrow = arrow
  -- the Blizzard look: the game's own dropdown (UIDropDownMenuTemplate):
  -- the label frame's art in three, its arrow button on the right, which
  -- lights up on hover; the text white. (The art has a clear margin round
  -- its box: it reaches past the button, the box itself on the button.)
  if UI.Blizz() then
    b.blzUp:Hide() b.blzDown:Hide() b.blzUp, b.blzDown = nil, nil
    b.blzHl:SetTexture(nil) b.blzHl:SetAlpha(0) b.blzHl = nil
    b.SetBackdropColor, b.SetBackdropBorderColor = nil, nil
    b:SetBackdrop(nil)
    b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
    local h = b:GetHeight() or 22
    if h < 10 then h = 22 end
    local k = h / 24
    local FV = UI.Forever() and UI.forever
    local function arrowArt(state)
      if FV then FV.DropArrow(arrow, state)
      else arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-" .. state) end
    end
    local DD = "Interface\\Glues\\CharacterCreate\\CharacterCreate-LabelFrame"
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(DD) t:SetHeight(64 * k) end
    l:SetWidth(25 * k) l:SetTexCoord(0, 0.1953125, 0, 1)
    l:SetPoint("TOPLEFT", b, "TOPLEFT", -17 * k, 18 * k)
    r:SetWidth(25 * k) r:SetTexCoord(0.8046875, 1, 0, 1)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 16 * k, 18 * k)
    m:SetTexCoord(0.1953125, 0.8046875, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    b.blzArt = { l, m, r }
    if FV then
      for _, t in ipairs(b.blzArt) do t:Hide() end
      b.blzArt = FV.Dropdown(b, h / 25)
    end
    UI.UnAccentTex(arrow)
    arrowArt("Up")
    arrow:SetVertexColor(1, 1, 1, 1)
    arrow:SetWidth(24 * k) arrow:SetHeight(24 * k)
    arrow:ClearAllPoints() arrow:SetPoint("RIGHT", b, "RIGHT", 1, 0)
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    glow:SetAllPoints(arrow)
    if FV then
      -- (its picture has a shadow under it: the box itself in the middle)
      k = h / 25
      arrow:SetWidth(27 * k) arrow:SetHeight(27 * k)
      arrow:ClearAllPoints() arrow:SetPoint("RIGHT", b, "RIGHT", k, -3 * k)
      FV.DropArrow(glow, "Highlight")
      if glow.SetBlendMode then glow:SetBlendMode("BLEND") end
    end
    b.blzGlow = glow
    b.label:SetFontObject(GameFontHighlightSmall)
    b.label:SetTextColor(1, 1, 1)
    b.label:ClearAllPoints()
    -- (clear of the frame's inner edge, and in its middle: the art's
    -- opening sits a little low in the button)
    b.label:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -24 * k - 4, 0)
    -- (the arrow pressed while the button is)
    b:SetScript("OnMouseDown", function() if this.enabledState ~= false then arrowArt("Down") end end)
    b:SetScript("OnMouseUp", function() arrowArt("Up") end)
    b:SetScript("OnEnter", nil)
    b:SetScript("OnLeave", function() arrowArt("Up") end)
    local en = b.SetEnabledState
    function b:SetEnabledState(on)
      en(self, on)
      arrowArt(on == false and "Disabled" or "Up")
    end
  end
  function b:SetLabel(t) self.label:SetText(t) end
  b.choices, b.pick = choices, onPick -- (what it offers, and picking one without the menu)
  b:SetScript("OnClick", function()
    local items = {}
    for _, ch in ipairs(choices()) do
      local value = ch.value
      table.insert(items, { text = ch.text, checked = ch.checked, title = ch.title, divider = ch.divider, newColumn = ch.newColumn, color = ch.color,
        func = not ch.title and function() UI.kitReveal = GetTime() onPick(value) end or nil,
        hover = onHover and not ch.title and function() onHover(value) end or nil })
    end
    UI:OpenMenu(this, items, this:GetWidth(), nil, onClose)
  end)
  return b
end

-- A flat slider from `min` to `max` in steps, its value written on its
-- right (fmt(v)). onChange(v) while it is dragged (live) or only once it is
-- let go; the mouse wheel steps it. s:SetTo(v) sets it without onChange.
local function slider(parent, width, min, max, step, fmt, onChange, live)
  local s = CreateFrame("Slider", nil, parent)
  s:SetOrientation("HORIZONTAL")
  s:SetWidth(width) s:SetHeight(18)
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  s:EnableMouse(true)
  if s.EnableMouseWheel then s:EnableMouseWheel(true) end
  -- flat, in the window's look: a thin dark track with a rim, the accent
  -- filling it up to a flat knob (drawn above both)
  local rim = s:CreateTexture(nil, "BACKGROUND")
  rim:SetTexture(0.25, 0.25, 0.27, 1)
  rim:SetHeight(6)
  rim:SetPoint("LEFT", s, "LEFT", 0, 0)
  rim:SetPoint("RIGHT", s, "RIGHT", 0, 0)
  local track = s:CreateTexture(nil, "BORDER")
  track:SetTexture(0.07, 0.07, 0.08, 1)
  track:SetHeight(4)
  track:SetPoint("LEFT", rim, "LEFT", 1, 0)
  track:SetPoint("RIGHT", rim, "RIGHT", -1, 0)
  local fill = s:CreateTexture(nil, "ARTWORK")
  fill:SetHeight(4)
  fill:SetPoint("LEFT", track, "LEFT", 0, 0)
  local knob = s:CreateTexture(nil, "OVERLAY")
  knob:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\thumb")
  knob:SetWidth(10) knob:SetHeight(18)
  -- (older clients take only a file: the same knob, untinted)
  if not pcall(s.SetThumbTexture, s, knob) then
    knob:Hide()
    s:SetThumbTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\thumb")
    local th = s.GetThumbTexture and s:GetThumbTexture()
    if th then th:SetWidth(10) th:SetHeight(18) knob = th end
  end
  s.knob = knob
  -- the Blizzard look: the game's options slider
  local blz = UI.Blizz()
  if blz then
    rim:Hide() track:Hide() fill:Hide()
    s:SetHeight(17)
    s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
      tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    knob:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    knob:SetWidth(32) knob:SetHeight(32)
    if UI.Forever() then s:SetBackdrop(nil) UI.forever.Slider(s, knob) end
  end
  local value = text(s, "GameFontHighlightSmall")
  value:SetPoint("LEFT", s, "RIGHT", 8, 0)
  s.valueText, s.fill = value, fill
  local function snap(v)
    v = min + math.floor((v - min) / step + 0.5) * step
    return tonumber(string.format("%.4f", math.max(min, math.min(max, v))))
  end
  function s:Paint(v)
    value:SetText(fmt(v))
    if blz then return end
    local c = UI:Accent()
    fill:SetTexture(c[1], c[2], c[3], 0.85)
    -- up to the knob's middle (the knob travels the whole width)
    fill:SetWidth(math.max(1, 5 + (width - 12) * (v - min) / (max - min)))
    if knob.SetVertexColor then knob:SetVertexColor(c[1], c[2], c[3], 1) end
  end
  s:SetScript("OnEnter", function() if not blz and this.knob.SetVertexColor then this.knob:SetVertexColor(1, 1, 1, 1) end end)
  s:SetScript("OnLeave", function() this:Paint(snap(this:GetValue() or min)) end)
  function s:SetEnabledState(on)
    self:EnableMouse(on and true or false)
    self:SetAlpha(on and 1 or 0.4)
  end
  function s:SetTo(v)
    v = snap(tonumber(v) or min)
    self.setting = true
    self:SetValue(v)
    self.setting = nil
    self.pending = nil
    self:Paint(v)
  end
  local function commit(f)
    local v = f.pending
    f.pending = nil
    if v ~= nil and onChange then onChange(v) end
  end
  s:SetScript("OnValueChanged", function()
    local v = snap(this:GetValue() or min)
    this:Paint(v)
    if this.setting then return end
    if live then
      this.pending = nil
      if onChange then onChange(v) end
    else
      -- once let go (or still for a moment, if the release goes unseen)
      this.pending = v
      this.commitAt = GetTime() + 0.6
    end
  end)
  s:SetScript("OnMouseUp", function() commit(this) end)
  s:SetScript("OnUpdate", function()
    if this.pending ~= nil and GetTime() >= (this.commitAt or 0)
        and not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then commit(this) end
  end)
  s:SetScript("OnMouseWheel", function()
    this:SetValue(snap((this:GetValue() or min) + (arg1 or 0) * step))
    commit(this)
  end)
  return s
end

-- The game's colour wheel, in the window: a wheel and a brightness bar.
-- onPick(r, g, b) as you drag; w:SetTo(r, g, b) without onPick. w.works is
-- false if this client's wheel couldn't be set up (then the game's own
-- colour picker is used).
local function colorWheel(parent, onPick)
  local cs = CreateFrame("ColorSelect", nil, parent)
  cs:SetWidth(166) cs:SetHeight(128)
  local wheel = cs:CreateTexture(nil, "BORDER")
  wheel:SetWidth(128) wheel:SetHeight(128)
  wheel:SetPoint("TOPLEFT", cs, "TOPLEFT", 0, 0)
  -- the game draws its wheel at a low resolution (jagged rim, banded
  -- colours): it stays there for the clicks, unseen, and a smooth picture of
  -- the same wheel (the same colour at each point) is shown over it
  local smooth = cs:CreateTexture(nil, "ARTWORK")
  smooth:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\wheel")
  smooth:SetAllPoints(wheel)
  local rim = cs:CreateTexture(nil, "ARTWORK")
  rim:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\wheelrim")
  rim:SetAllPoints(wheel)
  rim:SetVertexColor(0, 0, 0, 0.45)
  cs.smooth, cs.rim = smooth, rim
  local wthumb = cs:CreateTexture(nil, "OVERLAY")
  wthumb:SetTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
  wthumb:SetWidth(10) wthumb:SetHeight(10)
  wthumb:SetTexCoord(0, 0.15625, 0, 0.625)
  local bar = cs:CreateTexture(nil, "ARTWORK")
  bar:SetWidth(18) bar:SetHeight(128)
  bar:SetPoint("TOPLEFT", cs, "TOPLEFT", 144, 0)
  local bthumb = cs:CreateTexture(nil, "OVERLAY")
  bthumb:SetTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
  bthumb:SetWidth(32) bthumb:SetHeight(14)
  bthumb:SetTexCoord(0.25, 1, 0, 0.875)
  cs.works = pcall(function()
    cs:SetColorWheelTexture(wheel)
    cs:SetColorWheelThumbTexture(wthumb)
    cs:SetColorValueTexture(bar)
    cs:SetColorValueThumbTexture(bthumb)
  end) and true or false
  -- the game's picture: kept for the clicks, not seen
  wheel:SetAlpha(0)
  wheel:SetVertexColor(1, 1, 1, 0)
  cs:EnableMouse(true)
  cs:SetScript("OnColorSelect", function()
    if this.setting or not onPick then return end
    local r, g, b = this:GetColorRGB()
    -- (setting it can report the same colour back: not a pick)
    local c = this.shown
    if c and math.abs(c[1] - r) + math.abs(c[2] - g) + math.abs(c[3] - b) < 0.004 then return end
    this.shown = { r, g, b }
    onPick(r, g, b)
  end)
  function cs:SetTo(r, g, b)
    self.setting = true
    pcall(self.SetColorRGB, self, r, g, b)
    self.setting = nil
    self.shown = { r, g, b }
  end
  return cs
end

local function paintCard(f)
  -- the Blizzard look: a sunken panel, the window's stone showing through
  -- darker, so lists and panels stand apart from the window around them
  if UI.Blizz() then
    f.flatBg = { 0, 0, 0, 0.62 }
    f:SetBackdropColor(0, 0, 0, 0.62)
    if f.blzSetBorder then f.blzSetBorder(f, 0.5, 0.5, 0.5, 1) end
    return
  end
  local r, g, b = UI:ThemeColor("bg")
  r, g, b = math.min(1, r + 0.02), math.min(1, g + 0.02), math.min(1, b + 0.02)
  f.flatBg = { r, g, b, 0.9 }
  f:SetBackdropColor(r, g, b, 0.9)
end
UI.paintCard = paintCard

-- for the files after this one
shared.colorWheel = colorWheel
shared.dropdown = dropdown
shared.slider = slider
