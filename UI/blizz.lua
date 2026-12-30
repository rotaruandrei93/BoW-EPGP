-- blizz.lua
-- Rounded corners, and the Blizzard look's window frames, title bars, stone,
-- depth and boxes.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared

-- Rounded corners: the fill is the backdrop's middle (inset by the corner)
-- and eight textures around it, in the lowest layer: four bands and four
-- quarter discs (Textures\roundfill); the outline a line on each side and a
-- quarter ring in each corner (Textures\roundring). (Not the backdrop's own
-- edge: the game draws that over the frame's BORDER layer, which hid half of
-- a switch's sliding fill.) The frame's SetBackdropColor /
-- SetBackdropBorderColor are turned to paint those, so every caller (hover
-- fades, the accent, the theme) works as before.
-- Sizes are in screen pixels (a corner 6, the outline 1): a UI unit is less
-- than a pixel on a scaled-down UI, and a line one unit thick could come out
-- as no line at all.
local FILL_EDGE = "Interface\\AddOns\\BoW-EPGP\\Textures\\roundfill"
local RING = "Interface\\AddOns\\BoW-EPGP\\Textures\\roundring"
local CORNER_PX = 6
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local rounds = setmetatable({}, { __mode = "k" })
-- one screen pixel, in frame f's units
local function pixelOf(f)
  local _, _, ph = string.find(tostring(GetCVar and GetCVar("gxResolution") or ""), "%d+x(%d+)")
  ph = tonumber(ph)
  local sc = (f.GetEffectiveScale and f:GetEffectiveScale()) or 1
  if not ph or ph <= 0 or not sc or sc <= 0 then return 1 end
  return 768 / (ph * sc)
end
-- four bands between the corners: { point, x, y, point, x, y, width, height }
local function bands(R, t)
  return { { "TOPLEFT", R, 0, "TOPRIGHT", -R, 0, nil, t }, { "BOTTOMLEFT", R, 0, "BOTTOMRIGHT", -R, 0, nil, t },
    { "TOPLEFT", 0, -R, "BOTTOMLEFT", 0, R, t, nil }, { "TOPRIGHT", 0, -R, "BOTTOMRIGHT", 0, R, t, nil } }
end
local function place(frame, tx, sp)
  tx:ClearAllPoints()
  tx:SetPoint(sp[1], frame, sp[1], sp[2], sp[3])
  tx:SetPoint(sp[4], frame, sp[4], sp[5], sp[6])
  if sp[7] then tx:SetWidth(sp[7]) end
  if sp[8] then tx:SetHeight(sp[8]) end
end
-- size the corners and the outline for the frame's scale now (again when it changed)
local function fitRound(frame, force)
  if frame.roundOff then return end
  local px = pixelOf(frame)
  if not force and frame.roundPx and math.abs(frame.roundPx - px) < 0.001 then return end
  frame.roundPx = px
  local R = CORNER_PX * px
  frame.setBackdrop(frame, { bgFile = "Interface\\Buttons\\WHITE8X8", tile = false,
    insets = { left = R, right = R, top = R, bottom = R } })
  for k = 1, 4 do
    frame.ring[k]:SetWidth(R) frame.ring[k]:SetHeight(R)
    frame.fills[k]:SetWidth(R) frame.fills[k]:SetHeight(R)
  end
  for k, sp in ipairs(bands(R, px)) do place(frame, frame.ring[4 + k], sp) end
  for k, sp in ipairs(bands(R, R)) do place(frame, frame.fills[4 + k], sp) end
  -- (a new backdrop starts without colours: the ones it had)
  local bg = frame.roundBg
  if bg then frame.setBg(frame, bg[1], bg[2], bg[3], bg[4]) end
end
local function round(frame)
  if frame.rounded then return end
  frame.rounded = true
  rounds[frame] = true
  local ring, fills = {}, {}
  -- the corners: the fill's quarter discs (pieces 5-8 of the strip), the
  -- outline's top-left ring flipped for the others
  for k, c in ipairs({ { 0, 1, 0, 1 }, { 1, 0, 0, 1 }, { 0, 1, 1, 0 }, { 1, 0, 1, 0 } }) do
    local f = frame:CreateTexture(nil, "BACKGROUND")
    f:SetTexture(FILL_EDGE)
    f:SetTexCoord((3 + k) / 8, (4 + k) / 8, 0, 1)
    f:SetPoint(CORNERS[k], frame, CORNERS[k], 0, 0)
    fills[k] = f
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetTexture(RING)
    t:SetTexCoord(c[1], c[2], c[3], c[4])
    t:SetPoint(CORNERS[k], frame, CORNERS[k], 0, 0)
    ring[k] = t
  end
  for k = 1, 4 do
    local f = frame:CreateTexture(nil, "BACKGROUND")
    f:SetTexture("Interface\\Buttons\\WHITE8X8")
    fills[4 + k] = f
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    ring[4 + k] = t
  end
  frame.ring, frame.fills = ring, fills
  frame.setBackdrop, frame.setBg = frame.SetBackdrop, frame.SetBackdropColor
  frame.SetBackdropColor = function(self, r, g, b, a)
    fitRound(self)
    self.roundBg = { r, g, b, a }
    self.setBg(self, r, g, b, a)
    for _, t in ipairs(self.fills) do t:SetVertexColor(r, g, b, a or 1) end
  end
  frame.SetBackdropBorderColor = function(self, r, g, b, a)
    fitRound(self)
    self.ringColor = { r, g, b, a or 1 }
    for _, t in ipairs(self.ring) do t:SetVertexColor(r, g, b, a or 1) end
  end
  frame.GetBackdropBorderColor = function(self)
    local c = self.ringColor or { 0.18, 0.18, 0.2, 1 }
    return c[1], c[2], c[3], c[4]
  end
  -- SetBackdrop(nil): no box at all (a Settings section over its panel), so
  -- the corners, bands and outline go too; any other: the rounded box again
  frame.SetBackdrop = function(self, bd)
    if bd == nil then
      self.roundOff = true
      self.setBackdrop(self, nil)
      for _, t in ipairs(self.ring) do t:Hide() end
      for _, t in ipairs(self.fills) do t:Hide() end
      return
    end
    self.roundOff = nil
    for _, t in ipairs(self.ring) do t:Show() end
    for _, t in ipairs(self.fills) do t:Show() end
    fitRound(self, true)
  end
  fitRound(frame, true)
end
UI.Round = round
-- after a scale change (Settings, the window opening): every rounded frame
-- to its new pixel size
function UI:FitRounds()
  for f in pairs(rounds) do fitRound(f) end
end

-- frame.square = true before flat(): square corners (thin strips, a frame
-- shorter than two corners)
-- The Blizzard look's boxes: the tooltip's border and background. A grey
-- edge asked for comes out the game's light grey; a coloured one (a pick, a
-- bid's colour) keeps its hue, brightened to show on the texture.
UI.BLZ_BOX = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
UI.BLZ_WIN = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 11, top = 11, bottom = 11 } }
-- The Blizzard look's window background: the game's textured stone (the
-- quest log's and the options window's), tiled. Older clients without it:
-- the dialog background. (SetTexture says whether the file loaded, when the
-- client reports it at all: a file every client has is tried first.)
UI.BLZ_STONE = "Interface\\AddOns\\BoW-EPGP\\Textures\\stone"
UI.BLZ_INSET = "Interface\\AddOns\\BoW-EPGP\\Textures\\inset"
UI.BLZ_STONES = { { "Interface\\FrameGeneral\\UI-Background-Rock", 256 },
  { "Interface\\FrameGeneral\\UI-Background-Marble", 256 } }
