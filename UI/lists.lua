-- lists.lua
-- Cards, labelled controls, scroll bars and the scrolling list.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function paintCard(f) return UI.paintCard(f) end
local A = sepgp_anim
local ROW_H, cards, flat, headings, text = shared.ROW_H, shared.cards, shared.flat, shared.headings, shared.text

local function card(parent, title)
  local f = CreateFrame("Frame", nil, parent)
  flat(f, 0.05, 0.05, 0.06, 0.9, 0.18, 0.18, 0.2)
  cards[f] = true
  paintCard(f)
  if title then
    local t = UI.TitleText(text(f, "GameFontNormal"))
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText(title)
    f.title = t
    headings[t] = true
    local c = UI:Accent()
    t:SetTextColor(c[1], c[2], c[3])
  end
  return f
end

-- label above a control, at (x, y) inside parent
local function labelled(parent, label, control, x, y)
  local l = UI.TitleText(text(parent, "GameFontDisableSmall", 0.66, 0.66, 0.66))
  l:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  l:SetText(label)
  control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 14)
  return l
end

---------------------------------------------------------------------------
-- Scrolling list: fixed rows, mouse wheel and a scroll bar
-- columns = { {title=, width=, justify=}, ... }
---------------------------------------------------------------------------
-- a list row's background, eased
function UI.FadeRow(row, to, dur)
  local from = row.curBg or row.base or { 1, 1, 1, 0 }
  A:Tween(row, "bg", { from[1], from[2], from[3], from[4] or 0 }, { to[1], to[2], to[3], to[4] or 0 }, A:Dur("hover", dur), function(r, c)
    r.curBg = c
    r.bg:SetTexture(c[1], c[2], c[3], c[4])
  end)
end

-- a ScrollFrame glides to `to`
function UI.ScrollTo(sf, to)
  A:Tween(sf, "scroll", sf:GetVerticalScroll() or 0, to, A:Dur("scroll", 0.14), function(f, v) f:SetVerticalScroll(v) end)
end

-- a list's date cell drawn as "Sat", "12", "21:00" in their own places: the
-- day names start together, the numbers and times end together
function UI.WhenParts(row, item)
  local c = row.cells[1]
  if not row.when then
    local w = c:GetWidth()
    row.when = {}
    local spots = { { "LEFT", 0, 26 }, { "RIGHT", 24, 16 }, { "RIGHT", 40, w - 40 } }
    for i = 1, 3 do
      local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetJustifyH(spots[i][1])
      fs:SetPoint("LEFT", c, "LEFT", spots[i][2], 0)
      fs:SetWidth(spots[i][3])
      fs:SetHeight(c:GetHeight())
      row.when[i] = fs
    end
  end
  local t = item.when
  local parts = { "", "", "" }
  if t then parts = { date("%a", t), tostring(tonumber(date("%d", t))), date("%H:%M", t) } end
  for i = 1, 3 do row.when[i]:SetText(parts[i]) end
end

-- The Blizzard look: the game's scroll arrows (UIPanelScrollUpButton and
-- ...Down), 16 square, at a bar's top and bottom; step(-1 | 1) scrolls.
-- bar.blzArrows(atTop, atBottom) greys out the one that can't go on.
function UI.BlizzArrows(bar, step)
  local function arrow(dir, point)
    local a = CreateFrame("Button", nil, bar)
    a:SetWidth(16) a:SetHeight(16)
    a:SetPoint(point, bar, point, 0, 0)
    local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
    a:SetNormalTexture(base .. "Up")
    a:SetPushedTexture(base .. "Down")
    a:SetDisabledTexture(base .. "Disabled")
    a:SetHighlightTexture(base .. "Highlight", "ADD")
    if UI.Forever() then UI.forever.ScrollArrow(a, dir) end
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
      local t = a[g] and a[g](a)
      if t and t.SetTexCoord and not UI.Forever() then t:SetTexCoord(0.25, 0.75, 0.25, 0.75) end
    end
    a:SetScript("OnClick", function()
      step(dir == "Up" and -1 or 1)
      if PlaySound then PlaySound("UChatScrollButton") end
    end)
    return a
  end
  bar.blzUpB, bar.blzDownB = arrow("Up", "TOP"), arrow("Down", "BOTTOM")
  function bar.blzArrows(atTop, atBottom)
    if atTop then bar.blzUpB:Disable() else bar.blzUpB:Enable() end
    if atBottom then bar.blzDownB:Disable() else bar.blzDownB:Enable() end
  end
