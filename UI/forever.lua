-- forever.lua
-- The ForeverUI look: the Blizzard look's layout in the bronze art of the
-- ForeverUI addon (github.com/rotaruandrei93/ForeverUI-Turtle), taken
-- straight from its own folder: none of its pictures are copied here. Only
-- while ForeverUI is loaded; without it the Blizzard look is drawn.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local A = sepgp_anim
local ART = "Interface\\AddOns\\ForeverUI\\art\\"
local F = {}
UI.forever = F

function F.Loaded()
  return IsAddOnLoaded and IsAddOnLoaded("ForeverUI") and true or false
end
-- the look in use this session (as UI.Blizz: a change needs a reload)
function UI.Forever()
  if UI.foreverLatched == nil then UI.foreverLatched = A:Pref("theme") == "forever" and F.Loaded() end
  return UI.foreverLatched
end
-- the look in use, by its name in Settings
function UI.LookName()
  return UI.Forever() and "forever" or UI.Blizz() and "blizzard" or "modern"
end

-- its pictures: file, texcoords (left, right, top, bottom)
local PIC = {
  nav = { "auctionframe\\auctionhouse", 0.639648, 0.898438, 0.143555, 0.185547 },
  navSel = { "auctionframe\\auctionhouse", 0.286133, 0.543945, 0.274414, 0.31543 },
  navHl = { "auctionframe\\auctionhouse", 0.547852, 0.805664, 0.209961, 0.250977 },
  btn = { "common\\commonbuttontertiaryc60", 0.734375, 0.988281, 0.164062, 0.261719 },
  btnHl = { "common\\commonbuttontertiaryc60", 0.472656, 0.726562, 0.164062, 0.261719 },
  btnSel = { "common\\commonbuttontertiaryc60", 0.265625, 0.519531, 0.324219, 0.421875 },
  dd = { "common\\commondropdownc60", 0.171875, 0.277344, 0.664062, 0.984375 },
  ddUp = { "common\\commondropdownc60", 0.001953, 0.054688, 0.007812, 0.21875 },
  ddHighlight = { "common\\commondropdownc60", 0.058594, 0.111328, 0.460938, 0.671875 },
  ddDown = { "common\\commondropdownc60", 0.058594, 0.111328, 0.6875, 0.898438 },
  ddDisabled = { "common\\commondropdownc60", 0.001953, 0.054688, 0.460938, 0.671875 },
  menu = { "common\\commondropdownc60", 0.365234, 0.498047, 0.226562, 0.757812 },
  editL = { "common\\commonsearch", 0.886719, 0.949219, 0.335938, 0.648438 },
  editM = { "common\\commonsearch", 0.003906, 0.878906, 0.335938, 0.648438 },
  editR = { "common\\commonsearch", 0.003906, 0.066406, 0.664062, 0.976562 },
  check = { "common\\minimalcheckboxc60", 0.03125, 0.96875, 0.03125, 0.9375 },
  tick = { "common\\minimalcheckbox-hd", 0.015625, 0.484375, 0.5, 0.953125 },
  knob = { "buttons\\minimalsliderbarc60", 0.03125, 0.65625, 0.15625, 0.304688 },
  slideL = { "buttons\\minimalsliderbarc60", 0.4375, 0.78125, 0.320312, 0.453125 },
  slideM = { "buttons\\minimalsliderbarc60", 0, 0.03125, 0.007812, 0.140625 },
  slideR = { "buttons\\minimalsliderbarc60", 0.03125, 0.375, 0.484375, 0.617188 },
  scrollUp = { "buttons\\minimalscrollbarproportionalc60", 0.6875, 0.820312, 0.015625, 0.1875 },
  scrollUpHl = { "buttons\\minimalscrollbarproportionalc60", 0.835938, 0.96875, 0.015625, 0.1875 },
  scrollDown = { "buttons\\minimalscrollbarproportionalc60", 0.242188, 0.375, 0.8125, 0.984375 },
  scrollDownHl = { "buttons\\minimalscrollbarproportionalc60", 0.539062, 0.671875, 0.015625, 0.1875 },
  thumb = { "buttons\\minimalscrollbarproportionalc60", 0.007812, 0.070312, 0.609375, 0.734375 },
  thumbM = { "buttons\\minimalscrollbarverticalc60", 0.171875, 0.296875, 0.1, 0.4 },
  trackM = { "buttons\\minimalscrollbarverticalc60", 0.015625, 0.140625, 0, 0.000977 },
  -- (the tabs' ends cut 18 wide, so a short tab keeps both)
  tabL = { "framegeneral\\uiframetabsc60", 0.015625, 0.296875, 0.601562, 0.882812 },
  tabM = { "framegeneral\\uiframetabsc60", 0, 0.015625, 0.007812, 0.289062 },
  tabR = { "framegeneral\\uiframetabsc60", 0.25, 0.53125, 0.304688, 0.585938 },
  tabOnL = { "framegeneral\\uiframetabs", 0.015625, 0.296875, 0.496094, 0.660156 },
  tabOnM = { "framegeneral\\uiframetabs", 0, 0.015625, 0.003906, 0.167969 },
  tabOnR = { "framegeneral\\uiframetabs", 0.25, 0.53125, 0.324219, 0.488281 },
  close = { "buttons\\redbuttonsc60", 0.136719, 0.261719, 0.007812, 0.257812 },
  closeDown = { "buttons\\redbuttonsc60", 0.136719, 0.261719, 0.539062, 0.789062 },
  closeHl = { "buttons\\redbuttonsc60", 0.402344, 0.527344, 0.007812, 0.257812 },
  -- the portrait ring's top-left quarter
  ring = { "framegeneral\\uiframemetal2xc60", 0.389648, 0.449902, 0.404297, 0.524805 },
  slot = { "skin\\button", 0, 1, 0, 1 },
  -- (from here on: pictures its own code draws, all in art\skin. Others of
  -- its files come and go between its versions)
  -- the winged dragon round an elite's square portrait
  drake = { "skin\\compact-goldwinged", 0, 168 / 256, 0, 156 / 256 },
  -- its cast bar: the frame, the fills
  castFrame = { "skin\\cast", 53 / 512, 459 / 512, 49 / 128, 89 / 128 },
  castGold = { "skin\\cast-standard", 4 / 512, 508 / 512, 0, 1 },
  castRed = { "skin\\cast-interrupted", 0, 1, 0, 1 },
}
F.PIC = PIC
F.ROCK = ART .. "framegeneral\\ui-background-rock"
F.MARBLE = ART .. "framegeneral\\ui-background-marble"

-- a picture on a texture; `fx`/`fy` mirror it
function F.Set(tx, key, fx, fy)
  local p = PIC[key]
  local l, r, t, b = p[2], p[3], p[4], p[5]
  if fx then l, r = r, l end
  if fy then t, b = b, t end
  tx:SetTexture(ART .. p[1])
  tx:SetTexCoord(l, r, t, b)
  return tx
end
function F.Tex(parent, layer, key, fx, fy)
  return F.Set(parent:CreateTexture(nil, layer), key, fx, fy)
end
-- is this picture in the ForeverUI installed? (its versions differ: a
-- texture given a file that isn't there has none)
local has, probe = {}, nil
function F.Has(key)
  if has[key] == nil then
    probe = probe or CreateFrame("Frame", nil, UIParent)
    local t = probe:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(ART .. PIC[key][1])
    has[key] = t:GetTexture() and true or false
    t:Hide()
  end
  return has[key]
end
-- parts shown and hidden as one
function F.Group(parts)
  local g = { parts = parts, shown = true }
  function g:Show() for _, x in ipairs(self.parts) do x:Show() end self.shown = true end
  function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end self.shown = false end
  function g:IsShown() return self.shown end
  return g
end
-- a picture in three across `b`, its ends `w` wide as drawn, the middle
-- stretched, reaching past `b` by left, right, top, bottom
function F.Three(b, layer, key, w, ol, orr, ot, ob)
  local p = PIC[key]
  local l, m, r = F.Tex(b, layer, key), F.Tex(b, layer, key), F.Tex(b, layer, key)
  local e = w[2] * (p[3] - p[2])
  l:SetTexCoord(p[2], p[2] + e, p[4], p[5])
  m:SetTexCoord(p[2] + e, p[3] - e, p[4], p[5])
  r:SetTexCoord(p[3] - e, p[3], p[4], p[5])
  l:SetWidth(w[1]) r:SetWidth(w[1])
  l:SetPoint("TOPLEFT", b, "TOPLEFT", -(ol or 0), ot or 0) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -(ol or 0), -(ob or 0))
  r:SetPoint("TOPRIGHT", b, "TOPRIGHT", orr or 0, ot or 0) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", orr or 0, -(ob or 0))
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  return F.Group({ l, m, r })
end

-- The bronze frame, in the pieces the Blizzard look builds its frame from
-- (UI/blizz.lua): file, texcoords, size, how long a repeated piece is. The
-- corner and the line are the frame's bottom ones turned over: its top ones
-- have the title bar on them, which not every window has.
local M, H, V = ART .. "framegeneral\\uiframemetal2xc60", ART .. "framegeneral\\uiframemetalhorizontal2xc60",
  ART .. "framegeneral\\uiframemetalvertical2xc60"
F.FRAME = {
  -- (with the soft shadow outside them, 2 wide at the sides, 4 at the top
  -- and bottom: cut off, it left dark triangles at the cut corners)
  outX = 2, outY = 4,
  corner = { M, 167 / 1024, 191 / 1024, 398 / 512, 370 / 512, 12, 14 },
  line = { H, 0, 1, 196 / 512, 174 / 512, 0, 11, 128 },
  edge = { V, 366 / 512, 382 / 512, 0, 1, 8, 0, 128 },
  -- (a line across the window: no shadow)
  bar = { H, 0, 1, 188 / 512, 174 / 512, 0, 7, 128 },
  band = { H, 0, 1, 229 / 512, 284 / 512, 0, 27.5, 128 },
  box = { M, 328 / 1024, 378 / 1024, 219 / 512, 274 / 512, 25, 27.5 },
  boxLeft = { M, 218 / 1024, 268 / 1024, 27 / 512, 82 / 512, 25, 27.5 },
}

-- the same bronze, thinner, round a box inside a window: textures on `b`,
-- its outer edge on b's own. w: about how wide the box is
function F.Border(b, w)
  local k = 0.65
  local fr = F.FRAME
  local ox, oy = fr.outX * k, fr.outY * k
  local function piece(p, fx, fy)
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetTexture(p[1])
    local l, r, u, d = p[2], p[3], p[4], p[5]
    if fx then l, r = r, l end
    if fy then u, d = d, u end
    t:SetTexCoord(l, r, u, d)
    return t
  end
  local cw, ch = fr.corner[6] * k, fr.corner[7] * k
  local parts = {}
  for _, c in ipairs({ { "TOPLEFT" }, { "TOPRIGHT", 1 }, { "BOTTOMLEFT", nil, 1 }, { "BOTTOMRIGHT", 1, 1 } }) do
    -- (drawn as right ones: the left are mirrored)
    local t = piece(fr.corner, not c[2], c[3])
    t:SetWidth(cw) t:SetHeight(ch)
    t:SetPoint(c[1], b, c[1], c[2] and ox or -ox, c[3] and -oy or oy)
    parts[c[1]] = t
  end
  -- the long sides in as many pieces as keep the metal's grain, about
  local n = math.max(1, math.floor(w / fr.line[8] + 0.5))
  for _, side in ipairs({ "TOP", "BOTTOM" }) do
    local y = side == "TOP" and oy or -oy
    for i = 1, n do
      local t = piece(fr.line, nil, side == "BOTTOM")
      t:SetHeight(fr.line[7] * k) t:SetWidth((w + 2 * ox - 2 * cw) / n)
      t:SetPoint(side .. "LEFT", b, side .. "LEFT", cw - ox + (i - 1) * (w + 2 * ox - 2 * cw) / n, y)
    end
  end
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local t = piece(fr.edge, side == "LEFT")
    t:SetWidth(fr.edge[6] * k)
    t:SetPoint("TOP" .. side, parts["TOP" .. side], "BOTTOM" .. side, 0, 0)
    t:SetPoint("BOTTOM" .. side, parts["BOTTOM" .. side], "TOP" .. side, 0, 0)
  end
  b.foreverBorder = parts
end

-- a window's bronze in a colour (1, 1, 1: as it is), for a pulse or a
-- flash; `fresh`: its pieces looked up again
function F.Tint(f, r, g, b, fresh)
  local m = f.blzMetal
  if not m then return end
  if fresh or not m.tinted then m.tinted = { m:GetRegions() } end
  for _, t in ipairs(m.tinted) do
    if t.SetVertexColor then t:SetVertexColor(r, g, b, 1) end
  end
end

-- a box's border colour: the greys come out bronze, a colour stays itself
function F.Rim(r, g, b)
  r, g, b = r or 1, g or 1, b or 1
  if math.max(r, g, b) - math.min(r, g, b) < 0.08 then return r * 0.95, r * 0.76, r * 0.5 end
  return r, g, b
end

-- the close button's three pictures
function F.Close(c)
  c:SetBackdrop(nil)
  local function put(set, get, key, add)
    local p = PIC[key]
    c[set](c, ART .. p[1], add)
    local t = c[get] and c[get](c)
    if t and t.SetTexCoord then t:SetTexCoord(p[2], p[3], p[4], p[5]) end
    if t and t.ClearAllPoints then
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", c, "TOPLEFT", 4, -4) t:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -4, 4)
    end
  end
  put("SetNormalTexture", "GetNormalTexture", "close")
  put("SetPushedTexture", "GetPushedTexture", "closeDown")
  put("SetHighlightTexture", "GetHighlightTexture", "closeHl", "ADD")
end

-- a menu's box: black in a thin bronze line, its corners kept (18 of 68)
function F.Menu(f)
  local p = PIC.menu
  local C, k = 18, 18 / 68
  local L, R, T, B = 9, 9, 6, 12 -- (its soft shadow, outside the menu)
  local xs = { p[2], p[2] + k * (p[3] - p[2]), p[3] - k * (p[3] - p[2]), p[3] }
  local ys = { p[4], p[4] + k * (p[5] - p[4]), p[5] - k * (p[5] - p[4]), p[5] }
  local function piece(i, j)
    local t = F.Tex(f, "BACKGROUND", "menu")
    t:SetTexCoord(xs[i], xs[i + 1], ys[j], ys[j + 1])
    return t
  end
  local tl, tr, bl, br = piece(1, 1), piece(3, 1), piece(1, 3), piece(3, 3)
  for _, t in ipairs({ tl, tr, bl, br }) do t:SetWidth(C) t:SetHeight(C) end
  tl:SetPoint("TOPLEFT", f, "TOPLEFT", -L, T) tr:SetPoint("TOPRIGHT", f, "TOPRIGHT", R, T)
  bl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -L, -B) br:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", R, -B)
  local function between(t, a, b)
    t:SetPoint("TOPLEFT", a[1], a[2], 0, 0) t:SetPoint("BOTTOMRIGHT", b[1], b[2], 0, 0)
  end
  between(piece(2, 1), { tl, "TOPRIGHT" }, { tr, "BOTTOMLEFT" })
  between(piece(2, 3), { bl, "TOPRIGHT" }, { br, "BOTTOMLEFT" })
  between(piece(1, 2), { tl, "BOTTOMLEFT" }, { bl, "TOPRIGHT" })
  between(piece(3, 2), { tr, "BOTTOMLEFT" }, { br, "TOPRIGHT" })
  between(piece(2, 2), { tl, "BOTTOMRIGHT" }, { br, "TOPLEFT" })