function UI.BlizzStone(tx)
  local reports = tx:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
  tx.tileSize = 64
  for _, st in ipairs(UI.BLZ_STONES) do
    local loaded = tx:SetTexture(st[1])
    if loaded or not reports then tx.tileSize = st[2] tx.stone = st[1] return st[1] end
  end
  tx:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
  return nil
end
-- The Blizzard look's frame (our own art, Textures\metalframe): an iron
-- band 8 wide round the window, its corners cut, laid over the window's
-- edge on a frame of its own above everything in it. The art is the
-- frame's top-left corner; the other corners are it mirrored, the edges its
-- straight part stretched (the band is the same all along).
UI.BLZ_METAL = "Interface\\AddOns\\BoW-EPGP\\Textures\\metalframe"
UI.BLZ_KNOT = "Interface\\AddOns\\BoW-EPGP\\Textures\\metalknot"
UI.BLZ_T = 8
local function metalTex(m, layer, l, r, t, b)
  local tx = m:CreateTexture(nil, layer or "OVERLAY")
  tx:SetTexture(UI.BLZ_METAL)
  tx:SetTexCoord(l, r, t, b)
  return tx
end
-- The game's own metal frame, as Turtle WoW draws its character sheet: cut
-- from that sheet's pictures (Interface\PaperDollInfoFrame\UI-Character-
-- CharacterTab-L1 and -R1, which Turtle redrew): its silver line with a cut
-- corner, its title bar, the close button's box at the bar's end. One
-- texel is one unit, as on the sheet. Our own drawing instead with
-- sepgp_ownFrame set.
UI.BLZ_TW_L = "Interface\\PaperDollInfoFrame\\UI-Character-CharacterTab-L1"
UI.BLZ_TW_R = "Interface\\PaperDollInfoFrame\\UI-Character-CharacterTab-R1"
-- the pieces: file, texcoords (left, right, top, bottom), size
local TW = {
  corner = { "R", 249 / 360, 269 / 360, 33 / 720, 63 / 720, 7.1, 10.7 },   -- the box's top-right corner
  line = { "L", 384 / 720, 684 / 720, 33 / 720, 50 / 720, 0, 6 },         -- the title bar's top line
  edge = { "R", 258 / 360, 269 / 360, 213 / 720, 303 / 720, 3.9, 0 },     -- the right edge
  band = { "L", 384 / 720, 684 / 720, 33 / 720, 108 / 720, 0, 26.7 },     -- the title bar
  box = { "R", 189 / 360, 269 / 360, 33 / 720, 108 / 720, 28.4, 26.7 },   -- its end: the close button's box
}
UI.BLZ_TW = TW
-- the pieces in use: the ForeverUI look has its own
local function art() return UI.Forever() and UI.forever.FRAME or TW end
function UI.GameArt()
  if UI.gameArt == nil then UI.gameArt = not sepgp_ownFrame or UI.Forever() end
  return UI.gameArt