end

-- A slim scroll bar on a card's right edge, for lists painted a row at a
-- time (Rankings): bar:Update(offset, total, shown) places the thumb (hidden
-- when everything fits); dragging the thumb or clicking the track calls
-- onScroll(newOffset).
function UI.ScrollBar(parent, onScroll, top, bottom)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(8)
  -- (the Blizzard look: inside the card's border, not on it)
  local ex = UI.Blizz() and -5 or -2
  b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", ex, top or -34)
  b:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", ex, bottom or 8)
  b:RegisterForClicks("LeftButtonUp")
  local track = b:CreateTexture(nil, "BACKGROUND")
  track:SetTexture(1, 1, 1, 0.06)
  track:SetWidth(4)
  track:SetPoint("TOP", b, "TOP", 0, 0)
  track:SetPoint("BOTTOM", b, "BOTTOM", 0, 0)
  local th = CreateFrame("Button", nil, b)
  th:SetWidth(8)
  local tt = th:CreateTexture(nil, "ARTWORK")
  tt:SetTexture(1, 0.78, 0.35, 0.6)
  tt:SetWidth(4)
  tt:SetPoint("TOP", th, "TOP", 0, 0)
  tt:SetPoint("BOTTOM", th, "BOTTOM", 0, 0)
  th:SetScript("OnEnter", function() tt:SetTexture(1, 0.82, 0.4, 0.95) end)
  th:SetScript("OnLeave", function() if not this.drag then tt:SetTexture(1, 0.78, 0.35, 0.6) end end)
  -- the Blizzard look: the game's scroll knob on a dark track
  -- (arrows above and below, the knob between them)
  local pad = 0
  if UI.Blizz() then
    b:SetWidth(16) th:SetWidth(16)
    pad = 16
    track:SetTexture(0, 0, 0, 0.35) track:SetWidth(14)
    track:ClearAllPoints()
    track:SetPoint("TOP", b, "TOP", 0, -pad)
    track:SetPoint("BOTTOM", b, "BOTTOM", 0, pad)
    -- (as UIPanelScrollBarTemplate's thumb: 18 x 24, the same cut)
    tt:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    tt:SetTexCoord(0.2, 0.8, 0.125, 0.875)
    tt:SetVertexColor(1, 1, 1, 1)
    tt:SetWidth(18)
    if UI.Forever() then UI.forever.Thumb(th, tt) UI.forever.Track(track) end
    local keep = function() end
    th:SetScript("OnEnter", keep) th:SetScript("OnLeave", keep)
    b.blz = true
    UI.BlizzArrows(b, function(d)
      onScroll(math.max(0, math.min(math.max(0, b.total - b.shown), b.offset + d * math.max(1, math.floor(b.shown / 8)))))
    end)
  end
  b.thumb, b.offset, b.total, b.shown = th, 0, 0, 0
  -- its height from its edges on screen: GetHeight() of a frame held by
  -- two anchors can come back short in the game, which stopped the thumb
  -- above the bottom
  local function height()
    local t, bt = b:GetTop(), b:GetBottom()
    if t and bt and t > bt then return t - bt end
    return b:GetHeight() or 0
  end
  local function span() return math.max(1, height() - 2 * pad - (th:GetHeight() or 0)) end
  local function most() return math.max(0, b.total - b.shown) end
  local function cursorY()
    local _, y = GetCursorPosition()
    return (y or 0) / ((b.GetEffectiveScale and b:GetEffectiveScale()) or 1)
  end
  function b:Update(offset, total, shown)
    self.offset, self.total, self.shown = offset or 0, total or 0, shown or 0
    if self.total <= self.shown then self:Hide() return end
    self:Show()
    local h = height()
    th:SetHeight(pad > 0 and 24 or math.max(16, h * self.shown / self.total))
    th:ClearAllPoints()
    th:SetPoint("TOP", self, "TOP", 0, -pad - span() * self.offset / most())
    if self.blzArrows then self.blzArrows(self.offset <= 0, self.offset >= most()) end
  end
  th:RegisterForDrag("LeftButton")
  th:SetScript("OnMouseDown", function()
    this.drag, this.fromY, this.fromOff = true, cursorY(), b.offset
  end)
  th:SetScript("OnMouseUp", function()
    this.drag = nil
    if not b.blz and (not MouseIsOver or not MouseIsOver(this)) then tt:SetTexture(1, 0.78, 0.35, 0.6) end
  end)
  th:SetScript("OnUpdate", function()
    if not this.drag then return end
    local v = this.fromOff + (this.fromY - cursorY()) / span() * most()
    v = math.max(0, math.min(most(), math.floor(v + 0.5)))
    if v ~= b.offset then onScroll(v) end
  end)
  -- a click on the track: a page towards it
  b:SetScript("OnClick", function()
    local top = this:GetTop()
    if not top then return end
    local above = cursorY() > (th:GetTop() or top)
    local v = b.offset + (above and -1 or 1) * math.max(1, b.shown - 1)
    onScroll(math.max(0, math.min(most(), v)))
  end)
  b:Hide()
  return b
end

local function list(parent, columns, nrows, decorate)
  local L = CreateFrame("Frame", nil, parent)
  L.rows, L.data, L.offset = {}, {}, 0
  -- (the Blizzard look: rows inside the box's thick border, not over it)
  local blz = UI.Blizz()
  local RX = blz and 4 or 0
  -- rows for the shortest row height (Settings > Windows), so a compact list
  -- fills its space too
  nrows = math.ceil(nrows * ROW_H / 16)
  -- and spare rows for a taller window: L:Fit shows as many as fit
  L.nrows, L.maxRows = nrows, nrows + 14
  nrows = L.maxRows
  L.rowH = tonumber(A:Pref("listRowH")) or ROW_H
  UI.lists[L] = true
  -- a panel behind it, like every card (Rankings, Settings): the same dark
  -- background and border, so all tables look alike
  local panel = CreateFrame("Frame", nil, L)
  panel:SetPoint("TOPLEFT", L, "TOPLEFT", 0, 2)
  panel:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", 0, -4)
  if panel.SetFrameLevel and L.GetFrameLevel then panel:SetFrameLevel(math.max(0, (L:GetFrameLevel() or 1) - 1)) end
  flat(panel, 0.05, 0.05, 0.06, 0.9, 0.18, 0.18, 0.2)
  cards[panel] = true
  paintCard(panel)
  L.panel = panel
  -- columns.indent: room before the first column (a place number, say)
  local x = 6 + (columns.indent or 0)
  L.headers = {}
  -- (the Blizzard look's column tabs are taller: the rows start a little lower)
  -- (inside the box, under its top border: 4 lower, the rows too)
  if blz then L.headH = 30 end
  for i, col in ipairs(columns) do
    -- a header is a button: L.onHeaderClick(i), when set, sorts by it
    local hb = CreateFrame("Button", nil, L)
    hb:SetPoint("TOPLEFT", L, "TOPLEFT", x + RX, blz and -9 or 2)
    hb:SetWidth(col.width) hb:SetHeight(16)
    local h = UI.AccentText(text(hb, "GameFontNormalSmall", 1, 0.72, 0.3, col.justify or "LEFT"))
    h:SetAllPoints(hb)
    -- (headers in Title Case, like the cards' tables)
    h:SetText(col.title or "")
    hb.text, hb.title, hb.index, hb.justify = h, UI.Title(col.title or ""), i, col.justify
    hb:SetScript("OnClick", function() if L.onHeaderClick then L.onHeaderClick(this.index) end end)
    hb:SetScript("OnEnter", function() if L.onHeaderClick and not this.blz then this.text:SetTextColor(1, 0.9, 0.6) end end)
    hb:SetScript("OnLeave", function() if this.blz then return end local c = UI:Accent() this.text:SetTextColor(c[1], c[2], c[3]) end)
    -- the Blizzard look: the auction house's column tabs (WhoFrame's art),
    -- joined end to end, the label in white, the sort arrow the game's
    if blz then
      UI.BlizzColumn(hb, col.width + 8, h)
      -- (the first tab reaches back over the place numbers' room: no
      -- bare piece before it)
      local ind = columns.indent or 0
      if i == 1 and ind > 0 then
        local p1, rel1, rp1, x1, y1 = hb:GetPoint(1)
        hb:ClearAllPoints() hb:SetPoint(p1, rel1, rp1, x1 - ind, y1)
        hb:SetWidth(col.width + 8 + ind)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", hb, "TOPLEFT", 4 + ind, 0)
        h:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -4, 0)
      end
    end
    L.headers[i] = hb
    col.x = x
    x = x + col.width + 8
  end
  -- (the Blizzard look: the column tabs are the list's top: the box starts
  -- at their foot, so they stand on its edge (its line no longer runs
  -- through them), the first from its left side, the last to its right
  -- over the scroll bar; dark inside, as the list)
  local last = L.headers[table.getn(L.headers)]
  if blz and last then
    if last.blzDiv then for _, d in ipairs(last.blzDiv) do d:Hide() end end
    local p1, rel1, rp1, x1, y1 = last:GetPoint(1)
    last:SetPoint("TOPRIGHT", L, "TOPRIGHT", -4, y1)
    -- (a right-aligned title still ends where its column's text does, not
    -- at the tab's far end)
    local lc = columns[table.getn(columns)]
    if last.text and lc.justify == "RIGHT" then
      last.text:ClearAllPoints()
      last.text:SetPoint("TOPLEFT", last, "TOPLEFT", 4, 1)
      last.text:SetPoint("BOTTOMRIGHT", last, "BOTTOMLEFT", 4 + lc.width, 1)
    end
    local first = L.headers[1]
    local fp, frel, frp, fx, fy = first:GetPoint(1)
    -- (4 in: inside the box's border; its title over the rows' text)
    first:ClearAllPoints()
    first:SetPoint(fp, frel, frp, 4, fy)
    first:SetWidth(columns[1].width + 8 + (columns.indent or 0) + (fx or 0) - 4)
    if first.text then
      first.text:ClearAllPoints()
      first.text:SetPoint("TOPLEFT", first, "TOPLEFT", 6 + (columns.indent or 0) + RX - 4, 1)
      first.text:SetPoint("BOTTOMRIGHT", first, "BOTTOMRIGHT", -4, 1)
    end
    for _, hb in ipairs(L.headers) do
      local fill = hb:CreateTexture(nil, "BACKGROUND")
      fill:SetTexture(0, 0, 0, 0)
      fill:SetPoint("TOPLEFT", hb, "TOPLEFT", 2, -3)
      fill:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -2, 0)
      hb.blzFill = fill
    end
    -- (the box takes the column tabs in: its border round them, so they
    -- are its top row, not set on it; a view's tabs stand on its edge)
    panel:ClearAllPoints()
    -- (exactly the list's own box: level with the cards beside it)
    panel:SetPoint("TOPLEFT", L, "TOPLEFT", 0, (fy or -4) + 4)
    panel:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", 0, 0)
  end
  -- mark the sorted column with an arrow, by its title
  function L:MarkSorted(i, desc)
    for j, hb in ipairs(self.headers) do
      hb.text:SetText(hb.title)
      if j == i then UI.SortArrow(hb, desc) elseif hb.arrow then hb.arrow:Hide() end
    end
  end
  local line = L:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.2, 0.2, 0.23, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", L, "TOPLEFT", RX, -15)
  line:SetPoint("TOPRIGHT", L, "TOPRIGHT", -14 - RX, -15)
  if blz then line:Hide() end
  for r = 1, nrows do
    local row = CreateFrame("Button", nil, L)
    row:SetHeight(L.rowH)
    row:SetPoint("TOPLEFT", L, "TOPLEFT", RX, -(L.headH or 18) - (r - 1) * L.rowH)
    row:SetPoint("RIGHT", L, "RIGHT", -(blz and 18 or 14) - RX, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.isListRow = true
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints(row)
    hl:SetTexture(1, 1, 1, 0)
    row.bg = hl
    row.cells = {}
    for i, col in ipairs(columns) do
      local c = text(row, "GameFontHighlightSmall", nil, nil, nil, col.justify or "LEFT")
      c:SetPoint("LEFT", row, "LEFT", col.x, 0)
      c:SetWidth(col.width)
      -- the last column, left-aligned: to the row's end (more room for it on
      -- a wider window, and less cutting off on small screens)
      if i == table.getn(columns) and (col.justify or "LEFT") == "LEFT" then
        c:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      end
      c:SetHeight(L.rowH)
      row.cells[i] = c
    end
    row:SetScript("OnEnter", function()
      local b = this.base or { 1, 1, 1, 0 }
      UI.FadeRow(this, { b[1], b[2], b[3], math.max(b[4] or 0, 0) + 0.07 }, 0.1)
      if this.item and L.onEnter then L.onEnter(this, this.item) end
    end)
    row:SetScript("OnLeave", function()
      UI.FadeRow(this, this.base or { 1, 1, 1, 0 }, 0.2)
      GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function()
      if this.item and L.onClick then L.onClick(this, this.item, arg1) end
    end)
    if decorate then decorate(row) end
    L.rows[r] = row
  end
  local sb = CreateFrame("Slider", nil, L)
  sb:SetOrientation("VERTICAL")
  sb:SetWidth(10)
  sb:SetPoint("TOPRIGHT", L, "TOPRIGHT", 0, -18)
  sb:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", 0, 0)
  flat(sb, 0.03, 0.03, 0.04, 1, 0.15, 0.15, 0.17)
  sb:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
  local thumb = sb:GetThumbTexture()
  if thumb then thumb:SetVertexColor(0.42, 0.35, 0.12) thumb:SetWidth(10) thumb:SetHeight(24) end
  -- the Blizzard look: the game's scroll bar, its arrows above and below
  if UI.Blizz() then
    sb:SetBackdrop(nil)
    sb:SetWidth(16)
    sb:ClearAllPoints()
    -- (inside the box's border, under the column tabs, between its arrows)
    sb:SetPoint("TOPRIGHT", L, "TOPRIGHT", -RX, -(L.headH or 22) - 16)
    sb:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", -RX, 20)
    local tr = sb:CreateTexture(nil, "BACKGROUND")
    tr:SetTexture(0, 0, 0, 0.35)
    tr:SetPoint("TOPLEFT", sb, "TOPLEFT", 1, 0) tr:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -1, 0)
    sb:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    thumb = sb:GetThumbTexture()
    -- (its own colours: the Modern brown tint is on the same texture)
    if thumb then thumb:SetVertexColor(1, 1, 1, 1) thumb:SetWidth(18) thumb:SetHeight(24) thumb:SetTexCoord(0.2, 0.8, 0.125, 0.875) end
    if thumb and UI.Forever() then
      UI.forever.Thumb(sb, thumb)
      UI.forever.Track(tr)
      tr:ClearAllPoints()
      tr:SetPoint("TOP", sb, "TOP", 0, 0) tr:SetPoint("BOTTOM", sb, "BOTTOM", 0, 0)
    end
    local holder = CreateFrame("Frame", nil, L)
    holder:SetWidth(16)
    holder:SetPoint("TOPRIGHT", L, "TOPRIGHT", -RX, -(L.headH or 22))
    holder:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", -RX, 4)
    UI.BlizzArrows(holder, function(d)
      local lo, hi = sb:GetMinMaxValues()
      sb:SetValue(math.max(lo or 0, math.min(hi or 0, (sb:GetValue() or 0) + d)))
    end)
    sb.blzHolder = holder
  end
  sb:SetValueStep(1)
  sb:SetMinMaxValues(0, 0)
  sb:SetValue(0)
  sb:SetScript("OnValueChanged", function()
    local v = math.floor((this:GetValue() or 0) + 0.5)
    if this.blzHolder then
      local lo, hi = this:GetMinMaxValues()
      this.blzHolder.blzArrows(v <= (tonumber(lo) or 0), v >= (tonumber(hi) or 0))
    end
    if v ~= L.offset then L.offset = v L:Render() end
  end)
  L.scrollbar = sb
  L:EnableMouseWheel(true)
  -- the wheel glides there a row at a time
  L:SetScript("OnMouseWheel", function()
    local max = math.max(0, table.getn(L.data) - L.nrows)
    local from = L.target or L.offset
    local to = math.max(0, math.min(max, from - (arg1 or 0) * 3))
    L.target = to
    A:Tween(L, "scroll", L.offset, to, A:Dur("scroll", 0.12), function(l, v, done)
      v = math.floor(v + 0.5)
      if done >= 1 then v = to l.target = nil end
      if v ~= l.offset then l.offset = v sb:SetValue(v) l:Render() end
    end)
  end)
  -- show only the rows that fit the list's height (the rest scroll)
  -- The list's height and the rows' spacing are read the same way (screen
  -- edges), so a UI scale can't skew the count: GetHeight() of a frame sized
  -- by its anchors came back ~20% short on some clients, which left the
  -- standings with 14 of their 18 rows and empty space under them.
  function L:Fit()
    local h
    local okm, top, bottom, r1, r2 = pcall(function()
      return self:GetTop(), self:GetBottom(), self.rows[1] and self.rows[1]:GetTop(), self.rows[2] and self.rows[2]:GetTop()
    end)
    if okm and top and bottom and r1 and r2 and r1 > r2 and top > bottom then
      h = (top - bottom) * (self.step or self.rowH) / (r1 - r2)
    else
      h = self:GetHeight()
    end
    if h and h > 40 then
      -- (the Blizzard look: a little room under the last row, clear of the
      -- box's bottom border)
      local room = h - (self.headH or 18) - (UI.Blizz() and 4 or 0)
      self.nrows = math.max(1, math.min(self.maxRows, math.floor(room / self.rowH + 0.01)))
      -- the rows share what's left under the last one, so they reach the
      -- bottom of the box instead of leaving a band (a pixel or two each)
      local step = self.rowH
      if self.nrows < self.maxRows then step = math.min(self.rowH * 1.5, room / self.nrows) end
      self:Space(step)
    end
  end
  -- place the rows `step` apart, each as tall
  function L:Space(step)
    if self.step and math.abs(self.step - step) < 0.05 then return end
    self.step = step
    for r, row in ipairs(self.rows) do
      row:SetHeight(step)
      A:Stop(row, "reveal")
      row.revealAt, row.revealAt2 = nil, nil
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", self, "TOPLEFT", RX, -(blz and self.headH or 18) - (r - 1) * step)
      row:SetPoint("RIGHT", self, "RIGHT", -(self.wideRows and 0 or (blz and 18 or 14)) - RX, 0)
      for _, c in ipairs(row.cells) do c:SetHeight(step) end
    end
  end
  -- Settings > Windows: compact, normal or comfortable rows
  function L:SetRowHeight(h)
    h = math.max(14, math.min(28, h or ROW_H))
    if h == self.rowH then if self.data then self:Render() end return end
    self.rowH = h
    self.step = nil
    self:Space(h)
    if self.data then self:SetData(self.data) end
  end
  -- anchors can settle after the list was first filled: fit again on show
  L:SetScript("OnShow", function() if this.data then this:SetData(this.data) end end)
  L:SetScript("OnSizeChanged", function() this:Fit() if this.data then this:SetData(this.data) end end)
  function L:SetData(data)
    self:Fit()
    self.data = data or {}
    local max = math.max(0, table.getn(self.data) - self.nrows)
    if self.offset > max then self.offset = max end
    self.scrollbar:SetMinMaxValues(0, max)
    self.scrollbar:SetValue(self.offset)
    if max == 0 then self.scrollbar:Hide() else self.scrollbar:Show() end
    -- (the Blizzard look: with no scroll bar the rows' shading runs to the
    -- box's right side, under the last column)
    if blz and self.wideRows ~= (max == 0) then
      self.wideRows = (max == 0)
      for _, row in ipairs(self.rows) do
        row:SetPoint("RIGHT", self, "RIGHT", -(max == 0 and 0 or 18) - RX, 0)
      end
    end
    local hb = self.scrollbar.blzHolder
    if hb then UI.ShowIf(hb, max > 0) hb.blzArrows(self.offset <= 0, self.offset >= max) end
    self:Render()
  end
  -- L:Reveal(): the next fill comes in row by row (a view or filter just
  -- changed; picking from a menu or a switch does it on its own)
  function L:Reveal() self.revealNext = true end
  function L:Render()
    for r = self.nrows + 1, self.maxRows do self.rows[r].item = nil self.rows[r]:Hide() end
    local reveal = self.revealNext or (UI.kitReveal and GetTime() - UI.kitReveal < 0.35)
    self.revealNext = nil
    if reveal and not (self:IsVisible() and A:On("tabs")) then reveal = false end
    if reveal then UI.kitReveal = nil end
    local shown = 0
    for r = 1, self.nrows do
      local row = self.rows[r]
      local item = self.data[r + self.offset]
      local before = row.shownKey
      local beforeBg = row.base
      row.item = item
      row.shownKey = item and (item.key or item.cells[1]) or nil
      if item then
        for i = 1, table.getn(columns) do
          row.cells[i]:SetText(item.cells[i] or "")
          UI.FitText(row.cells[i])
        end
        -- every other row a little lighter, if chosen
        local stripe = A:Pref("listStripes") and math.mod(r + self.offset, 2) == 0
        row.base = item.bg or (stripe and { 1, 1, 1, 0.035 }) or { 1, 1, 1, 0 }
        local b0 = beforeBg
        if not reveal and before and before == row.shownKey and b0 and row:IsVisible()
            and (b0[1] ~= row.base[1] or b0[2] ~= row.base[2] or b0[3] ~= row.base[3] or (b0[4] or 0) ~= (row.base[4] or 0)) then
          -- the same row picked or let go: its colour eases over
          row.curBg = row.curBg or b0
          UI.FadeRow(row, row.base, 0.18)
        elseif not (row.curBg and A:Busy(row, "bg") and before == row.shownKey) then
          A:Stop(row, "bg")
          row.curBg = nil
          row.bg:SetTexture(unpack(row.base))
        end
        local alpha = item.alpha or 1
        row:SetAlpha(alpha)
        if self.renderRow then self.renderRow(row, item) end
        row:Show()
        shown = shown + 1
        if reveal then
          -- one after another, each sliding the last few pixels in
          local p1, rel, rp, x0, y0 = row:GetPoint(1)
          if row.revealAt then p1, rel, rp, x0, y0 = unpack(row.revealAt)
          else
            local q1, qrel, qrp, qx, qy = row:GetPoint(2)
            row.revealAt2 = q1 and { q1, qrel, qrp, qx or 0, qy or 0 } or nil
          end
          local delay = math.min(shown - 1, 14) * 0.022
          local d = 0.2 + delay
          local lead = delay / d
          row.revealAt = p1 and { p1, rel, rp, x0 or 0, y0 or 0 } or nil
          A:Stop(row, "entrance")
          row:SetAlpha(0)
          A:Tween(row, "reveal", 0, 1, A:Dur("tabs", d), function(o, v)
            local t = math.max(0, (v - lead) / (1 - lead))
            local e = A.ease.out(t)
            o:SetAlpha(alpha * e)
            local at = o.revealAt
            if at then
              o:ClearAllPoints()
              o:SetPoint(at[1], at[2], at[3], at[4] + (1 - e) * 8, at[5])
              -- (the row's other edge, if it had one, follows)
              if o.revealAt2 then local b2 = o.revealAt2 o:SetPoint(b2[1], b2[2], b2[3], b2[4] + (1 - e) * 8, b2[5]) end
            end
          end, function(o) o.revealAt, o.revealAt2 = nil, nil end, A.ease.linear)
        end
      else
        row:Hide()
      end
    end
  end
  return L
end

-- for the files after this one
shared.card = card
shared.labelled = labelled
shared.list = list