end

-- an edit box's field, its ends 8 wide
function F.Edit(e)
  UI.NoDepth(e)
  e.SetBackdropColor, e.SetBackdropBorderColor = nil, nil
  e:SetBackdrop(nil)
  e.SetBackdropColor, e.SetBackdropBorderColor = function() end, function() end
  local l, m, r = F.Tex(e, "BACKGROUND", "editL"), F.Tex(e, "BACKGROUND", "editM"), F.Tex(e, "BACKGROUND", "editR")
  l:SetWidth(8) r:SetWidth(8)
  l:SetPoint("TOPLEFT", e, "TOPLEFT", 0, 0) l:SetPoint("BOTTOMLEFT", e, "BOTTOMLEFT", 0, 0)
  r:SetPoint("TOPRIGHT", e, "TOPRIGHT", 0, 0) r:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 0, 0)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
end

-- a dropdown's box (its art has a clear margin: it reaches past the button)
function F.Dropdown(b, k)
  return F.Three(b, "BACKGROUND", "dd", { 19 * k, 19 / 54 }, 8 * k, 8 * k, 7 * k, 9 * k).parts
end
-- its arrow, by state (Up, Down, Disabled)
function F.DropArrow(tx, state) return F.Set(tx, "dd" .. state) end

-- a slider's track and knob
function F.Slider(s, knob)
  local l, m, r = F.Tex(s, "BACKGROUND", "slideL"), F.Tex(s, "BACKGROUND", "slideM"), F.Tex(s, "BACKGROUND", "slideR")
  for _, t in ipairs({ l, m, r }) do t:SetHeight(17) end
  l:SetWidth(11) r:SetWidth(11)
  l:SetPoint("LEFT", s, "LEFT", 0, 0) r:SetPoint("RIGHT", s, "RIGHT", 0, 0)
  m:SetPoint("LEFT", l, "RIGHT", 0, 0) m:SetPoint("RIGHT", r, "LEFT", 0, 0)
  F.Set(knob, "knob")
  knob:SetWidth(20) knob:SetHeight(19)