end
-- a piece; `fx`/`fy` mirror it
local function twTex(m, key, fx, fy, layer)
  local pc = art()[key]
  local tx = m:CreateTexture(nil, layer or "OVERLAY")
  tx:SetTexture(pc[1] == "L" and UI.BLZ_TW_L or pc[1] == "R" and UI.BLZ_TW_R or pc[1])
  local l, r, tp, b = pc[2], pc[3], pc[4], pc[5]
  if fx then l, r = r, l end
  if fy then tp, b = b, tp end
  tx:SetTexCoord(l, r, tp, b)
  if pc[6] > 0 then tx:SetWidth(pc[6]) end
  if pc[7] > 0 then tx:SetHeight(pc[7]) end
  return tx
end
-- a piece repeated at its own size along a side of `f` (stretched, it went
-- blurry): `p` the side's start ("TOPLEFT", ...), `x`, `y` its offset there,
-- `a`, `b` the room left free at each end; `vert`: down the side. The
-- last piece is cut short. Laid out again when `f` changes size.
local function twStrip(m, f, key, fx, fy, layer, p, x, y, a, b, vert)
  local pc = art()[key]
  local full = (pc[1] == "L" and 512 or 256) / 2
  local seg = pc[8] or (vert and (pc[5] - pc[4]) * 512 / 2 or (pc[3] - pc[2]) * full)
  local st = { pieces = {} }
  function st.lay()
    local ew, eh = UI.EdgeSize(f)
    local len = (vert and eh or ew) - a - b
    if len <= 0 then len = 0 end
    local n = math.max(1, math.ceil(len / seg - 0.01))
    for i = 1, math.max(n, table.getn(st.pieces)) do
      local tx = st.pieces[i]
      if i > n then
        if tx then tx:Hide() tx.twCut = true end
      else
        if tx then tx.twCut = nil end
        if not tx then tx = twTex(m, key, fx, fy, layer) st.pieces[i] = tx end
        local off = (i - 1) * seg
        local w = math.max(1, math.min(seg, len - off))
        local k = w / seg
        local l, r, tp, bt = pc[2], pc[3], pc[4], pc[5]
        if vert then bt = tp + (bt - tp) * k else r = l + (r - l) * k end
        if fx then l, r = r, l end
        if fy then tp, bt = bt, tp end
        tx:SetTexCoord(l, r, tp, bt)
        tx:ClearAllPoints()
        local sx = string.find(p, "RIGHT") and -1 or 1
        local sy = string.find(p, "BOTTOM") and 1 or -1
        if vert then
          tx:SetHeight(w)
          tx:SetPoint(p, f, p, x, y + sy * (a + off))
        else
          tx:SetWidth(w)
          tx:SetPoint(p, f, p, x + sx * (a + off), y)
        end
        if m.off then tx:Hide() else tx:Show() end
      end
    end
  end
  st.lay()
  m.twStrips = m.twStrips or {}
  table.insert(m.twStrips, st)
  if not f.twSized and f.SetScript then
    f.twSized = true
    local old = f.GetScript and f:GetScript("OnSizeChanged")
    f:SetScript("OnSizeChanged", function()
      if old then old() end
      for _, h in ipairs(f.twHolders or {}) do
        for _, s2 in ipairs(h.twStrips or {}) do s2.lay() end
      end
    end)
  end
  f.twHolders = f.twHolders or {}
  local known
  for _, h in ipairs(f.twHolders) do if h == m then known = true end end
  if not known then table.insert(f.twHolders, m) end
  return st
