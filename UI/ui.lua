-- ui.lua
-- The BoW-EPGP main window: one movable window with tabs, replacing the
-- long minimap drop-down and the old list windows.
--
--   Standings        everyone   PR list with search, raid-only, class filter
--   Points           officers   EP to the raid, EP/GP to one player, boss/on-time EP
--   EP/GP Log        everyone   history.lua's log; officers can Undo / Move
--   Loot             officers   this raid's loot list
--   Settings         everyone   this character's own options (animations)
--   Guild config     officers   guild settings, pushed on Save
--   Decay & Backups  officers   decay, reset, backups
--
-- The minimap icon (FuBarPlugin) opens it: click = window, Shift+Click = log,
-- right-click = a short menu of shortcuts. Every slash command still works.
-- Built by hand from 1.12 frames; follows pfUI when it is installed.
--
-- This file: scales, colours and settings to share, the list of pages, and
-- the text helpers. The rest of the window, in the .toc's order:
--   blizz.lua         corners, the Blizzard look's frames, stone and boxes
--   controls.lua      buttons, edit boxes, tick boxes
--   menus.lua         drop-down menus, sliders, the colour wheel
--   lists.lua         cards and the scrolling list
--   window.lua        the window itself, tabs and side menus
--   standingsui.lua, pointsui.lua, lootui.lua, softresui.lua,
--   settingsui.lua, guildconfigui.lua    the pages
--   reportsui.lua     the small windows
--   minimap.lua       the minimap icon and its menu
-- WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local D = AceLibrary("Dewdrop-2.0")
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end

local UI = { pages = {}, tabButtons = {} }
sepgp_ui = UI
-- what the window's other files (blizz.lua ... minimap.lua) use from the ones
-- before them; each file lists its own at its end
local shared = {}
UI.shared = shared
local A = sepgp_anim

-- Window scales (Settings > Windows): "ui" is BoW-EPGP's own windows (this
-- one, the roll window, the dialogs); "popup" is the raiders' popups (the
-- roll popup here; the bid window places itself, see sepgp:PlaceBidPopup).
local scaled, noLook = {}, {}
-- what Settings changes later: texts (size), buttons and headings (accent),
-- lists (row height)
local texts = setmetatable({}, { __mode = "k" })
local buttons = setmetatable({}, { __mode = "k" })
local headings = setmetatable({}, { __mode = "k" })
local cards = setmetatable({}, { __mode = "k" })
local checks = setmetatable({}, { __mode = "k" }) -- the ticks: in the accent colour
local accentTex = setmetatable({}, { __mode = "k" }) -- textures in the accent (value: alpha)   -- the panels inside: the background, a shade lighter
local function paintCard(f) return UI.paintCard(f) end   -- in menus.lua
UI.lists = setmetatable({}, { __mode = "k" })
local sizeText   -- defined with text() below
function UI:ScaleOf(kind)
  local v = tonumber(A:Pref(kind == "popup" and "bidScale" or "uiScale")) or 1
  if v < 0.5 or v > 2 then v = 1 end
  return v
end
-- plain: scaled only, keeps its own colours (the drop-down menu)
function sepgp_scale(f, kind, plain)
  if not (f and f.SetScale) then return end
  scaled[f] = kind or "ui"
  noLook[f] = plain or nil
  f:SetScale(UI:ScaleOf(kind))
end

-- Colours and transparency (Settings > Colours): the windows' background
-- and border. With pfUI skinning a window, pfUI's colours stay and only the
-- transparency applies.
UI.BG_COLORS = {
  { "dark", "Dark (default)", 0.03, 0.03, 0.04 }, { "black", "Black", 0, 0, 0 },
  { "slate", "Slate blue", 0.04, 0.05, 0.10 }, { "warm", "Warm brown", 0.08, 0.05, 0.03 },
  { "forest", "Forest green", 0.03, 0.07, 0.04 }, { "wine", "Wine red", 0.09, 0.03, 0.04 },
  { "custom", "Custom..." },
}
UI.BORDER_COLORS = {
  { "grey", "Grey (default)", 0.29, 0.29, 0.32 }, { "gold", "Gold", 0.62, 0.5, 0.16 },
  { "blue", "Blue", 0.18, 0.45, 0.85 }, { "red", "Red", 0.7, 0.2, 0.2 },
  { "class", "Your class colour" }, { "none", "None (as the background)" },
  { "custom", "Custom..." },
}
UI.DEFAULT_BG, UI.DEFAULT_BORDER = { 0.03, 0.03, 0.04 }, { 0.29, 0.29, 0.32 }
-- the accent: buttons, the selected tab, headings
UI.ACCENTS = {
  { "gold", "Gold (default)", 1, 0.82, 0 }, { "blue", "Blue", 0.35, 0.68, 1 },
  { "green", "Green", 0.45, 0.88, 0.5 }, { "purple", "Purple", 0.78, 0.55, 1 },
  { "red", "Red", 1, 0.42, 0.42 }, { "white", "Silver", 0.85, 0.85, 0.88 },
  { "class", "Your class colour" },
}
-- The look (Settings > Windows): "modern", the addon's own, or "blizzard",
-- the game's own frames, buttons and tick boxes (its textures, read from the
-- client: nothing of the game's is in the addon). Read once a session:
-- frames already made keep theirs, so a change applies after a reload.
function UI.Blizz()
  -- (the ForeverUI look is this one in other art; without ForeverUI, this one)
  if UI.blizzLatched == nil then UI.blizzLatched = (A:Pref("theme") == "blizzard" or A:Pref("theme") == "forever") end
  return UI.blizzLatched