end

-- a scroll bar's arrow, 17 x 11 in the middle of its button
function F.ScrollArrow(a, dir)
  local function put(set, get, key, dim)
    local p = PIC[key]
    a[set](a, ART .. p[1])
    local t = a[get] and a[get](a)
    if not t then return end
    if t.SetTexCoord then t:SetTexCoord(p[2], p[3], p[4], p[5]) end
    if dim and t.SetVertexColor then t:SetVertexColor(0.45, 0.45, 0.45, 1) end
    if t.ClearAllPoints then
      t:ClearAllPoints()
      t:SetWidth(17) t:SetHeight(11)
      t:SetPoint("CENTER", a, "CENTER", 0, 0)
    end
  end
  put("SetNormalTexture", "GetNormalTexture", "scroll" .. dir)
  put("SetPushedTexture", "GetPushedTexture", "scroll" .. dir .. "Hl")
  put("SetDisabledTexture", "GetDisabledTexture", "scroll" .. dir, true)
  put("SetHighlightTexture", "GetHighlightTexture", "scroll" .. dir .. "Hl")
end
-- its thumb: `tx`, with the rounded ends over it, half each (on `owner`)
function F.Thumb(owner, tx)
  F.Set(tx, "thumbM")
  tx:SetVertexColor(1, 1, 1, 1)
  tx:SetWidth(8)
  local top, bottom = F.Tex(owner, "OVERLAY", "thumb"), F.Tex(owner, "OVERLAY", "thumb", false, true)
  top:SetPoint("TOPLEFT", tx, "TOPLEFT", 0, 0) top:SetPoint("BOTTOMRIGHT", tx, "RIGHT", 0, 0)
  bottom:SetPoint("BOTTOMLEFT", tx, "BOTTOMLEFT", 0, 0) bottom:SetPoint("TOPRIGHT", tx, "RIGHT", 0, 0)
  return top, bottom