end
-- the frame round a window: the cut corner four ways, the top line along
-- the top (turned over along the bottom), the edge down each side
local function gameFrame(f, m)
  -- (ForeverUI's pieces have a shadow, which lies outside the window)
  local ox, oy = art().outX or 0, art().outY or 0
  local C, CH = art().corner[6] - ox, art().corner[7] - oy
  local function corner(p, fx, fy)
    local tx = twTex(m, "corner", fx, fy)
    tx:SetPoint(p, m, p, fx and -ox or ox, fy and -oy or oy)
    return tx
  end
  corner("TOPLEFT", true, false)
  corner("TOPRIGHT", false, false)
  corner("BOTTOMLEFT", true, true)
  corner("BOTTOMRIGHT", false, true)
  twStrip(m, f, "line", false, false, nil, "TOPLEFT", 0, oy, C, C)
  twStrip(m, f, "line", false, true, nil, "BOTTOMLEFT", 0, -oy, C, C)
  twStrip(m, f, "edge", true, false, nil, "TOPLEFT", -ox, 0, CH, CH, true)
  twStrip(m, f, "edge", false, false, nil, "TOPRIGHT", ox, 0, CH, CH, true)
  m.game = true
end
-- a title band over that (it hides with the band): the sheet's title bar
-- across the top, the close button's box at its right end
local function gameTitle(holder, f)
  local TW = art()
  local box = twTex(holder, "box")
  box:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  -- (ForeverUI's bar has a left end of its own)
  if TW.boxLeft then
    twTex(holder, "boxLeft"):SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    twStrip(holder, f, "band", false, false, nil, "TOPLEFT", 0, 0, TW.boxLeft[6], TW.box[6])
    return
  end
  twStrip(holder, f, "band", false, false, nil, "TOPLEFT", 0, 0, TW.edge[6], TW.box[6])
  -- (the cut corner again over the band's left end, the edge on down)
  local tl = twTex(holder, "corner", true)
  tl:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  local left = twTex(holder, "edge", true)
  left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TW.corner[7])
  left:SetHeight(TW.band[7] - TW.corner[7])
end
function UI.MetalFrame(f, T)
  if f.blzMetal then f.blzMetal:Show() return f.blzMetal end
  if not T and UI.GameArt() then
    local m = CreateFrame("Frame", nil, f)
    m.blzSkip = true
    m:SetAllPoints(f)
    if m.SetFrameLevel and f.GetFrameLevel then m:SetFrameLevel((f:GetFrameLevel() or 0) + 12) end
    gameFrame(f, m)
    m.T = UI.BLZ_T
    f.blzMetal = m
    return m
  end
  T = T or UI.BLZ_T
  local C = 2 * T
  local m = CreateFrame("Frame", nil, f)
  m.blzSkip = true
  m:SetAllPoints(f)
  if m.SetFrameLevel and f.GetFrameLevel then m:SetFrameLevel((f:GetFrameLevel() or 0) + 12) end
  local function corner(p, l, r, t, b)
    local tx = metalTex(m, nil, l, r, t, b)
    tx:SetWidth(C) tx:SetHeight(C)
    tx:SetPoint(p, m, p, 0, 0)
  end
  corner("TOPLEFT", 0, 1, 0, 1) corner("TOPRIGHT", 1, 0, 0, 1)
  corner("BOTTOMLEFT", 0, 1, 1, 0) corner("BOTTOMRIGHT", 1, 0, 1, 0)
  local top = metalTex(m, nil, 0.75, 1, 0, 0.5)
  top:SetHeight(T)
  top:SetPoint("TOPLEFT", m, "TOPLEFT", C, 0) top:SetPoint("TOPRIGHT", m, "TOPRIGHT", -C, 0)
  local bottom = metalTex(m, nil, 0.75, 1, 0.5, 0)
  bottom:SetHeight(T)
  bottom:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", C, 0) bottom:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -C, 0)
  local left = metalTex(m, nil, 0, 0.5, 0.75, 1)
  left:SetWidth(T)
  left:SetPoint("TOPLEFT", m, "TOPLEFT", 0, -C) left:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 0, C)
  local right = metalTex(m, nil, 0.5, 0, 0.75, 1)
  right:SetWidth(T)
  right:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, -C) right:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 0, C)
  m.T = T
  f.blzMetal = m
  return m