end
-- the Blizzard look keeps still, as the game's own windows; the ForeverUI
-- look moves as the addon's own does
function UI.Still() return UI.Blizz() and not (UI.Forever and UI.Forever()) end
-- text colour, button background, button border
function UI:Accent()
  if UI.Blizz() then return { 1, 0.82, 0 }, { 0.16, 0.14, 0.06 }, { 0.42, 0.35, 0.12 } end
  local key = A:Pref("accent")
  if key == "gold" or not key then
    return { 1, 0.82, 0 }, { 0.16, 0.14, 0.06 }, { 0.42, 0.35, 0.12 }
  end
  local r, g, b
  if key == "class" then
    local _, class = UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then r, g, b = c.r, c.g, c.b end
  elseif key == "custom" then
    local c = A:Pref("accentCustom")
    if type(c) == "table" and c[1] then r, g, b = c[1], c[2], c[3] end
  else
    for _, c in ipairs(self.ACCENTS) do if c[1] == key then r, g, b = c[3], c[4], c[5] end end
  end
  if not r then return { 1, 0.82, 0 }, { 0.16, 0.14, 0.06 }, { 0.42, 0.35, 0.12 } end
  return { r, g, b }, { 0.03 + r * 0.13, 0.03 + g * 0.13, 0.03 + b * 0.13 }, { 0.06 + r * 0.4, 0.06 + g * 0.4, 0.06 + b * 0.4 }
end
local function findColor(list, key)
  for _, c in ipairs(list) do if c[1] == key then return c end end
end
-- which: "bg" or "border"; returns r, g, b
function UI:ThemeColor(which)
  local isBg = which == "bg"
  local key = A:Pref(isBg and "bgColor" or "borderColor")
  if key == "custom" then
    local c = A:Pref(isBg and "bgCustom" or "borderCustom")
    if type(c) == "table" and c[1] then return c[1], c[2], c[3] end
  elseif key == "class" then
    local _, class = UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
  elseif key == "none" then
    return self:ThemeColor("bg")
  else
    local c = findColor(isBg and self.BG_COLORS or self.BORDER_COLORS, key)
    if c and c[3] then return c[3], c[4], c[5] end
  end
  local d = isBg and self.DEFAULT_BG or self.DEFAULT_BORDER
  return d[1], d[2], d[3]
end
-- the colour left as it comes: with pfUI, pfUI's own colour stays
function UI:IsDefaultColor(which)
  local key = A:Pref(which == "bg" and "bgColor" or "borderColor")
  return key == nil or key == "default" or key == (which == "bg" and "dark" or "grey")
end
function UI:Opacity(kind)
  local v = tonumber(A:Pref(kind == "popup" and "popAlpha" or "winAlpha")) or 0.95
  return math.max(0.2, math.min(1, v))
end
-- a menu's room inside its border (the Blizzard look's is thick)
function UI.MenuInset() return UI.Blizz() and 10 or 0 end
-- The Blizzard look's window: the game's thick dialog border, solid, on its
-- stone (every window, popup and menu standing on its own)
-- A texture laid over f in tiles (the client doesn't repeat a texture past
-- its edge: one texture per tile, in a grid, the last ones cut to fit),
-- `inset` in from f's edges; laid again when f changes size or shows.
-- Returns the tiles' list.
-- a frame's width and height, from its edges where it has them
function UI.EdgeSize(f)
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  local l, r, t, b = f.GetLeft and f:GetLeft(), f.GetRight and f:GetRight(), f.GetTop and f:GetTop(), f.GetBottom and f:GetBottom()
  if l and r and r - l > 1 then w = r - l end
  if t and b and t - b > 1 then h = t - b end
  return w, h
end
function UI.BlizzTiles(f, file, T, inset, layer, r, g, b)
  local tiles = {}
  local function lay()
    -- (measured by its edges: the size a box placed by its corners reports
    -- came back short on some clients, and the stone stopped short)
    local fw, fh = UI.EdgeSize(f)
    local w, h = fw - 2 * inset, fh - 2 * inset
    local n = 0
    if not tiles.off then
      for y = 0, h - 1, T do
        for x = 0, w - 1, T do
          n = n + 1
          local tx = tiles[n]
          if not tx then
            tx = f:CreateTexture(nil, layer or "BACKGROUND")
            tx:SetTexture(file)
            if r then tx:SetVertexColor(r, g, b, 1) end
            tiles[n] = tx
          end
          -- (a frame can ask for its own shade: tiles.rgb)
          if tiles.rgb then tx:SetVertexColor(tiles.rgb[1], tiles.rgb[2], tiles.rgb[3], 1) end
          local tw, th = math.min(T, w - x), math.min(T, h - y)
          tx:SetWidth(tw) tx:SetHeight(th)
          tx:SetTexCoord(0, tw / T, 0, th / T)
          tx:ClearAllPoints()
          tx:SetPoint("TOPLEFT", f, "TOPLEFT", inset + x, -inset - y)
          tx:Show()
        end
      end
    end
    for i = n + 1, table.getn(tiles) do tiles[i]:Hide() end
  end
  tiles.lay = lay
  lay()
  if f.GetScript and f.SetScript then
    local was = f:GetScript("OnSizeChanged")
    f:SetScript("OnSizeChanged", function() lay() if was then was() end end)
    local watch = CreateFrame("Frame", nil, f)
    watch.blzSkip = true
    watch:SetWidth(1) watch:SetHeight(1)
    watch:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    -- (and again a frame later: a box placed by its corners has its size
    -- only then, and laid out early it stopped short of its right side)
    watch:SetScript("OnShow", function()
      lay()
      this:SetScript("OnUpdate", function() this:SetScript("OnUpdate", nil) lay() end)
    end)
  end
  return tiles