end
-- its track, 8 wide in the middle of `tr`'s place
function F.Track(tx)
  F.Set(tx, "trackM")
  tx:SetWidth(8)
end

-- a tab in three: hanging under a window, or `top`, standing on a panel;
-- `out`: how far its ends reach past the button
function F.Tab(b, layer, on, h, y, top, out)
  local k = on and "tabOn" or "tab"
  local l, m, r = F.Tex(b, layer, k .. "L", false, top), F.Tex(b, layer, k .. "M", false, top), F.Tex(b, layer, k .. "R", false, top)
  local p = top and "BOTTOM" or "TOP"
  for _, t in ipairs({ l, m, r }) do t:SetHeight(h) end
  l:SetWidth(18) r:SetWidth(18)
  out = out or 3
  -- (the picked one's picture sits 1 to the left)
  local dx = on and 1 or 0
  l:SetPoint(p .. "LEFT", b, p .. "LEFT", dx - out, y) r:SetPoint(p .. "RIGHT", b, p .. "RIGHT", dx + out, y)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  return { l, m, r }
end
-- a switch's free-standing button: quiet, or the picked one lit
function F.Toggle(b, on) return F.Three(b, "BACKGROUND", on and "btnSel" or "btn", { 10, 10 / 65 }, 1, 1, 1, 2) end

-- the main menu's header on a frame, `h` high (39 as drawn there), its ends
-- in proportion
local HEAD = ART .. "framegeneral\\uiframediamondmetalheader2xc60"
function F.Header(p, h)
  p:SetHeight(h)
  local function part(l, r, t, b)
    local x = p:CreateTexture(nil, "BACKGROUND")
    x:SetTexture(HEAD) x:SetTexCoord(l, r, t, b)
    return x
  end
  local l, m, r = part(0.003906, 0.503906, 0.310547, 0.615234), part(0, 0.5, 0.001953, 0.306641), part(0.003906, 0.503906, 0.619141, 0.923828)
  for _, x in ipairs({ l, r }) do x:SetWidth(h * 32 / 39) x:SetHeight(h) end
  l:SetPoint("LEFT", p, "LEFT", 0, 0) r:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  p.foreverHead = { l, m, r }
end

-- the game menu's red button in its bronze rim, on a button that has the
-- game's red panel art (UI.BlizzButton): its ends 32 of 128 high, kept
local RED = ART .. "buttons\\"
function F.RedButton(b)
  if b.foreverRed or not b.blzUp then return end
  b.foreverRed = true
  local h = (b:GetHeight() or 22) + 4
  local function slices(state)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    l:SetTexCoord(0.015625, 0.265625, 0, 1) m:SetTexCoord(0.015625, 0.515625, 0, 1) r:SetTexCoord(0.511719, 0.574219, 0, 1)
    l:SetWidth(h / 4) r:SetWidth(h / 4)
    -- (its soft shadow reaches past the button)
    l:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -2, -2)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 2) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    local g = F.Group({ l, m, r })
    -- (by state, whatever file of the game's is asked for)
    function g:SetTexture(file)
      local s = string.find(file or "", "Disabled") and "-disabled" or string.find(file or "", "Down") and "-pressed" or ""
      l:SetTexture(RED .. "128-redbutton-left" .. s .. "-c60")
      m:SetTexture(RED .. "_128-redbutton-center" .. s .. "-c60")
      r:SetTexture(RED .. "128-redbutton-right" .. s .. "-c60")
    end
    function g:SetAlpha(a) for _, x in ipairs(self.parts) do x:SetAlpha(a) end end
    function g:SetVertexColor(r1, g1, b1, a) for _, x in ipairs(self.parts) do x:SetVertexColor(r1, g1, b1, a) end end
    g:SetTexture(state)
    return g
  end
  b.blzUp:Hide() b.blzDown:Hide()
  b.blzUp, b.blzDown = slices(b.enabledState == false and "Disabled" or "Up"), slices("Down")
  b.blzDown:Hide()
  if b.blzHl then
    b.blzHl:SetTexture(RED .. "128-redbutton-highlight")
    b.blzHl:SetTexCoord(0.003906, 0.865234, 0, 1)
  end
end

-- a countdown (UI.glowBar) as its cast bar: the fill cut off where the
-- time is, not squeezed; red in the last seconds. Without its pictures it
-- stays the game's status bar
function F.CastBar(bar, track)
  if not (F.Has("castFrame") and F.Has("castGold") and F.Has("castRed")) then return end
  track:SetTexture(0.03, 0.025, 0.02, 0.9)
  local fill = bar.fill
  local key = "castGold"
  F.Set(fill, key)
  local p = PIC.castFrame
  local e = 16 / 512
  local l, m, r = F.Tex(bar, "OVERLAY", "castFrame"), F.Tex(bar, "OVERLAY", "castFrame"), F.Tex(bar, "OVERLAY", "castFrame")
  l:SetTexCoord(p[2], p[2] + e, p[4], p[5]) m:SetTexCoord(p[2] + e, p[3] - e, p[4], p[5]) r:SetTexCoord(p[3] - e, p[3], p[4], p[5])
  l:SetWidth(7) r:SetWidth(7)
  l:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3) l:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -3, -3)
  r:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 3, 3) r:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  for _, t in ipairs({ l, m, r }) do t:SetVertexColor(1, 0.8, 0.52, 1) end
  bar.castFrame = m
  local function crop()
    local c = PIC[key]
    fill:SetTexCoord(c[2], c[2] + (c[3] - c[2]) * math.max(0.01, bar.progress or 1), c[4], c[5])
  end
  function bar:SetColor(r1, g1, b1)
    self.color = { r1, g1, b1 }
    if self.pulse then self.pulse:SetVertexColor(r1, g1, b1) end
    key = (r1 > 0.6 and g1 < 0.5) and "castRed" or "castGold"
    F.Set(fill, key)
    -- (a little darker than drawn: the seconds are read on it)
    fill:SetVertexColor(0.72, 0.68, 0.68, 1)
    crop()
  end
  local set = bar.SetProgress
  function bar:SetProgress(x) set(self, x) crop() end
end