end
-- the frames that carry a window's bars: over its frame (the knots on top)
function UI.MetalHolder(parent, f)
  local mt = CreateFrame("Frame", nil, parent)
  mt.blzSkip = true
  mt:SetAllPoints(f)
  local base = f.blzMetal and f.blzMetal:GetFrameLevel() or ((f:GetFrameLevel() or 0) + 12)
  if mt.SetFrameLevel then mt:SetFrameLevel(base + 1) end
  return mt
end
local function knot(holder, f, p, x, y)
  local k = holder:CreateTexture(nil, "OVERLAY")
  k:SetTexture(UI.BLZ_KNOT)
  k:SetWidth(14) k:SetHeight(14)
  k:SetPoint("CENTER", f, p, x, y)
  return k
end
-- a bar across the window, from frame to frame, `y` from its top (its top
-- edge) or, `bottom`, from its bottom (its bottom edge); a knot at each end
function UI.MetalH(holder, f, y, bottom)
  local T = UI.BLZ_T
  if f.blzMetal and f.blzMetal.game then
    -- (the sheet's line across, from edge to edge)
    local p = bottom and "BOTTOM" or "TOP"
    local yy = bottom and y + T / 2 - 3 or y - T / 2 + 3
    local st = twStrip(holder, f, art().bar and "bar" or "line", false, false, "ARTWORK", p .. "LEFT", 0, yy, 2, 2)
    return st.pieces[1]
  end
  local p = bottom and "BOTTOM" or "TOP"
  local tx = metalTex(holder, "ARTWORK", 0.75, 1, 0, 0.5)
  tx:SetHeight(T)
  tx:SetPoint(p .. "LEFT", f, p .. "LEFT", T / 2, y)
  tx:SetPoint(p .. "RIGHT", f, p .. "RIGHT", -T / 2, y)
  local cy = bottom and y + T / 2 or y - T / 2
  knot(holder, f, p .. "LEFT", T / 2, cy)
  knot(holder, f, p .. "RIGHT", -T / 2, cy)
  return tx
end
-- a bar down the window, its middle `x` from the window's right edge, from
-- `ya` to `yb` below its top (the bars' middles it joins); a knot at each end
function UI.MetalV(holder, f, x, ya, yb)
  local T = UI.BLZ_T
  local tx = metalTex(holder, "ARTWORK", 0, 0.5, 0.75, 1)
  tx:SetWidth(T)
  tx:SetPoint("TOP", f, "TOPRIGHT", x, ya)
  tx:SetPoint("BOTTOM", f, "TOPRIGHT", x, yb)
  knot(holder, f, "TOPRIGHT", x, ya)
  knot(holder, f, "TOPRIGHT", x, yb)
  return tx
end
-- The Blizzard look: a window's title band: across the top inside its frame,
-- dark, closed off by an iron bar; `close` at its right end in a section of
-- its own (an iron bar between). The window's own texts stay where they
-- are; the band's are put on it.
function UI.BlizzTitleBar(f, close, h, fill)
  h = h or 28
  local T = UI.BLZ_T
  local m = UI.MetalFrame(f)
  if m.game then
    local bar = CreateFrame("Frame", nil, f)
    bar.blzSkip = true
    -- (the sheet's bar has its own dark inside: no fill of ours)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    bar:SetHeight(18)
    -- (the sheet's bar drawn on the window itself, on its BORDER layer: over
    -- its stone, under every text the window or its frames put there; it
    -- shows and hides with the band)
    local mt = { tex = {}, blzSkip = true }
    function mt:CreateTexture(n) local t = f:CreateTexture(n, "BORDER") table.insert(self.tex, t) return t end
    function mt:GetRegions() return unpack(self.tex) end
    function mt:GetFrameLevel() return f.GetFrameLevel and f:GetFrameLevel() or 0 end
    function mt:Show() self.off = nil for _, t in ipairs(self.tex) do if not t.twCut then t:Show() end end end
    function mt:Hide() self.off = true for _, t in ipairs(self.tex) do t:Hide() end end
    function mt:IsShown() return not self.off end
    local lv = f.GetFrameLevel and (f:GetFrameLevel() or 0) or 0
    if bar.SetFrameLevel then bar:SetFrameLevel(lv + 2) end
    bar:SetScript("OnShow", function() mt:Show() end)
    bar:SetScript("OnHide", function() mt:Hide() end)
    gameTitle(mt, f)
    bar.metal, bar.h, bar.game = mt, 18, true
    f.blzRim = nil
    f.blzBar = bar
    if close then UI.BlizzBarClose(close, bar) end
    return bar
  end
  local bar = CreateFrame("Frame", nil, f)
  bar.blzSkip = true
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", T, -T)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -T, -T)
  bar:SetHeight(h)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(bar)
  bg:SetTexture(0, 0, 0, fill or 0.55)
  bar.bg = bg
  if bar.SetFrameLevel and f.GetFrameLevel then bar:SetFrameLevel((f:GetFrameLevel() or 0) + 1) end
  -- (the bars on a frame of the band's own: they hide with it)
  local mt = UI.MetalHolder(bar, f)
  UI.MetalH(mt, f, -(T + h))
  bar.metal, bar.h = mt, h
  f.blzRim = nil
  f.blzBar = bar
  if close then UI.BlizzBarClose(close, bar) end
  return bar
end
-- what a title band's texts keep clear of on the close button's left (the
-- bar between)
function UI.BarGap() return UI.gameArt and 14 or UI.BLZ_T + 8 end
-- a close button at a title band's right end: the game's X alone, filling
-- its section, an iron bar on its left (no frame of its own)
function UI.BlizzBarClose(close, bar)
  local T = UI.BLZ_T
  local h = bar.h or 28
  local s = math.max(18, h - 6)
  close:ClearAllPoints()
  close:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
  close:SetWidth(s) close:SetHeight(s)
  close.SetBackdropColor, close.SetBackdropBorderColor = nil, nil
  close:SetBackdrop(nil)
  close.SetBackdropColor, close.SetBackdropBorderColor = function() end, function() end
  if close.blzMetal then close.blzMetal:Hide() end
  for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
    local tx = close[g] and close[g](close)
    if tx and tx.ClearAllPoints then tx:ClearAllPoints() tx:SetAllPoints(close) end
  end
  if bar.game then
    -- (in the sheet's box at the band's end: 18 square, its middle 12
    -- in from the window's right edge, 13 down)
    close:ClearAllPoints()
    close:SetPoint("CENTER", bar:GetParent(), "TOPRIGHT", -12, -13)
    close:SetWidth(18) close:SetHeight(18)
    if UI.Forever() then
      close:SetPoint("CENTER", bar:GetParent(), "TOPRIGHT", -14, -13.5)
      close:SetWidth(22) close:SetHeight(22)
    end
  end
  if close.SetFrameLevel and bar.GetFrameLevel then
    local lv = (bar:GetFrameLevel() or 0) + 2
    if bar.metal and bar.metal.GetFrameLevel then lv = (bar.metal:GetFrameLevel() or 0) + 1 end
    -- (the sheet's box: over the window's frame, whose corner is there too)
    local f = bar:GetParent()
    if bar.game and f.blzMetal and f.blzMetal.GetFrameLevel then lv = (f.blzMetal:GetFrameLevel() or 0) + 1 end
    close:SetFrameLevel(lv)
  end
  if bar.metal and not bar.closeBar and not bar.game then
    local f = bar:GetParent()
    bar.closeBar = UI.MetalV(bar.metal, f, -(T + 3 + s + 3 + T / 2), -T / 2, -(T + h + T / 2))
  end
end
-- the window's body: black under the stone (the iron frame drawn over it)
UI.BLZ_SOLID = { bgFile = "Interface\\Buttons\\WHITE8X8", tile = false,
  insets = { left = 2, right = 2, top = 2, bottom = 2 } }
UI.BLZ_SOLID_IN = { bgFile = "Interface\\Buttons\\WHITE8X8", tile = false,
  insets = { left = 4, right = 4, top = 4, bottom = 4 } }
-- a box sunk into the window, as the auction house's panels: a shadow
-- inside its top and left edges, a faint light on its bottom and right
function UI.BlizzDepth(frame)
  frame.blzNoDepth = nil
  if frame.blzDepth then for _, x in ipairs(frame.blzDepth) do x:Show() end return end
  if not frame.CreateTexture then return end
  local function t() local x = frame:CreateTexture(nil, "BORDER") x:SetTexture("Interface\\Buttons\\WHITE8X8") return x end
  local top, left, bottom, right = t(), t(), t(), t()
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3) top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
  top:SetHeight(12)
  top:SetGradientAlpha("VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.75)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3) left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
  left:SetWidth(8)
  left:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0.6, 0, 0, 0, 0)
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3) bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
  bottom:SetHeight(1)
  bottom:SetVertexColor(1, 1, 1, 0.08)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3) right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
  right:SetWidth(1)
  right:SetVertexColor(1, 1, 1, 0.06)
  frame.blzDepth = { top, left, bottom, right }
  -- (and the deeper shadow the Resets cards have: everything laid on the
  -- window's stone sits into it the same way; hidden and shown with these)
  if UI.BlizzDeep then
    UI.BlizzDeep(frame)
    for _, x in ipairs(frame.blzDeep or {}) do table.insert(frame.blzDepth, x) end
  end
  -- the inside: a darker, finer stone of its own, so a list or a panel
  -- stands apart from the window's stone round it
  if UI.BLZ_INSET and frame.GetScript then
    -- (darkened further: the rows' text reads clearly on it)
    -- (as dark as the loot window's box, for every sunken panel)
    local tiles
    if UI.Forever() then tiles = UI.BlizzTiles(frame, UI.forever.MARBLE, 256, 3, nil, 0.7, 0.7, 0.7)
    else tiles = UI.BlizzTiles(frame, UI.BLZ_INSET, 128, 3, nil, 0.16, 0.16, 0.16) end
    frame.blzInsetTiles = tiles
    -- (hidden and shown with the shadows)
    local hold = { tiles = tiles }
    function hold:Show() self.tiles.off = nil self.tiles.lay() end
    function hold:Hide() self.tiles.off = true self.tiles.lay() end
    table.insert(frame.blzDepth, hold)
  end
end
-- deeper still (cards that sit apart): a heavier shadow inside all four
-- edges and a brighter rim of light along the bottom and right
function UI.BlizzDeep(frame)
  if frame.blzDeep or not UI.Blizz() or not frame.CreateTexture then return end
  local function t(a, b, c, d, w, dir, a1, a2)
    local x = frame:CreateTexture(nil, "BORDER")
    x:SetTexture("Interface\\Buttons\\WHITE8X8")
    x:SetPoint(a, frame, a, b, c) x:SetPoint(d, frame, d, (d == "TOPRIGHT" or d == "BOTTOMRIGHT") and -3 or 3, (d == "BOTTOMLEFT" or d == "BOTTOMRIGHT") and 3 or -3)
    if dir == "VERTICAL" then x:SetHeight(w) else x:SetWidth(w) end
    x:SetGradientAlpha(dir, 0, 0, 0, a1, 0, 0, 0, a2)
    return x
  end
  frame.blzDeep = {
    t("TOPLEFT", 3, -3, "TOPRIGHT", 18, "VERTICAL", 0, 0.8),
    t("TOPLEFT", 3, -3, "BOTTOMLEFT", 14, "HORIZONTAL", 0.65, 0),
    t("BOTTOMLEFT", 3, 3, "BOTTOMRIGHT", 10, "VERTICAL", 0.45, 0),
    t("TOPRIGHT", -3, -3, "BOTTOMRIGHT", 8, "HORIZONTAL", 0, 0.35),
  }
  local function rim(a, d, horiz, al)
    local x = frame:CreateTexture(nil, "BORDER")
    x:SetTexture("Interface\\Buttons\\WHITE8X8")
    x:SetPoint(a, frame, a, a == "BOTTOMRIGHT" and -3 or 3, 3) x:SetPoint(d, frame, d, -3, d == "TOPRIGHT" and -3 or 3)
    if horiz then x:SetHeight(1) else x:SetWidth(1) end
    x:SetVertexColor(1, 1, 1, al)
    table.insert(frame.blzDeep, x)
  end
  rim("BOTTOMLEFT", "BOTTOMRIGHT", true, 0.16)
  rim("BOTTOMRIGHT", "TOPRIGHT", false, 0.12)
end
-- (a frame that turns out to be a button, a tab or a slot: no depth)
function UI.NoDepth(frame)
  frame.blzNoDepth = true
  if frame.blzDepth then for _, x in ipairs(frame.blzDepth) do x:Hide() end end
end
-- the game's own menus: black, a thin grey border
UI.BLZ_MENU = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 } }
local function blizzBox(frame)
  if frame.blzBox then return end
  frame.blzBox = true
  if frame.blzMenu and UI.Forever() then
    frame:SetBackdrop(nil)
    UI.forever.Menu(frame)
    frame.SetBackdropColor, frame.SetBackdropBorderColor = function() end, function() end
    return
  end
  if frame.blzMenu then
    frame:SetBackdrop(UI.BLZ_MENU)
    frame:SetBackdropColor(0, 0, 0, 1)
    -- (nearly solid: the text easy to read over a busy window)
    if not frame.blzMenuFill then
      local fill = frame:CreateTexture(nil, "BACKGROUND")
      fill:SetTexture(0, 0, 0, 0.8)
      fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
      fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
      frame.blzMenuFill = fill
    end
    frame:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)
    frame.SetBackdropColor, frame.SetBackdropBorderColor = function() end, function() end
    return
  end
  -- (standing on its own: on the screen, or marked so; the window look)
  local standalone = frame.blzWindow or (frame.GetParent and frame:GetParent() == UIParent)
  if standalone and not frame.blzWin then
    local set = frame.SetBackdropBorderColor
    frame.blzSetBorder = set
    UI.BlizzWindow(frame)
    -- (its colours stay the window's)
    frame.blzSetBg = frame.blzSetBg or frame.SetBackdropColor
    frame.SetBackdropColor = function() end
    frame.SetBackdropBorderColor = function() end
    return
  end
  if not frame.blzWin then
    frame:SetBackdrop(UI.BLZ_BOX)
    UI.BlizzDepth(frame)
    -- (a box whose backdrop is taken away later, as Settings' sections:
    -- its shadow goes with it, not left as lines and a dark corner)
    local setBd = frame.SetBackdrop
    frame.SetBackdrop = function(self, bd)
      setBd(self, bd)
      if self.blzDepth then for _, x in ipairs(self.blzDepth) do if bd and not self.blzNoDepth then x:Show() else x:Hide() end end end
    end
  end
  local set = frame.SetBackdropBorderColor
  if UI.Forever() then
    local raw = set
    set = function(self, r, g, b, a)
      r, g, b = UI.forever.Rim(r, g, b)
      raw(self, r, g, b, a or 1)
    end
  end
  frame.blzSetBorder = set
  frame.SetBackdropBorderColor = function(self, r, g, b, a)
    r, g, b = r or 0, g or 0, b or 0
    local hi, lo = math.max(r, g, b), math.min(r, g, b)
    if hi - lo < 0.08 then r, g, b = 0.7, 0.7, 0.7
    elseif hi > 0 then r, g, b = r / hi, g / hi, b / hi end
    set(self, r, g, b, a or 1)
  end
end
UI.BlizzBox = blizzBox
-- The Blizzard look: a sunken box (the game's inset lists): a dark fill,
-- the tooltip's border in grey
function UI.BlizzSunken(fr)
  fr:SetBackdrop(UI.BLZ_BOX)
  UI.BlizzDepth(fr)
  fr:SetBackdropColor(0, 0, 0, 0.62)
  if UI.Forever() then fr:SetBackdropBorderColor(UI.forever.Rim(0.6, 0.6, 0.6))
  else fr:SetBackdropBorderColor(0.55, 0.55, 0.55, 1) end
end
-- the slot round an icon: 64 for a 36 icon (ForeverUI's has the same share)
function UI.SlotArt() return UI.Forever() and "Interface\\AddOns\\ForeverUI\\art\\skin\\button" or "Interface\\Buttons\\UI-Quickslot2" end
-- The Blizzard look: an icon `size` square on `box`, in the game's action
-- button slot (UI-Quickslot2, 64 for a 36 icon), with no box of our own
function UI.BlizzSlot(box, icon, size)
  UI.NoDepth(box)
  if box.SetBackdrop then
    box.SetBackdropColor, box.SetBackdropBorderColor = nil, nil
    box:SetBackdrop(nil)
    box.SetBackdropColor, box.SetBackdropBorderColor = function() end, function() end
  end
  icon:ClearAllPoints()
  icon:SetWidth(size) icon:SetHeight(size)
  icon:SetPoint("CENTER", box, "CENTER", 0, 0)
  local slot = box:CreateTexture(nil, "OVERLAY")
  slot:SetTexture(UI.SlotArt())
  slot:SetWidth(size * 64 / 36) slot:SetHeight(size * 64 / 36)
  slot:SetPoint("CENTER", icon, "CENTER", 0, 0)
  box.blzSlot = slot
  return slot
end

-- for the files after this one
shared.blizzBox = blizzBox
shared.round = round