end
function UI.BlizzWindow(f)
  -- solid, as the game's old windows: a black backdrop under the dialog
  -- background (tiled on its own texture), whatever see-through is set to
  if not f.blzWin then
    f.blzWin = true
    -- (the main window's border twice as thick, as its close button's rim:
    -- the game's border twice, one inside the other, each at its own size;
    -- one border at twice its size was blurred)
    -- (Turtle's frame: its lines have a clear margin outside them; the
    -- body starts under them, not out past their cut corners)
    f:SetBackdrop(UI.GameArt() and UI.BLZ_SOLID_IN or UI.BLZ_SOLID)
    UI.MetalFrame(f)
    local IN = 4
    -- (the client doesn't repeat a texture past its edge: one texture
    -- per tile, in a grid, the last ones cut to fit)
    -- (our own stone: the game's FrameGeneral stone isn't in every client)
    local probe = f:CreateTexture(nil, "BACKGROUND")
    local file, T, shade = UI.BLZ_STONE, 256, 0.55
    if UI.Forever() then file, T, shade = UI.forever.ROCK, 512, 0.7 f.foreverKeep = true end
    probe:SetTexture(file)
    probe:Hide()
    f.blzTiles = {}
    f.blzRock = probe
    local function tile()
      -- (a window that wears other art for a while: no stone)
      if f.blzStoneOff then
        for _, t in ipairs(f.blzTiles) do t:Hide() end
        if f.blzMetal then f.blzMetal:Hide() end
        return
      end
      if f.blzMetal then f.blzMetal:Show() end
      local ew, eh = UI.EdgeSize(f)
      local w, h = (ew > 1 and ew or 64) - 2 * IN, (eh > 1 and eh or 64) - 2 * IN
      local n = 0
      for y = 0, h - 1, T do
        for x = 0, w - 1, T do
          n = n + 1
          local tx = f.blzTiles[n]
          if not tx then
            tx = f:CreateTexture(nil, "BACKGROUND")
            tx:SetTexture(file)
            -- (darkened: the window's stone stays in the background)
            tx:SetVertexColor(shade, shade, shade, 1)
            f.blzTiles[n] = tx
          end
          local tw, th = math.min(T, w - x), math.min(T, h - y)
          tx:SetWidth(tw) tx:SetHeight(th)
          tx:SetTexCoord(0, tw / T, 0, th / T)
          tx:ClearAllPoints()
          tx:SetPoint("TOPLEFT", f, "TOPLEFT", IN + x, -IN - y)
          tx:Show()
        end
      end
      for i = n + 1, table.getn(f.blzTiles) do f.blzTiles[i]:Hide() end
    end
    tile()
    f.blzTile = tile
    -- what is placed just inside its edge moves in past the thick border,
    -- whenever it shows (a child frame's OnShow comes with its window's)
    local watch = CreateFrame("Frame", nil, f)
    watch.blzSkip = true
    watch:SetWidth(1) watch:SetHeight(1)
    watch:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    watch:SetScript("OnShow", function() UI.BlizzInset(f) end)
    UI.BlizzInset(f)
    local was = f:GetScript("OnSizeChanged")
    f:SetScript("OnSizeChanged", function() tile() if was then was() end end)
  end
  -- (a window in other art keeps its own colour)
  if f.blzOwnBg then
    local setBg = f.blzSetBg or f.SetBackdropColor
    setBg(f, unpack(f.blzOwnBg))
    f.flatBg = f.blzOwnBg
    return
  end
  f:SetBackdropColor(0.11, 0.1, 0.09, 1)
  f.flatBg = { 0.11, 0.1, 0.09, 1 };
  (f.blzSetBorder or f.SetBackdropBorderColor)(f, 1, 1, 1, 1)
end
-- The Blizzard look: a window's texts and buttons placed 5 to 16 from its
-- edge (room enough for a thin border) moved to 18 in, clear of the game's
-- thick one. Only what is anchored inside, to the same point of the window
-- (the tabs hang below it); its close button and its art stay.
UI.BLZ_EDGE = 18
UI.BLZ_MORE = 2 -- (room inside the main window's border beyond the others': its inner rim)
local SIDES = { TOPLEFT = { -1, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { -1, -1 }, BOTTOMRIGHT = { 1, -1 },
  LEFT = { -1, 0 }, RIGHT = { 1, 0 }, TOP = { 0, 1 }, BOTTOM = { 0, -1 } }
function UI.BlizzInset(f)
  local E = UI.BLZ_EDGE + (f.blzThick and UI.BLZ_MORE or 0)
  local function push(o, side)
    if not o.GetNumPoints or o.blzSkip or o.blzClose then return end
    for i = 1, o:GetNumPoints() or 0 do
      local p, rel, rp, x, y = o:GetPoint(i)
      local sd = p and rel == f and p == rp and SIDES[p]
      if sd then
        x, y = x or 0, y or 0
        local nx, ny = x, y
        -- (x toward the inside is -sd[1]: right edge counts back)
        local ix, iy = -sd[1] * x, sd[2] * -y
        if sd[1] ~= 0 and ix > 4 and ix < E then nx = -sd[1] * E end
        if sd[2] ~= 0 and iy > 4 and iy < E then ny = -sd[2] * E end
        if nx ~= x or ny ~= y then
          -- (every point again, the one changed)
          local pts = {}
          for j = 1, o:GetNumPoints() do
            local a, b, c, d, e = o:GetPoint(j)
            if j == i then d, e = nx, ny end
            pts[j] = { a, b, c, d, e }
          end
          o:ClearAllPoints()
          for _, q in ipairs(pts) do o:SetPoint(q[1], q[2], q[3], q[4], q[5]) end
        end
      end
    end
  end
  for _, r in ipairs({ f:GetRegions() }) do if r.GetObjectType and r:GetObjectType() == "FontString" then push(r) end end
  for _, c in ipairs({ f:GetChildren() }) do push(c) end
end
-- the colours on one window (after its flat() or pfUI's skin)
function UI:LookFrame(f)
  local kind = scaled[f]
  if not kind or noLook[f] or not f.SetBackdropColor then return end
  local a = self:Opacity(kind)
  -- the Blizzard look: the game's dialog frame, in its own colours
  if UI.Blizz() and not f.backdrop then
    UI.BlizzWindow(f)
    f:SetBackdropColor(0.11, 0.1, 0.09, 1)
    f.flatBg = { 0.11, 0.1, 0.09, 1 };
    (f.blzSetBorder or f.SetBackdropBorderColor)(f, 1, 1, 1, 1)
    return
  end
  local bd = f.backdrop
  if bd and bd.GetBackdropColor then
    -- pfUI's skin: its colours unless you picked one (kept, to go back to)
    if not bd.pfBg then
      local r, g, b = bd:GetBackdropColor()
      local br, bgc, bb = bd:GetBackdropBorderColor()
      bd.pfBg = { r or 0, g or 0, b or 0 }
      bd.pfBorder = { br or 0.2, bgc or 0.2, bb or 0.2 }
    end
    local r, g, b = bd.pfBg[1], bd.pfBg[2], bd.pfBg[3]
    if not self:IsDefaultColor("bg") then r, g, b = self:ThemeColor("bg") end
    bd:SetBackdropColor(r, g, b, a)
    local br, bgc, bb = bd.pfBorder[1], bd.pfBorder[2], bd.pfBorder[3]
    if not self:IsDefaultColor("border") then br, bgc, bb = self:ThemeColor("border") end
    if bd.SetBackdropBorderColor then bd:SetBackdropBorderColor(br, bgc, bb, 1) end
    return
  end
  local r, g, b = self:ThemeColor("bg")
  f:SetBackdropColor(r, g, b, a)
  f.flatBg = { r, g, b, a }
  local br, bgc, bb = self:ThemeColor("border")
  f:SetBackdropBorderColor(br, bgc, bb, 1)
end
-- after a change in Settings: every window's size, colours and place
function UI:ApplyLook()
  for f, kind in pairs(scaled) do
    f:SetScale(self:ScaleOf(kind))
  end
  if self.FitRounds then self:FitRounds() end
  for f in pairs(scaled) do self:LookFrame(f) end
  for f in pairs(cards) do paintCard(f) end
  for fs in pairs(texts) do sizeText(fs, true) end
  for b in pairs(buttons) do if not b.fixedWidth and b.SetLabel then b:SetLabel(b.label:GetText() or "") end end
  if self.frame and self.LayoutTabs then self:LayoutTabs() end
  self:ApplyAccent()
  for l in pairs(self.lists) do l:SetRowHeight(tonumber(A:Pref("listRowH")) or 18) end
  if sepgp.PlaceBidPopup then sepgp:PlaceBidPopup() end
  if sepgp_rollPopup and sepgp_rollPopup.Place then sepgp_rollPopup:Place() end
end
UI.ApplyScales = UI.ApplyLook

-- Sharing settings: every character's are kept account-wide
-- (sepgp_prefs_chars, updated as they change and at logout) so another
-- character can copy them; or as a text string to paste to a guildie.
function UI:CharKey()
  return (UnitName("player") or "?") .. " - " .. (GetRealmName and GetRealmName() or "")
end
local function copyPrefs(t)
  local out = {}
  for k, v in pairs(t or {}) do
    if type(v) == "table" then out[k] = { v[1], v[2], v[3] } else out[k] = v end
  end
  return out
end
function UI:SnapshotPrefs()
  if type(sepgp_prefs_chars) ~= "table" then sepgp_prefs_chars = {} end
  sepgp_prefs_chars[self:CharKey()] = { prefs = copyPrefs(A:Prefs()), off = sepgp_anim_off and true or nil, t = time() }
end
function UI:OtherChars()
  local out, me = {}, self:CharKey()
  for k in pairs(type(sepgp_prefs_chars) == "table" and sepgp_prefs_chars or {}) do
    if k ~= me then table.insert(out, k) end
  end
  table.sort(out)
  return out
end
function UI:AfterPrefsChange()
  self:ApplyLook()
  if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
  local p = self.pages and self.pages.prefs
  if p and p.Refresh then p:Refresh() end
end
function UI:CopyPrefsFrom(key)
  local src = type(sepgp_prefs_chars) == "table" and sepgp_prefs_chars[key]
  if not src then return nil end
  sepgp_anim_prefs = copyPrefs(src.prefs)
  sepgp_anim_off = src.off
  self:AfterPrefsChange()
  return true
end
-- "BoWEPGP-SET1;key=type:value;...": only the options changed from default
local SET_TAG = "BoWEPGP-SET1"
function UI:ExportPrefs()
  local keys = {}
  for k in pairs(A:Prefs()) do table.insert(keys, k) end
  table.sort(keys)
  local parts = { SET_TAG }
  if sepgp_anim_off then table.insert(parts, "_off=b:1") end
  for _, k in ipairs(keys) do
    local v = A:Prefs()[k]
    if type(v) == "number" then table.insert(parts, k .. "=n:" .. v)
    elseif type(v) == "boolean" then table.insert(parts, k .. "=b:" .. (v and "1" or "0"))
    elseif type(v) == "string" and not string.find(v, "[;=]") then table.insert(parts, k .. "=s:" .. v)
    elseif type(v) == "table" and tonumber(v[1]) then
      table.insert(parts, string.format("%s=c:%.3f,%.3f,%.3f", k, v[1], v[2] or 0, v[3] or 0))
    end
  end
  return table.concat(parts, ";")
end
-- returns how many options were set, or nil and why
function UI:ImportPrefs(s)
  s = s or ""
  local start = string.find(s, SET_TAG, 1, true)
  if not start then return nil, "That isn't a BoW-EPGP settings text (it starts with " .. SET_TAG .. ")." end
  s = string.sub(s, start + string.len(SET_TAG))
  local out, off, n = {}, nil, 0
  for k, t, v in string.gfind(s, ";([%w_]+)=(%a):([^;]*)") do
    local def = A.DEFAULTS[k]
    local val
    if t == "n" then val = tonumber(v)
    elseif t == "b" then val = (v == "1")
    elseif t == "s" then val = v
    elseif t == "c" then
      local _, _, r, g, b = string.find(v, "^([%d%.]+),([%d%.]+),([%d%.]+)$")
      if r then val = { tonumber(r), tonumber(g), tonumber(b) } end
    end
    if k == "_off" then off = val n = n + 1
    elseif val ~= nil and ((def ~= nil and type(def) == type(val)) or ((k == "bgCustom" or k == "borderCustom" or k == "accentCustom") and type(val) == "table")) then
      out[k] = val
      n = n + 1
    end
  end
  if n == 0 then return nil, "No settings found in that text." end
  sepgp_anim_prefs = out
  sepgp_anim_off = off and true or nil
  self:AfterPrefsChange()
  return n
end
do
  local saver = CreateFrame("Frame")
  saver:RegisterEvent("PLAYER_LOGOUT")
  saver:SetScript("OnEvent", function() UI:SnapshotPrefs() end)
end

-- "Custom...": the game's colour picker; Cancel puts back what was chosen
-- before (prev: the colour choice before "Custom...")
function UI:PickColor(which, key, customKey, prev, done)
  local CPF = ColorPickerFrame
  if type(CPF) ~= "table" or not CPF.SetColorRGB then return end
  local oldCustom = A:Pref(customKey)
  local r, g, b = self:ThemeColor(which)
  local function apply()
    local nr, ng, nb = CPF:GetColorRGB()
    A:SetPref(customKey, { nr, ng, nb })
    A:SetPref(key, "custom")
    UI:ApplyLook()
    if done then done() end
  end
  CPF.hasOpacity, CPF.opacityFunc = nil, nil
  CPF.func = apply
  CPF.previousValues = { r, g, b }
  CPF.cancelFunc = function()
    A:SetPref(customKey, oldCustom)
    A:SetPref(key, (prev ~= "custom" or oldCustom) and prev or nil)
    UI:ApplyLook()
    if done then done() end
  end
  CPF:SetColorRGB(r, g, b)
  if ShowUIPanel then ShowUIPanel(CPF) else CPF:Show() end
  CPF:SetFrameStrata("FULLSCREEN_DIALOG")
end

local W, H = 780, 600
local ROW_H = 18
local FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
  tile = false, edgeSize = 1, insets = { left = 0, right = 0, top = 0, bottom = 0 } }

local TABS = {
  { key = "standings", label = "Standings" },
  { key = "points",    label = "Points",          officer = true },
  { key = "log",       label = "EP/GP Log" },
  { key = "loot",      label = "Loot",            officer = true },
  { key = "raidnight", label = "Raid night",      officer = true },
  { key = "raidprep",  label = "Raid prep",       officer = true },
  { key = "wishlist",  label = "Wishlist" },
  { key = "softres",   label = "Soft-res" },
  { key = "calendar",  label = "Calendar" },
  { key = "rankings",  label = "Rankings" },
  { key = "gbank",     label = "Guild" },
  { key = "prefs",     label = "Settings" },
  { key = "settings",  label = "Guild config",    officer = true },
  { key = "backups",   label = "Decay & Backups", officer = true },
}
UI.tabs = TABS

-- The window's menus: a few at the top, each with a side menu of its pages
-- (a page, or one view of a page: the Guild page's Crafters, say). Settings
-- has its own side menu (its sections), so none from here.
local ICONS = "Interface\\Icons\\"
local NAV_W, NAV_GAP = 150, 12
-- one size for every page: as wide as a page with its side menu. Settings
-- (no side menu) is narrower by the preview's room, so the preview fits
-- inside it and the window doesn't jump from size to size
local FULL_W = W + NAV_W + NAV_GAP
-- Settings: the page less the preview's room (the preview sits on its right,
-- inside the window, so the window is the same size on every page)
UI.PREVIEW_ROOM = 270
UI.SETTINGS_W = FULL_W - 28 - UI.PREVIEW_ROOM
local GROUPS = {
  { key = "raid", label = "Raid", icon = "INV_Misc_Head_Dragon_01", entries = {
    { key = "standings", label = "Standings", icon = "INV_Misc_Book_09" },
    { key = "log", label = "EP/GP Log", icon = "INV_Misc_Note_02" },
    { key = "wishlist", label = "Wishlist", icon = "INV_Scroll_03" },
    { key = "calendar", label = "Calendar", icon = "INV_Misc_PocketWatch_01", view = "raids" },
    { key = "softres", label = "Soft-res", icon = "Spell_Holy_SealOfMight", view = "reserve" },
    { key = "resets", tab = "calendar", label = "Resets", icon = "Spell_Holy_BorrowedTime", view = "resets" },
    { key = "rankings", label = "Rankings", icon = "Ability_Warrior_BattleShout" },
  } },
  { key = "guild", label = "Guild", icon = "INV_Shirt_GuildTabard_01", entries = {
    { key = "gbank", label = "Guild bank", icon = "INV_Misc_Bag_08", view = "alts" },
    -- (the Guild bank's views: picked on its page, not in the side menu)
    { key = "requests", tab = "gbank", label = "Requests", icon = "INV_Letter_01", view = "requests", navAs = "gbank" },
    { key = "boards", tab = "gbank", label = "Boards", icon = "INV_Misc_Note_01", view = "boards", navAs = "gbank" },
    { key = "templates", tab = "gbank", label = "Vault templates", icon = "INV_Misc_Gear_01", view = "templates", officer = true, navAs = "gbank" },
    { key = "crafters", tab = "gbank", label = "Crafters", icon = "Trade_BlackSmithing", view = "crafters" },
    { key = "attunes", tab = "gbank", label = "Attunements", icon = "INV_Misc_Key_01", view = "attunes" },
    { key = "market", label = "AH Prices", icon = "INV_Misc_Coin_05" },
    { key = "census", label = "Census", icon = "INV_Misc_Spyglass_02" },
  } },
  { key = "officer", label = "Officer", icon = "INV_Crown_01", officer = true, entries = {
    { key = "points", label = "Points", icon = "INV_Misc_Coin_01", officer = true },
    { key = "loot", label = "Loot", icon = "INV_Misc_Bag_10", officer = true },
    { key = "raidnight", label = "Raid night", icon = "Spell_Nature_TimeStop", officer = true },
    { key = "raidprep", label = "Raid prep", icon = "INV_Potion_41", officer = true, navAs = "raidnight" },
    { key = "settings", label = "Guild config", icon = "INV_Misc_Book_11", officer = true },
    { key = "backups", label = "Decay & Backups", icon = "INV_Misc_Book_07", officer = true, navAs = "settings" },
  } },
  { key = "prefs", label = "Settings", icon = "INV_Misc_Wrench_01", noNav = true, entries = {
    { key = "prefs", label = "Settings" },
  } },
}
UI.groups = GROUPS
local ENTRY, GROUP_OF = {}, {}
for _, g in ipairs(GROUPS) do
  for _, e in ipairs(g.entries) do
    e.tab = e.tab or e.key
    ENTRY[e.key] = e
    GROUP_OF[e.key] = g
  end
end
-- the menu entry for a page (and its view)
function UI:EntryFor(key, view)
  if ENTRY[key] and not view then return ENTRY[key] end
  for _, g in ipairs(GROUPS) do
    for _, e in ipairs(g.entries) do
      if e.tab == key and (not view or e.view == view) then return e end
    end
  end
end

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local seq = 0
local function uname(kind)
  seq = seq + 1
  return "BoWEPGP" .. kind .. seq
end

local function hexColor(class)
  local hex = class and BC:GetHexColor(class)
  return hex or "ffffff"
end

local function classText(name, class)
  return "|cff" .. hexColor(class) .. name .. "|r"
end

local function properName(s)
  s = string.gsub(s or "", "%s", "")
  if s == "" then return nil end
  return string.upper(string.sub(s, 1, 1)) .. string.lower(string.sub(s, 2))
end

local function itemString(link)
  if not link then return nil end
  local _, _, s = string.find(link, "|H(item:[%-%d:]+)|h")
  return s
end

local function pct(v) return tostring(math.floor((v or 0) * 100 + 0.5)) end

local function ago(t)
  local d = time() - (t or 0)
  if d < 3600 then return string.format("%d min ago", math.floor(d / 60)) end
  if d < 172800 then return string.format("%d h ago", math.floor(d / 3600)) end
  return string.format("%d days ago", math.floor(d / 86400))
end

-- a text with a font object and colour
-- every text made here follows Settings > Windows > Text size
-- (the game keeps a text's width from when it was set: a bigger font, or
-- its window scaled up, would cut it off, "FLE" for FLEX, until it is set
-- again)
local function reset(fs)
  local t = fs:GetText()
  if t and t ~= "" then fs:SetText("") fs:SetText(t) end
end
sizeText = function(fs, rescaled)
  local k = tonumber(A:Pref("textSize")) or 1
  if k == 1 and not fs.resized then
    if rescaled then reset(fs) end
    return
  end
  local obj = getglobal(fs.fontObject or "")
  if type(obj) ~= "table" or not obj.GetFont then return end
  local path, size, flags = obj:GetFont()
  if not (path and size) then return end
  -- set the size itself, at 100% too: once a text has its own size the
  -- client keeps it, and SetFontObject alone would leave it as it was
  fs:SetFont(path, size * k, flags)
  fs.resized = k ~= 1 or nil
  reset(fs)
end
-- a text wider than its box (a small screen, a long name): a smaller font,
-- down to three quarters of its size, rather than cut off with "..."
function UI.FitText(fs)
  local obj = getglobal(fs.fontObject or "")
  if type(obj) ~= "table" or not obj.GetFont then return end
  local path, size, flags = obj:GetFont()
  if not (path and size) then return end
  local full = size * (tonumber(A:Pref("textSize")) or 1)
  if fs.fitSize then
    fs:SetFont(path, full, flags)
    fs.fitSize = nil
    reset(fs)
  end
  local w, sw = fs:GetWidth() or 0, fs:GetStringWidth() or 0
  if w > 0 and sw > w + 1 then
    local s = math.max(full * 0.75, math.floor(full * w / sw * 10) / 10)
    fs:SetFont(path, s, flags)
    fs.fitSize, fs.resized = s, true
    reset(fs)
  end
end
-- The Blizzard look: a list's column header as the auction house's sort
-- tabs (WhoFrame-ColumnTabs: 5 / middle / 4 wide, 24 high, the top three
-- quarters of the file), `w` wide; its label in white, inset
local COLTAB = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
function UI.BlizzColumn(hb, w, label)
  hb.blz = true
  -- (the Who list's own size: 24 high, its art unsquashed)
  hb:SetWidth(w) hb:SetHeight(24)
  local p, rel, rp, x, y = hb:GetPoint(1)
  if p then hb:ClearAllPoints() hb:SetPoint(p, rel, rp, (x or 0) - 4, (y or 0) + 5) end
  -- (on the BORDER layer: a dark fill can go under it)
  local l, m, r = hb:CreateTexture(nil, "BORDER"), hb:CreateTexture(nil, "BORDER"), hb:CreateTexture(nil, "BORDER")
  for _, t in ipairs({ l, m, r }) do t:SetTexture(COLTAB) t:SetHeight(24) end
  l:SetWidth(5) l:SetTexCoord(0, 0.078125, 0, 0.75) l:SetPoint("TOPLEFT", hb, "TOPLEFT", 0, 0)
  r:SetWidth(4) r:SetTexCoord(0.90625, 0.96875, 0, 0.75) r:SetPoint("TOPRIGHT", hb, "TOPRIGHT", 0, 0)
  m:SetTexCoord(0.078125, 0.90625, 0, 0.75)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
  -- (no end caps: the tabs run as one band across the list's top, with no
  -- brackets between the titles)
  l:Hide() r:Hide()
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", hb, "TOPLEFT", 0, 0) m:SetPoint("TOPRIGHT", hb, "TOPRIGHT", 0, 0)
  m:SetHeight(24)
  -- a divider at its right end: a thin groove, a dark line by a light one
  -- (the list hides the last column's)
  local d1, d2 = hb:CreateTexture(nil, "ARTWORK"), hb:CreateTexture(nil, "ARTWORK")
  d1:SetTexture(0, 0, 0, 0.8) d2:SetTexture(0.6, 0.6, 0.6, 0.45)
  d1:SetWidth(1) d2:SetWidth(1) d1:SetHeight(14) d2:SetHeight(14)
  d1:SetPoint("RIGHT", hb, "RIGHT", -1, 1) d2:SetPoint("LEFT", d1, "RIGHT", 0, 0)
  hb.blzDiv = { d1, d2 }
  if UI.Forever() then m:SetVertexColor(UI.forever.Rim(1, 1, 1)) d2:SetTexture(0.55, 0.42, 0.25, 0.6) end
  local hl = hb:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetPoint("TOPLEFT", hb, "TOPLEFT", 0, 0) hl:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", 0, 0)
  if label then
    headings[label] = nil
    label:ClearAllPoints()
    -- (4 in: level with the column's text in the rows)
    -- (1 up: level with the middle of the tab's art, under its rim)
    label:SetPoint("TOPLEFT", hb, "TOPLEFT", 4, 1)
    label:SetPoint("BOTTOMRIGHT", hb, "BOTTOMRIGHT", -4, 1)
    label:SetFontObject(GameFontHighlightSmall)
    label:SetTextColor(1, 1, 1)
  end
end
-- the sorted column's arrow (down: high to low), next to its title
function UI.SortArrow(hb, desc)
  local a = hb.arrow
  if not a and hb.blz then
    -- the game's small yellow arrow
    a = hb:CreateTexture(nil, "OVERLAY")
    a:SetTexture("Interface\\Buttons\\UI-SortArrow")
    a:SetWidth(9) a:SetHeight(8)
    hb.arrow, hb.arrowBlz = a, true
  end
  if hb.arrowBlz then
    local sw = hb.text:GetStringWidth() or 0
    local j = hb.justify or "LEFT"
    a:ClearAllPoints()
    if j == "RIGHT" then a:SetPoint("RIGHT", hb, "RIGHT", -4 - sw - 3, 0)
    elseif j == "CENTER" then a:SetPoint("LEFT", hb, "CENTER", sw / 2 + 3, 0)
    else a:SetPoint("LEFT", (hb.text or hb), "LEFT", sw + 3, 0) end
    if desc then a:SetTexCoord(0, 0.5625, 0, 1) else a:SetTexCoord(0, 0.5625, 1, 0) end
    a:Show()
    return
  end
  if not a then
    a = hb:CreateTexture(nil, "OVERLAY")
    a:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\caret")
    a:SetWidth(12) a:SetHeight(12)
    UI.AccentTex(a)
    hb.arrow = a
  end
  local sw = hb.text:GetStringWidth() or 0
  local j = hb.justify or "LEFT"
  a:ClearAllPoints()
  if j == "RIGHT" then a:SetPoint("RIGHT", hb, "RIGHT", -sw - 1, 0)
  elseif j == "CENTER" then a:SetPoint("LEFT", hb, "CENTER", sw / 2 - 1, 0)
  else a:SetPoint("LEFT", hb, "LEFT", sw - 1, 0) end
  if desc then a:SetTexCoord(0, 1, 0, 1) else a:SetTexCoord(0, 1, 1, 0) end
  a:Show()
end
-- every text in a window set again, after the window's scale changed
-- (only the window's own: walked down from it, not every text the addon
-- made checked for being inside it, which took a noticeable moment as a
-- bid or roll window opened)
local function resetTree(f, depth)
  if f.GetRegions then
    local regions = { f:GetRegions() }
    for _, r in ipairs(regions) do if texts[r] then reset(r) end end
  end
  if depth < 14 and f.GetChildren then
    local kids = { f:GetChildren() }
    for _, c in ipairs(kids) do resetTree(c, depth + 1) end
  end
end
function UI:ResetTexts(win)
  if win then resetTree(win, 0) end
end
-- Title Case for labels, buttons, tabs, headings and menus: each word
-- starts with a capital ("Raid Wide", "Boss Swings Avoided"); the small
-- joining words stay small inside ("Temple of Ahn'Qiraj", "Flask of the
-- Titans"). Colour codes, links and textures are left as they are, and so
-- is a word that starts with a digit ("2h ago" keeps its h).
local SMALL = { a = 1, an = 1, ["and"] = 1, ["or"] = 1, of = 1, the = 1, to = 1, ["in"] = 1, on = 1, at = 1,
  by = 1, ["for"] = 1, per = 1, vs = 1, from = 1, with = 1, as = 1 }
-- (units after a number stay small: "2 h ago", "8 s", "18 px")
local UNITS = { h = 1, m = 1, s = 1, d = 1, g = 1, px = 1, min = 1, ms = 1 }
local AFTER = { [" "] = 1, ["("] = 1, ["-"] = 1, ["+"] = 1, ["["] = 1, ['"'] = 1 }
-- a sentence (a hint, a message) stays as it is written
local function sentence(s)
  if string.find(s, "\n") or string.find(s, "%. ") or string.find(s, "[%.%?!]%s*$") or string.find(s, "[%.%?!]|r%s*$") then return true end
  local plain = string.gsub(string.gsub(s, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
  return string.len(plain) > 64
end
local titled, nTitled = {}, 0
local function title(s)
  -- quick way out: no word starts small
  if not (string.find(s, "^%l") or string.find(s, "[ %(%-%+%[\"]%l") or string.find(s, "|c%x%x%x%x%x%x%x%x%l")) then return s end
  if sentence(s) then return s end
  local out, i, n, start, first = {}, 1, string.len(s), true, true
  while i <= n do
    local c = string.sub(s, i, i)
    if c == "|" then
      local nx = string.sub(s, i + 1, i + 1)
      local j
      if nx == "c" then j = i + 9
      elseif nx == "H" then
        -- a link: |H...|h[text]|h, all of it as it is
        local _, e1 = string.find(s, "|h", i + 2, true)
        local e2
        if e1 then _, e2 = string.find(s, "|h", e1 + 1, true) end
        j = e2 or n
      elseif nx == "T" then local _, e = string.find(s, "|t", i + 2, true) j = e or n
      else j = i + 1 end
      table.insert(out, string.sub(s, i, j))
      i = j + 1
    else
      if start and string.find(c, "%l") then
        local _, _, word = string.find(s, "^(%a+)", i)
        local afterNumber = i > 2 and string.find(string.sub(s, i - 2, i - 2), "%d")
        if not (afterNumber and UNITS[word]) and (first or not SMALL[word]) then c = string.upper(c) end
      end
      if string.find(c, "%w") then first = false end
      -- a new part of the label ("Records · The Guild's Best", "Note: The ..."):
      -- its first word gets its capital too
      if c == ":" or c == "\183" or c == "(" then first = true end
      start = AFTER[c] and true or false
      table.insert(out, c)
      i = i + 1
    end
  end
  return table.concat(out)
end
-- the same texts come back each paint: each worked out once (a few
-- thousand kept, then started again)
function UI.Title(s)
  if type(s) ~= "string" or s == "" then return s end
  local v = titled[s]
  if v then return v end
  v = title(s)
  if nTitled > 4000 then titled, nTitled = {}, 0 end
  titled[s], nTitled = v, nTitled + 1
  return v
end
local titleCase = UI.Title
-- a font string whose text is always put in Title Case
function UI.TitleText(fs)
  if fs.sepgpTitled then return fs end
  fs.sepgpTitled = true
  local set = fs.SetText
  fs.SetText = function(self, t) return set(self, titleCase(t)) end
  if fs.GetText and fs:GetText() then set(fs, titleCase(fs:GetText())) end
  return fs
end

local function text(parent, font, r, g, b, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  UI.TitleText(fs)
  fs.fontObject = font or "GameFontHighlightSmall"
  texts[fs] = true
  sizeText(fs)
  if r then fs:SetTextColor(r, g, b) end
  if justify then fs:SetJustifyH(justify) end
  return fs
end

-- for the files after this one
shared.ENTRY = ENTRY
shared.FLAT = FLAT
shared.FULL_W = FULL_W
shared.GROUPS = GROUPS
shared.GROUP_OF = GROUP_OF
shared.H = H
shared.ICONS = ICONS
shared.NAV_GAP = NAV_GAP
shared.NAV_W = NAV_W
shared.ROW_H = ROW_H
shared.W = W
shared.accentTex = accentTex
shared.ago = ago
shared.buttons = buttons
shared.cards = cards
shared.checks = checks
shared.classText = classText
shared.headings = headings
shared.itemString = itemString
shared.pct = pct
shared.properName = properName
shared.scaled = scaled
shared.text = text
shared.uname = uname
