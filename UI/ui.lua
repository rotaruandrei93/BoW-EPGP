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
-- Loaded last (see BoW-EPGP.toc). WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local D = AceLibrary("Dewdrop-2.0")
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end

local UI = { pages = {}, tabButtons = {} }
sepgp_ui = UI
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
local paintCard
UI.lists = setmetatable({}, { __mode = "k" })
local sizeText, paintAccent   -- defined with text() and button() below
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
  if UI.blizzLatched == nil then UI.blizzLatched = (A:Pref("theme") == "blizzard") end
  return UI.blizzLatched
end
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
    local file, T = UI.BLZ_STONE, 256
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
            tx:SetVertexColor(0.55, 0.55, 0.55, 1)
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
function UI.GameArt()
  if UI.gameArt == nil then UI.gameArt = not sepgp_ownFrame end
  return UI.gameArt
end
-- a piece; `fx`/`fy` mirror it
local function twTex(m, key, fx, fy, layer)
  local pc = TW[key]
  local tx = m:CreateTexture(nil, layer or "OVERLAY")
  tx:SetTexture(pc[1] == "L" and UI.BLZ_TW_L or UI.BLZ_TW_R)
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
  local pc = TW[key]
  local full = (pc[1] == "L" and 512 or 256) / 2
  local seg = vert and (pc[5] - pc[4]) * 512 / 2 or (pc[3] - pc[2]) * full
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
  local C, CH = TW.corner[6], TW.corner[7]
  local function corner(p, fx, fy)
    local tx = twTex(m, "corner", fx, fy)
    tx:SetPoint(p, m, p, 0, 0)
    return tx
  end
  corner("TOPLEFT", true, false)
  corner("TOPRIGHT", false, false)
  corner("BOTTOMLEFT", true, true)
  corner("BOTTOMRIGHT", false, true)
  twStrip(m, f, "line", false, false, nil, "TOPLEFT", 0, 0, C, C)
  twStrip(m, f, "line", false, true, nil, "BOTTOMLEFT", 0, 0, C, C)
  twStrip(m, f, "edge", true, false, nil, "TOPLEFT", 0, 0, CH, CH, true)
  twStrip(m, f, "edge", false, false, nil, "TOPRIGHT", 0, 0, CH, CH, true)
  m.game = true
end
-- a title band over that (it hides with the band): the sheet's title bar
-- across the top, the close button's box at its right end
local function gameTitle(holder, f)
  local box = twTex(holder, "box")
  box:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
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
    local st = twStrip(holder, f, "line", false, false, "ARTWORK", p .. "LEFT", 0, yy, 2, 2)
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
    local tiles = UI.BlizzTiles(frame, UI.BLZ_INSET, 128, 3, nil, 0.16, 0.16, 0.16)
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
  fr:SetBackdropBorderColor(0.55, 0.55, 0.55, 1)
end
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
  slot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
  slot:SetWidth(size * 64 / 36) slot:SetHeight(size * 64 / 36)
  slot:SetPoint("CENTER", icon, "CENTER", 0, 0)
  box.blzSlot = slot
  return slot
end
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
paintAccent = function(b)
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
    gloss:Hide() pulse:Hide() sheenL:Hide() sheenR:Hide()
  end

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
local slider, colorWheel   -- after dropdown() below

local function editbox(parent, width, onChange, onEnter)
  local e = CreateFrame("EditBox", uname("Edit"), parent)
  e:SetWidth(width) e:SetHeight(22)
  e:SetAutoFocus(false)
  e:SetFontObject(GameFontHighlightSmall)
  e:SetTextInsets(6, 6, 0, 0)
  flat(e, 0.02, 0.02, 0.03, 1, 0.27, 0.27, 0.29)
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
    if this:GetChecked() and A and A.Tween and not blz then
      A:Tween(this.tick, "pop", 19, 12, A:Dur("hover", 0.22), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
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
      elseif sb then
        sb:Hide() self.strack:Hide()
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
    if m.sbar then m.sbar:Hide() m.strack:Hide() end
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
    UI.UnAccentTex(arrow)
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    arrow:SetVertexColor(1, 1, 1, 1)
    arrow:SetWidth(24 * k) arrow:SetHeight(24 * k)
    arrow:ClearAllPoints() arrow:SetPoint("RIGHT", b, "RIGHT", 1, 0)
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    if glow.SetBlendMode then glow:SetBlendMode("ADD") end
    glow:SetAllPoints(arrow)
    b.blzGlow = glow
    b.label:SetFontObject(GameFontHighlightSmall)
    b.label:SetTextColor(1, 1, 1)
    b.label:ClearAllPoints()
    -- (clear of the frame's inner edge, and in its middle: the art's
    -- opening sits a little low in the button)
    b.label:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -24 * k - 4, 0)
    -- (the arrow pressed while the button is)
    b:SetScript("OnMouseDown", function() if this.enabledState ~= false then arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down") end end)
    b:SetScript("OnMouseUp", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
    b:SetScript("OnEnter", nil)
    b:SetScript("OnLeave", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
    local en = b.SetEnabledState
    function b:SetEnabledState(on)
      en(self, on)
      arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-" .. (on == false and "Disabled" or "Up"))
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
slider = function(parent, width, min, max, step, fmt, onChange, live)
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
colorWheel = function(parent, onPick)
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

paintCard = function(f)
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
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
      local t = a[g] and a[g](a)
      if t and t.SetTexCoord then t:SetTexCoord(0.25, 0.75, 0.25, 0.75) end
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

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The Blizzard look's window, like the game's auction house: the menus
-- (Raid, Guild, ...) as the game's tabs under the window, so the pages start
-- a row higher (the window is that much shorter); the side menus as the
-- auction house's filters, gold names in a thin box, the picked one on a
-- blue bar.
function UI.TopY() return UI.Blizz() and (UI.gameArt and 40 or 46 + UI.BLZ_MORE) or 76 end
-- the space inside the window's sides: more inside the game's thick border
function UI.PadX() return UI.Blizz() and 20 + UI.BLZ_MORE or 14 end
local TAB_TEX = "Interface\\PaperDollInfoFrame\\UI-Character-"
function UI.BlizzTab(b)
  -- (the panel button's art off: a texture in the HIGHLIGHT layer shows on
  -- hover even hidden, so its image goes too)
  b.blzUp:Hide() b.blzDown:Hide()
  b.blzHl:SetTexture(nil) b.blzHl:SetAlpha(0) b.blzHl:Hide()
  b.blzUp, b.blzDown, b.blzHl = nil, nil, nil
  if b.icon then b.icon:Hide() end
  b:SetHeight(32)
  local function three(name, dy)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(TAB_TEX .. name) t:SetHeight(32) end
    l:SetWidth(20) l:SetTexCoord(0, 0.15625, 0, 1) l:SetPoint("TOPLEFT", b, "TOPLEFT", 0, dy)
    r:SetWidth(20) r:SetTexCoord(0.84375, 1, 0, 1) r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, dy)
    m:SetTexCoord(0.15625, 0.84375, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("TOPRIGHT", r, "TOPLEFT", 0, 0)
    return { l, m, r }
  end
  b.tabOff, b.tabOn = three("InActiveTab", 0), three("ActiveTab", 0)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -2) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 2)
  b.label:ClearAllPoints()
  function b:SetTabActive(on)
    for _, t in ipairs(self.tabOn) do if on then t:Show() else t:Hide() end end
    for _, t in ipairs(self.tabOff) do if on then t:Hide() else t:Show() end end
    self.label:ClearAllPoints()
    self.label:SetPoint("CENTER", self, "CENTER", 0, on and 0 or 2)
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
    -- (the picked tab doesn't light up on hover, as the game's)
    hl:SetAlpha(on and 0 or 1)
    self.tabIsOn = on and true or false
  end
  b:SetTabActive(false)
end
-- The Blizzard look: a small tab on top of a panel: the character
-- window's tabs turned upside down (the 1.12 client has no top tab art of
-- its own), 24 high, their ends kept; the picked one reaches 3 lower, into
-- the panel under it.
function UI.BlizzTopTab(b)
  local function three(name, low)
    local l, m, r = b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(TAB_TEX .. name) t:SetHeight(24) end
    local e = 0.15625
    l:SetWidth(12) l:SetTexCoord(0, e, 1, 0) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, low)
    r:SetWidth(12) r:SetTexCoord(1 - e, 1, 1, 0) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, low)
    m:SetTexCoord(e, 1 - e, 1, 0)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("TOPRIGHT", r, "TOPLEFT", 0, 0)
    return { l, m, r }
  end
  b.tabOff = three("InActiveTab", 0)
  b.tabOn = three("ActiveTab", -3)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetAlpha(0.6)
  hl:SetTexCoord(0, 1, 1, 0)
  hl:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -1) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 1)
  function b:SetTabActive(on)
    for _, t in ipairs(self.tabOn) do if on then t:Show() else t:Hide() end end
    for _, t in ipairs(self.tabOff) do if on then t:Hide() else t:Show() end end
    hl:SetAlpha(on and 0 or 1)
    self.label:ClearAllPoints()
    self.label:SetPoint("CENTER", self, "CENTER", 0, on and -2 or 0)
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
  end
  b:SetTabActive(false)
end
-- The Blizzard look: a switch's buttons (In the Raid / Guild / Alts, the
-- Rankings tabs) as the game's red buttons; the picked one held down, lit,
-- its name white
-- (as the Friends list's Friends / Ignore: the game's small tabs, the
-- picked one open, lit, its name white; the others dimmer, gold)
local HELP_TAB = "Interface\\HelpFrame\\HelpFrameTab-"
function UI.BlizzToggle(b)
  if b.blzUp then b.blzUp:Hide() b.blzDown:Hide() end
  b.blzUp, b.blzDown = nil, nil
  UI.NoDepth(b)
  b.SetBackdropColor, b.SetBackdropBorderColor = nil, nil
  b:SetBackdrop(nil)
  b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
  if b.stripe then b.stripe:Hide() b.stripe.Show = function() end end
  -- the tab's art in three: its ends 16 wide, the middle stretched; a bit
  -- taller than the button, its open foot at the button's bottom
  local function slices(name)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(HELP_TAB .. name) end
    l:SetWidth(16) l:SetTexCoord(0, 0.25, 0, 1)
    l:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 7) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -2, -3)
    r:SetWidth(16) r:SetTexCoord(0.75, 1, 0, 1)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 7) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -3)
    m:SetTexCoord(0.25, 0.75, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    local g = { parts = { l, m, r } }
    function g:Show() for _, x in ipairs(self.parts) do x:Show() end self.shown = true end
    function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end self.shown = false end
    function g:IsShown() return self.shown end
    g.shown = true
    return g
  end
  if not b.blzTabOn then
    b.blzTabOn, b.blzTabOff = slices("Active"), slices("Inactive")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    -- (the character sheet's own tab highlight)
    hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    -- (the glow is drawn high in its picture: set lower, its middle on the tab's)
    hl:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, -11)
    b.blzTabHl = hl
  end
  -- b:AsButton(true): the game's red panel button instead (a row of them
  -- standing free, not on a panel's edge); the one picked shown pressed
  function b:AsButton(on)
    on = on and true or false
    if self.asButton == on then return end
    self.asButton = on
    if on and not self.blzBtnUp then
      local function three(name)
        local l, m, r = self:CreateTexture(nil, "BACKGROUND"), self:CreateTexture(nil, "BACKGROUND"), self:CreateTexture(nil, "BACKGROUND")
        for _, t in ipairs({ l, m, r }) do t:SetTexture("Interface\\Buttons\\UI-Panel-Button-" .. name) end
        l:SetWidth(12) l:SetTexCoord(0, 0.09375, 0, 0.6875)
        l:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) l:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 0)
        r:SetWidth(12) r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
        r:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0) r:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
        m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
        m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
        local g = { parts = { l, m, r } }
        function g:Show() for _, x in ipairs(self.parts) do x:Show() end end
        function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end end
        return g
      end
      self.blzBtnUp, self.blzBtnDown = three("Up"), three("Down")
    end
    local hl = self.blzTabHl
    hl:ClearAllPoints()
    if on then
      self.blzTabOn:Hide() self.blzTabOff:Hide()
      hl:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
      hl:SetTexCoord(0, 0.625, 0, 0.6875)
      hl:SetAlpha(1)
      hl:SetAllPoints(self)
    else
      if self.blzBtnUp then self.blzBtnUp:Hide() self.blzBtnDown:Hide() end
      hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
      hl:SetTexCoord(0, 1, 0, 1)
      hl:SetAlpha(1)
      hl:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -3) hl:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, -11)
    end
    self:SetTabActive(self.tabOn)
  end
  function b:SetTabActive(on)
    self.tabOn = on
    if self.asButton then
      if on then self.blzBtnUp:Hide() self.blzBtnDown:Show() else self.blzBtnDown:Hide() self.blzBtnUp:Show() end
      if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
      if self.label.ClearAllPoints then
        self.label:ClearAllPoints()
        self.label:SetPoint("CENTER", self, "CENTER", on and 1 or 0, on and -1 or 0)
      end
      return
    end
    if on then self.blzTabOff:Hide() self.blzTabOn:Show() else self.blzTabOn:Hide() self.blzTabOff:Show() end
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
    -- (in the middle of the tab as drawn: a tab not chosen is drawn lower)
    if self.label.ClearAllPoints then
      self.label:ClearAllPoints()
      self.label:SetPoint("CENTER", self, "CENTER", 0, on and -1 or -3)
    end
    if self.UnlockHighlight then self:UnlockHighlight() end
  end
  b:SetTabActive(false)
end
function UI.BlizzNav(b)
  -- the side menus as the game's category lists (the auction house's
  -- filters, the Options window): the filter button's art, the game's
  -- highlight on hover, the picked one on a gold bar with white text
  if b.blzUp then b.blzUp:Hide() b.blzDown:Hide() end
  b.blzUp, b.blzDown = nil, nil
  UI.NoDepth(b)
  b.SetBackdropColor, b.SetBackdropBorderColor = nil, nil
  b:SetBackdrop(nil)
  b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
  -- the auction house filter's stone bar under each name
  if not b.blzBg then
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
    bg:SetTexCoord(0, 0.53125, 0, 0.625)
    bg:SetAllPoints(b)
    b.blzBg = bg
  end
  if not b.blzHl then
    b.blzHl = b:CreateTexture(nil, "HIGHLIGHT")
    b.blzHl:SetAllPoints(b)
  end
  b.blzHl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  b.blzHl:SetTexCoord(0, 1, 0, 1)
  if b.blzHl.SetBlendMode then b.blzHl:SetBlendMode("ADD") end
  b.blzHl:SetVertexColor(1, 1, 1, 1)
  local sel = b:CreateTexture(nil, "BORDER")
  sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
  if sel.SetBlendMode then sel:SetBlendMode("ADD") end
  sel:SetVertexColor(1, 0.82, 0, 0.85)
  sel:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1) sel:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  sel:Hide()
  b.blzSel = sel
  -- (the Modern stripe never shows)
  if b.stripe then b.stripe:Hide() b.stripe.Show = function() end end
  function b:SetTabActive(on)
    if on then sel:Show() self.label:SetTextColor(1, 1, 1) else sel:Hide() self.label:SetTextColor(1, 0.82, 0) end
    if self.icon then self.icon:SetVertexColor(1, 1, 1) end
    if self.UnlockHighlight then self:UnlockHighlight() end
  end
end

function UI:Create()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "BoWEPGPMainFrame", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  -- (the Blizzard look: its thick border's room on each side; no menus
  -- on top, so shorter)
  f:SetWidth(FULL_W + (UI.Blizz() and 12 + 2 * UI.BLZ_MORE or 0)) f:SetHeight(H - (UI.Blizz() and 30 - 2 * UI.BLZ_MORE - 8 or 0))
  self.pendingH = tonumber(self:State().extraH)
  f:SetFrameStrata("HIGH")
  -- in front of other addons' frames on the same layer (Outfitter's bar,
  -- say): raised when it opens and when it is clicked
  if f.SetToplevel then f:SetToplevel(true) end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local p, _, rp, x, y = this:GetPoint()
    sepgp_ui_pos = { p, rp, x, y }
  end)
  f:SetScript("OnHide", function() UI:CloseMenu() end)
  -- (raising it moves its frames up: the tabs go back behind and in front)
  local function relevel()
    for _, b in pairs(UI.groupButtons or {}) do
      if b.SetTabActive and b.tabIsOn ~= nil then b:SetTabActive(b.tabIsOn) end
    end
  end
  f:SetScript("OnShow", function()
    if this.Raise then this:Raise() end
    relevel()
    if UI.Blizz() then UI.BlizzInset(this) end
  end)
  if UI.Blizz() then f:SetScript("OnMouseUp", function() relevel() end) end
  local pos = sepgp_ui_pos
  if type(pos) == "table" and pos[1] then
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
  -- (the Blizzard look: a thick border, a thin rim inside it)
  if UI.Blizz() then f.blzThick = true end
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:Hide()
  table.insert(UISpecialFrames, "BoWEPGPMainFrame")

  local title = text(f, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  local sub = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
  -- (the version alone: what the TOC adds after a dash is the guild again)
  sub:SetText("Blades of Wrynn · " .. string.gsub(sepgp._versionString or "", "%-.*$", ""))
  local close = closeButton(f)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", UI.Blizz() and -15 or -8, UI.Blizz() and -15 or -10)
  self.closeBtn = close
  local who = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
  who:SetPoint("RIGHT", close, "LEFT", -8, 0)
  who:SetWidth(260) -- (set again to the room there is, when it's written)
  self.titleSub = sub
  self.who = who
  -- the Blizzard look: the title on a bar of its own along the top, inside
  -- the window's border (as the auction house's "Browse Auctions"): a thin
  -- metal rim round it, the name in the middle, the close button at its
  -- right end in the same rim
  if UI.Blizz() then
    -- the Blizzard look: the iron frame round the window; a title band
    -- across its top (the guild and version on its left, who you are on
    -- its right, the close button in a section of its own at its end), the
    -- name on a plate of its own in the middle standing over the frame's
    -- top edge; the footer on a band of its own at the foot
    local bar = UI.BlizzTitleBar(f, close, 30, 0.6)
    self.blzTitleBar = bar
    local plate = CreateFrame("Frame", nil, f)
    plate.blzSkip = true
    plate:SetWidth(190) plate:SetHeight(UI.GameArt() and 34 or 36)
    -- (the sheet's look: its middle on the title bar's, 12.8 down)
    plate:SetPoint("TOP", f, "TOP", 0, UI.GameArt() and 8 or 10)
    -- (in Turtle's frame the fill stays inside its rounded corners)
    plate:SetBackdrop(UI.GameArt() and UI.BLZ_SOLID_IN or UI.BLZ_SOLID)
    plate:SetBackdropColor(0.05, 0.045, 0.04, 1)
    if plate.SetFrameLevel then plate:SetFrameLevel((f:GetFrameLevel() or 0) + 15) end
    UI.BlizzTiles(plate, UI.BLZ_STONE, 256, UI.GameArt() and 5 or 3, nil, 0.45, 0.45, 0.45)
    UI.MetalFrame(plate)
    self.blzPlate = plate
    title:Hide()
    title = text(plate, "GameFontNormalLarge")
    title:SetPoint("CENTER", plate, "CENTER", 0, 0)
    title:SetText("BoW-EPGP")
    self.blzTitle = title
    -- the footer's band: an iron bar over it
    local foot = UI.MetalHolder(f, f)
    UI.MetalH(foot, f, 28, true)
    self.blzFootBar = foot
    -- (texts on the bar itself: the window's own would be under it)
    local sub2 = text(bar, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    sub2:SetText(sub:GetText())
    sub:Hide()
    sub2:SetPoint("LEFT", bar, "LEFT", 12, 0)
    local who2 = text(bar, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
    who2:SetWidth(260)
    who:Hide()
    who2:SetPoint("RIGHT", close, "LEFT", -UI.BarGap(), 0)
    self.titleSub, self.who = sub2, who2
  end

  -- the menus at the top: an icon and a name
  self.groupButtons = {}
  for _, g in ipairs(GROUPS) do
    local grp = g
    local b = button(f, g.label, function() UI:ShowGroup(grp.key) end)
    b:SetHeight(26)
    b.group = g
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture(ICONS .. g.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetWidth(18) ic:SetHeight(18)
    ic:SetPoint("LEFT", b, "LEFT", 6, 0)
    b.icon = ic
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", ic, "RIGHT", 6, 0)
    if UI.Blizz() then UI.BlizzTab(b) end
    self.groupButtons[g.key] = b
  end
  -- the Blizzard look: the side menu a list in a sunken box, as the game's
  -- category lists (the options window, the quest log)
  if UI.Blizz() then
    local nb = CreateFrame("Frame", nil, f)
    nb:SetWidth(NAV_W) nb:SetHeight(40)
    UI.BlizzSunken(nb)
    nb:Hide()
    self.navBox = nb
  end
  -- the side menus: an icon, a name, a count on the right; the chosen one
  -- has a stripe on its left
  for _, g in ipairs(GROUPS) do
    for _, e in ipairs(g.entries) do
      local key = e.key
      if g.noNav then
        self.tabButtons[key] = self.groupButtons[g.key]
      else
        local b = button(self.navBox or f, e.label, function() UI:ShowTab(key) end)
        b:SetWidth(self.navBox and NAV_W - 10 or NAV_W) b:SetHeight(30)
        b.entry, b.tab = e, e
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", b, "LEFT", 36, 0)
        local holder = b:CreateTexture(nil, "BORDER")
        holder:SetTexture(0, 0, 0, 0.8)
        holder:SetWidth(22) holder:SetHeight(22)
        holder:SetPoint("LEFT", b, "LEFT", 8, 0)
        local ic = b:CreateTexture(nil, "ARTWORK")
        ic:SetTexture(ICONS .. e.icon)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ic:SetWidth(20) ic:SetHeight(20)
        ic:SetPoint("CENTER", holder, "CENTER", 0, 0)
        b.icon = ic
        local stripe = b:CreateTexture(nil, "OVERLAY")
        stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
        stripe:SetWidth(3) stripe:SetHeight(24)
        stripe:SetPoint("LEFT", b, "LEFT", 1, 0)
        stripe:Hide()
        b.stripe = stripe
        local badge = text(b, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "RIGHT")
        badge:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.badge = badge
        if UI.Blizz() then
          UI.BlizzNav(b)
          holder:Hide()
          ic:SetTexCoord(0, 1, 0, 1)
          local slot = b:CreateTexture(nil, "OVERLAY")
          slot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
          slot:SetWidth(36) slot:SetHeight(36)
          slot:SetPoint("CENTER", ic, "CENTER", 0, 0)
        end
        b:Hide()
        self.tabButtons[key] = b
      end
    end
  end
  -- under a side menu: a few figures for that menu (UI.summaries)
  local sum = card(f)
  sum:SetWidth(NAV_W) sum:SetHeight(58)
  -- (the Blizzard look: sunk into the window as the side menu's box is)
  if UI.Blizz() then
    cards[sum] = nil
    sum.SetBackdropColor, sum.SetBackdropBorderColor = nil, nil
    UI.BlizzSunken(sum)
    sum.SetBackdropColor, sum.SetBackdropBorderColor = nop, nop
  end
  sum:Hide()
  local sIcon = sum:CreateTexture(nil, "ARTWORK")
  sIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  sIcon:SetWidth(26) sIcon:SetHeight(26)
  sIcon:SetPoint("TOPLEFT", sum, "TOPLEFT", 8, -8)
  sum.icon = sIcon
  sum.label = text(sum, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  sum.label:SetPoint("TOPLEFT", sIcon, "TOPRIGHT", 8, 0)
  sum.label:SetWidth(NAV_W - 50) sum.label:SetHeight(12) sum.label.sepgpTruncates = true
  sum.value = UI.AccentText(text(sum, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT"))
  sum.value:SetPoint("TOPLEFT", sum.label, "BOTTOMLEFT", 0, -2)
  sum.value:SetWidth(NAV_W - 50) sum.value:SetHeight(14) sum.value.sepgpTruncates = true
  sum.sub = text(sum, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  sum.sub:SetPoint("BOTTOMLEFT", sum, "BOTTOMLEFT", 8, 7)
  sum.sub:SetWidth(NAV_W - 16) sum.sub:SetHeight(12) sum.sub.sepgpTruncates = true
  -- hover: more, when the menu gives it (a list of lines)
  sum:EnableMouse(true)
  sum:SetScript("OnEnter", function()
    if not this.tip then return end
    GameTooltip:SetOwner(this, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", this, "BOTTOMLEFT", 0, -4)
    for i, l in ipairs(this.tip) do
      if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
    end
    GameTooltip:Show()
  end)
  sum:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- a click: where the figures come from (the next raid: that raid in the Calendar)
  sum:SetScript("OnMouseUp", function() if this.go then GameTooltip:Hide() this.go() end end)
  self.summary = sum
  local rule = f:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(0.23, 0.23, 0.25, 1)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -66)
  rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -66)
  if UI.Blizz() then rule:Hide() end
  -- a gold line under the selected tab; it slides to the next one
  local under = f:CreateTexture(nil, "OVERLAY")
  under:SetTexture(UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 1)
  under:SetHeight(2)
  under:Hide()
  self.underline = under

  -- (its own size: the window widens for the Settings preview, the pages
  -- don't)
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY())
  self.navW = 0
  content:SetWidth(W - 28) content:SetHeight(H - 106)
  self.content = content
  -- the height Settings last needed (a big text size), from the start
  if self.pendingH then local e = self.pendingH self.pendingH = nil self:Grow(e) end

  local foot = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  -- (the Blizzard look: on its strip under the pages' panel)
  -- (Turtle's frame: its middle on the middle of the strip, between the
  -- bar at 28 and the frame's bottom edge, about 5 thick)
  if UI.Blizz() and UI.gameArt then
    foot:SetPoint("LEFT", f, "BOTTOMLEFT", UI.PadX(), 18)
  else
    foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.PadX(), UI.Blizz() and 14 or 10)
  end
  self.foot = foot
  local hint = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  -- (Turtle's frame: in the middle of the strip between its two lines)
  if UI.Blizz() and UI.gameArt then
    hint:SetPoint("RIGHT", f, "BOTTOMRIGHT", -UI.PadX(), 18)
  else
    hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.PadX(), UI.Blizz() and 14 or 10)
  end
  hint:SetText("/bowepgp  ·  drag the title to move")

  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(f, function()
      sepgp_pfui.SkinFrame(f)
      UI:LookFrame(f)
    end)
  end
  self.frame = f
  return f
end

-- How tall a text is drawn: a label (no width of its own) is one line a
-- row; a text that wraps is measured by the client, or else estimated
function UI.TextHeight(fs)
  local _, size = fs:GetFont()
  size = tonumber(size) or 12
  if not fs.sepgpWidth then
    local _, nl = string.gsub(fs:GetText() or "", "\n", "")
    return (nl + 1) * (size + 2)
  end
  local h = fs:GetHeight()
  if h and h > 2 then return h end
  return sepgp_textHeight and sepgp_textHeight(fs) or (size + 2)
end

-- The window grows taller by `extra` (a Settings section that needs more
-- room at a big text size), its top left staying where it is; 0: back
function UI:Grow(extra)
  local f = self.frame
  extra = math.max(0, math.floor((extra or 0) + 0.5))
  if not f or (self.extraH or 0) == extra then return end
  self.extraH = extra
  -- (kept: the window opens at that height next time, without a jump)
  self:State().extraH = extra > 0 and extra or nil
  if not A:Busy(f, "slide") then
    local l, t = f:GetLeft(), f:GetTop()
    if l and t then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    end
  end
  f:SetHeight(H - (UI.Blizz() and 30 - 2 * UI.BLZ_MORE - 8 or 0) + extra)
  if self.content then self.content:SetHeight(H - 106 + extra) end
end

-- Lays a settings card out again for the text size: a text that wraps onto
-- more lines than it was given room for pushes everything under it down,
-- and the card's section grows by as much. Only what is anchored by its
-- TOPLEFT to the card's TOPLEFT moves (each keeps its first place as
-- flowX, flowY); texts marked .flowWrap are measured.
function UI:Reflow(card)
  if not card then return 0 end
  local items = {}
  local function take(o)
    if type(o) ~= "table" or not o.GetPoint then return end
    if not o.flowY then
      local pt, rel, rp, x, y = o:GetPoint(1)
      if pt ~= "TOPLEFT" or rel ~= card or rp ~= "TOPLEFT" or type(y) ~= "number" then return end
      o.flowX, o.flowY = x, y
    end
    table.insert(items, o)
  end
  if card.GetRegions then for _, r in ipairs({ card:GetRegions() }) do take(r) end end
  if card.GetChildren then for _, c in ipairs({ card:GetChildren() }) do take(c) end end
  table.sort(items, function(a, b) return a.flowY > b.flowY end)
  -- how far each text overflows into what is under it
  local pushes = {}
  local n = table.getn(items)
  for i, o in ipairs(items) do
    if o.flowWrap and o:IsShown() and sepgp_textHeight then
      local below
      for j = i + 1, n do
        if items[j].flowY < o.flowY - 1 then below = items[j].flowY break end
      end
      local room = below and (o.flowY - below - 3)
      local h = UI.TextHeight(o)
      if room and h > room then table.insert(pushes, { o.flowY, h - room }) end
    end
  end
  local total = 0
  for _, ps in ipairs(pushes) do total = total + ps[2] end
  for _, o in ipairs(items) do
    local shift = 0
    for _, ps in ipairs(pushes) do if o.flowY < ps[1] - 1 then shift = shift + ps[2] end end
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", card, "TOPLEFT", o.flowX, o.flowY - shift)
  end
  local sct = card.flowSection
  if sct then
    sct.flowBaseH = sct.flowBaseH or sct:GetHeight()
    sct:SetHeight(sct.flowBaseH + total)
  end
  return total
end

-- (the window keeps one width now: the preview has its room in Settings)
-- (the preview's room is part of the window: nothing to widen)
function UI:Widen(extra, done)
  if done then done() end
end
function UI:LayoutTabs()
  local x = 14
  local officer = admin()
  -- the Blizzard look: the game's tabs under the window, overlapping a little
  if UI.Blizz() then
    -- (from the window's left corner, flush under its border)
    x = 4
    for _, g in ipairs(GROUPS) do
      local b = self.groupButtons[g.key]
      b:SetWidth(math.max(70, (b.label:GetStringWidth() or 40) + 40))
      if g.officer and not officer then b:Hide()
      else
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", x, 6)
        b.tabX = x
        b:Show()
        x = x + b:GetWidth() - 16
      end
    end
    return
  end
  for _, g in ipairs(GROUPS) do
    local b = self.groupButtons[g.key]
    b:SetWidth(math.max(60, (b.label:GetStringWidth() or 40) + 42))
    if g.officer and not officer then
      b:Hide()
    else
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -38)
      b.tabX = x
      b:Show()
      x = x + b:GetWidth() + 6
    end
  end
end

-- a menu: the page last open in it
function UI:ShowGroup(gkey)
  local last = self:State().groupLast
  local key = type(last) == "table" and last[gkey]
  for _, g in ipairs(GROUPS) do
    if g.key == gkey then
      if not (key and ENTRY[key] and (not ENTRY[key].officer or admin())) then key = g.entries[1].key end
    end
  end
  self:ShowTab(key)
end

-- the side menu of the shown menu: its entries, their counts, the figures
-- under it; the window as wide as it needs
function UI:LayoutNav()
  local e = ENTRY[self.currentEntry or ""]
  local g = e and GROUP_OF[e.key]
  local f = self.frame
  if not (g and f) then return end
  local officer = admin()
  for _, gg in ipairs(GROUPS) do
    if not gg.noNav then
      for _, en in ipairs(gg.entries) do self.tabButtons[en.key]:Hide() end
    end
  end
  local navW = g.noNav and 0 or (NAV_W + NAV_GAP)
  local y = 0
  local nb = self.navBox
  if not g.noNav then
    for _, en in ipairs(g.entries) do
      local b = self.tabButtons[en.key]
      if (officer or not en.officer) and not en.navAs then
        b:ClearAllPoints()
        if nb then b:SetPoint("TOPLEFT", nb, "TOPLEFT", 5, -5 - y)
        else b:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY() - y) end
        b:Show()
        local badge = UI.badges[en.key]
        local okB, txt = true, ""
        if badge then okB, txt = pcall(badge) end
        b.badge:SetText(okB and txt or "")
        y = y + (nb and 30 or 34)
      end
    end
  end
  if nb then
    nb:ClearAllPoints()
    nb:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY())
    -- (down the whole side, to the footer; the figure at its foot)
    nb:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.PadX(), 40)
    UI.ShowIf(nb, not g.noNav and y > 0)
    if y > 0 then y = y + 14 end
  end
  local sum = self.summary
  local fill = UI.summaries[g.key]
  local okS, ic, label, value, sub, tip, go = false
  if fill then okS, ic, label, value, sub, tip, go = pcall(fill) end
  if okS and ic then
    sum:ClearAllPoints()
    if nb and nb:IsShown() then
      sum:SetPoint("BOTTOMLEFT", nb, "BOTTOMLEFT", 5, 5)
      sum:SetWidth(NAV_W - 10)
      sum.sub:SetWidth(NAV_W - 26) sum.label:SetWidth(NAV_W - 60) sum.value:SetWidth(NAV_W - 60)
      if sum.SetFrameLevel then sum:SetFrameLevel((nb:GetFrameLevel() or 1) + 2) end
    else sum:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY() - y - 6) end
    sum.icon:SetTexture(ICONS .. ic)
    sum.label:SetText(label or "") sum.value:SetText(value or "") sum.sub:SetText(sub or "")
    sum.tip = type(tip) == "table" and tip or nil
    sum.go = type(go) == "function" and go or nil
    sum:Show()
  else
    sum:Hide()
  end
  -- the pages keep their width; the window grows by the side menu
  self.content:ClearAllPoints()
  self.content:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX() + navW, -UI.TopY())
  self.navW = navW
  self.content:SetWidth(g.noNav and UI.SETTINGS_W or (W - 28))
end

-- the counts in the side menus and the figures under them
UI.badges, UI.summaries = {}, {}
local function n(x) return (x and x > 0) and tostring(x) or "" end
-- the guild bank: its bank alts, and the vault once read
UI.badges.gbank = function()
  local v = sepgp_gbank:DB().vault
  return n(table.getn(sepgp_gbank:Alts()) + ((v and v.at) and 1 or 0))
end
UI.badges.requests = function()
  -- officers: all waiting; a raider: theirs
  local k, me, officer = 0, UnitName("player"), admin()
  for _, rq in ipairs(sepgp_gbank:Requests()) do
    if rq.status == "pending" and (officer or rq.by == me) then k = k + 1 end
  end
  return k > 0 and ("|cffffd100" .. k .. "|r") or ""
end
UI.badges.boards = function()
  -- what the Boards page lists (this guild's)
  return n(table.getn(sepgp_gbank:Board("sell")) + table.getn(sepgp_gbank:Board("want")))
end
UI.badges.crafters = function()
  local k = 0
  for _ in pairs(sepgp_crafters:DB().chars) do k = k + 1 end
  return n(k)
end
UI.badges.calendar = function() return n(table.getn(sepgp_raidcal:Upcoming())) end
UI.summaries.guild = function()
  local GB = sepgp_gbank
  local alts, total, pending = GB:Alts(), 0, 0
  for _, a in ipairs(alts) do total = total + (a.gold or 0) end
  -- officers: all waiting; a raider: theirs
  local me, officer = UnitName("player"), admin()
  for _, rq in ipairs(GB:Requests()) do
    if rq.status == "pending" and (officer or rq.by == me) then pending = pending + 1 end
  end
  local waiting
  if officer then
    waiting = pending > 0 and ("|cffffd100" .. pending .. "|r " .. (pending == 1 and "request" or "requests") .. " waiting") or "No requests waiting"
  else
    waiting = pending > 0 and ("|cffffd100" .. pending .. "|r of your requests waiting") or "None of your requests waiting"
  end
  -- the guild bank's gold: the vault's and the bank alts'
  local v = GB:DB().vault
  local vg = v and (not v.guild or v.guild == GB:GuildKey()) and v.gold
  if vg then total = total + vg end
  return "INV_Misc_Coin_01", "Guild bank gold", (table.getn(alts) > 0 or vg) and GB.money(total) or "|cff808080none yet|r",
    waiting, nil, function() UI:OpenGuild("alts") end
end
UI.summaries.raid = function()
  local e = sepgp_raidcal:Upcoming()[1]
  if not e then return "INV_Misc_PocketWatch_01", "Next raid", "|cff808080none planned|r", "From Discord, when linked" end
  local t = tonumber(e.startTime) or 0
  local now = time()
  local function span(secs)
    secs = math.max(0, secs)
    local d, h, m = math.floor(secs / 86400), math.floor(math.mod(secs, 86400) / 3600), math.floor(math.mod(secs, 3600) / 60)
    if d > 0 then return d .. "d " .. h .. "h" end
    if h > 0 then return h .. "h " .. m .. "m" end
    return m .. "m"
  end
  -- (times are your computer's clock, not the server's)
  local h, m
  if GetGameTime then h, m = GetGameTime() end
  local tip = { e.title or "Raid", date("%A %b %d, %H:%M", t) .. " on your clock.",
    string.format("Server time now: %02d:%02d.", h or 0, m or 0), "From the Discord calendar.",
    "|cff999999Click: open it in the Calendar (sign-ups, groups, soft-reserves)|r" }
  local id = e.id
  local function go() UI:OpenRaid(id) end
  if t <= now then
    return "INV_Misc_PocketWatch_01", "|cff40ff40Raid now|r", e.title or "?",
      "started " .. span(now - t) .. " ago · " .. date("%H:%M", t), tip, go
  end
  return "INV_Misc_PocketWatch_01", "Next raid", e.title or "?",
    "in " .. span(t - now) .. " · " .. date("%a %H:%M", t), tip, go
end

-- the Calendar on one raid (its sign-ups, groups and soft-reserves)
function UI:OpenRaid(eventId)
  self:Open("calendar")
  local p = self.pages.calendar
  if p and eventId then
    p.sel = "e:" .. eventId
    if p.Refresh then p:Refresh() end
  end
end

function UI:Footer()
  local parts = {}
  if GetNumRaidMembers() > 0 then
    local n, on = 0, 0
    for i = 1, GetNumRaidMembers() do
      local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
      if name then n = n + 1 if online then on = on + 1 end end
    end
    table.insert(parts, string.format("%s · %d in raid · %d online", GetRealZoneText() or "", n, on))
    local method, _, raidID = GetLootMethod()
    if method == "master" and raidID then
      local ml = GetRaidRosterInfo(raidID)
      if ml then table.insert(parts, "Master looter: " .. ml) end
    end
  else
    table.insert(parts, "Not in a raid")
  end
  self.foot:SetText(table.concat(parts, "     "))
  local me = UnitName("player") or "?"
  local _, class = UnitClass("player")
  self.who:SetText("You: " .. classText(me, UnitClass("player")) .. " · " .. (admin() and "Officer" or "Raider"))
  -- as wide as the room between the version and the close button
  local okW, room = pcall(function()
    -- (the Blizzard look: from the name in the middle of the title bar)
    if self.blzPlate then return self.closeBtn:GetLeft() - UI.BarGap() - self.blzPlate:GetRight() - 12 end
    return self.closeBtn:GetLeft() - self.titleSub:GetRight() - 20
  end)
  if okW and room and room > 60 then self.who:SetWidth(room) end
  UI.FitText(self.who)
end

-- remembered between sessions: last tab, Standings class filter and sort
function UI:State()
  if type(sepgp_ui_state) ~= "table" then sepgp_ui_state = {} end
  return sepgp_ui_state
end

local ENTRANCE
function UI:ShowTab(key, view)
  self:Create()
  -- (the Vault entry, before 5.8.31: the Guild bank, filtered to the vault)
  if key == "vault" then
    local p = self.pages and self.pages.gbank
    if p then p.alt = sepgp_gbank.VAULT p.sel = nil end
    self:State().gbankView = p and "alts" or "vault"
    key, view = "gbank", nil
  end
  local e = self:EntryFor(key, view)
  if not e or (e.officer and not admin()) then e = ENTRY.standings end
  -- a page with views shown without one: the view it is on
  if not view and not ENTRY[key] then
    local p = self.pages[e.tab]
    local cur = (p and p.view) or (e.tab == "gbank" and self:State().gbankView) or (e.tab == "calendar" and self:State().calView)
    local ev = cur and self:EntryFor(e.tab, cur)
    if ev and (not ev.officer or admin()) then e = ev end
  end
  key = e.tab
  self.current = key
  self.currentEntry = e.key
  self:State().tab = e.key
  local g = GROUP_OF[e.key]
  local last = self:State().groupLast
  if type(last) ~= "table" then last = {} self:State().groupLast = last end
  last[g.key] = e.key
  -- the Settings preview only goes with the Settings tab
  if key ~= "prefs" and sepgp_preview then sepgp_preview:Hide() end
  -- and so does the room a Settings section may need
  local changed = self.shownEntry ~= e.key
  -- another view of the same page (Guild Bank's Items / Requests / Boards /
  -- Templates, Raid Night's Before / After): the page stays, only its list
  -- comes in. A whole-page fade here faded the switch just clicked.
  local function family(k) local en = ENTRY[k or ""] return en and (en.navAs or en.key) or k end
  local sameFamily = self.shownEntry and family(self.shownEntry) == family(e.key)
  if sameFamily then UI.kitReveal = UI.kitReveal or GetTime() end
  self:LayoutNav()
  self:PaintTabs(e.key)
  self:MoveUnderline(g.key)
  for k, p in pairs(self.pages) do if k ~= key then p:Hide() end end
  local page = self.pages[key]
  local built = false
  if not page then
    page = CreateFrame("Frame", nil, self.content)
    page:SetAllPoints(self.content)
    self.builders[key](page)
    self.pages[key] = page
    built = true
  end
  page:Show()
  -- (a page just built was born shown: no OnShow, so its switch would sit
  -- on the view instead of sliding there from the other one)
  if built and page.kitArrive then page.kitArrive() end
  self.shownPage = key
  self.shownEntry = e.key
  if e.view and page.ShowView then page:ShowView(e.view) end
  -- the new page's content fades in
  local entrance = changed and not sameFamily
  if entrance and ENTRANCE[e.key] then page.grow = true end
  if entrance and not ENTRANCE[e.key] then A:Tween(page, "alpha", 0, 1, A:Dur("tabs", 0.15), function(f, v) f:SetAlpha(v) end) end
  if not entrance then A:Stop(page, "alpha") page:SetAlpha(1) end
  if page.Refresh then page:Refresh() end
  if entrance and ENTRANCE[e.key] then UI:Entrance(page, ENTRANCE[e.key] == "cards") end
  page.grow = nil
  UI:CloseMenu()
end

---------------------------------------------------------------------------
-- A page's entrance: its cards and tiles fade in from the top down, the
-- rows in them one after another. Only looks (the alpha, nothing moved):
-- the page is whole at once when animations are off.
---------------------------------------------------------------------------
ENTRANCE = { gbank = true, requests = true, boards = true, crafters = true,
  attunes = true, market = true, census = true,
  standings = true, log = true, wishlist = true, calendar = true, softres = true, resets = true,
  -- (Rankings' rows have their own entrance: only its cards fade in)
  rankings = "cards" }

local function shownKids(f)
  local out = {}
  local kids = { f:GetChildren() }
  for _, c in ipairs(kids) do
    if c:IsShown() and c.GetTop and c:GetTop() and (c:GetWidth() or 0) > 30 and not c.kitStatic then table.insert(out, c) end
  end
  table.sort(out, function(x, y)
    local tx, ty = math.floor(x:GetTop() or 0), math.floor(y:GetTop() or 0)
    if tx ~= ty then return tx > ty end
    return (x:GetLeft() or 0) < (y:GetLeft() or 0)
  end)
  return out
end

-- fade in after `delay`. Only the alpha: a frame's anchors are never
-- touched (the client gives an anchor to an unnamed frame back without it,
-- so one put back would land somewhere else)
local function enter(f, delay, dur)
  local d, dl = A:Dur("tabs", dur), A:Dur("tabs", delay)
  if d <= 0 then return end
  -- (a list row already sliding in: one animation on it, not two)
  if A:Busy(f, "reveal") then return end
  f:SetAlpha(0)
  local total = d + dl
  A:Tween(f, "entrance", 0, total, total, function(o, v)
    local q = (v - dl) / d
    if q < 0 then q = 0 elseif q > 1 then q = 1 end
    o:SetAlpha(A.ease.out(q))
  end, function(o) o:SetAlpha(1) end, A.ease.linear)
end

function UI:Entrance(page, cardsOnly, pick)
  if not (A and A.On and A:On("tabs")) then return end
  local t = 0
  for _, card in ipairs(shownKids(page)) do
   if not pick or pick(card) then
    enter(card, t, 0.2)
    -- the card's rows, one after another (the first 12; the rest with the
    -- last), quick: the page is whole in about half a second
    local rows, n = {}, 0
    for _, r in ipairs(shownKids(card)) do
      if (r:GetHeight() or 0) <= 44 then table.insert(rows, r) end
      -- (rows in a list frame inside the card)
      if (r:GetHeight() or 0) > 44 then
        for _, rr in ipairs(shownKids(r)) do if (rr:GetHeight() or 0) <= 44 then table.insert(rows, rr) end end
      end
    end
    if cardsOnly then rows = {} end
    for i, r in ipairs(rows) do
      n = math.min(i, 12)
      enter(r, t + 0.04 + n * 0.02, 0.2)
    end
    -- (a page of many parts: the later ones together, not ever later)
    t = math.min(t + 0.04, 0.12)
   end
  end
end
-- whether f is a card (K.card)
function UI.IsCard(f) return cards[f] and true or false end

-- the selected tab in the accent colour
function UI:PaintTabs(key)
  key = (ENTRY[key] and key) or self.currentEntry or key
  -- (a view picked on its page: its page's entry is lit)
  if ENTRY[key] and ENTRY[key].navAs then key = ENTRY[key].navAs end
  local g = GROUP_OF[key]
  local t, bg, bd = UI:Accent()
  local blz = UI.Blizz()
  for gk, b in pairs(self.groupButtons or {}) do
    local on = g and gk == g.key
    if blz and b.LockHighlight and not b.SetTabActive then if on then b:LockHighlight() else b:UnlockHighlight() end end
    if on then
      b.bgColor = bg
      UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
      b.label:SetTextColor(t[1], t[2], t[3])
      b.icon:SetVertexColor(1, 1, 1)
    else
      b.bgColor = { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
      b.label:SetTextColor(0.8, 0.8, 0.8)
      b.icon:SetVertexColor(0.65, 0.65, 0.65)
    end
    if b.SetTabActive then b:SetTabActive(on) end
  end
  for k, b in pairs(self.tabButtons) do
    if b.entry then
      local on = k == key
      if blz and b.LockHighlight and not b.SetTabActive then if on then b:LockHighlight() else b:UnlockHighlight() end end
      if on then
        b.bgColor = bg
        UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
        b.label:SetTextColor(t[1], t[2], t[3])
        b.stripe:SetVertexColor(t[1], t[2], t[3], 1)
        b.stripe:Show()
        b.icon:SetVertexColor(1, 1, 1)
      else
        b.bgColor = { 0.08, 0.08, 0.09 }
        UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
        b.label:SetTextColor(0.8, 0.8, 0.8)
        b.stripe:Hide()
        b.icon:SetVertexColor(0.6, 0.6, 0.6)
      end
      if b.SetTabActive then b:SetTabActive(on) end
    end
  end
  -- the chosen entry's icon pops, its stripe grows in
  local sb = self.tabButtons[key]
  if sb and sb.entry and self.paintedEntry ~= key then
    self.paintedEntry = key
    A:Tween(sb.icon, "pop", 27, 20, A:Dur("tabs", 0.25), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
    A:Tween(sb.stripe, "grow", 2, 24, A:Dur("tabs", 0.2), function(o, v) o:SetHeight(v) end)
  end
end

-- the gold line slides from the tab it was under to `key`'s
function UI:MoveUnderline(key)
  local u, b = self.underline, self.groupButtons and self.groupButtons[key]
  if not (u and b and b.tabX) then return end
  if UI.Blizz() then u:Hide() return end
  local x, w = b.tabX, b:GetWidth() or 40
  local apply = function(t, v)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", self.frame, "TOPLEFT", v[1], -64)
    t:SetWidth(math.max(1, v[2]))
    self.underlineAt = v
  end
  u:Show()
  if not self.underlineAt or not self.frame:IsShown() then
    A:Stop(u, "move")
    apply(u, { x, w })
  else
    A:Tween(u, "move", self.underlineAt, { x, w }, A:Dur("tabs", 0.18), apply, nil, A.ease.inout)
  end
end

function UI:Open(key)
  local f = self:Create()
  self:FitRounds()
  self:LayoutTabs()
  self:Footer()
  A:Open(f)
  key = key or self.currentEntry or self:State().tab or "standings"
  self:ShowTab(key)
  if key == "standings" then
    if sepgp.extRemote then sepgp.extRemote:OnOpen() end
  end
end

-- the Guild tab on one of its views
function UI:OpenGuild(view)
  -- (the vault is the Guild bank's now, filtered to it)
  if view == "vault" then
    local p = self.pages and self.pages.gbank
    if p then view = "alts" p.alt = sepgp_gbank.VAULT p.sel = nil end
  end
  self:State().gbankView = view
  local e = self:EntryFor("gbank", view) or ENTRY.gbank
  self:Open(e.key)
end

function UI:Toggle(key)
  if self.frame and self.frame:IsShown() and not self.frame.animClosing and (not key or key == self.current) then
    A:Close(self.frame)
  else
    self:Open(key)
  end
end

function UI:IsShown(key)
  return self.frame and self.frame:IsShown() and (not key or self.current == key)
end

-- force: also refresh a tab that holds unsaved edits (Settings)
function UI:Refresh(key, force)
  if not self:IsShown(key) then return end
  local p = self.pages[self.current]
  self:Footer()
  if p and p.Refresh and (force or not p.keepEdits) then p:Refresh() end
end

-- coalesce roster-update bursts into one refresh a second
local soon = CreateFrame("Frame")
soon:Hide()
soon:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t <= 0 then this:Hide() UI:Refresh() if UI.frame and UI.frame:IsShown() then UI:LayoutNav() end end
end)
function UI:RefreshSoon()
  if not self:IsShown() then return end
  if not soon:IsShown() then soon.t = 1 soon:Show() end
end

UI.builders = {}

-- the helpers, for tabs built in their own files (calendarui.lua)
UI.kit = { text = text, flat = flat, button = button, closeButton = closeButton, editbox = editbox,
  checkbox = checkbox, dropdown = dropdown, card = card, list = list, labelled = labelled,
  classText = classText, uname = uname, ago = ago, W = W, H = H, ROW_H = ROW_H }

---------------------------------------------------------------------------
-- Standings
---------------------------------------------------------------------------
local CLASSES = { "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior" }

local function lastItems()
  local out = {}
  local H = sepgp_historyMod
  if not H then return out end
  local l = H:store()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if e.kind == "GP" and e.item and e.item ~= "" and not e.undone and not e.undoOf then
      for _, r in ipairs(e.rows) do
        local who = r[3] or r[1]
        if not out[who] then out[who] = e.item end
        if not out[r[1]] then out[r[1]] = e.item end
      end
    end
  end
  return out
end

local function attText(n, of)
  if of == 0 then return "|cffa8a8a8-|r" end
  local r = n / of
  local c = (r >= 0.75 and "7bd88f") or (r >= 0.5 and "ffd100") or "ff8a6a"
  return string.format("|cff%s%d/%d|r", c, n, of)
end

-- a button that works as a tab in a page (Standings: In the raid / Guild / Alts)
local function paintViewTab(b, on)
  if on then
    local t, bg, bd = UI:Accent()
    b.bgColor = bg
    UI.SetBg(b, bg) b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
    b.label:SetTextColor(t[1], t[2], t[3])
  else
    b.bgColor = { 0.08, 0.08, 0.09 }
    UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
    b.label:SetTextColor(0.8, 0.8, 0.8)
  end
end
UI.kit.paintViewTab = paintViewTab

-- an edit box that takes a shift-clicked item (bags or chat) while focused
-- (or, with none focused, the one on the page in front of you)
UI.linkBoxes = {}
function UI.kit.linkBox(parent, width, onChange)
  local e = UI.kit.editbox(parent, width, onChange)
  e:SetScript("OnEditFocusGained", function() this.hasFocus = true UI.linkTarget = this end)
  e:SetScript("OnEditFocusLost", function() this.hasFocus = nil end)
  table.insert(UI.linkBoxes, e)
  return e
end
-- the box a shift-click goes to: the focused one, else the only one shown
function UI:LinkTarget()
  local e = self.linkTarget
  if e and e.hasFocus and e:IsVisible() then return e end
  local found
  for _, b in ipairs(self.linkBoxes) do
    if b:IsVisible() then
      if found then return nil end
      found = b
    end
  end
  return found
end
function UI:TakeLink(link)
  local e = self:LinkTarget()
  if not (link and e) then return false end
  e:SetText(link)
  local h = e:GetScript("OnTextChanged")
  if h then local old = this this = e h() this = old end
  return true
end

local function weekText(d)
  if d == nil then return "|cffa8a8a8-|r" end
  if d == "new" then return "|cffa8a8a8new|r" end
  if d >= 0.005 then return string.format("|cff7bd88f+%.2f|r", d) end
  if d <= -0.005 then return string.format("|cffff8a6a%.2f|r", d) end
  return "|cffa8a8a80|r"
end

local PR_BAR_X, PR_BAR_W = 40, 60   -- inside the PR column: the number, then the bar
local ME_BG = { 0.3, 0.5, 0.9, 0.14 }

function UI.builders.standings(p)
  local state = UI:State()
  p.classFilter = state.classFilter
  p.sortBy, p.sortDesc = state.sortBy, state.sortDesc
  p.view = state.standView or (sepgp_raidonly and "raid" or "guild")

  -- the head: Standings, a line about it, the views, Find; then the bar
  local K = UI.kit
  local head = K.head(p, "INV_Misc_Book_09", "Standings")
  local seg = K.headSeg(head, { { "raid", "In the Raid" }, { "guild", "Guild" }, { "alts", "Alts" } }, function(key)
    p.view = key
    UI:State().standView = key
    if key ~= "alts" then sepgp_raidonly = (key == "raid") sepgp:SetRefresh(true) end
    p.list.offset = 0
    p:Refresh()
  end)
  p.seg, p.head = seg, head
  local find = K.find(head, 150, function() p:Refresh() end)
  local bar = K.bar(p)
  local showL = K.lbl(bar, "Show")
  local cls = dropdown(bar, 120, function()
    local out = { { text = "All Classes", value = false, checked = not p.classFilter } }
    for _, c in ipairs(CLASSES) do table.insert(out, { text = c, value = c, checked = p.classFilter == c }) end
    return out
  end, function(v)
    p.classFilter = v or nil
    UI:State().classFilter = p.classFilter
    p:Refresh()
  end)
  cls.squeeze, cls.gap = true, 8
  local group = checkbox(bar, "Group by Class", function(_, v)
    sepgp_groupbyclass = v
    sepgp_groupbyarmor, sepgp_groupbyrole = false, false
    UI.kitReveal = GetTime()
    p:Refresh()
  end):Boxed()
  group.gap = 14
  bar:Set({ showL, cls, group })
  bar:Actions(function()
    return {
      { text = "Export", func = function() sepgp_standings:Export() end },
      admin() and { text = "Manage Alts", officer = true, func = function() UI:OpenAlts() end } or {},
      admin() and { text = "Import", officer = true, func = function() sepgp_standings:Import() end } or {},
    }
  end)
  p.bar = bar

  local COLS = {
    indent = 22,
    { title = "Name", width = 150 }, { title = "Class", width = 62 },
    { title = "EP", width = 50, justify = "RIGHT" }, { title = "GP", width = 50, justify = "RIGHT" },
    { title = "PR", width = 104 }, { title = "Att.", width = 40, justify = "RIGHT" },
    { title = "Week", width = 46, justify = "RIGHT" },
    { title = "Last item", width = 148 },
  }
  -- the place number before the name, and the PR bar after the number
  local function decorate(row)
    row.num = text(row, "GameFontDisableSmall", 0.55, 0.55, 0.55, "RIGHT")
    row.num:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.num:SetWidth(20) row.num:SetHeight(14)
    row.num.sepgpTruncates = true
    local x = COLS[5].x + PR_BAR_X
    row.prTrack = row:CreateTexture(nil, "BORDER")
    -- (the Blizzard look: the game's status bar on a black track, as the
    -- character sheet's reputation bars)
    local blzBar = UI.Blizz()
    row.prTrack:SetTexture(1, 1, 1, 0.08)
    if blzBar then row.prTrack:SetTexture(0, 0, 0, 0.6) end
    row.prTrack:SetHeight(blzBar and 8 or 4) row.prTrack:SetWidth(PR_BAR_W)
    row.prTrack:SetPoint("LEFT", row, "LEFT", x, 0)
    row.prBar = row:CreateTexture(nil, "ARTWORK")
    local ac = UI:Accent()
    row.prBar:SetTexture(ac[1], ac[2], ac[3], 0.85)
    row.prBar:SetHeight(blzBar and 8 or 4) row.prBar:SetWidth(1)
    row.prBlz = blzBar
    row.prBar:SetPoint("LEFT", row, "LEFT", x, 0)
  end
  local L = list(p, COLS, 18, decorate)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -106)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 20)
  local function paintBar(row, item, maxPR)
    local w = (maxPR > 0 and item.pr > 0) and math.max(1, math.floor(PR_BAR_W * math.min(1, item.pr / maxPR) + 0.5)) or 0
    if w > 0 then row.prBar:SetWidth(w) row.prBar:Show() else row.prBar:Hide() end
    if row.prBlz then
      row.prBar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
      row.prBar:SetTexCoord(0, (w > 0 and w or 1) / PR_BAR_W, 0, 1)
      if item.lowEP then row.prBar:SetVertexColor(0.5, 0.5, 0.5, 1) else row.prBar:SetVertexColor(1, 0.82, 0, 1) end
    elseif item.lowEP then row.prBar:SetTexture(0.5, 0.5, 0.5, 0.6) else local ac = UI:Accent() row.prBar:SetTexture(ac[1], ac[2], ac[3], 0.85) end
  end
  L.renderRow = function(row, item)
    row.num:SetText(item.place and tostring(item.place) or "")
    paintBar(row, item, p.maxPR or 0)
  end

  -- your own row, pinned above the list while it scrolls
  local pin = CreateFrame("Button", nil, p)
  pin:SetHeight(22)
  pin:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -78)
  -- (the list's full width, its right edge with the list's)
  pin:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  flat(pin, 0.06, 0.09, 0.16, 1, 0.2, 0.32, 0.55)
  pin.cells = {}
  for i, col in ipairs(COLS) do
    local c = text(pin, "GameFontHighlightSmall", nil, nil, nil, col.justify or "LEFT")
    c:SetPoint("LEFT", pin, "LEFT", col.x, 0)
    c:SetWidth(col.width) c:SetHeight(22)
    c.sepgpTruncates = true
    pin.cells[i] = c
  end
  decorate(pin)
  pin.none = text(pin, "GameFontDisableSmall", 0.55, 0.55, 0.55, "LEFT")
  pin.none:SetPoint("LEFT", pin, "LEFT", COLS[1].x, 0)
  pin:SetScript("OnClick", function()
    -- scroll the list to your row
    local i = this.index
    if i then
      local max = math.max(0, table.getn(L.data) - L.nrows)
      L.offset = math.max(0, math.min(max, i - math.floor(L.nrows / 2)))
      L:SetData(L.data)
    end
  end)
  p.pin = pin
  -- the Blizzard look: the views as the Friends list's tabs, standing on
  -- the list's column heads; your own row under the list
  if UI.Blizz() then
    L:ClearAllPoints()
    -- (room for the tabs between the filters and the list: they touched
    -- the class menu)
    L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -108)
    L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 46)
    pin:ClearAllPoints()
    pin:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 20)
    pin:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    seg.dockTo = L
    seg:Place()
  end

  local note = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  note:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 2)
  note:SetHeight(12)
  note.sepgpTruncates = true
  p.list, p.find, p.note, p.group = L, find, note, group
  -- click a header to sort by it, again to flip, a third time for PR order
  local SORT_KEYS = { "name", "class", "ep", "gp", "pr", "att", "week", "item" }
  local ASC = { name = true, class = true, item = true }
  L.onHeaderClick = function(i)
    local key = SORT_KEYS[i]
    if p.sortBy ~= key then
      p.sortBy, p.sortDesc = key, not ASC[key]
    elseif p.sortDesc == (not ASC[key]) then
      p.sortDesc = not p.sortDesc
    else
      p.sortBy, p.sortDesc = nil, nil
    end
    local st = UI:State()
    st.sortBy, st.sortDesc = p.sortBy, p.sortDesc
    p:Refresh()
  end

  L.onClick = function(row, item, mouse)
    if mouse ~= "RightButton" then return end
    local who = item.holder or item.name
    local items = { { text = item.name, title = true } }
    if admin() then
      table.insert(items, { text = "Give EP", func = function() UI:Open("points") UI.pages.points:Prefill(who, "EP") end })
      table.insert(items, { text = "Give GP", func = function() UI:Open("points") UI.pages.points:Prefill(who, "GP") end })
    end
    table.insert(items, { text = "EP/GP history", func = function() UI:OpenLog(who) end })
    table.insert(items, { text = "Loot history", func = function() UI:OpenLog(who, "LOOT") end })
    UI:OpenMenu(row, items, nil, true)
  end

  local function plain(s) return (string.gsub(s or "", "|c%x%x%x%x%x%x%x%x(.-)|r", "%1")) end

  function p:Refresh()
    self.seg:Set(self.view)
    group:SetChecked(sepgp_groupbyclass and true or false)
    cls:SetLabel(self.classFilter or "All Classes")
    self.bar:Place()
    local alts = self.view == "alts"
    local keepRaid = sepgp_raidonly
    if alts then sepgp_raidonly = nil end
    local rows = sepgp_standings:BuildStandingsTable()
    sepgp_raidonly = keepRaid
    local items = lastItems()
    local att, nights = {}, 0
    if sepgp_insights then att, nights = sepgp_insights:Attendance() end
    local filter = string.lower(self.find:GetText() or "")
    local me, main = UnitName("player"), sepgp_main
    local minep = tonumber(sepgp_minep) or 0
    -- the week's PR change, for everyone listed
    local now = {}
    for _, r in ipairs(rows) do now[r[1]] = { r[4] or 0, r[5] or 0 } end
    local week = sepgp_insights and sepgp_insights.WeekChange and sepgp_insights:WeekChange(now) or {}
    -- every player's line, in PR order (place = their place in this view)
    local all = {}
    local byName = {}
    for i, r in ipairs(rows) do
      local name, class, ep, gp, pr, ext = r[1], r[2], r[4], r[5], r[6], r[7]
      local d = { holder = name, name = ext or name, class = class or "", ep = ep or 0, gp = gp or 0, pr = pr or 0,
        att = att[ext or name] or att[name] or 0, week = week[name], place = i,
        item = items[ext or name] or items[name] or "", link = items[ext or name] or items[name],
        lowEP = minep > 0 and (ep or 0) < minep, ext = ext }
      d.mine = (name == me) or (main and name == main) or (ext == me)
      byName[name] = d
      table.insert(all, d)
    end
    -- Alts: each alt with its main's points
    if alts then
      local list = {}
      for mainC, set in pairs(sepgp.alts or {}) do
        local m = byName[plain(mainC)]
        if m then
          for alt, aclass in pairs(set) do
            table.insert(list, { holder = m.holder, name = alt, main = m.name, class = aclass or "", ep = m.ep, gp = m.gp,
              pr = m.pr, att = m.att, week = m.week, place = m.place, item = m.item, link = m.link, lowEP = m.lowEP,
              mine = (alt == me) })
          end
        end
      end
      table.sort(list, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        return a.name < b.name
      end)
      all = list
    end
    local data = {}
    local mineRow = nil
    self.maxPR = 0
    for _, d in ipairs(all) do
      if d.pr > self.maxPR then self.maxPR = d.pr end
      local okFilter = filter == "" or string.find(string.lower(d.name), filter, 1, true)
        or string.find(string.lower(d.holder), filter, 1, true) or (d.main and string.find(string.lower(d.main), filter, 1, true))
      local okClass = (not self.classFilter) or d.class == self.classFilter
      local label = classText(d.name, d.class)
      if d.ext then label = label .. " |cffa8a8a8(" .. d.holder .. ")|r" end
      if d.main then label = label .. " |cffa8a8a8(" .. d.main .. ")|r" end
      if d.lowEP then label = label .. " |cffa8a8a8below min EP|r" end
      d.cells = { label, "|cffa8a8a8" .. d.class .. "|r",
        tostring(d.ep), tostring(d.gp),
        (d.lowEP and "|cffa8a8a8" or "|cffffd100") .. string.format("%.2f", d.pr) .. "|r",
        attText(d.att, nights), weekText(d.week), d.item }
      d.alpha = d.lowEP and 0.55 or nil
      d.bg = d.mine and ME_BG or nil
      if d.mine and not mineRow then mineRow = d end
      if okFilter and okClass then table.insert(data, d) end
    end
    if not alts then self:NoteChanges(data) end
    local key, desc = self.sortBy, self.sortDesc
    if key then
      -- stable: ties keep the PR order
      for i, d in ipairs(data) do d.order = i end
      local function val(d)
        local v = d[key]
        if key == "item" then return (string.gsub(v or "", "^.-%[", "")) end
        if key == "week" then return type(v) == "number" and v or -1000 end
        return v
      end
      table.sort(data, function(x, y)
        local a, b = val(x), val(y)
        if a ~= b then if desc then return a > b end return a < b end
        return x.order < y.order
      end)
    end
    local cols = { name = 1, class = 2, ep = 3, gp = 4, pr = 5, att = 6, week = 7, item = 8 }
    self.list:MarkSorted(key and cols[key], desc)
    self.list:SetData(data)
    -- the pinned row
    pin.index = nil
    if mineRow then
      for i, d in ipairs(data) do if d == mineRow then pin.index = i end end
      pin.num:SetText(tostring(mineRow.place))
      local c = mineRow.cells
      pin.cells[1]:SetText("|cffffffffYou|r · " .. c[1])
      for i = 2, table.getn(COLS) do pin.cells[i]:SetText(c[i] or "") end
      paintBar(pin, mineRow, self.maxPR)
      pin.prTrack:Show()
      pin.none:SetText("")
    else
      pin.num:SetText("")
      for i = 1, table.getn(COLS) do pin.cells[i]:SetText("") end
      pin.prBar:Hide() pin.prTrack:Hide()
      pin.none:SetText(alts and "Your alts show here once they are linked to your main."
        or (self.view == "raid" and "You aren't in this list: no EP yet, or not in the raid." or "You aren't in this list: no EP yet."))
    end
    -- the head's line: how many, and where you stand
    local sub = string.format("%d players", table.getn(data))
    if mineRow then sub = sub .. string.format(" · you're %s, PR %.2f", UI.Ordinal and UI.Ordinal(mineRow.place) or ("#" .. mineRow.place), mineRow.pr) end
    self.head:Set(nil, sub)
    self.note:SetWidth(math.max(100, (self:GetWidth() or 752) - 4))
    self.note:SetText(string.format("%d players. Att. = nights with raid EP, of the last %d. Week = PR change in 7 days.%s",
      table.getn(data), nights, admin() and " Right-click: Give EP / GP, history." or " Right-click: history."))
  end
  L.onEnter = function(row, item)
    local s = itemString(item.link)
    if s then
      GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
      GameTooltip:SetHyperlink(s)
      GameTooltip:Show()
    end
  end

  -- EP/GP that changed since the last refresh: the row glows green (PR up)
  -- or red (PR down) and the numbers count to their new value
  p.prev, p.changes = nil, {}
  local GLOW = 1.6
  function p:NoteChanges(data)
    local now, first = GetTime(), not self.prev
    local prev = self.prev or {}
    self.prev = {}
    for _, d in ipairs(data) do
      local o = prev[d.name]
      self.prev[d.name] = { ep = d.ep, gp = d.gp, pr = d.pr }
      if not first and o and (o.ep ~= d.ep or o.gp ~= d.gp) then
        local up = (d.pr > o.pr) or (d.pr == o.pr and d.ep > o.ep)
        self.changes[d.name] = { t = now, up = up, ep = o.ep, gp = o.gp }
      end
    end
    for _, d in ipairs(data) do d.change = self.changes[d.name] end
    if not A:On("changes") then self.changes = {} end
    if next(self.changes) then A:Loop(self, "glow", function(pg, t) pg:Glow(t == nil) end) end
  end
  -- still: animations off, show the end state
  function p:Glow(still)
    local now, any = GetTime(), false
    for name, c in pairs(self.changes) do
      if still or now - c.t >= GLOW * (A:Pref("speed") or 1) then self.changes[name] = nil else any = true end
    end
    for _, row in ipairs(self.list.rows) do
      local item = row.item
      local c = item and row:IsShown() and self.changes[item.name]
      if c then
        local k = (now - c.t) / (GLOW * (A:Pref("speed") or 1))
        local base = row.base or { 1, 1, 1, 0 }
        local g = c.up and { 0.3, 0.85, 0.4 } or { 0.95, 0.3, 0.3 }
        local a = 0.35 * (1 - k)
        row.bg:SetTexture(A.lerp(base[1], g[1], a / 0.35), A.lerp(base[2], g[2], a / 0.35), A.lerp(base[3], g[3], a / 0.35), math.max(base[4] or 0, a))
        local n = A.ease.out(math.min(1, k / 0.6))
        row.cells[3]:SetText(tostring(math.floor(A.lerp(c.ep, item.ep, n) + 0.5)))
        row.cells[4]:SetText(tostring(math.floor(A.lerp(c.gp, item.gp, n) + 0.5)))
        row.glowing = true
      elseif row.glowing then
        row.glowing = nil
        if item then
          row.bg:SetTexture(unpack(row.base or { 1, 1, 1, 0 }))
          row.cells[3]:SetText(item.cells[3]) row.cells[4]:SetText(item.cells[4])
        end
      end
    end
    if not any then A:Stop(self, "glow") end
  end
end

---------------------------------------------------------------------------
-- Points
---------------------------------------------------------------------------
local function raidCount(onlineOnly)
  local n = 0
  for i = 1, GetNumRaidMembers() do
    local name, _, _, level, _, _, _, online = GetRaidRosterInfo(i)
    if name and (tonumber(level) or 0) >= sepgp.VARS.minlevel and (online or not onlineOnly) then n = n + 1 end
  end
  return n
end

local function bossPresets()
  local out, seen = {}, {}
  local zone = GetRealZoneText and GetRealZoneText() or ""
  for name, e in pairs(SEPGP_BOSS_AWARDS or {}) do
    local key = e.encounter or name
    if e.zone == zone and not seen[key] then
      seen[key] = true
      table.insert(out, { text = string.format("Boss kill: %s (%d EP)", key, e.ep), reason = "Boss kill: " .. key, ep = e.ep })
      if e.hard then
        table.insert(out, { text = string.format("Boss kill: %s Hard Mode (%d EP)", key, e.hard.ep), reason = "Boss kill: " .. key .. " (Hard Mode)", ep = e.hard.ep })
      end
    end
  end
  table.sort(out, function(a, b) return a.text < b.text end)
  table.insert(out, 1, { text = "Raid EP", reason = "Raid EP" })
  return out
end

function UI.builders.points(p)
  local cw = (W - 28 - 14) / 2
  local K = UI.kit
  -- the head: Points, what's going on in the raid
  local head = K.head(p, "INV_Misc_Coin_01", "Points")
  p.head = head
  -- EP to the raid
  local a = card(p, "The Raid")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetWidth(cw) a:SetHeight(220)
  p.reason = { text = "Raid EP", reason = "Raid EP" }
  local reason = dropdown(a, cw - 24, function()
    local out = {}
    for _, pr in ipairs(bossPresets()) do
      local v = pr
      table.insert(out, { text = pr.text, value = v, checked = p.reason.text == pr.text })
    end
    return out
  end, function(v)
    p.reason = v
    if v.ep then p.amount:SetText(tostring(v.ep)) end
    p:Refresh()
  end)
  labelled(a, "Reason", reason, 12, -34)
  local amount = editbox(a, 80, function() p:UpdateLabels() end)
  labelled(a, "Amount", amount, 12, -76)
  p.amount = amount
  local online = checkbox(a, "Online raiders only", function(_, v)
    sepgp_raid_ep_online_only = v
    p:UpdateLabels()
  end)
  online:SetPoint("TOPLEFT", a, "TOPLEFT", 10, -120)
  local award = K.primary(a, "Award", function(this)
    local n = tonumber(amount:GetText() or "")
    if not n or n <= 0 or n >= sepgp.VARS.max or n ~= math.floor(n) then
      say(string.format("Enter a whole number of EP from 1 to %d.", sepgp.VARS.max - 1))
      return
    end
    if GetNumRaidMembers() == 0 then say("You are not in a raid.") return end
    sepgp:award_raid_ep(n, p.reason.reason)
    this:Flash()
    p:Refresh()
  end)
  award:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -152)
  p.reasonBtn, p.online, p.award = reason, online, award

  -- One player
  local b = card(p, "One Player")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetWidth(cw) b:SetHeight(220)
  local player = editbox(b, 160, function() p:UpdateLabels() end)
  labelled(b, "Player", player, 12, -34)
  p.kind = "EP"
  -- EP or GP: one switch
  local kindSeg = K.seg(b, { { "EP", "EP" }, { "GP", "GP" } }, function(k) p.kind = k p:UpdateLabels() end, 22)
  kindSeg:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -78)
  local epBox, gpBox = kindSeg.btns.EP, kindSeg.btns.GP
  p.kindSeg = kindSeg
  local amt = editbox(b, 70, function() p:UpdateLabels() end)
  local amtL = text(b, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  amtL:SetText("Amount")
  amtL:SetPoint("LEFT", kindSeg, "RIGHT", 16, 0)
  amt:SetPoint("LEFT", amtL, "RIGHT", 6, 0)
  local why = editbox(b, cw - 24)
  labelled(b, "Reason (shows in the log)", why, 12, -108)
  local give = K.primary(b, "Give", function(this)
    local name = properName(player:GetText())
    local n = tonumber(amt:GetText() or "")
    if not name then say("Type a player name.") return end
    if not (sepgp:guildIndex(name) or sepgp:resolveExternalMain(name)) then
      say(string.format("%s is not in the guild (or a registered external main).", name))
      return
    end
    if not n or n == 0 or n ~= math.floor(n) or math.abs(n) >= sepgp.VARS.max then
      say(string.format("Enter a whole number from -%d to %d, not 0.", sepgp.VARS.max - 1, sepgp.VARS.max - 1))
      return
    end
    local r = why:GetText() or ""
    if r == "" then r = "Manual" end
    if p.kind == "EP" then
      sepgp:givename_ep(name, n, r)
    else
      sepgp:givename_gp(name, n, "", nil, r)
    end
    say(string.format("%+d %s to %s (%s).", n, p.kind, name, r))
    this:Flash()
    amt:SetText("")
    why:SetText("")
    p:UpdateLabels()
    sepgp:refreshPRTablets()
  end)
  give:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -152)
  p.player, p.amt, p.why, p.give, p.epBox, p.gpBox = player, amt, why, give, epBox, gpBox

  -- Boss-kill and on-time EP
  local c = card(p)
  c:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -14)
  c:SetWidth(cw) c:SetHeight(64)
  local ct = text(c, "GameFontNormal") ct:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -12) ct:SetText("Boss-kill EP")
  local cs = text(c, "GameFontDisableSmall", 0.66, 0.66, 0.66) cs:SetPoint("TOPLEFT", ct, "BOTTOMLEFT", 0, -4)
  local auto = checkbox(c, "Auto", function(_, v) sepgp_bossaward_auto = v p:Refresh() end)
  auto:SetPoint("RIGHT", c, "RIGHT", -50, 0)
  p.bossSub, p.bossAuto = cs, auto

  local o = card(p)
  o:SetPoint("TOPLEFT", c, "TOPRIGHT", 14, 0)
  o:SetWidth(cw) o:SetHeight(64)
  local ot = text(o, "GameFontNormal") ot:SetPoint("TOPLEFT", o, "TOPLEFT", 12, -12) ot:SetText("On-time EP")
  local os = text(o, "GameFontDisableSmall", 0.66, 0.66, 0.66) os:SetPoint("TOPLEFT", ot, "BOTTOMLEFT", 0, -4)
  os:SetWidth(cw - 120) os:SetJustifyH("LEFT")
  local now = button(o, "Award now", function()
    if sepgp_ontime and sepgp_ontime.Command then sepgp_ontime.Command("now") end
  end)
  now:SetPoint("RIGHT", o, "RIGHT", -12, 0)
  p.onSub = os

  -- Standby / bench (standby.lua)
  local SB = sepgp_standbyMod
  local sb = card(p)
  sb:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -14)
  sb:SetWidth(W - 28) sb:SetHeight(76)
  local st = text(sb, "GameFontNormal") st:SetPoint("TOPLEFT", sb, "TOPLEFT", 12, -12) st:SetText("Standby")
  local names = text(sb, "GameFontHighlightSmall", 0.81, 0.81, 0.81, "LEFT")
  names:SetPoint("TOPLEFT", st, "BOTTOMLEFT", 0, -6)
  names:SetWidth(330) names:SetHeight(36)
  -- (the Blizzard look's buttons are wider: the row is placed from the
  -- card's right side, the note wraps before it)
  local blzRow = UI.Blizz()
  if names.SetJustifyV then names:SetJustifyV("TOP") end
  local sbName = editbox(sb, 110)
  if not blzRow then sbName:SetPoint("TOPLEFT", sb, "TOPLEFT", 360, -10) end
  local sbAdd = button(sb, "Add", function()
    if SB:Add(sbName:GetText()) then sbName:SetText("") end
    p:Refresh()
  end)
  if not blzRow then sbAdd:SetPoint("LEFT", sbName, "RIGHT", 6, 0) end
  local sbRemove = button(sb, "Remove", function()
    local n = properName(sbName:GetText())
    if n then SB:Remove(n) sbName:SetText("") end
    p:Refresh()
  end)
  if not blzRow then sbRemove:SetPoint("LEFT", sbAdd, "RIGHT", 6, 0) end
  local sbClear = K.armed(button(sb, "Clear", nil, true), function() SB:Clear() p:Refresh() end)
  if not blzRow then sbClear:SetPoint("LEFT", sbRemove, "RIGHT", 6, 0) end
  local sbOnline = button(sb, "Add online", function()
    local n = 0
    for _, name in ipairs(sepgp_toolsMod:OnlineNotInRaid()) do
      if not SB:Has(name) and SB:Add(name) then n = n + 1 end
    end
    say(n > 0 and string.format("%d online guild members added to standby.", n) or "Nobody online to add: every level 60 main online is in the raid or on standby.")
    p:Refresh()
  end)
  if blzRow then
    sbOnline:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -12, -10)
    sbClear:SetPoint("RIGHT", sbOnline, "LEFT", -4, 0)
    sbRemove:SetPoint("RIGHT", sbClear, "LEFT", -4, 0)
    sbAdd:SetPoint("RIGHT", sbRemove, "LEFT", -4, 0)
    sbName:SetPoint("RIGHT", sbAdd, "LEFT", -6, 0)
    local used = 12 + 18 + 6 + 110
    for _, o in ipairs({ sbOnline, sbClear, sbRemove, sbAdd }) do used = used + (o:GetWidth() or 60) end
    names:SetWidth(math.max(160, (W - 28) - 12 - used - 12))
  else
    sbOnline:SetPoint("LEFT", sbClear, "RIGHT", 6, 0)
  end
  p.sbOnline = sbOnline
  local sbInclude = checkbox(sb, "Gets raid EP", function(_, v)
    sepgp_standby_raid_ep = v
    p:Refresh()
  end)
  if blzRow then sbInclude:SetPoint("TOPLEFT", sbName, "BOTTOMLEFT", -4, -8)
  else sbInclude:SetPoint("TOPLEFT", sb, "TOPLEFT", 356, -42) end
  local sbGive = K.primary(sb, "Give EP to Standby", function(this)
    local n = tonumber(amount:GetText() or "")
    if not n or n <= 0 or n ~= math.floor(n) then say("Enter the EP amount in the EP to the raid box.") return end
    local got = sepgp:award_standby_ep(n, "Standby EP")
    if got == 0 then say("Nobody on standby (outside the raid).") else say(string.format("%d EP to %d on standby.", n, got)) this:Flash() end
    p:Refresh()
  end)
  sbGive:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -12, -44)
  p.sbName, p.sbAdd, p.sbRemove, p.sbClear, p.sbInclude, p.sbGive, p.sbNames = sbName, sbAdd, sbRemove, sbClear, sbInclude, sbGive, names

  function p:Prefill(name, kind)
    self.player:SetText(name or "")
    self.kind = kind or "EP"
    self:UpdateLabels()
    self.amt:SetFocus()
  end

  function p:UpdateLabels()
    local onlineOnly = sepgp_raid_ep_online_only ~= false
    self.online:SetChecked(onlineOnly)
    local inRaid = GetNumRaidMembers() > 0
    local n = tonumber(self.amount:GetText() or "") or 0
    local count = raidCount(onlineOnly)
    local off = raidCount(false) - raidCount(true)
    self.online.labelText:SetText(onlineOnly and off > 0 and string.format("Online raiders only (%d offline skipped)", off) or "Online raiders only")
    if self.online.FitHit then self.online:FitHit() end
    local standby = (sepgp_standbyMod and sepgp_standbyMod:IncludeInRaidEP()) and table.getn(sepgp_standbyMod:NotInRaid()) or 0
    local extra = standby > 0 and string.format(" + %d standby", standby) or ""
    self.award:SetLabel(inRaid and string.format("Award %d EP to %d raiders%s", n, count, extra) or "Award EP (not in a raid)")
    local sbn = table.getn(sepgp_standbyMod:NotInRaid())
    self.sbGive:SetLabel(string.format("Give %d EP to %d on standby", n, sbn))
    self.sbGive:SetEnabledState(n > 0 and sbn > 0)
    self.award:SetEnabledState(inRaid and n > 0)
    self.kindSeg:Set(self.kind)
    local who = properName(self.player:GetText()) or "player"
    local a = tonumber(self.amt:GetText() or "") or 0
    self.give:SetLabel(string.format("Give %+d %s to %s", a, self.kind, who))
    self.give:SetEnabledState(a ~= 0 and who ~= "player")
  end

  function p:Refresh()
    self.reasonBtn:SetLabel(self.reason.text)
    if (self.amount:GetText() or "") == "" then
      self.amount:SetText(tostring(self.reason.ep or sepgp:suggestedAwardEP() or 0))
    end
    self.bossAuto:SetChecked(sepgp_bossaward_auto and true or false)
    self.bossSub:SetText(sepgp_bossaward_auto and "Awarded automatically after the loot is handed out"
      or "Asks after the last item is handed out")
    local s = sepgp_ontime and sepgp_ontime.Summary and sepgp_ontime:Summary()
    self.onSub:SetText(s or "Needs the RaidCalendar addon")
    local sbNames = sepgp_standbyMod:Names()
    self.sbNames:SetText(table.getn(sbNames) > 0 and ("On standby: " .. table.concat(sbNames, ", "))
      or "Nobody on standby. Add players who are ready to come but not in the raid.")
    self.sbInclude:SetChecked(sepgp_standbyMod:IncludeInRaidEP())
    self:UpdateLabels()
    -- the head's line: the raid now
    local inRaid = GetNumRaidMembers() > 0
    local n = table.getn(sepgp_standbyMod:NotInRaid())
    self.head:Set(nil, (inRaid and string.format("%d in the raid", raidCount(false)) or "Not in a raid")
      .. (n > 0 and string.format(" · %d on standby", n) or "") .. (sepgp_bossaward_auto and " · boss-kill EP automatic" or ""))
  end
end

---------------------------------------------------------------------------
-- EP/GP Log
---------------------------------------------------------------------------
-- kind: nil (all), "EP", "GP" or "LOOT" (items only)
function UI:OpenLog(name, kind)
  self:Open("log")
  local p = self.pages.log
  if p then p.filter:SetText(name or "") p.kindFilter = kind p:Refresh() end
end

function UI.builders.log(p)
  local H = sepgp_historyMod
  local K = UI.kit
  -- the head: EP/GP Log, how many, Find Player; the bar: what to show
  local head = K.head(p, "INV_Misc_Note_02", "EP/GP Log")
  local filter = K.find(head, 150, function() p:Refresh() end, "Find Player")
  local bar = K.bar(p)
  local showL = K.lbl(bar, "Show")
  p.kindFilter, p.since = nil, nil
  local kinds = dropdown(bar, 110, function()
    return { { text = "EP and GP", value = false, checked = not p.kindFilter },
             { text = "EP Only", value = "EP", checked = p.kindFilter == "EP" },
             { text = "GP Only", value = "GP", checked = p.kindFilter == "GP" },
             { text = "Loot Only", value = "LOOT", checked = p.kindFilter == "LOOT" } }
  end, function(v) p.kindFilter = v or nil p:Refresh() end)
  kinds.squeeze = true
  local SINCE = { { false, "Any Time" }, { 7, "This Week" }, { 30, "Last 30 Days" } }
  local since = dropdown(bar, 110, function()
    local out = {}
    for _, o in ipairs(SINCE) do table.insert(out, { text = o[2], value = o[1], checked = (p.since or false) == o[1] }) end
    return out
  end, function(v) p.since = v or nil p:Refresh() end)
  since.squeeze = true
  -- one player's PR over the last 8 weeks: a bar a week, oldest first
  local trend = CreateFrame("Frame", nil, bar)
  trend:SetWidth(200) trend:SetHeight(20)
  trend.gap = 16
  trend:EnableMouse(true)
  trend.label = text(trend, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  trend.label:SetPoint("LEFT", trend, "LEFT", 0, 0)
  trend.label:SetText("PR, 8 weeks")
  trend.bars = {}
  for b = 1, 9 do
    local t = trend:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE)
    UI.AccentTex(t, 0.75)
    t:SetWidth(6)
    t:SetPoint("BOTTOMLEFT", trend, "BOTTOMLEFT", 66 + (b - 1) * 8, 1)
    trend.bars[b] = t
  end
  trend.value = text(trend, "GameFontHighlightSmall")
  trend.value:SetPoint("LEFT", trend, "LEFT", 66 + 9 * 8 + 4, 0)
  trend:SetScript("OnEnter", function()
    if not this.points then return end
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("PR at the end of each week", 1, 0.82, 0)
    for _, pt in ipairs(this.points) do
      GameTooltip:AddDoubleLine(date("%b %d", pt.t), pt.pr and string.format("%.2f", pt.pr) or "-", 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  trend:SetScript("OnLeave", function() GameTooltip:Hide() end)
  trend:Hide()
  p.trend = trend
  function p:ShowTrend(name)
    local pts = name and sepgp:guildIndex(name) and sepgp_insights:PRTrend(name, 8)
    if not pts then trend:Hide() trend.points = nil return end
    local lo, hi
    for _, pt in ipairs(pts) do
      if pt.pr then lo = math.min(lo or pt.pr, pt.pr) hi = math.max(hi or pt.pr, pt.pr) end
    end
    for b, pt in ipairs(pts) do
      local bar = trend.bars[b]
      if pt.pr then
        local k = (hi > lo) and ((pt.pr - lo) / (hi - lo)) or 0.5
        bar:SetHeight(3 + 15 * k)
        bar:SetAlpha(b == table.getn(pts) and 1 or 0.6)
        bar:Show()
      else
        bar:Hide()
      end
    end
    local first
    for _, pt in ipairs(pts) do if pt.pr and not first then first = pt.pr end end
    trend.value:SetText(string.format("%.2f > %.2f", first or 0, pts[table.getn(pts)].pr or 0))
    trend.points = pts
    trend:Show()
  end

  bar:Set({ showL, kinds, since, trend })
  p.bar = bar

  -- the list: click a line to pick it; what it can do is in the strip
  local L = list(p, {
    { title = "Time", width = 76 }, { title = "Player", width = 140 },
    { title = "Change", width = 66, justify = "RIGHT" }, { title = "For", width = 290 },
    -- (an undone line says so after who gave it: a column of its own ran
    -- past the list's edge)
    { title = "By", width = 130 },
  }, 19)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and -86 or -78) -- (the game's column tabs stand taller)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 34)
  L.onClick = function(row, item, mouse)
    if mouse == "RightButton" then return end
    p.sel = (p.sel ~= item.entry) and item.entry or nil
    p:Refresh()
  end
  -- the strip: the picked entry, Move and Undo (officers)
  local strip = K.strip(p)
  local move = button(strip, "Move to Another Player", function() if p.sel then sepgp:confirmMove(p.sel) end end)
  local undo = K.primary(strip, "Undo", function() if p.sel then sepgp:confirmUndo(p.sel) end end)
  strip:Set({}, { move, undo })
  p.strip, p.undo, p.move = strip, undo, move
  L.onEnter = function(row, item)
    local e = item.entry
    local s = itemString(e.item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    if s then
      GameTooltip:SetHyperlink(s)
    else
      GameTooltip:AddLine(H:describe(e), 1, 0.82, 0)
      local shown = 0
      for _, r in ipairs(item.rows) do
        if shown < 30 then
          GameTooltip:AddLine(string.format("%s %+d", (r[3] and r[3] ~= r[1]) and (r[1] .. " (" .. r[3] .. ")") or r[1], r[2]), 1, 1, 1)
        end
        shown = shown + 1
      end
      if shown > 30 then GameTooltip:AddLine(string.format("and %d more", shown - 30), 0.66, 0.66, 0.66) end
    end
    GameTooltip:AddLine(string.format("by %s, %s", e.by, date("%b/%d %H:%M", e.t)), 0.66, 0.66, 0.66)
    GameTooltip:Show()
  end
  p.list, p.filter = L, filter

  function p:Refresh()
    local name = self.filter:GetText() or ""
    if name == "" then name = nil end
    local officer = admin()
    local l = H:store()
    local data = {}
    local after = self.since and (time() - self.since * 86400) or nil
    local selItem
    for i = table.getn(l), 1, -1 do
      local e = l[i]
      local rows = name and H:rowsFor(e, name) or e.rows
      local kindOk = (not self.kindFilter) or e.kind == self.kindFilter
        or (self.kindFilter == "LOOT" and e.kind == "GP" and e.item and e.item ~= "")
      if after and (e.t or 0) < after then kindOk = false end
      if kindOk and ((e.kind == "NOTE" and not name) or table.getn(rows) > 0) then
        local change = H:changeText(e, rows)
        if e.undone then change = "|cff808080" .. change .. "|r"
        elseif e.undoOf then change = "|cffffd100" .. change .. "|r"
        elseif e.kind == "EP" then change = "|cff7bd88f" .. change .. "|r"
        elseif e.kind == "GP" then change = "|cffff8a6a" .. change .. "|r" end
        local forText = (e.kind == "NOTE") and ("|cffffd100" .. (e.reason or "") .. "|r") or H:forText(e)
        if e.undoOf then forText = "|cffcfcfcfundo: |r" .. forText end
        local picked = self.sel == e
        table.insert(data, { entry = e, rows = rows, officer = officer, key = e.id,
          alpha = e.undone and 0.55 or 1, bg = picked and UI.SelBg() or nil,
          cells = { "|cffa8a8a8" .. date("%b/%d %H:%M", e.t) .. "|r", H:whoText(e, rows), change, forText,
            "|cffa8a8a8" .. (e.by or "") .. "|r" .. (e.undone and "  |cffff8a8aUndone|r" or "") } })
      end
    end
    self.list:SetData(data)
    self:ShowTrend(name)
    head:Set(nil, string.format("%d entries · shared with the guild", table.getn(data)))
    local labels = { EP = "EP Only", GP = "GP Only", LOOT = "Loot Only" }
    kinds:SetLabel(labels[self.kindFilter or ""] or "EP and GP")
    for _, o in ipairs(SINCE) do if (self.since or false) == o[1] then since:SetLabel(o[2]) end end
    bar:Place()
    -- the strip: what's picked, and what an officer can do with it
    local e = self.sel
    local found = false
    for _, d in ipairs(data) do if d.entry == e then found = true end end
    if not found then e, self.sel = nil, nil end
    local can = officer and e and H:canUndo(e)
    K.vis(undo, officer) K.vis(move, officer)
    undo:SetEnabledState(can and true or false)
    move:SetEnabledState((can and e.kind == "GP" and table.getn(e.rows) == 1) and true or false)
    if e then
      strip:Say("Selected: " .. H:whoText(e, e.rows) .. " " .. H:changeText(e, e.rows) .. (e.item and e.item ~= "" and (" " .. e.item) or ""))
    else
      strip:Say(officer and "Click a line to Undo it or move it to another player." or "Shared with the guild: every officer's changes, as they happen.")
    end
    strip:Place()
  end
end

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
StaticPopupDialogs["SEPGP_UI_CLEAR_LOOT"] = {
  text = "Clear the loot list? (EP/GP and the EP/GP log are not changed.)",
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function()
    sepgp_looted = {}
    sepgp:defaultPrint("Loot info cleared")
    UI:Refresh("loot")
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- the bid a loot entry went for: a short tag in the bid's colour
local LOOT_BIDS = {
  { "MS", "msgp", "ff5a5a" }, { "FLEX", "flexgp", "ffaa33" }, { "OS", "osgp", "44cc66" },
  { "TM", "tmgp", "33dddd" }, { "D/E", "bankde", "b48cff" },
}
local function lootBid(action)
  local v = sepgp.VARS
  for _, b in ipairs(LOOT_BIDS) do
    if action == v[b[2]] then return b[1], b[3] end
  end
  return nil
end
-- "Dec/05 21:14:09" -> "Dec/05", "21:14"
local function lootWhen(t)
  local _, _, day, hm = string.find(t or "", "^(%a+/%d+)%s+(%d+:%d+)")
  return day or (t or "?"), hm or ""
end
-- "Dec/05" -> "Thu Dec 05" (this year, or last year for a date still ahead)
local MONTHS = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local function lootDayLabel(day)
  local _, _, mon, d = string.find(day or "", "^(%a+)/(%d+)$")
  local m = mon and MONTHS[mon]
  if not m then return day end
  local okT, label = pcall(function()
    local now = time()
    local y = tonumber(date("%Y", now))
    local t = time({ year = y, month = m, day = tonumber(d), hour = 12 })
    if t > now + 86400 then t = time({ year = y - 1, month = m, day = tonumber(d), hour = 12 }) end
    return date("%a %b %d", t)
  end)
  return okT and label or day
end

function UI.builders.loot(p)
  local K = UI.kit
  -- the head: Loot, the totals; Find (player or item). The bar: which bids;
  -- Pending Trades and Clear in "..."
  local head = K.head(p, "INV_Misc_Bag_10", "Loot")
  local find = K.find(head, 150, function() p:Refresh() end)
  p.find, p.head = find, head
  local bar = K.bar(p)
  p.bidFilter = nil
  local bids = dropdown(bar, 130, function()
    local out = { { text = "All Bids", value = false, checked = not p.bidFilter } }
    for _, b in ipairs(LOOT_BIDS) do
      table.insert(out, { text = "|cff" .. b[3] .. b[1] .. "|r Only", value = b[1], checked = p.bidFilter == b[1] })
    end
    table.insert(out, { text = "Not Handed Out", value = "none", checked = p.bidFilter == "none" })
    return out
  end, function(v) p.bidFilter = v or nil p:Refresh() end)
  bids.squeeze = true
  p.bids = bids
  local hint = K.lbl(bar, "")
  hint.SetText = nil
  hint:SetText("Shift+click: link in chat · Ctrl+click: try on")
  hint.gap = 16
  bar:Set({ K.lbl(bar, "Show"), bids, hint })
  local trades = { label = "Pending Trades" }
  function trades:SetLabel(t) self.label = t end
  bar:Actions(function()
    return { { text = trades.label, func = function() sepgp:listPendingTrades() end },
      { text = "Clear the List", danger = true, func = function()
        sepgp_looted = {}
        sepgp:defaultPrint("Loot info cleared")
        UI:Refresh("loot")
      end } }
  end)
  p.trades, p.bar = trades, bar
  local sumText = { SetText = function(self, t) self.t = t head:Set(nil, t) end, GetText = function(self) return self.t end }
  p.sumText = sumText

  local L = list(p, {
    { title = "", width = 16 }, { title = "Item", width = 262 },
    { title = "Winner", width = 140 }, { title = "Bid", width = 70 },
    { title = "GP", width = 50, justify = "RIGHT" }, { title = "Time", width = 60, justify = "RIGHT" },
  }, 18, function(row)
    -- the item's icon, in a thin frame of its quality colour
    local ib = row:CreateTexture(nil, "ARTWORK")
    ib:SetPoint("LEFT", row, "LEFT", 5, 0)
    ib:SetTexture(1, 1, 1, 1)
    row.iconBorder = ib
    local ic = row:CreateTexture(nil, "OVERLAY")
    ic:SetPoint("CENTER", ib, "CENTER", 0, 0)
    if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    row.icon = ic
  end)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and -86 or -78)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  p.list = L
  L.renderRow = function(row, item)
    local s = (row.GetHeight and row:GetHeight()) or 18
    local k = math.max(12, math.min(22, s - 3))
    row.iconBorder:SetWidth(k) row.iconBorder:SetHeight(k)
    row.icon:SetWidth(k - 2) row.icon:SetHeight(k - 2)
    -- a night's heading runs across the row (it has the other cells empty)
    row.cells[2]:SetWidth(item.header and 600 or 262)
    if item.header or not item.icon then
      row.icon:Hide() row.iconBorder:Hide()
    else
      row.icon:SetTexture(item.icon)
      local q = item.qc or { 0.4, 0.4, 0.4 }
      row.iconBorder:SetVertexColor(q[1], q[2], q[3], 0.9)
      row.icon:Show() row.iconBorder:Show()
    end
  end
  L.onEnter = function(row, item)
    if item.header then return end
    local s = itemString(item.link)
    if s then
      GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
      GameTooltip:SetHyperlink(s)
      if item.when then GameTooltip:AddLine(item.when, 0.66, 0.66, 0.66) end
      GameTooltip:Show()
    end
  end
  L.onClick = function(row, item)
    if item.header or not item.link then return end
    if IsShiftKeyDown() and ChatFrameEditBox and ChatFrameEditBox:IsVisible() then
      ChatFrameEditBox:Insert(item.link)
    elseif IsControlKeyDown() and DressUpItemLink then
      DressUpItemLink(item.link)
    end
  end
  local empty = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66, "CENTER")
  empty:SetPoint("TOP", L, "TOP", 0, -60)
  empty:SetWidth(420)
  p.empty = empty

  function p:Refresh()
    local li = sepgp.loot_index
    local v = sepgp.VARS
    local q = string.lower(self.find:GetText() or "")
    local rows, days, order = {}, {}, {}
    local total = { items = 0, gp = 0 }
    local counts = {}
    for _, d in ipairs(sepgp_loot:BuildLootTable()) do
      local action = d[li.action]
      local tag, hex = lootBid(action)
      local link, who = d[li.item] or "", d[li.player] or ""
      local match = q == "" or string.find(string.lower(who), q, 1, true)
        or string.find(string.lower(link), q, 1, true)
      local bidOk = not self.bidFilter or (self.bidFilter == "none" and not tag) or self.bidFilter == tag
      if match and bidOk then
        local gp = 0
        if action == v.msgp or action == v.flexgp then gp = d[li.price] or 0
        elseif action == v.osgp then gp = d[li.off_price] or 0 end
        local day, hm = lootWhen(d[li.time])
        if not days[day] then days[day] = { items = 0, gp = 0 } table.insert(order, day) end
        local zone = li.zone and d[li.zone]
        if zone and not days[day].zone then days[day].zone = zone end
        days[day].items = days[day].items + 1
        days[day].gp = days[day].gp + gp
        total.items = total.items + 1
        total.gp = total.gp + gp
        counts[tag or "none"] = (counts[tag or "none"] or 0) + 1
        local _, _, quality, _, _, _, _, _, tex = GetItemInfo(itemString(link) or "")
        local qc
        if quality and GetItemQualityColor then
          local r, g, b = GetItemQualityColor(quality)
          if r then qc = { r, g, b } end
        end
        local winner = d[li.player_c] or who
        local _, _, name = string.find(link, "|h%[(.-)%]|h")
        for _, t in ipairs(sepgp._pendingTrades or {}) do
          if t.to == who and (t.link == link or (name and t.item and string.find(t.item, name, 1, true))) then
            winner = winner .. " |cffffaa33(to trade)|r" break
          end
        end
        table.insert(rows, { day = day, link = link, icon = tex, qc = qc, when = d[li.time],
          cells = { "", link, winner,
            tag and ("|cff" .. hex .. tag .. "|r") or "|cffff6a6anot given|r",
            gp > 0 and ("|cffffd100" .. gp .. "|r") or "|cff8080800|r",
            "|cffa8a8a8" .. hm .. "|r" } })
      end
    end
    -- grouped by day, newest first (as BuildLootTable sorts them)
    local data, lastDay = {}, nil
    for _, r in ipairs(rows) do
      if r.day ~= lastDay then
        lastDay = r.day
        local dd = days[r.day]
        local c = UI:Accent()
        table.insert(data, { header = true, bg = { c[1], c[2], c[3], 0.10 },
          cells = { "", string.format("|cffffd100%s|r  |cffa8a8a8%s%d item%s · %d GP|r", lootDayLabel(r.day),
            dd.zone and (dd.zone .. " · ") or "", dd.items, dd.items == 1 and "" or "s", dd.gp), "", "", "", "" } })
      end
      table.insert(data, r)
    end
    self.list:SetData(data)
    -- totals line
    local parts = { string.format("|cffffffff%d|r |cffa8a8a8item%s|r   |cffffd100%d|r |cffa8a8a8GP|r",
      total.items, total.items == 1 and "" or "s", total.gp) }
    for _, b in ipairs(LOOT_BIDS) do
      if counts[b[1]] then table.insert(parts, string.format("|cff%s%s|r %d", b[3], b[1], counts[b[1]])) end
    end
    if counts.none then table.insert(parts, string.format("|cffff6a6anot given|r %d", counts.none)) end
    self.sumText:SetText(table.concat(parts, "   "))
    local n = table.getn(sepgp._pendingTrades or {})
    trades:SetLabel(n > 0 and string.format("Pending Trades (|cffffaa33%d|r)", n) or "Pending Trades (0)")
    bids:SetLabel(({ MS = "MS Only", FLEX = "FLEX Only", OS = "OS Only", TM = "TM Only", ["D/E"] = "D/E Only", none = "Not Handed Out" })[self.bidFilter or ""] or "All Bids")
    bar:Place()
    if table.getn(sepgp_looted or {}) == 0 then
      self.empty:SetText("No loot yet. Items you hand out as master looter show up here, by night.")
      self.empty:Show()
    elseif table.getn(rows) == 0 then
      self.empty:SetText("Nothing matches. Clear Find, or pick All bids.")
      self.empty:Show()
    else
      self.empty:Hide()
    end
  end
end

---------------------------------------------------------------------------
-- Raid night: a summary of one night from the EP/GP log, ready to copy
---------------------------------------------------------------------------
function UI.builders.raidnight(p)
  local I = sepgp_insights
  local K = UI.kit
  -- the head: Raid Night, Before (Raid Prep) / After; Thank the Raid
  local head = K.pairHead(p, "Spell_Nature_TimeStop", "Raid Night", { { "raidprep", "Before" }, { "raidnight", "After" } }, "raidnight")
  head:Set(nil, "How the night went; Text: the same to copy to Discord")
  local thank = K.primary(head, "Thank the Raid", function(this) UI:ThankRaid() this:Flash() end)
  thank:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 2)
  head.rightmost = thank
  head:Fit()
  local bar = K.bar(p)
  local nl = K.lbl(bar, "Night")
  p.night = nil
  local pick = dropdown(bar, 170, function()
    local out = {}
    for _, n in ipairs(I:Nights(20)) do
      table.insert(out, { text = n.label, value = n.key, checked = p.night == n.key })
    end
    if table.getn(out) == 0 then table.insert(out, { text = "No raid nights in the log yet", value = false }) end
    table.insert(out, 1, { text = "Loot report (8 weeks)", value = "loot8", checked = p.night == "loot8" })
    table.insert(out, 1, { text = "Loot report (4 weeks)", value = "loot4", checked = p.night == "loot4" })
    table.insert(out, 1, { text = "Attendance report", value = "attendance", checked = p.night == "attendance" })
    return out
  end, function(v) if v then p.night = v p:Refresh() end end)
  pick.squeeze = true
  local sel = button(bar, "Select All", function()
    p.box:SetFocus()
    p.box:HighlightText()
  end)
  sel.gap = 10
  local hint = K.lbl(bar, "Ctrl+C")
  hint.SetText = nil
  hint:SetText("then Ctrl+C")
  -- the night as cards, or as the text for Discord
  p.mode = UI:State().nightMode or "cards"
  local modeSeg = K.seg(bar, { { "cards", "Overview" }, { "text", "Text" } }, function(key)
    p.mode = key UI:State().nightMode = key p:Refresh()
  end, 22)
  modeSeg.kitStatic = true
  modeSeg.gap = 10
  p.modeSeg = modeSeg
  bar:Set({ nl, pick, modeSeg, sel, hint })
  bar:Actions(function()
    return { { text = "Checklist", func = function() UI:Checklist() end },
      { text = "Wanted Tonight", func = function() UI:WantedTonight() end },
      { text = "Addon Check", func = function() UI:RaidCheck() end } }
  end)
  p.bar = bar
  local check = { click = function() UI:RaidCheck() end }
  local wanted = { click = function() UI:WantedTonight() end }
  local list = { click = function() UI:Checklist() end }
  p.raidCheck, p.wanted, p.thank, p.checklist = check, wanted, thank, list

  local bg = card(p)
  bg:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -78)
  bg:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
  sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 10, -10)
  sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -10, 10)
  local box = CreateFrame("EditBox", uname("Summary"), sf)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject(GameFontHighlightSmall)
  box:SetWidth(W - 28 - 24)
  box:SetHeight(300)
  box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  -- read only: typing puts the summary back
  box:SetScript("OnTextChanged", function()
    if p.text and this:GetText() ~= p.text then this:SetText(p.text) end
  end)
  sf:SetScrollChild(box)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function()
    local max = math.max(0, box:GetHeight() - this:GetHeight())
    UI.ScrollTo(this, math.max(0, math.min(max, this:GetVerticalScroll() - (arg1 or 0) * 30)))
  end)
  bg:EnableMouse(true)
  bg:SetScript("OnMouseUp", function() box:SetFocus() end)
  p.box, p.pick, p.textCard = box, pick, bg
  if sepgp_nightui then sepgp_nightui:Build(p) end

  function p:Refresh()
    if not self.night then
      local n = I:Nights(1)[1]
      self.night = n and n.key or I:NightKey(time())
    end
    local label = self.night
    for _, n in ipairs(I:Nights(20)) do if n.key == self.night then label = n.label end end
    local lines
    if self.night == "attendance" then
      label = "Attendance report"
      lines = sepgp_toolsMod:AttendanceLines(3)
    elseif self.night == "loot4" or self.night == "loot8" then
      local wk = self.night == "loot4" and 4 or 8
      label = string.format("Loot report (%d weeks)", wk)
      lines = sepgp_toolsMod:LootReport(wk)
    else
      -- the latest night is the wrap-up: also how the standings moved
      local latest = I:Nights(1)[1]
      lines = (latest and latest.key == self.night) and I:WrapUp(self.night) or I:Summary(self.night)
    end
    pick:SetLabel(label)
    self.text = table.concat(lines, "\n")
    self.box:SetText(self.text)
    self.box:SetHeight(math.max(300, table.getn(lines) * 14 + 20))
    -- a night: as cards (or its text); the reports are text only
    local report = self.night == "attendance" or self.night == "loot4" or self.night == "loot8"
    local cards = not report and self.mode ~= "text" and self.overview ~= nil
    K.vis(modeSeg, not report)
    -- (instantly: a click on it slides it by itself)
    modeSeg:Set(self.mode == "text" and "text" or "cards", true)
    K.vis(sel, not cards) K.vis(hint, not cards)
    K.vis(self.textCard, not cards)
    if self.overview then
      K.vis(self.overview, cards)
      if cards then sepgp_nightui:Paint(self, self.night) end
    end
    bar:Place()
  end
end

---------------------------------------------------------------------------
-- Wishlist: items you want; the bid window and the master looter see it
---------------------------------------------------------------------------
function UI.builders.wishlist(p)
  local WL = sepgp_wishMod
  local cw = (W - 28 - 14) / 2
  local function itemTip(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end

  -- the head: Wishlist, how it works; the item search is its Find
  local head = UI.kit.head(p, "INV_Scroll_03", "Wishlist")
  local find = UI.kit.find(head, 180, function() p:Refresh() end, "Find Item")
  local a = card(p, "Items")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
  a:SetWidth(cw)
  local found = list(a, { { title = "Item", width = cw - 120 }, { title = "GP", width = 50, justify = "RIGHT" } }, 14)
  found:SetPoint("TOPLEFT", a, "TOPLEFT", 8, -32)
  found:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", -8, 8)
  found.onClick = function(row, item, mouse)
    if mouse == "RightButton" and admin() then UI:ItemDialog(item.id) return end
    WL:Add(item.id) p:Refresh()
  end
  found.onEnter = itemTip

  local b = card(p, "My Wishlist")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
  b:SetWidth(cw)
  local mine = list(b, { { title = "Item", width = cw - 120 }, { title = "GP", width = 50, justify = "RIGHT" } }, 16)
  mine:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -32)
  mine:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 8)
  mine.onClick = function(row, item, mouse)
    if mouse == "RightButton" and admin() then UI:ItemDialog(item.id) return end
    WL:Remove(item.id) p:Refresh()
  end
  mine.onEnter = itemTip

  local note = { SetText = function(_, t) head:Set(nil, t) end }
  p.find, p.found, p.mine, p.head = find, found, mine, head

  local function cells(it, on)
    local IT = sepgp_itemInfo
    local prio = IT and IT:Note(it.id)
    local own = IT and IT:Price(it.id)
    return { (on and "|cff7bd88f" or "|cffc08cff") .. it.name .. "|r" .. (prio and (" |cffffd100(" .. prio .. ")|r") or ""),
      it.gp and ((own and "|cffffd100" or "") .. tostring(it.gp) .. (own and "|r" or "")) or "-" }
  end
  function p:Refresh()
    note:SetText(admin() and "Click to add or remove · right-click: the item's GP and note for the guild (gold: set by officers)"
      or "Click to add or remove · the master looter sees it when the item is up for bids")
    local data = {}
    for _, it in ipairs(sepgp_prices:Search(self.find:GetText() or "", 60)) do
      local on = WL:Has(it.id)
      table.insert(data, { id = it.id, cells = cells(it, on), alpha = on and 0.6 or 1 })
    end
    self.found:SetData(data)
    local my = {}
    for _, it in ipairs(WL:Items()) do table.insert(my, { id = it.id, cells = cells(it, true) }) end
    self.mine:SetData(my)
  end
end

---------------------------------------------------------------------------
-- Errors caught (diag.lua) and the last self-check, as text to copy
---------------------------------------------------------------------------
function UI:Errors()
  local D = sepgp_diag
  local f = self.errorsFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPErrors", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(520) f:SetHeight(370)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPErrors")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Errors and self-check")
    f.title = t
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local bg = card(f)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 74)
    local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
    sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -8, 8)
    local box = CreateFrame("EditBox", uname("ErrorsBox"), sf)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(480) box:SetHeight(240)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
    -- read only: typing puts the text back
    box:SetScript("OnTextChanged", function() if f.text and this:GetText() ~= f.text then this:SetText(f.text) end end)
    sf:SetScrollChild(box)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function()
      local max = math.max(0, box:GetHeight() - this:GetHeight())
      UI.ScrollTo(this, math.max(0, math.min(max, this:GetVerticalScroll() - (arg1 or 0) * 30)))
    end)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseUp", function() box:SetFocus() end)
    local copy = button(f, "Select all", function() box:SetFocus() box:HighlightText() end)
    copy:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local hint = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    hint:SetPoint("LEFT", copy, "RIGHT", 8, 0)
    hint:SetText("then Ctrl+C")
    local clear = button(f, "Clear errors", function() D:Clear() f:Refresh() end, true)
    clear:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
    local run = button(f, "Run self-check", function()
      D:SelfCheckCommand()
      f:Show()
      f:Refresh()
    end)
    run:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    -- a problem report: what happened (typed here) and everything else
    local whatL = text(f, "GameFontHighlightSmall")
    whatL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 50)
    whatL:SetText("What happened?")
    local what = editbox(f, 250)
    what:SetPoint("LEFT", whatL, "RIGHT", 8, 0)
    what:SetMaxLetters(200)
    local report = button(f, "Copy report", function() D:ReportCommand(what:GetText()) end)
    report:SetPoint("LEFT", what, "RIGHT", 6, 0)
    f.box, f.copy, f.clear, f.run, f.what, f.report = box, copy, clear, run, what, report
    -- the report in the box, selected, ready for Ctrl+C
    function f:ShowReport(note)
      if note and note ~= "" then self.what:SetText(note) end
      self.title:SetText("Problem report")
      self.text = D:Report(self.what:GetText())
      self.box:SetText(self.text)
      local lines = 1
      for _ in string.gfind(self.text, "\n") do lines = lines + 1 end
      self.box:SetHeight(math.max(240, lines * 14 + 20))
      A:Open(self)
      self.box:SetFocus()
      self.box:HighlightText()
    end
    function f:Refresh()
      self.title:SetText("Errors and self-check")
      local parts = { D:Text() }
      local sc = D:SelfCheckText()
      if sc then table.insert(parts, 1, sc) table.insert(parts, 2, "") end
      self.text = table.concat(parts, "\n")
      self.box:SetText(self.text)
      local lines = 1
      for _ in string.gfind(self.text, "\n") do lines = lines + 1 end
      self.box:SetHeight(math.max(240, lines * 14 + 20))
    end
    self.errorsFrame = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

---------------------------------------------------------------------------
-- An item's GP price and priority note, for the guild (iteminfo.lua)
---------------------------------------------------------------------------
function UI:ItemDialog(id)
  if not admin() then say("Item prices and notes are set by officers.") return end
  local IT = sepgp_itemInfo
  id = IT:IdFrom(id)
  if not id then return end
  local f = self.itemFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPItemFrame", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(380) f:SetHeight(196)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPItemFrame")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetWidth(330) t:SetJustifyH("LEFT")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local list = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
    local gp = editbox(f, 80)
    labelled(f, "GP price (empty = price list)", gp, 12, -48)
    local prio = editbox(f, 356)
    labelled(f, "Priority note (bid window)", prio, 12, -92)
    local save = button(f, "Save for the guild", function()
      local v = gp:GetText() or ""
      if v ~= "" and not tonumber(v) then say("The GP price must be a number, or empty.") return end
      if IT:Set(f.id, v ~= "" and tonumber(v) or nil, prio:GetText()) then
        say("Saved and sent to the guild.")
        f:Hide()
        UI:RefreshSoon()
      end
    end)
    save:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local clear = button(f, "Clear", function() gp:SetText("") prio:SetText("") end, true)
    clear:SetPoint("LEFT", save, "RIGHT", 6, 0)
    local by = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
    by:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 16)
    f.title, f.list, f.gp, f.prio, f.save, f.by = t, list, gp, prio, save, by
    self.itemFrame = f
  end
  f.id = id
  f.title:SetText(sepgp_wishMod and sepgp_wishMod:Name(id) or ("Item " .. id))
  local lp = sepgp_prices:ListPrice(id)
  f.list:SetText(lp and string.format("Price list: %d GP (raid tier %s)", lp, tostring(sepgp_progress)) or "Not in the price list")
  local e = IT:Get(id)
  f.gp:SetText(e and e.gp and tostring(e.gp) or "")
  f.prio:SetText(e and e.note or "")
  f.by:SetText(e and e.by and string.format("Last set by %s, %s", e.by, ago(e.ts)) or "")
  A:Open(f)
  return f
end

---------------------------------------------------------------------------
-- Alts: link an alt to its main ({Main} in the alt's officer note)
---------------------------------------------------------------------------
local ALTS_W = 440
function UI:OpenAlts()
  if not admin() then say("Linking alts is for officers.") return end
  local f = self.altsFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPAltsFrame", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(ALTS_W) f:SetHeight(440)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPAltsFrame")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Alts")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local alt = editbox(f, 120)
    labelled(f, "Alt", alt, 12, -34)
    local main = editbox(f, 120)
    labelled(f, "Main", main, 142, -34)
    local link = button(f, "Link", function()
      if sepgp:linkAlt(alt:GetText(), main:GetText()) then alt:SetText("") main:SetText("") end
      f:Refresh()
    end)
    link:SetPoint("TOPLEFT", f, "TOPLEFT", 272, -48)
    -- a player changes main: the new one takes over the points
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(0.15, 0.15, 0.17, 1) rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -80) rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -80)
    local plan
    local oldMain = editbox(f, 120, function() plan() end)
    labelled(f, "Old main", oldMain, 12, -88)
    local newMain = editbox(f, 120, function() plan() end)
    labelled(f, "New main", newMain, 142, -88)
    local move = button(f, "Change main", function()
      if sepgp:changeMain(oldMain:GetText(), newMain:GetText()) then oldMain:SetText("") newMain:SetText("") end
      f:Refresh()
    end)
    move:SetPoint("TOPLEFT", f, "TOPLEFT", 272, -102)
    local planText = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    planText:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -130)
    planText:SetWidth(ALTS_W - 24) planText:SetJustifyH("LEFT")
    function plan()
      if (oldMain:GetText() or "") == "" or (newMain:GetText() or "") == "" then
        planText:SetText("The new main takes over the EP and GP; the old main becomes their alt.")
        move:SetEnabledState(false)
        return
      end
      local pl, why = sepgp:changeMainPlan(oldMain:GetText(), newMain:GetText())
      if pl then
        planText:SetText(string.format("|cffffffff%s gets %d EP / %d GP; %s becomes their alt%s.|r", pl.new, pl.ep, pl.gp, pl.old,
          table.getn(pl.alts) > 0 and (", and so do " .. table.concat(pl.alts, ", ")) or ""))
      else
        planText:SetText("|cffff8a6a" .. why .. "|r")
      end
      move:SetEnabledState(pl and true or false)
    end
    f.oldMain, f.newMain, f.move, f.planText, f.plan = oldMain, newMain, move, planText, plan
    -- Main: a name and " (other guild)" on one line
    local L = list(f, { { title = "Alt", width = 110 }, { title = "Main", width = 190 }, { title = "", width = 70, justify = "RIGHT" } },
      12, function(row)
        row.unlink = button(row, "Unlink", function() sepgp:unlinkAlt(row.item.alt) f:Refresh() end, true)
        row.unlink:SetHeight(16)
        row.unlink:SetPoint("RIGHT", row, "RIGHT", -2, 0)
      end)
    L:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -152)
    L:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)
    local note = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
    note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
    note:SetWidth(ALTS_W - 24)
    note:SetText("Writes {Main} into the alt's note. A main in another guild: {X:Main}, the alt holds their points.")
    f.alt, f.main, f.link, f.list = alt, main, link, L
    function f:Refresh()
      local data = {}
      for _, r in ipairs(sepgp:altLinks()) do
        local mainCell = r.external and (r.main .. " |cffa8a8a8(other guild)|r") or classText(r.main, r.mainClass)
        table.insert(data, { alt = r.alt, cells = { classText(r.alt, r.altClass), mainCell, "" } })
      end
      self.list:SetData(data)
      self.plan()
    end
    self.altsFrame = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

---------------------------------------------------------------------------
-- Report dialogs: a list in its own small window (raid check, decay
-- preview, note space). o = { key=, title=, columns=, rows=function() ->
-- list data, note=function() -> text, buttons={ {label, fn} }, width= }
---------------------------------------------------------------------------
UI.reports = {}

function UI:Report(o)
  local f = self.reports[o.key]
  if not f then
    local w = o.width or 460
    f = CreateFrame("Frame", "BoWEPGPReport_" .. o.key, UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(w) f:SetHeight(o.height or 380)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPReport_" .. o.key)
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText(o.title)
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local prev = close
    f.buttons = {}
    for i = table.getn(o.buttons or {}), 1, -1 do
      local spec = o.buttons[i]
      local b = button(f, spec[1], function() spec[2](f) f:Refresh() end)
      b:SetHeight(20)
      b:SetPoint("RIGHT", prev, "LEFT", -6, 0)
      prev = b
      f.buttons[i] = b
    end
    local L = list(f, o.columns, 20, o.decorate)
    L:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -38)
    L:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)
    local note = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    note:SetWidth(w - 24) note:SetHeight(28) note:SetJustifyH("LEFT")
    if note.SetJustifyV then note:SetJustifyV("BOTTOM") end
    f.list, f.note, f.o = L, note, o
    function f:Refresh()
      self.list:SetData(self.o.rows())
      self.note:SetText(self.o.note and self.o.note() or "")
      if self.o.onRefresh then self.o.onRefresh(self) end
    end
    self.reports[o.key] = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

local STATE_TEXT = {
  none = "|cffff8a6aNo BoW-EPGP|r", old = "|cffffd100Old version|r", offline = "|cffa8a8a8Offline|r",
  waiting = "|cffa8a8a8Waiting|r", ok = "|cff7bd88fOK|r",
}

-- who in the raid has the addon, and which version
function UI:RaidCheck()
  local T = sepgp_toolsMod
  if not T:RaidCheck() then return end
  local f = self:Report({ key = "raidcheck", title = "Raid addon check", width = 420,
    columns = { { title = "Name", width = 140 }, { title = "Version", width = 90 }, { title = "", width = 130 } },
    buttons = { { "Whole guild", function() UI:GuildVersions() end }, { "Check again", function() T:RaidCheck() end } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:CheckRows()) do
        table.insert(out, { cells = { classText(r.name, r.class), r.version or "-", STATE_TEXT[r.state] } })
      end
      return out
    end,
    note = function()
      local n, without, old = 0, 0, 0
      for _, r in ipairs(T:CheckRows()) do
        n = n + 1
        if r.state == "none" then without = without + 1 elseif r.state == "old" then old = old + 1 end
      end
      if T.check and GetTime() - T.check.at < T.WAIT then return "Asking the raid..." end
      return string.format("%d in the raid: %d without the addon, %d on an older version.", n, without, old)
    end })
  T.onChange = function() if f:IsShown() then f:Refresh() end end
  -- refresh once more when the wait is over (no answer = no addon)
  f.wait = T.WAIT + 0.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- who in the guild runs which version (for officers: who to remind)
local function ago(t)
  local d = math.floor((time() - (t or 0)) / 86400)
  if d <= 0 then return "Today" elseif d == 1 then return "Yesterday" end
  return d .. " days ago"
end
function UI:GuildVersions()
  local T = sepgp_toolsMod
  local f = self:Report({ key = "guildversions", title = "BoW-EPGP versions in the guild", width = 440,
    columns = { { title = "Name", width = 140 }, { title = "Version", width = 130 }, { title = "Last seen", width = 100 } },
    buttons = { { "Ask the guild", function() T:AskGuild() end } },
    rows = function()
      local out = {}
      for _, r in ipairs((T:GuildRows())) do
        local v = r.old and ("|cffffd100" .. r.version .. "|r") or r.version
        table.insert(out, { cells = { classText(r.name, r.class), v, ago(r.at) } })
      end
      return out
    end,
    note = function()
      if T.guildAsked and GetTime() - T.guildAsked < 6 then return "Asking the guild..." end
      local rows, without = T:GuildRows()
      local old = 0
      for _, r in ipairs(rows) do if r.old then old = old + 1 end end
      return string.format("%d on an older version (yellow, at the top). %d guild members haven't been seen with BoW-EPGP. "
        .. "Versions are heard when people log in; Ask the guild asks whoever is online now.", old, without)
    end })
  T.onGuildChange = function() if f:IsShown() then f:Refresh() end end
  f.wait = 6.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- everyone's EP, GP and PR after the next decay
function UI:DecayPreview()
  local T = sepgp_toolsMod
  return self:Report({ key = "decay", title = "Decay preview", width = 560,
    columns = { { title = "Name", width = 130 }, { title = "EP", width = 80, justify = "RIGHT" },
      { title = "GP", width = 80, justify = "RIGHT" }, { title = "PR", width = 100, justify = "RIGHT" },
      { title = "", width = 100 } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:DecayPreview()) do
        table.insert(out, { cells = { classText(r.name, r.class),
          string.format("%d |cffa8a8a8>|r %d", r.ep, r.ep2), string.format("%d |cffa8a8a8>|r %d", r.gp, r.gp2),
          string.format("%.2f |cffa8a8a8>|r |cffffd100%.2f|r", r.pr, r.pr2),
          r.belowMin and "|cffff8a6aBelow min EP|r" or "" },
          bg = r.belowMin and { 1, 0.3, 0.2, 0.1 } or nil })
      end
      return out
    end,
    note = function()
      local n = 0
      for _, r in ipairs(T:DecayPreview()) do if r.belowMin then n = n + 1 end end
      return string.format("Decay of %s%%, nothing changed yet. Minimum EP is %d: %d would fall below it.",
        pct(1 - (sepgp_decay or sepgp.VARS.decay)), sepgp_minep or 0, n)
    end })
end

-- the items of this raid that raiders have on their wishlists
function UI:WantedTonight()
  local WL = sepgp_wishMod
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local f = self:Report({ key = "wanted", title = "Wanted tonight", width = 560,
    columns = { { title = "Item", width = 190 }, { title = "GP", width = 36, justify = "RIGHT" }, { title = "Wanted by", width = 280 } },
    buttons = { { "Ask the raid", function() WL:Ask() end } },
    rows = function()
      local out = {}
      for _, it in ipairs(WL:Wanted(GetRealZoneText())) do
        table.insert(out, { id = it.id, cells = { "|cffc08cff" .. it.name .. "|r" .. (it.prio and (" |cffffd100(" .. it.prio .. ")|r") or ""),
          it.gp and tostring(it.gp) or "-", table.concat(it.who, ", ") } })
      end
      return out
    end,
    note = function()
      local z = GetRealZoneText and GetRealZoneText() or ""
      if not (sepgp_prices.ZoneItems and sepgp_prices:ZoneItems(z)) then
        return "Go into a raid with a price list (MC, Onyxia, BWL, ES, AQ40, Naxx, Upper Kara) to see this."
      end
      local n = 0
      for _ in pairs(WL.raid) do n = n + 1 end
      return string.format("%s: %d raiders with the addon told us their wishlist. Raiders send it when they enter; Ask the raid sends it again.", z, n)
    end })
  f.list.onEnter = function(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end
  return f
end

-- players with points and no raid EP for some weeks: reset, or make an alt
function UI:Inactive()
  local T = sepgp_toolsMod
  local f
  local function weeksBtn(n)
    return { n .. " weeks", function() T.inactiveWeeks = n end }
  end
  f = self:Report({ key = "inactive", title = "Inactive players", width = 520,
    columns = { { title = "Name", width = 120 }, { title = "EP", width = 50, justify = "RIGHT" },
      { title = "GP", width = 50, justify = "RIGHT" }, { title = "Last raid", width = 90 }, { title = "", width = 120 } },
    buttons = { weeksBtn(4), weeksBtn(8), weeksBtn(12), { "Reset all listed", function()
      local names = {}
      for _, r in ipairs((T:Inactive())) do table.insert(names, r.name) end
      if table.getn(names) == 0 then return end
      UI._resetNames = names
      StaticPopup_Show("BOWEPGP_RESET_INACTIVE", table.getn(names), sepgp.VARS.basegp)
    end } },
    decorate = function(row)
      row.reset = button(row, "Reset", function()
        T:ResetPlayers({ row.item.name })
        say(string.format("%s reset to 0 EP / %d GP (backup saved; undo in the log).", row.item.name, sepgp.VARS.basegp))
        f:Refresh()
      end, true)
      row.reset:SetHeight(16)
      row.reset:SetPoint("RIGHT", row, "RIGHT", -2, 0)
      row.alt = button(row, "Make alt", function()
        local a = UI:OpenAlts()
        a.alt:SetText(row.item.name)
        a.main:SetFocus()
      end)
      row.alt:SetHeight(16)
      row.alt:SetPoint("RIGHT", row.reset, "LEFT", -4, 0)
    end,
    rows = function()
      local out = {}
      for _, r in ipairs((T:Inactive())) do
        table.insert(out, { name = r.name, cells = { classText(r.name, r.class) .. (r.ext and (" |cffa8a8a8(" .. r.ext .. ")|r") or ""),
          tostring(r.ep), tostring(r.gp), r.last and ago(r.last) or "|cffa8a8a8not in the log|r", "" } })
      end
      return out
    end,
    note = function()
      local rows, oldest = T:Inactive()
      local s = string.format("No raid EP for %d weeks: %d players. Reset = 0 EP / %d GP, logged, backup first.",
        T.inactiveWeeks, table.getn(rows), sepgp.VARS.basegp)
      if oldest > time() - T.inactiveWeeks * 7 * 86400 then
        s = s .. " |cffff8a6aThe log only goes back " .. ago(oldest) .. ": it may list active players.|r"
      end
      return s
    end,
    onRefresh = function(fr)
      for i, b in ipairs(fr.buttons) do
        if i <= 3 then b.bgColor = (T.inactiveWeeks == i * 4) and { 0.3, 0.25, 0.08 } or { 0.16, 0.14, 0.06 }
          b:SetBackdropColor(b.bgColor[1], b.bgColor[2], b.bgColor[3], 1) end
      end
    end })
  return f
end

StaticPopupDialogs["BOWEPGP_RESET_INACTIVE"] = {
  text = "|cffff0000Reset %d inactive players to 0 EP / %d GP?|r\nA backup is saved first, and the log can undo it.",
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function()
    local n = sepgp_toolsMod:ResetPlayers(UI._resetNames or {})
    UI._resetNames = nil
    say(string.format("%d players reset.", n))
    if UI.reports.inactive and UI.reports.inactive:IsShown() then UI.reports.inactive:Refresh() end
  end,
  OnCancel = function() UI._resetNames = nil end,
  timeout = 0, whileDead = 1, exclusive = 1, showAlert = 1, hideOnEscape = 1,
}

-- everyone's EP/GP as text to keep in Discord, and pasting one back
function UI:BackupText()
  if not admin() then say("Backups are for officers.") return end
  local f = self.backupTextFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPBackupText", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(460) f:SetHeight(300)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPBackupText")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Backup as text")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local bg = card(f)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 64)
    local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
    sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -8, 8)
    local box = CreateFrame("EditBox", uname("BackupBox"), sf)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(420) box:SetHeight(180)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
    sf:SetScrollChild(box)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseUp", function() box:SetFocus() end)
    local info = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    info:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 40)
    info:SetWidth(436) info:SetJustifyH("LEFT")
    local export = button(f, "Copy current EP/GP", function()
      local s, n = sepgp:exportBackupText()
      box:SetText(s)
      box:SetFocus()
      box:HighlightText()
      info:SetText(string.format("%d members. Ctrl+C now, and paste it somewhere safe (Discord).", n))
    end)
    export:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local import = button(f, "Add as a backup", function()
      local b, why = sepgp:importBackupText(box:GetText())
      if not b then info:SetText("|cffff8a6a" .. why .. "|r") return end
      info:SetText(string.format("|cff7bd88fAdded: the backup from %s, %d members, %d differ from now.|r Use Restore on it to put it back.",
        b.date, b.count, sepgp:backupDiff(b)))
      if UI.pages.backups then UI.pages.backups:Refresh() end
    end)
    import:SetPoint("LEFT", export, "RIGHT", 6, 0)
    f.box, f.info, f.export, f.import = box, info, export, import
    self.backupTextFrame = f
  end
  f.box:SetText("")
  f.info:SetText("Copy the current EP/GP as text, or paste a copied text and add it as a backup.")
  A:Open(f)
  return f
end

-- officer notes close to the 31-character limit
function UI:NoteSpace()
  local T = sepgp_toolsMod
  return self:Report({ key = "notes", title = "Officer note space", width = 440,
    columns = { { title = "Name", width = 110 }, { title = "Officer note", width = 210 }, { title = "Left", width = 50, justify = "RIGHT" } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:NoteSpace()) do
        local c = r.left <= 1 and "ff8a6a" or "ffd100"
        table.insert(out, { cells = { r.name, r.note, string.format("|cff%s%d|r", c, r.left) } })
      end
      return out
    end,
    note = function()
      local n = table.getn(T:NoteSpace())
      if n == 0 then return string.format("Every officer note has more than %d characters free.", T.NOTE_WARN) end
      return string.format("%d notes have %d or fewer of 31 characters left. EP and GP grow a digit as they rise; shorten the free text.", n, T.NOTE_WARN)
    end })
end

-- start of the raid: what to look at before the first pull (tools.lua)
local CHECK_MARK = { ok = "|cff7bd88fOK|r", warn = "|cffff8a6aLook|r", info = "|cffa8a8a8-|r" }
function UI:Checklist()
  local T = sepgp_toolsMod
  if GetNumRaidMembers() > 0 then T:RaidCheck() end
  local f = self:Report({ key = "checklist", title = "Start of raid checklist", width = 560, height = 360,
    columns = { { title = "", width = 40 }, { title = "Check", width = 110 }, { title = "", width = 370 } },
    buttons = { { "Check again", function() if GetNumRaidMembers() > 0 then T:RaidCheck() end end } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:Checklist()) do
        table.insert(out, { cells = { CHECK_MARK[r.state], r.what, r.text } })
      end
      return out
    end,
    note = function()
      local n = 0
      for _, r in ipairs(T:Checklist()) do if r.state == "warn" then n = n + 1 end end
      return n == 0 and "Nothing to look at. Have a good raid!" or string.format("%d to look at.", n)
    end })
  T.onChange = function() if f:IsShown() then f:Refresh() end end
  f.wait = T.WAIT + 0.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- end of the raid: one line in raid chat (asks first)
function UI:ThankRaid()
  local line = sepgp_insights:WrapUpLine()
  if GetNumRaidMembers() == 0 then say("You are not in a raid. It would say: " .. line) return end
  StaticPopupDialogs["BOWEPGP_THANK_RAID"] = {
    text = "Say in raid chat?\n\n" .. line, button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() SendChatMessage(line, "RAID") end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
  StaticPopup_Show("BOWEPGP_THANK_RAID")
end

-- officer notes against the EP/GP log (guard.lua)
function UI:CheckNotes()
  local G = sepgp_guard
  if not G:Checkpoint() then G:Mark() end
  local function result() local r, why, e = G:Compare() return r, why, e end
  return self:Report({ key = "checknotes", title = "Officer notes against the log", width = 470,
    columns = { { title = "Name", width = 110 }, { title = "Note", width = 75, justify = "RIGHT" },
      { title = "Log says", width = 75, justify = "RIGHT" }, { title = "Difference", width = 170 } },
    buttons = { { "Start again from now", function() G:Mark() end } },
    rows = function()
      local out = {}
      local r = result()
      for _, x in ipairs(r and r.rows or {}) do
        local d = {}
        if x.ep ~= x.lep then table.insert(d, string.format("%+d EP", x.ep - x.lep)) end
        if x.gp ~= x.lgp then table.insert(d, string.format("%+d GP", x.gp - x.lgp)) end
        table.insert(out, { name = x.name, cells = { x.name, x.ep .. ":" .. x.gp, x.lep .. ":" .. x.lgp,
          "|cffff8a6a" .. table.concat(d, ", ") .. "|r" } })
      end
      return out
    end,
    note = function()
      local r, why, e = result()
      if why == "everyone" then
        return string.format("%s on %s changed everyone's points after the starting point. Start again from now.",
          e.reason or "A decay", date("%b %d", e.t))
      elseif not r then
        return "No officer notes to check yet."
      elseif table.getn(r.rows) == 0 then
        return string.format("Every note matches the log since %s (%d awards).", r.since, r.entries)
      end
      return string.format("%d notes don't match the log since %s: changed by hand, or an award missing from your log. "
        .. "Their EP/GP Log shows what was given.", table.getn(r.rows), r.since)
    end })
end

---------------------------------------------------------------------------
-- Soft-res: loot mode, the soft-reserve import, and who reserved what
---------------------------------------------------------------------------
local function buildSetup(p)
  local SR, R = sepgp_softresMod, sepgp_rollsMod
  local K = UI.kit
  local PW = W - 28
  -- the head: Soft-Res, the switch back to the sheets, "..." for the rest
  local head = K.head(p, "Spell_Holy_SealOfMight", "Soft-Res")
  p.head = head
  local seg = K.headSeg(head, { { "reserve", "Sheet" }, { "setup", "Loot Master Tools" } }, function(key)
    local page = UI.pages.softres
    page:ShowView(key) page:Refresh()
  end)
  seg:Set("setup", true)
  p.seg = seg
  local function clearAll() SR:Clear() p:Refresh() end
  p.clear = { click = clearAll }
  K.headMore(head, function()
    return {
      { text = "Roll Window", func = function() R:ShowWindow(GetNumLootItems() > 0 and R:LootItems() or nil) end },
      { text = "Clear the Soft-Reserves", danger = true, func = clearAll },
    }
  end)
  head:PlaceMore()
  -- (the old way back to the sheets: the switch now)
  p.back = { click = function() seg.btns.reserve:GetScript("OnClick")() end }

  -- three cards side by side: how loot goes out, what happens by itself,
  -- where the soft-reserves come from
  local GAPC = 8
  local CW = math.floor((PW - 2 * GAPC) / 3)
  local CH = 140
  local function box(i, title, sub)
    local c = card(p, title)
    c:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (CW + GAPC), -44)
    c:SetWidth(CW) c:SetHeight(CH)
    local s = text(c, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "LEFT")
    s.SetText = nil
    s:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -28)
    s:SetWidth(CW - 24) s:SetHeight(12)
    s.sepgpTruncates = true
    s:SetText(sub)
    return c
  end
  local c1 = box(1, "How Loot Goes Out", "For this raid.")
  local ml = K.lbl(c1, "Mode")
  ml:SetPoint("TOPLEFT", c1, "TOPLEFT", 12, -54)
  local mode = dropdown(c1, CW - 24 - 44, function()
    local m = SR:Mode()
    return { { text = "Auto (soft-reserve in ZG, AQ20, Lower Kara)", value = "auto", checked = m == "auto" },
             { text = "EPGP bids", value = "epgp", checked = m == "epgp" },
             { text = "Soft-reserve rolls", value = "sr", checked = m == "sr" } }
  end, function(v) SR:SetMode(v) p:Refresh() end)
  mode:SetPoint("TOPLEFT", c1, "TOPLEFT", 56, -48)
  local secL = K.lbl(c1, "Roll")
  secL:SetPoint("TOPLEFT", c1, "TOPLEFT", 12, -80)
  local secs = editbox(c1, 36, function()
    local n = tonumber(this:GetText() or "")
    if n and n >= 3 and n <= 60 then sepgp_roll_seconds = n end
  end)
  secs:SetPoint("TOPLEFT", c1, "TOPLEFT", 56, -75)
  local sL = text(c1, "GameFontHighlightSmall", 0.6, 0.6, 0.6)
  sL.SetText = nil
  sL:SetText("s")
  sL:SetPoint("LEFT", secs, "RIGHT", 4, 0)
  local announce = checkbox(c1, "List loot in raid chat", function(_, v) sepgp_roll_announce = v end)
  announce:SetPoint("TOPLEFT", c1, "TOPLEFT", 8, -96)
  local popup = checkbox(c1, "Roll popup for raiders", function(_, v) sepgp_roll_popup = v end)
  popup:SetPoint("TOPLEFT", c1, "TOPLEFT", 8, -116)

  -- RollFor's automation (autoloot.lua): only where its ticks sit changed
  local c2 = box(2, "Automatic", "What happens by itself, as before.")
  local autoLoot = checkbox(c2, "Auto-loot trash to me", function(_, v) sepgp_autoloot = v end)
  autoLoot:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -50)
  local autoMaster = checkbox(c2, "Master loot when I target a boss", function(_, v) sepgp_auto_master = v end)
  autoMaster:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -72)
  local autoGroup = checkbox(c2, "Group loot once the boss is looted", function(_, v) sepgp_auto_group = v end)
  autoGroup:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -94)
  -- main spec +1 (plusone.lua), and who has how many
  local plusOne = checkbox(c2, "+1 for main spec wins", function(_, v) sepgp_plusOne:SetOn(v) p:Refresh() end)
  plusOne:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -116)
  local ones = button(c2, "+1s", function(b) sepgp_plusOne:Menu(b) end)
  ones:SetHeight(20)
  ones:SetPoint("TOPRIGHT", c2, "TOPRIGHT", -10, -116)
  p.plusOne, p.ones = plusOne, ones

  -- import
  local a = box(3, "Import Soft-Reserves", "Paste an export, or pick a sheet.")
  local box = CreateFrame("EditBox", uname("SRImport"), a)
  box:SetMultiLine(false)
  box:SetAutoFocus(false)
  if box.SetMaxLetters then box:SetMaxLetters(0) end
  box:SetFontObject(GameFontHighlightSmall)
  box:SetTextInsets(6, 6, 0, 0)
  flat(box, 0.02, 0.02, 0.03, 1, 0.27, 0.27, 0.29)
  box:SetHeight(22)
  box:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -48)
  box:SetWidth(CW - 24)
  box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  -- select what's there, so a paste replaces it instead of adding to it
  box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
  box:SetScript("OnEnterPressed", function() this:ClearFocus() end)
  local imp = K.primary(a, "Import", function()
    local okImp, why = SR:Import(box:GetText())
    if okImp then
      box:SetText("")
      local i = SR:Info()
      say(string.format("Soft-reserves imported: %d players.", i.players))
      if this and this.Flash then this:Flash() end
    else
      say(why)
      -- select the text, so the next paste replaces it instead of going into it
      box:SetFocus()
      box:HighlightText()
    end
    p:Refresh()
  end)
  imp:SetHeight(22)
  -- or the guild's own SR sheets (Calendar tab): pick one, the rolls use it
  -- and follow its picks
  local SS = sepgp_srsheet
  local localSR = dropdown(a, CW - 24, function()
    local out = {}
    local cur = SS:Applied()
    for _, s in ipairs(SS:List()) do
      table.insert(out, { text = string.format("%s %s (%d)", date("%b %d", s.raidAt or time()), s.title or s.zone or "?", SS:Count(s)),
        value = s.id, checked = cur and cur.id == s.id })
    end
    if table.getn(out) == 0 then table.insert(out, { text = "No local SR sheet yet", title = true }) end
    table.insert(out, { text = "New sheet...", value = "new" })
    return out
  end, function(v)
    if v == "new" then
      local page = UI.pages.softres
      page:ShowView("reserve")
      page.reserve.sel = "new"
      UI:ShowTab("softres", "reserve")
      return
    end
    local s = SS:Get(v)
    if not s then return end
    SS:UseForRaid(s)
    say(string.format("Soft-reserves from the local SR sheet %s: %d players.", s.title or s.zone or "?", SS:Count(s)))
    p:Refresh()
  end)
  localSR:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -76)
  imp:SetPoint("TOPRIGHT", a, "TOPRIGHT", -12, -106)
  local remind = button(a, "Remind", function()
    local n = SR:Remind()
    say(n > 0 and string.format("Whispered %d raiders who haven't soft-reserved.", n) or "Everyone in the raid has soft-reserved.")
  end)
  remind:SetHeight(22)
  remind:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -106)

  -- misspelled names: a reservation counts for the raider it was meant for
  local nm = card(p, "Names That Didn't Match")
  nm:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44 - CH - GAPC)
  nm:SetWidth(PW) nm:SetHeight(76)
  local nmSub = text(nm, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "LEFT")
  nmSub.SetText = nil
  nmSub:SetPoint("LEFT", nm.title, "RIGHT", 10, 0)
  nmSub:SetText("a reserve under another name: type it, then the raider it counts for")
  local resName = editbox(nm, 130)
  resName:SetPoint("TOPLEFT", nm, "TOPLEFT", 12, -30)
  local isL = text(nm, "GameFontHighlightSmall", 0.6, 0.6, 0.6)
  isL:SetText("counts for")
  isL:SetPoint("LEFT", resName, "RIGHT", 8, 0)
  local raider = editbox(nm, 130)
  raider:SetPoint("LEFT", isL, "RIGHT", 8, 0)
  local match = K.primary(nm, "Match", function()
    local okM, why = SR:Match(resName:GetText(), raider:GetText())
    if okM then resName:SetText("") raider:SetText("") else say(why) end
    p:Refresh()
  end)
  match:SetHeight(22)
  match:SetPoint("LEFT", raider, "RIGHT", 8, 0)
  local unmatch = button(nm, "Unmatch", function()
    if (resName:GetText() or "") ~= "" then SR:Unmatch(resName:GetText()) resName:SetText("") end
    p:Refresh()
  end, true)
  unmatch:SetHeight(22)
  unmatch:SetPoint("LEFT", match, "RIGHT", 6, 0)
  local matched = text(nm, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  matched:SetPoint("TOPLEFT", nm, "TOPLEFT", 12, -58)
  matched:SetWidth(PW - 24) matched:SetHeight(12)
  matched.sepgpTruncates = true
  -- how the soft-reserves stand: who is missing, who has none
  local info = text(p, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  info:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 2, -6)
  info:SetWidth(PW - 4)
  local L = list(p, { { title = "Item", width = 240 }, { title = "Soft-reserved by", width = 460 } }, 14)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44 - 140 - 8 - 76 - 34)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 18)
  L.onEnter = function(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end
  local note = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  note:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  note:SetText("Grey = not in the raid. Master looter: open a corpse to list and roll its loot.")
  -- the slash commands: on the head's tooltip
  head:EnableMouse(true)
  head:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Soft-Res: Loot Master Tools")
    GameTooltip:AddLine("/rf, /rr, /fr, /cr, /rfal", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  head:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p.mode, p.box, p.import, p.list, p.info, p.secs, p.announce = mode, box, imp, L, info, secs, announce
  p.remind, p.localSR = remind, localSR
  p.autoLoot, p.autoMaster, p.autoGroup, p.popup = autoLoot, autoMaster, autoGroup, popup
  p.resName, p.raider, p.match, p.unmatch, p.matched = resName, raider, match, unmatch, matched

  function p:Refresh()
    mode:SetLabel(SR:ModeText())
    -- the head's line: how loot goes out, who loots, what is imported
    local lm = sepgp.lootMasterName and sepgp:lootMasterName()
    local parts = { SR:ModeText() }
    if lm then table.insert(parts, "master looter: " .. lm) end
    table.insert(parts, SR:HasData() and string.format("%d players soft-reserved", SR:Info().players)
      or "no soft-reserves (every item is a free roll)")
    head:Set(nil, table.concat(parts, "  ·  "))
    local sheet = sepgp_srsheet:Applied()
    self.localSR:SetLabel(sheet and ("Local: " .. (sheet.title or sheet.zone or "?")) or "Use a local SR sheet")
    secs:SetText(tostring(R:Seconds()))
    announce:SetChecked(sepgp_roll_announce ~= false)
    autoLoot:SetChecked(sepgp_autoloot ~= false)
    autoMaster:SetChecked(sepgp_auto_master ~= false)
    autoGroup:SetChecked(sepgp_auto_group ~= false)
    self.plusOne:SetChecked(sepgp_plusOne:Enabled())
    local nOnes = table.getn(sepgp_plusOne:List())
    ones:SetLabel(nOnes > 0 and string.format("+1s (%d)", nOnes) or "+1s")
    UI.ShowIf(ones, sepgp_plusOne:Enabled())
    ones:SetEnabledState(sepgp:lootMaster())
    popup:SetChecked(sepgp_roll_popup ~= false)
    local m, maybe = SR:MatchText()
    local ms = (m ~= "") and ("Matched: " .. m) or "No names matched."
    if maybe ~= "" then ms = ms .. "  |cffffd100Maybe: " .. maybe .. "|r" end
    self.matched:SetText(ms)
    local data = {}
    for _, r in ipairs(SR:Rows()) do
      table.insert(data, { id = r.id, cells = { "|cffc08cff" .. r.name .. "|r", r.who } })
    end
    self.list:SetData(data)
    if SR:HasData() then
      local i = SR:Info()
      local sheet = sepgp_srsheet:Applied()
      local s = sheet and string.format("%d players%s, from the local SR sheet (follows its picks).", i.players,
          i.zone and (" in " .. i.zone) or "")
        or string.format("%d players%s, imported %s.", i.players, i.zone and (" in " .. i.zone) or "",
        date("%b %d %H:%M", i.at or time()))
      local wrong = SR:WrongRaid()
      if wrong then s = s .. "  |cffff4040These are for " .. wrong .. ", not " .. (GetRealZoneText() or "?") .. "!|r" end
      if GetNumRaidMembers() > 0 then
        local away = SR:Absent()
        -- a few names, then a count, so the line stays one line
        local function few(t)
          if table.getn(t) <= 5 then return table.concat(t, ", ") end
          return table.concat(t, ", ", 1, 4) .. string.format(" and %d more", table.getn(t) - 4)
        end
        if table.getn(away) > 0 then s = s .. "  |cffff8a6aNot in the raid: " .. few(away) .. "|r" end
        local none = SR:NoReserve()
        if table.getn(none) > 0 then s = s .. "  |cffffd100No reserve: " .. few(none) .. "|r" end
      end
      remind:SetLabel(string.format("Remind (%d)", table.getn(SR:NoReserve())))
      remind:SetEnabledState(table.getn(SR:NoReserve()) > 0)
      self.info:SetText(s)
    else
      self.info:SetText("No soft-reserves imported. Without them, every item is a free roll (MS / OS / TMOG).")
      remind:SetLabel("Remind")
      remind:SetEnabledState(false)
    end
  end
end

-- The Soft-res tab, the one place for soft-reserves:
--  reserve: the sheets; everyone picks their items here (calendarui.lua's
--           sheet panel, the sheets only)
--  setup:   the loot master's side (its Loot master tools button, for
--           everyone): loot mode, the raidres import, the sheet in use,
--           name matching

-- the Soft-res page on a sheet ("s:<id>"), picking its items; or on a new
-- one ("new"), for a Calendar raid
function UI:GoSoftRes(sel, event)
  self:ShowTab("softres", "reserve")
  local rv = self.pages.softres.reserve
  rv.sel, rv.viewing = sel, false
  rv.newEvent = sel == "new" and event or nil
  rv.newRaid = nil
  local s = sel ~= "new" and sepgp_srsheet:Get(string.sub(sel or "", 3))
  rv.picking = s and not sepgp_srsheet:IsLockedFor(s) and true or false
  rv:Refresh()
end

function UI.builders.softres(p)
  local K = UI.kit
  local S = CreateFrame("Frame", nil, p)
  S:SetAllPoints(p)
  buildSetup(S)
  -- the setup's parts, reachable from the page as before (p.mode, p.info...)
  for k, v in pairs(S) do
    if type(k) == "string" and k ~= "Refresh" and k ~= "ShowView" and p[k] == nil then p[k] = v end
  end
  local Rv = CreateFrame("Frame", nil, p)
  Rv:SetAllPoints(p)
  Rv.srOnly = true
  UI.builders.calendar(Rv)
  p.setup, p.reserve = S, Rv
  local st = UI:State()
  p.view = st.srView == "setup" and "setup" or "reserve"
  function p:ShowView(v) p.view = v st.srView = v end
  function p:Refresh()
    S:Refresh()
    -- (each view's switch on itself; it slides there from the other's)
    if p.view == "setup" then Rv:Hide() S:Show() K.segArrive(S.seg, "Soft-Res", "setup")
    else S:Hide() Rv:Show() Rv:Refresh() K.segArrive(Rv.seg, "Soft-Res", "reserve") end
  end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local TIERS = { { "T1", "T1 (Molten Core)" }, { "T2", "T2 (Blackwing Lair)" },
  { "T2.5", "T2.5 (Ahn'Qiraj)" }, { "T3", "T3 (Naxxramas)" } }
local CHANNELS = { "PARTY", "RAID", "GUILD", "OFFICER" }

---------------------------------------------------------------------------
-- Settings: this character's own options (everyone)
---------------------------------------------------------------------------
local SAMPLE_ITEM = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
local SPEEDS = { { 1.6, "Slow" }, { 1, "Normal" }, { 0.6, "Fast" } }
local FPS = { 10, 15, 20, 25, 30 }
local TOAST_S = { 3, 4, 6, 8 }
local BANNER_S = { 4, 6, 8, 10 }

-- the bid window's preview: made-up raiders bid on the sample item, one
-- after another, during its countdown (names that aren't real people)
local PREVIEW_BIDS = {
  { 1.5, "bids_main", { "Brightmantle", "PALADIN", 1840, 620, 2.97 } },
  { 3.0, "bids_off", { "Oakenbrew", "DRUID", 960, 410, 2.34 } },
  { 4.5, "bids_main", { "Frostwhisker", "MAGE", 2210, 930, 2.38 } },
  { 6.0, "bids_flex", { "Thornwick", "ROGUE", 1500, 560, 2.68 } },
  { 7.5, "bids_tm", { "Emberlyn", "WARLOCK", 700, 300, 2.33 } },
  { 9.0, "bids_main", { "Stonebarrow", "WARRIOR", 1320, 700, 1.89 } },
}
local previewBids -- { saved = the real lists, fake = ours, at = start, next = index }
local function previewBidsEnd()
  local pb = previewBids
  if not pb then return end
  previewBids = nil
  -- (only ours are put back: a real bid that began since keeps its own)
  for k, list in pairs(pb.fake) do
    if sepgp[k] == list then sepgp[k] = pb.saved[k] end
  end
  if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
end
local function previewBidsStart()
  previewBidsEnd()
  local pb = { saved = {}, fake = {}, at = GetTime(), next = 1 }
  for _, k in ipairs({ "bids_main", "bids_flex", "bids_off", "bids_tm" }) do
    pb.saved[k] = sepgp[k]
    pb.fake[k] = {}
    sepgp[k] = pb.fake[k]
  end
  previewBids = pb
end

-- a bid in the preview: yours among the made-up ones (true: it was one)
local PREVIEW_LIST = { MS = "bids_main", FLEX = "bids_flex", OS = "bids_off", TM = "bids_tm" }
function UI.PreviewBid(keyword)
  local pb = previewBids
  if not pb then return false end
  -- (only on the sample item: a real bid window that opened since is real)
  if not (sepgp_bid_popup and sepgp_bid_popup.itemLink == SAMPLE_ITEM) then return false end
  local me = UnitName("player")
  for k, list in pairs(pb.fake) do
    for i = table.getn(list), 1, -1 do if list[i][1] == me then table.remove(list, i) end end
  end
  local k = PREVIEW_LIST[keyword]
  if k and sepgp[k] == pb.fake[k] then
    local _, cls = UnitClass("player")
    table.insert(sepgp[k], { me, cls, 1500, 600, 2.50 })
  end
  return true
end

local previewTimer = CreateFrame("Frame")
previewTimer:Hide()
previewTimer:SetScript("OnUpdate", function()
  local pb = previewBids
  if pb then
    local e = PREVIEW_BIDS[pb.next]
    if e and GetTime() - pb.at >= e[1] then
      pb.next = pb.next + 1
      if sepgp[e[2]] == pb.fake[e[2]] then
        local b = e[3]
        table.insert(sepgp[e[2]], { b[1], b[2], b[3], b[4], b[5] })
        if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
      end
    end
  end
  if UI.previewEnds and GetTime() >= UI.previewEnds then
    UI.previewEnds = nil
    this:Hide()
    if not sepgp._runningBid then sepgp:StopBidTimer() end
    -- (the made-up bids stay a moment after the bar drains, then go)
    UI.previewBidsOff = GetTime() + 4
    this.after = true
  end
end)
local previewAfter = CreateFrame("Frame")
previewAfter:SetScript("OnUpdate", function()
  if UI.previewBidsOff and GetTime() >= UI.previewBidsOff and not UI.previewEnds then
    UI.previewBidsOff = nil
    previewBidsEnd()
  end
end)

local STYLES = { { "normal", "Normal" }, { "compact", "Compact" }, { "slim", "Slim bar" } }
local STYLE_TEXT = {
  normal = "Everything: the item, the costs, who had it before, what you wear, your PR after, the bid buttons and everyone's bids.",
  compact = "The item, the costs and the bid buttons, then your bid and place in line. No info lines or bid list.",
  slim = "One bar: the item, your bid and place, the five bid buttons with their cost and the countdown. Click another button to change your bid.",
}
local DOCKS = { { "off", "Off (it floats)" }, { "right", "pfUI: right chat panel" }, { "left", "pfUI: left chat panel" },
}
local DOCK_ALIGN = { { "bottom", "Bottom" }, { "top", "Top" } }
local DOCK_STYLES = { { "compact", "Compact (fits a dock)" }, { "slim", "Slim bar" }, { "same", "As outside the dock" } }

-- in their groups, as the side menu shows them: key, name, icon, the grey
-- line under the name on the head
local SECTIONS = {
  { "windows", "Windows & Text", group = "Look", icon = "INV_Misc_Spyglass_02", sub = "Size, see-through and text of every window" },
  { "colors", "Colours", icon = "INV_Misc_Gem_Opal_01", sub = "The accent and the window's colours" },
  { "anim", "Animations", icon = "Spell_Nature_Lightning", sub = "How windows, lists and bars move" },
  { "sounds", "Sounds", icon = "Ability_Warrior_BattleShout", sub = "What plays when you win, and with the banner" },
  { "bid", "Bid Window", group = "Raid Night", icon = "INV_Misc_Coin_01", sub = "What every raider sees when an item is up for bids" },
  { "loot", "Loot", icon = "INV_Misc_Bag_10", sub = "The loot window, and giving items out" },
  { "dock", "Docking", icon = "INV_Misc_Gear_01", sub = "The bid window in a pfUI chat panel" },
  { "alerts", "Alerts", icon = "Spell_Holy_BorrowedTime", sub = "Toasts, banners and the bid timer" },
  { "calendar", "Calendar", group = "Pages", icon = "INV_Misc_Note_02", sub = "The calendar and soft-reserves" },
  { "rankings", "Rankings", icon = "Ability_DualWield", sub = "Threat for the tank score" },
  { "raidtools", "Raid Tools", officer = true, icon = "INV_Crown_01", sub = "For officers" },
  { "share", "Share Settings", group = "Other", icon = "INV_Letter_01", sub = "Copy them from another character, or as text" },
}
-- a section this player gets: Raid tools for officers; the rest for all
-- (Loot too: anyone can set it up before they loot a raid)
local function sectionShown(sct)
  -- (the Blizzard look keeps the game's own colours: no Colours section)
  -- nor the sections it ignores: Animations (it has none, but for the
  -- "You won" banner's, under Alerts) and Docking (pfUI's chat panels)
  if UI.Blizz() and (sct[1] == "colors" or sct[1] == "anim" or sct[1] == "dock") then return false end
  if sct.officer then return admin() end
  return true
end
local AUTO_HIDE = { { "never", "Never" }, { "bid", "5 s after you bid" }, { "closed", "5 s after bidding closes" } }

-- The Settings tab: a sidebar of sections on the left, one section shown
-- on the right, the preview buttons under it.
function UI.builders.prefs(p)
  -- the side menu on the left, in groups (as Raid / Guild / Officer have
  -- theirs); the shown section on its right, under its head
  local K = UI.kit
  -- (the Blizzard look: as wide as the other pages' side menus, NAV_W)
  local SIDE = UI.Blizz() and 150 or 128
  local TOP = 44                       -- where the sections start
  local PX = SIDE + (UI.Blizz() and 12 or 10)
  local PW = UI.SETTINGS_W - PX        -- their width
  -- a second column inside a card: a little left of the middle, so a menu
  -- and its button, or a slider and what it says, end inside the card
  local COL2 = math.floor(PW * 0.42) + 6
  p.opts, p.sections, p.sectionButtons, p.cards = {}, {}, {}, {}

  -- the grey panel behind the sections: placed by two corners, like Raid
  -- Night's (a card sized with SetWidth/SetHeight drew only part of its
  -- backdrop in the game: a small square in its corner, no grey)
  local back = card(p)
  back:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP)
  back:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", PX + PW, 30)
  p.sectionBack = back
  -- a section: its title and controls, over that panel (no backdrop of its own)
  local function section(key, title, height)
    local c = card(p, title)
    cards[c] = nil
    c:SetBackdrop(nil)
    c.flatBg = nil
    if c.SetFrameLevel and back.GetFrameLevel then c:SetFrameLevel((back:GetFrameLevel() or 1) + 2) end
    -- (the head has the section's name: the card's own title goes)
    if c.title then c.title:Hide() headings[c.title] = nil end
    c:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP + 18)
    c:SetWidth(PW) c:SetHeight(height)
    c.flowSection = c
    c:Hide()
    p.sections[key] = c
    p.cards[key] = c
    return c
  end
  local function showSection(key)
    for _, sct in ipairs(SECTIONS) do
      if sct[1] == key and not sectionShown(sct) then key = "windows" end
    end
    if not p.sections[key] then key = "windows" end
    local was = p.section
    p.section = key
    UI:State().prefsSection = key
    for k, s in pairs(p.sections) do if k == key then s:Show() else s:Hide() end end
    for _, sct in ipairs(SECTIONS) do
      if sct[1] == key then p.head:Set(sct[2], sct.sub .. "  ·  this character only", sct.icon) end
    end
    -- a new section fades in from a little lower
    local s = p.sections[key]
    if was and was ~= key and s and A:On("tabs") and p:IsVisible() then
      A:Tween(s, "reveal", 0, 1, A:Dur("tabs", 0.22), function(o, v)
        o:SetAlpha(v)
        o:ClearAllPoints()
        o:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP + 18 - (1 - v) * 10)
      end, nil, A.ease.out)
    end
    p:Fit()
    -- its animated preview, on the right (preview.lua)
    if sepgp_preview and p:IsVisible() then sepgp_preview:Show(key) end
    p:PaintSections()
  end
  function p:PaintSections()
    -- the sections this player gets, down the side menu under their
    -- groups' names (a group with none shown loses its name too)
    local y, t, bg, bd = 0, UI:Accent()
    local groupL
    for _, sct in ipairs(SECTIONS) do
      if sct.group then
        groupL = p.groupLabels[sct.group]
        groupL:Hide()
      end
      local b = p.sectionButtons[sct[1]]
      local on = sectionShown(sct)
      UI.ShowIf(b, on)
      if on then
        if groupL and not groupL:IsShown() then
          if y > 0 then y = y + 6 end
          groupL:ClearAllPoints()
          if p.navBox then groupL:SetPoint("TOPLEFT", p.navBox, "TOPLEFT", 9, -y - 8)
          else groupL:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -y - 2) end
          groupL:Show()
          y = y + (p.navBox and 18 or 16)
        end
        b:ClearAllPoints()
        if p.navBox then b:SetPoint("TOPLEFT", p.navBox, "TOPLEFT", 5, -y - 6) y = y + 30
        else b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y) y = y + 28 end
      end
    end
    -- (down the whole side to the footer, as the other pages' side menus;
    -- at least as tall as its sections need)
    if p.navBox then
      p.navBox:SetHeight(y + 12)
      local win = UI.frame
      if win then
        p.navBox:ClearAllPoints()
        p.navBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        p.navBox:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", UI.PadX(), 40)
      end
    end
    for k, b in pairs(p.sectionButtons) do
      local on = k == p.section
      b.bgColor = on and bg or { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor)
      if on then b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1) else b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1) end
      if on then b.label:SetTextColor(t[1], t[2], t[3]) else b.label:SetTextColor(0.8, 0.8, 0.8) end
      b.icon:SetVertexColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.6)
      if on then b.stripe:SetVertexColor(t[1], t[2], t[3], 1) b.stripe:Show() else b.stripe:Hide() end
      if b.SetTabActive then b:SetTabActive(on) end
    end
    -- the chosen one's stripe grows in, its icon pops
    local sb = p.sectionButtons[p.section]
    if sb and p.paintedSection ~= p.section then
      p.paintedSection = p.section
      local isz = UI.Blizz() and 20 or 16
      A:Tween(sb.icon, "pop", isz + 6, isz, A:Dur("tabs", 0.25), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
      A:Tween(sb.stripe, "grow", 2, 20, A:Dur("tabs", 0.2), function(o, v) o:SetHeight(v) end)
    end
  end
  p.ShowSection = function(_, key) showSection(key) end
  -- lays the sections out again and makes the window tall enough for the
  -- tallest of them (at a big text size): one height for every section and
  -- page, so the window doesn't jump from one size to the next
  function p:Fit()
    local need = 0
    for key, c in pairs(p.cards) do
      UI:Reflow(c)
      local s = p.sections[key]
      if s then need = math.max(need, (s:GetHeight() or 0) + TOP + 40 - (H - 106)) end
    end
    if p:IsVisible() then UI:Grow(need) end
  end

  -- the side menu: an icon, a name; the chosen one has a stripe on its left
  p.groupLabels = {}
  if UI.Blizz() then
    p.navBox = CreateFrame("Frame", nil, p)
    p.navBox:SetWidth(SIDE)
    p.navBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    UI.BlizzSunken(p.navBox)
  end
  for _, sct in ipairs(SECTIONS) do
    local key = sct[1]
    if sct.group then p.groupLabels[sct.group] = K.lbl(p.navBox or p, sct.group) end
    local b = button(p.navBox or p, sct[2], function() showSection(key) end)
    -- (the Blizzard look: as tall as the other pages' side buttons, their
    -- icon's size and place)
    local nbz = UI.Blizz()
    b:SetWidth(p.navBox and SIDE - 10 or SIDE) b:SetHeight(nbz and 30 or 25)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", nbz and 36 or 28, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label:SetJustifyH("LEFT")
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture("Interface\\Icons\\" .. sct.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetWidth(nbz and 20 or 16) ic:SetHeight(nbz and 20 or 16)
    ic:SetPoint("CENTER", b, "LEFT", nbz and 19 or 15, 0)
    b.icon = ic
    local stripe = b:CreateTexture(nil, "OVERLAY")
    stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
    stripe:SetWidth(3) stripe:SetHeight(20)
    stripe:SetPoint("LEFT", b, "LEFT", 1, 0)
    stripe:Hide()
    b.stripe = stripe
    if UI.Blizz() then UI.BlizzNav(b) end
    p.sectionButtons[key] = b
  end
  -- the head: the section's name, its grey line, "..." (Show the Preview;
  -- Back to Defaults, red, asks first)
  local head = K.head(p)
  head:ClearAllPoints()
  head:SetPoint("TOPLEFT", p, "TOPLEFT", PX, 0)
  head:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  p.head = head
  -- (kept for old callers: the line on the head says it now)
  p.sideNote = K.null
  -- the preview panel, if it was closed
  local function showPreviewNow()
    UI:State().previewHidden = nil
    if sepgp_preview then sepgp_preview:Show(p.section) end
    p:Refresh()
  end
  p.showPreview = { click = showPreviewNow, shown = false,
    IsShown = function(self) return self.shown end, Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end }
  p:SetScript("OnShow", function()
    if sepgp_preview then sepgp_preview:Show(p.section) end
    p:Fit()
  end)
  p:SetScript("OnHide", function()
    if sepgp_preview then sepgp_preview:Hide() end
  end)

  -- an option: a checkbox for A:Pref(key); motion = greyed out while the
  -- animations are off
  local function opt(parent, label, key, y, indent, motion, x)
    local c
    c = checkbox(parent, label, function(_, v)
      A:SetPref(key, v)
      p:Refresh()
      if c.onChange then c.onChange(v) end
    end)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", (x or 0) + (indent and 30 or 10), y)
    c.key, c.motion = key, motion
    table.insert(p.opts, c)
    return c
  end
  -- a small dropdown after a checkbox's label or a text (or at x, y)
  -- (an entry { title = "...", newColumn = true } is a heading; menu: a
  -- list for the menu, with headings, instead of `list`)
  local function pick(parent, after, width, list, key, fmt, picked, menuList, hover, closed)
    local d
    d = dropdown(parent, width, function()
      local out = {}
      for _, v in ipairs(menuList or list) do
        if type(v) == "table" and v.title then
          table.insert(out, { text = v.title, title = true, newColumn = v.newColumn })
        else
          local value = type(v) == "table" and v[1] or v
          local label = type(v) == "table" and v[2] or string.format(fmt, v)
          table.insert(out, { text = label, value = value, checked = A:Pref(key) == value })
        end
      end
      return out
    end, function(v) A:SetPref(key, v) p:Refresh() if picked then picked(v) end end,
      -- the preview plays the option under the mouse
      hover or function(v) sepgp_preview:Try(key, v) end,
      closed or function() sepgp_preview:Try(key, nil) end)
    d:SetPoint("LEFT", after, "RIGHT", 8, 0)
    d.key, d.list, d.fmt = key, list, fmt
    return d
  end
  local function lbl(parent, s, x, y)
    local t = text(parent, "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetText(s)
    t.flowWrap = true
    return t
  end
  local function grey(parent, s, x, y, w)
    local t = text(parent, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetWidth(w or (PW - x - 12))
    t.sepgpWidth = w or (PW - x - 12)
    t:SetText(s)
    t.flowWrap = true
    return t
  end
  -- a dropdown in the card's right column, on the line of label `l`
  local function at(d, parent, y) d:ClearAllPoints() d:SetPoint("TOPLEFT", parent, "TOPLEFT", COL2, y + 5) return d end
  local bidChanged = function()
    if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
    if sepgp.PlaceBidPopup then sepgp:PlaceBidPopup() end
  end
  local look = function() UI:ApplyLook() end

  -- Windows: sizes
  local wc = section("windows", "Windows and text", 410)
  -- a slider for A:Pref(key) in the card's right column; `scale`: stored
  -- as v / scale (percentages)
  local function slide(parent, y, key, min, max, step, fmt, live, after, scale)
    scale = scale or 1
    -- (as long as leaves room after it for what it says, "100% of its width")
    local sl = slider(parent, math.min(190, PW - 12 - COL2 - 112), min, max, step, fmt, function(v)
      A:SetPref(key, v / scale)
      if after then after(v) end
      if not live then p:Refresh() end
    end, live)
    sl:SetPoint("TOPLEFT", parent, "TOPLEFT", COL2, y + 2)
    sl.key, sl.scale = key, scale
    table.insert(p.sliders, sl)
    return sl
  end
  local pctFmt = function(v) return string.format("%d%%", v) end
  p.sliders = {}
  lbl(wc, "BoW-EPGP windows", 12, -40)
  -- (applied once you let go: the window you drag it in changes size)
  local uiScale = slide(wc, -40, "uiScale", 50, 150, 5, pctFmt, false, look, 100)
  grey(wc, "This window, the master looter's roll window and the other BoW-EPGP windows. Applied when you let go.", 12, -58)
  lbl(wc, "Bid window and roll popup", 12, -92)
  local popScale = slide(wc, -92, "bidScale", 50, 150, 5, pctFmt, true, look, 100)
  grey(wc, "The windows every raider gets for a bid or a roll." .. (UI.Blizz() and "" or " Docked, the Docking size counts instead."), 12, -110)
  lbl(wc, "Text size", 12, -144)
  local textSize = slide(wc, -144, "textSize", 80, 140, 5, pctFmt, false, look, 100)
  grey(wc, "The text in every BoW-EPGP window, on its own: keeps lists readable in a small window.", 12, -162)
  lbl(wc, "List rows", 12, -196)
  local rowH = slide(wc, -196, "listRowH", 14, 28, 1, function(v) return v .. " px" end, false, look)
  opt(wc, "Every other list row a little lighter", "listStripes", -222).onChange = look
  opt(wc, "Lock the bid window and roll popup in place", "bidLock", -248)
  local resetPos = button(wc, "Put the bid window and roll popup back in place", function()
    if sepgp.ResetBidPopupPlace then sepgp:ResetBidPopupPlace() end
    say("Bid window and roll popup back in place: at the top of the screen, or in their dock.")
  end)
  resetPos:SetPoint("TOPLEFT", wc, "TOPLEFT", 12, -280)
  -- the look: the addon's own, or the game's frames and buttons
  local THEMES = { { "modern", "Modern" }, { "blizzard", "Blizzard" } }
  local themeL = lbl(wc, "Look", 12, -318)
  local theme = at(pick(wc, themeL, 150, THEMES, "theme", nil, function(v)
    if v ~= (UI.Blizz() and "blizzard" or "modern") then
      say("The " .. (v == "blizzard" and "Blizzard" or "Modern") .. " look applies after a reload: click Reload Now, or type /reload.")
    end
  end, nil, function() end, function() end), wc, -318)
  grey(wc, "Modern: the addon's own look, in your colours. Blizzard: the game's own frames, buttons and tick boxes, in its gold, for those who like the classic look. Applies after a reload.", 12, -338)
  local reload = button(wc, "Reload Now", function() ReloadUI() end)
  reload:SetPoint("TOPLEFT", wc, "TOPLEFT", 12, -374)
  p.themeReload, p.themePick = reload, theme

  -- Bid window: style and dock
  local bc = section("bid", "Bid window", 316)
  local style = at(pick(bc, lbl(bc, "Style", 12, -38), 150, STYLES, "bidStyle", nil, bidChanged), bc, -38)
  local styleText = grey(bc, "", 12, -58)
  local minimized = opt(bc, "Open as the Slim bar (+ shows the whole window)", "bidMinimized", -92)
  local autoHide = at(pick(bc, lbl(bc, "Close by itself", 12, -124), 150, AUTO_HIDE, "bidAutoHide", nil, nil), bc, -124)
  opt(bc, "Ask before PASS (it closes the window)", "confirmPass", -148)
  lbl(bc, "|cffa8a8a8Show in the bid window:|r", 12, -180)
  opt(bc, "Item priority note", "infoPrio", -198, true).onChange = bidChanged
  opt(bc, "Who had it before", "infoHistory", -220, true).onChange = bidChanged
  opt(bc, "What you wear in that slot", "infoWorn", -242, true).onChange = bidChanged
  opt(bc, "Your PR if you win", "infoPR", -198, nil, nil, COL2).onChange = bidChanged
  opt(bc, "\"on your wishlist\"", "infoWish", -220, nil, nil, COL2).onChange = bidChanged
  opt(bc, "Where you'd stand", "infoStand", -242, nil, nil, COL2).onChange = bidChanged
  grey(bc, UI.Blizz() and "The loot window: Loot." or "To have it pop up in a pfUI chat panel: Docking. The loot window: Loot.", 12, -282)

  -- Docking: where the bid window pops up, and how big it is there
  local dc = section("dock", "Docking", 316)
  local dock = at(pick(dc, lbl(dc, "Dock the bid window", 12, -40), 170, DOCKS, "bidDock", nil, bidChanged), dc, -40)
  local dockText = grey(dc, "", 12, -62)
  lbl(dc, "Size in the dock", 12, -104)
  local dockSize = slide(dc, -104, "bidDockSize", 40, 100, 5, function(v) return string.format("%d%% of its width", v) end,
    true, bidChanged, 100)
  local alignL = lbl(dc, "Sits at its", 12, -136)
  local dockAlign = at(pick(dc, alignL, 110, DOCK_ALIGN, "bidDockAlign", nil, bidChanged), dc, -136)
  local dsL = lbl(dc, "Style in the dock", 12, -168)
  local dockStyle = at(pick(dc, dsL, 170, DOCK_STYLES, "bidDockStyle", nil, bidChanged), dc, -168)
  local dockLock = opt(dc, "Lock it to the dock (unticked: drag it to move it from there)", "bidDockLock", -200)
  dockLock.onChange = bidChanged
  local dockState = grey(dc, "", 12, -234)
  p.dockStyle, p.dsL = dockStyle, dsL
  p.dockSize, p.dockAlign, p.dockState, p.dockLock = dockSize, dockAlign, dockState, dockLock

  -- Colours: one of background, border or accent, picked on a colour
  -- wheel or from presets; the opacity
  local cc = section("colors", "Colours", 352)
  local TARGETS = {
    { "bg", "Background", "bgColor", "bgCustom", UI.BG_COLORS },
    { "border", "Border", "borderColor", "borderCustom", UI.BORDER_COLORS },
    { "accent", "Accent", "accent", "accentCustom", UI.ACCENTS },
  }
  local function target()
    for _, tg in ipairs(TARGETS) do if tg[1] == p.colorTarget then return tg end end
    return TARGETS[1]
  end
  p.colorTarget = "bg"
  -- coalesced: at most once a frame while the wheel turns
  local applier = CreateFrame("Frame", nil, cc)
  applier:Hide()
  applier:SetScript("OnUpdate", function() this:Hide() UI:ApplyColors() p:PaintColors() end)
  p.colorTargets = {}
  for i, tg in ipairs(TARGETS) do
    local which = tg[1]
    local b = button(cc, tg[2], function() p.colorTarget = which p:Refresh() end)
    b:SetWidth(118) b:SetHeight(24)
    b:SetPoint("TOPLEFT", cc, "TOPLEFT", 12 + (i - 1) * 124, -34)
    -- (on a light rim: a dark colour shows against the dark button)
    local rim = b:CreateTexture(nil, "ARTWORK")
    rim:SetTexture(WHITE)
    rim:SetVertexColor(0.62, 0.62, 0.66, 1)
    rim:SetWidth(14) rim:SetHeight(14)
    rim:SetPoint("LEFT", b, "LEFT", 7, 0)
    local sw = b:CreateTexture(nil, "OVERLAY")
    sw:SetTexture(WHITE)
    sw:SetWidth(12) sw:SetHeight(12)
    sw:SetPoint("CENTER", rim, "CENTER", 0, 0)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", sw, "RIGHT", 6, 0)
    b.swatch, b.which = sw, which
    p.colorTargets[which] = b
  end
  local wheel = colorWheel(cc, function(r, g, b)
    local tg = target()
    A:SetPref(tg[4], { r, g, b })
    A:SetPref(tg[3], "custom")
    applier:Show()
  end)
  wheel:SetPoint("TOPLEFT", cc, "TOPLEFT", 16, -70)
  -- (without a wheel: the game's colour picker)
  local gamePicker = button(cc, "Pick a colour...", function()
    local tg = target()
    UI:PickColor(tg[1], tg[3], tg[4], A:Pref(tg[3]), function() p:Refresh() end)
  end)
  gamePicker:SetPoint("TOPLEFT", cc, "TOPLEFT", 16, -70)
  if wheel.works then gamePicker:Hide() else wheel:Hide() end
  local presetL = lbl(cc, "|cffa8a8a8Presets|r", 206, -72)
  p.presets = {}
  for i = 1, 8 do
    -- a light plate with the colour inside: dark colours show on the dark page
    local sw = CreateFrame("Button", nil, cc)
    sw:SetWidth(26) sw:SetHeight(26)
    flat(sw, 0.3, 0.3, 0.33, 1, 0.55, 0.55, 0.6)
    sw:SetPoint("TOPLEFT", cc, "TOPLEFT", 206 + math.mod(i - 1, 4) * 32, -90 - math.floor((i - 1) / 4) * 32)
    local chip = sw:CreateTexture(nil, "ARTWORK")
    chip:SetTexture(WHITE)
    chip:SetPoint("TOPLEFT", sw, "TOPLEFT", 4, -4)
    chip:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -4, 4)
    sw.chip = chip
    sw:SetScript("OnClick", function()
      local tg = target()
      A:SetPref(tg[3], this.id)
      UI:ApplyColors()
      p:Refresh()
    end)
    sw:SetScript("OnEnter", function()
      this:SetBackdropBorderColor(1, 1, 1, 1)
      GameTooltip:SetOwner(this, "ANCHOR_TOP")
      GameTooltip:SetText(this.name or "")
      GameTooltip:Show()
    end)
    sw:SetScript("OnLeave", function() GameTooltip:Hide() p:PaintColors() end)
    p.presets[i] = sw
  end
  local colorName = text(cc, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  colorName:SetPoint("TOPLEFT", cc, "TOPLEFT", 206, -152)
  colorName:SetWidth(PW - 220)
  local defaultBtn = button(cc, "Default", function()
    local tg = target()
    A:SetPref(tg[3], A.DEFAULTS[tg[3]])
    UI:ApplyColors()
    p:Refresh()
  end)
  defaultBtn:SetPoint("TOPLEFT", cc, "TOPLEFT", 206, -172)
  local pfNote = grey(cc, "", 206, -200, PW - 220)
  lbl(cc, "BoW-EPGP windows: opacity", 12, -238)
  local winAlpha = slide(cc, -238, "winAlpha", 20, 100, 5, pctFmt, true, function() UI:ApplyColors() end, 100)
  lbl(cc, "Bid window and roll popup: opacity", 12, -270)
  local popAlpha = slide(cc, -270, "popAlpha", 20, 100, 5, pctFmt, true, function() UI:ApplyColors() end, 100)
  grey(cc, "Lower lets the game show through. Opacity works with pfUI too.", 12, -298)
  -- the target buttons' swatches and the presets for the target
  local function colorOf(tg, id)
    if tg[1] == "accent" then
      if id == "class" then
        local _, class = UnitClass("player")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
      end
      for _, c in ipairs(UI.ACCENTS) do if c[1] == id and c[3] then return c[3], c[4], c[5] end end
      return 1, 0.82, 0
    end
    if id == "class" then
      local _, class = UnitClass("player")
      local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
      if c then return c.r, c.g, c.b end
    elseif id == "none" then
      return UI:ThemeColor("bg")
    end
    for _, c in ipairs(tg[5]) do if c[1] == id and c[3] then return c[3], c[4], c[5] end end
    return 0.5, 0.5, 0.5
  end
  function p:PaintColors()
    for _, tg in ipairs(TARGETS) do
      local b = p.colorTargets[tg[1]]
      local r, g, bl
      if tg[1] == "accent" then local t = UI:Accent() r, g, bl = t[1], t[2], t[3]
      else r, g, bl = UI:ThemeColor(tg[1]) end
      b.swatch:SetVertexColor(r, g, bl, 1)
    end
    local tg = target()
    local cur = A:Pref(tg[3])
    local i = 0
    for _, c in ipairs(tg[5]) do
      if c[1] ~= "custom" then
        i = i + 1
        local sw = p.presets[i]
        if sw then
          sw.id, sw.name = c[1], c[2]
          local cr, cg, cb = colorOf(tg, c[1])
          sw.chip:SetVertexColor(cr, cg, cb, 1)
          -- a dark colour: the true one at the bottom, the same hue brighter
          -- at the top, so the dark presets can be told apart (black stays black)
          local m = math.max(cr, cg, cb)
          if m > 0 and m < 0.4 and sw.chip.SetGradient then
            local k = 0.5 / m
            sw.chip:SetGradient("VERTICAL", cr, cg, cb, cr * k, cg * k, cb * k)
          end
          -- the one picked: on a plate of the accent
          if cur == c[1] then
            local ac = UI:Accent()
            sw:SetBackdropColor(ac[1], ac[2], ac[3], 1) sw:SetBackdropBorderColor(1, 1, 1, 1)
          else
            sw:SetBackdropColor(0.3, 0.3, 0.33, 1) sw:SetBackdropBorderColor(0.55, 0.55, 0.6, 1)
          end
          sw:Show()
        end
      end
    end
    for j = i + 1, table.getn(p.presets) do p.presets[j]:Hide() end
    local name = "Your own colour"
    for _, c in ipairs(tg[5]) do if c[1] == cur and cur ~= "custom" then name = c[2] end end
    colorName:SetText(tg[2] .. ": |cffffffff" .. name .. "|r")
  end
  p.wheel, p.gamePicker, p.defaultBtn, p.colorName = wheel, gamePicker, defaultBtn, colorName

  -- Animations
  local ac = section("anim", "Animations", 326)
  local master = checkbox(ac, "Animations", function(_, v)
    A:SetOff(not v)
    p:Refresh()
  end)
  master:SetPoint("TOPLEFT", ac, "TOPLEFT", 10, -32)
  local speedL = lbl(ac, "Speed", 12, -64)
  local speed = pick(ac, speedL, 90, SPEEDS, "speed")
  local low = opt(ac, "Pause while the frame rate is under", "lowfps", -92, nil, true)
  local fps = pick(ac, low.labelText, 70, FPS, "fps", "%d FPS")
  -- two columns, each under its heading, on the same lines
  lbl(ac, "|cffffd100Everywhere|r", 12, -128)
  opt(ac, "Windows fade in and out", "windows", -148, nil, true)
  opt(ac, "Windows slide as they open", "slide", -172, true, true).sub = "windows"
  opt(ac, "Tabs: the gold line slides, pages fade in", "tabs", -196, nil, true)
  opt(ac, "Lists and text boxes scroll smoothly", "scroll", -220, nil, true)
  opt(ac, "Buttons and rows ease their highlight", "hover", -244, nil, true)
  opt(ac, "Buttons sink when pressed", "press", -268, nil, true)
  opt(ac, "Timer bars pulse and shine", "shine", -292, nil, true)
  local inRaid = lbl(ac, "|cffffd100In raids|r", COL2 + 10, -128)
  opt(ac, "Standings: changed rows glow and count up", "changes", -148, nil, true, COL2)
  opt(ac, "Bid window slides in with the item's colour", "bidflash", -172, nil, true, COL2)
  opt(ac, "Bid window pulses red in the last 5 seconds", "urgent", -196, nil, true, COL2)
  grey(ac, "They pause by themselves when the frame rate drops.", COL2 + 10, -226, PW - COL2 - 24)

  -- Alerts
  -- (the drop-downs in the card's right column, one row each, as elsewhere)
  local lc = section("alerts", "Alerts", 342)
  local toasts = opt(lc, "Toasts in this window, for", "toasts", -36)
  local toastS = at(pick(lc, toasts.labelText, 90, TOAST_S, "toastSeconds", "%d s"), lc, -38)
  local banner = opt(lc, "\"You won\" banner, shown for", "banner", -70)
  local bannerS = at(pick(lc, banner.labelText, 90, BANNER_S, "bannerSeconds", "%d s"), lc, -72)
  local bsL = lbl(lc, "Banner style", 36, -106)
  -- (the preview plays the style picked; Try it shows it on the screen)
  local bannerStyle = at(pick(lc, bsL, 150, sepgp_fx.BANNER_STYLES, "bannerStyle"), lc, -106)
  local tryBanner = button(lc, "Try it", function() sepgp_fx:Won(SAMPLE_ITEM, "MS  ·  50 GP") end)
  tryBanner:SetPoint("LEFT", bannerStyle, "RIGHT", 8, 0)
  local confetti = opt(lc, "Celebration", "bannerConfetti", -138, true)
  confetti.sub = "banner"
  -- grouped in two columns; the preview plays the one under the mouse
  local extraPick = at(pick(lc, confetti.labelText, 150, sepgp_fx.EXTRAS, "bannerExtra", nil, nil,
    sepgp_fx:ExtrasMenu(), function(v) sepgp_preview:TryCelebration(v) end,
    function() sepgp_preview:TryCelebration(nil) end), lc, -140)
  local amL = lbl(lc, "Amount", 66, -174)
  local amountPick = at(pick(lc, amL, 150, sepgp_fx.AMOUNTS, "bannerAmount"), lc, -174)
  local itemCol = opt(lc, "In the item's colours", "bannerExtraItem", -202, true, nil, 30)
  itemCol.sub = "bannerConfetti"
  opt(lc, "Minimap icon glows when something needs you", "glow", -240)
  opt(lc, "\"Your night\" when you leave the raid (EP, items, PR, place)", "nightSummary", -266)
  opt(lc, "Banner when you make a boss's top 3 (Rankings, from Chronicle)", "chronBanner", -292)

  -- Sounds
  local sc = section("sounds", "Sounds", 210)
  local soundList = {}
  for _, snd in ipairs(sepgp_fx.SOUNDS) do table.insert(soundList, { snd[1], snd[2] }) end
  local sound = opt(sc, "Sound with the \"You won\" banner", "sound", -36)
  sound.sub = "banner"
  local soundPick = at(pick(sc, sound.labelText, 130, soundList, "winSound", nil, function(v) sepgp_fx:PlayWinSound(v) end), sc, -38)
  local play = button(sc, "Play", function() sepgp_fx:PlayWinSound() end)
  play:SetPoint("LEFT", soundPick, "RIGHT", 6, 0)
  grey(sc, "Your own file: put a win.wav in the addon's Sounds folder.", 36, -62)
  local bidSoundList = { { "off", "Off" } }
  for _, x in ipairs(soundList) do table.insert(bidSoundList, x) end
  local bsL = lbl(sc, "When the bid window pops up", 12, -104)
  local bidSoundPick = at(pick(sc, bsL, 130, bidSoundList, "bidSound", nil, function(v)
    if v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end), sc, -104)
  local playBid = button(sc, "Play", function()
    local v = A:Pref("bidSound")
    if v and v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end)
  playBid:SetPoint("LEFT", bidSoundPick, "RIGHT", 6, 0)
  local usL = lbl(sc, "Last 5 seconds, if you haven't bid", 12, -136)
  local urgentPick = at(pick(sc, usL, 130, bidSoundList, "urgentSound", nil, function(v)
    if v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end), sc, -136)

  -- Loot: the master looter's loot window and the roll window with it
  local lootChanged = function()
    if sepgp_lootWin and sepgp_lootWin.Refresh then sepgp_lootWin:Refresh() end
    if sepgp_rollsMod and sepgp_rollsMod.Refresh then sepgp_rollsMod:Refresh() end
  end
  local loc = section("loot", "Loot", 412)
  local function lootHead(s, y)
    local t = UI.AccentText(text(loc, "GameFontNormalSmall", 1, 0.82, 0))
    t:SetPoint("TOPLEFT", loc, "TOPLEFT", 12, y)
    t:SetText(s)
  end
  lootHead("When someone else is the master looter", -36)
  opt(loc, "BoW-EPGP's loot window", "lootWindowRaider", -54).onChange = lootChanged
  grey(loc, "Off: the game's own loot window, or pfUI's. From the next corpse you open.", 36, -78, PW - 48)
  lootHead("When you are the master looter", -110)
  local AWARD_MODES = { { "give", "Give to (pick who from a menu)" }, { "award", "Award to the winner (one click)" } }
  p.awardMode = at(pick(loc, lbl(loc, "Giving out an item", 12, -132), 240, AWARD_MODES, "awardMode", nil, function()
    lootChanged()
    if sepgp._awardInfo and sepgp.LayoutAwardSection then sepgp:LayoutAwardSection() end
  end), loc, -132)
  grey(loc, "Nothing is given until you click. With Award, right-click it for the Give to menu.", 12, -160, PW - 24)
  opt(loc, "BoW-EPGP's loot window (off: your usual one)", "lootWindow", -196).onChange = lootChanged
  opt(loc, "The roll window sits under the loot window, as one", "rollAttach", -222).onChange = lootChanged
  opt(loc, "Your own roll buttons in the roll window (no roll popup for you)", "mlRollHere", -248).onChange = lootChanged
  opt(loc, "Show who D/E and Bank are, under the loot window", "lootRoles", -274).onChange = lootChanged
  opt(loc, "Raid leader: whisper raiders with an older BoW-EPGP to update (once each)", "versionNudge", -300)
  grey(loc, "D/E and Bank only get items while in the group. Right-click a player to set them.", 12, -332, PW - 24)
  grey(loc, "Roll length, announces and auto loot: Soft-res page, Loot master tools.", 12, -354)
  grey(loc, "A give to put right: History page, Undo or Move on its GP charge.", 12, -376)

  -- Calendar: soft-reserve sheets
  local cac = section("calendar", "Calendar and soft-reserves", 316)
  opt(cac, "Remind me in a raid when I haven't soft-reserved yet", "srRemind", -36)
  opt(cac, "Show what is reserved, and by whom, under a sheet", "calReserved", -62)
  opt(cac, "Item, class and spec icons in soft-reserve lists", "calIcons", -88)
  opt(cac, "Look up items the game hasn't seen yet (asks the server)", "calLookup", -114)
  grey(cac, "Without the look-up, items you haven't seen show a question mark and no rarity colour.", 12, -142, PW - 24)
  local cah = UI.AccentText(text(cac, "GameFontNormalSmall", 1, 0.82, 0))
  cah:SetPoint("TOPLEFT", cac, "TOPLEFT", 12, -174)
  cah:SetText("Soft-reserve sheets you open")
  opt(cac, "Take soft-reserves by whisper (\"!sr item\"), for players without BoW-EPGP", "calWhisper", -194)
  opt(cac, "Lock the sheet in use when the first boss is pulled", "srAutoLock", -220)
  opt(cac, "Ask me to let a late joiner pick once it's locked", "srLateAsk", -246)
  grey(cac, "Only matters if you open a sheet (Soft-res page, New SR sheet).", 12, -278, PW - 24)

  -- Rankings: live threat (livelog.lua)
  local rkc = section("rankings", "Rankings", 150)
  lbl(rkc, "|cffffd100Live threat|r", 12, -36)
  local liveStatus = text(rkc, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  liveStatus:SetPoint("TOPLEFT", rkc, "TOPLEFT", 12, -58)
  local liveState = grey(rkc, "", 12, -80)
  p.rankings = { liveState = liveState, liveStatus = liveStatus }

  -- Raid tools (officers): inviting the sign-ups
  local rtc = section("raidtools", "Raid tools", 126)
  opt(rtc, "Invite sign-ups: whisper Late and Maybe when there's room", "inviteWhisper", -36)
  opt(rtc, "Invite offline sign-ups when they log in", "inviteOffline", -62)
  grey(rtc, "Officers only. Used by Invite sign-ups on a raid's card.", 12, -96)

  -- Share: copy another character's settings, or as text
  local shc = section("share", "Share", 250)
  lbl(shc, "Copy from another character", 12, -40)
  local fromPick
  fromPick = dropdown(shc, 200, function()
    local out = {}
    for _, k in ipairs(UI:OtherChars()) do table.insert(out, { text = k, value = k, checked = p.copyFrom == k }) end
    if table.getn(out) == 0 then out[1] = { text = "No other character yet", value = nil } end
    return out
  end, function(v) p.copyFrom = v p:Refresh() end)
  at(fromPick, shc, -40)
  local copyBtn = button(shc, "Copy", function()
    if p.copyFrom and UI:CopyPrefsFrom(p.copyFrom) then say("Settings copied from " .. p.copyFrom .. ".") end
  end)
  copyBtn:SetPoint("LEFT", fromPick, "RIGHT", 6, 0)
  grey(shc, "Each character's settings are kept once you log in with it.", 12, -62)
  lbl(shc, "As text, to share with a guildie", 12, -100)
  local box = editbox(shc, PW - 24)
  box:SetPoint("TOPLEFT", shc, "TOPLEFT", 12, -118)
  box:SetMaxLetters(0)
  local shareInfo = grey(shc, "Export puts your settings in the box: Ctrl+C. To use someone's, paste theirs and Import.", 12, -176)
  local exportBtn = button(shc, "Export", function()
    box:SetText(UI:ExportPrefs())
    box:SetFocus() box:HighlightText()
    shareInfo:SetText("Copied into the box: Ctrl+C now.")
  end)
  exportBtn:SetPoint("TOPLEFT", shc, "TOPLEFT", 12, -146)
  local importBtn = button(shc, "Import", function()
    local n, why = UI:ImportPrefs(box:GetText())
    if n then shareInfo:SetText(string.format("|cff7bd88fImported %d settings.|r", n))
    else shareInfo:SetText("|cffff8a6a" .. why .. "|r") end
  end)
  importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)
  p.fromPick, p.copyBtn, p.shareBox, p.shareInfo, p.exportBtn, p.importBtn = fromPick, copyBtn, box, shareInfo, exportBtn, importBtn

  -- previews, under the section
  -- (short names after "Preview:", so they fit beside Defaults)
  local pLabel = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  pLabel:SetText("Preview:")
  local pb = button(p, "Bid window", function()
    -- (bid_item alone isn't a bid: a looted item's price is kept there too)
    local pop = sepgp_bid_popup
    local live = sepgp._runningBid or sepgp._awaitingAward
      or (pop and pop:IsShown() and not pop.closed and not (UI.previewEnds and GetTime() < UI.previewEnds + 5))
    if live then
      say("A bid is open: no preview now.")
      return
    end
    previewBidsStart()
    UI.previewBidsOff = nil
    sepgp:ShowBidPopup(SAMPLE_ITEM, "[Choker of the Firelord]", 50, UnitName("player"))
    -- a short countdown to see the bar; at the end it drains, without
    -- closing bidding (no award buttons for a sample item)
    sepgp:StartBidTimer(12)
    UI.previewEnds = GetTime() + 12.3
    previewTimer:Show()
  end)
  pLabel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", PX, 6)
  pb:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", PX + 52, 0)
  local pw = button(p, "\"You won\"", function() sepgp_fx:Won(SAMPLE_ITEM, "MS  ·  50 GP") end)
  pw:SetPoint("LEFT", pb, "RIGHT", 6, 0)
  local pt = button(p, "Toast", function()
    sepgp_fx:Toast("This is a toast: BoW-EPGP's messages show here for a few seconds.", true)
  end)
  pt:SetPoint("LEFT", pw, "RIGHT", 6, 0)
  local pl = button(p, "Loot window", function() sepgp_lootWin:Preview() end)
  pl:SetPoint("LEFT", pt, "RIGHT", 6, 0)
  local reset = button(p, "Defaults", function()
    A:Reset()
    UI:ApplyLook()
    if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
    p:Refresh()
    say("Settings back to their defaults.")
  end)
  -- (Defaults is in "..." now, red, asking first: this button stays for
  -- that menu and old callers, out of sight)
  reset:Hide()
  K.headMore(head, function()
    -- (no Hide the Preview: the window keeps its room for it, hidden it
    -- left an empty box)
    local items = {}
    table.insert(items, { text = "Share These Settings", func = function() showSection("share") end })
    table.insert(items, { text = "Back to Defaults (All Settings)", danger = true, func = function()
      this = reset
      reset:GetScript("OnClick")()
    end })
    return items
  end)
  head:PlaceMore()
  p.master, p.speed, p.fps, p.toastS, p.bannerS, p.soundPick, p.play = master, speed, fps, toastS, bannerS, soundPick, play
  p.previews = { bid = pb, won = pw, toast = pt, loot = pl, reset = reset }
  p.uiScale, p.popScale, p.style, p.dock, p.styleText, p.dockText = uiScale, popScale, style, dock, styleText, dockText
  p.winAlpha, p.popAlpha, p.pfNote = winAlpha, popAlpha, pfNote
  p.bidSoundPick, p.playBid, p.urgentPick = bidSoundPick, playBid, urgentPick
  p.textSize, p.rowH, p.autoHide = textSize, rowH, autoHide
  p.bannerStyle, p.tryBanner, p.extraPick, p.amountPick, p.itemCol = bannerStyle, tryBanner, extraPick, amountPick, itemCol

  local function label(d)
    local v = A:Pref(d.key)
    for _, x in ipairs(d.list) do
      if type(x) == "table" and x[1] == v then return x[2] end
    end
    return d.fmt and string.format(d.fmt, v) or tostring(v)
  end
  local function enable(c, on)
    if on then c:Enable() else c:Disable() end
    c.labelText:SetAlpha(on and 1 or 0.4)
  end
  function p:Refresh()
    p:Fit()
    local animOn = not sepgp_anim_off
    -- (Reload Now: only while the look picked isn't the one in use)
    UI.ShowIf(p.themeReload, (A:Pref("theme") == "blizzard") ~= UI.Blizz())
    -- Rankings: did the server answer
    local LL, rk = sepgp_livelog, self.rankings
    if LL and rk then
      rk.liveStatus:SetText("Status: " .. (LL.answered and "|cff66ff66the server shares threat|r"
        or LL.supported == false and "|cffff8866this server doesn't share threat|r"
        or "|cffbbbbbbnot checked yet (target a boss in a raid)|r"))
      rk.liveState:SetText("In a boss fight, while you target the boss, the addon asks the server for everyone's threat "
        .. "(as TWThreat does on Turtle WoW), or just listens when TWThreat is installed. Nothing is shown during the fight. "
        .. "At the kill, the threat goes to the guild, and for that boss the tank score uses the real lead over the others "
        .. "and the real times someone else took the boss. Without it, the tank score uses WrynnPost's estimate from the log.")
    end
    master:SetChecked(animOn)
    for _, c in ipairs(self.opts) do
      c:SetChecked(A:Pref(c.key) and true or false)
      local on = true
      if c.motion and not animOn then on = false end
      if c.sub and not A:Pref(c.sub) then on = false end
      enable(c, on)
    end
    for _, d in ipairs({ speed, fps, toastS, bannerS, soundPick, style, dock, dockAlign, dockStyle,
        bidSoundPick, urgentPick, autoHide, bannerStyle, extraPick, amountPick, self.awardMode, self.themePick }) do d:SetLabel(label(d)) end
    for _, sl in ipairs(self.sliders) do sl:SetTo((tonumber(A:Pref(sl.key)) or 0) * sl.scale) end
    bannerStyle:SetEnabledState(A:Pref("banner"))
    tryBanner:SetEnabledState(A:Pref("banner"))
    local celebrate = A:Pref("banner") and A:Pref("bannerConfetti") and true or false
    extraPick:SetEnabledState(celebrate)
    amountPick:SetEnabledState(celebrate)
    amL:SetTextColor(celebrate and 1 or 0.5, celebrate and 1 or 0.5, celebrate and 1 or 0.5)
    if UI:State().previewHidden then p.showPreview:Show() else p.showPreview:Hide() end
    fromPick:SetLabel(p.copyFrom or (table.getn(UI:OtherChars()) > 0 and "Pick a character" or "No other character yet"))
    copyBtn:SetEnabledState(p.copyFrom and true or false)
    UI:SnapshotPrefs()
    self:RefreshColorPick()
    self:RefreshSound(animOn)
  end
  -- Colours: the target picked, the wheel on its colour
  function p:RefreshColorPick()
    local t, bgc, bd = UI:Accent()
    for which, b in pairs(p.colorTargets) do
      local on = which == p.colorTarget
      b.bgColor = on and bgc or { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor)
      if on then b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1) b.label:SetTextColor(t[1], t[2], t[3])
      else b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1) b.label:SetTextColor(0.8, 0.8, 0.8) end
    end
    if p.colorTarget == "accent" then wheel:SetTo(t[1], t[2], t[3]) else wheel:SetTo(UI:ThemeColor(p.colorTarget)) end
    self:PaintColors()
  end
  function p:RefreshSound(animOn)
    local withSound = A:Pref("banner") and A:Pref("sound")
    soundPick:SetEnabledState(withSound)
    play:SetEnabledState(withSound)
    playBid:SetEnabledState(A:Pref("bidSound") ~= "off")
    speed:SetEnabledState(animOn)
    fps:SetEnabledState(animOn and A:Pref("lowfps"))
    toastS:SetEnabledState(A:Pref("toasts"))
    bannerS:SetEnabledState(A:Pref("banner"))
    speedL:SetAlpha(animOn and 1 or 0.4)
    inRaid:SetAlpha(animOn and 1 or 0.4)
    styleText:SetText(STYLE_TEXT[A:Pref("bidStyle")] or STYLE_TEXT.normal)
    self:RefreshDock()
  end
  -- (its own function: the client's Lua allows a function 32 upvalues)
  function p:RefreshDock()
    local hasPf = pfUI and true or false
    -- (My own spot is gone: it floats instead)
    if A:Pref("bidDock") == "custom" then A:SetPref("bidDock", "off") end
    local where = A:Pref("bidDock")
    local docked = where ~= "off"
    if docked and not hasPf then
      dockText:SetText("|cffff8a6aThat needs pfUI: without it, it floats.|r")
    elseif docked then
      dockText:SetText("It pops up in pfUI's " .. where .. " chat panel (or where it would be, if the panel has no chat: next to a meter like DPSMate).")
    else
      dockText:SetText("It pops up where you last dragged it. Dock it in a pfUI chat panel instead.")
    end
    dockLock:SetAlpha(docked and 1 or 0.4)
    dockSize:SetEnabledState(docked)
    dockAlign:SetEnabledState(docked)
    alignL:SetAlpha(docked and 1 or 0.4)
    dockStyle:SetEnabledState(docked)
    dsL:SetAlpha(docked and 1 or 0.4)
    local area = docked and sepgp.BidDockArea and sepgp:BidDockArea()
    if not docked then dockState:SetText("")
    elseif area then
      dockState:SetText(string.format("Dock found: %d x %d. The bid window fills up to %d%% of its width, at its %s, and never more than its height.",
        area.w, area.h, (A:Pref("bidDockSize") or 1) * 100 + 0.5, A:Pref("bidDockAlign") == "top" and "top" or "bottom"))
    else
      dockState:SetText("|cffff8a6aNo dock found: the bid window floats.|r")
    end
    pfNote:SetText((hasPf and "Default keeps pfUI's own colours; any other colour is used over them. " or "")
      .. "Drag on the wheel, or click a preset.")
  end
  showSection(UI:State().prefsSection or "windows")
end

local function tierName(v)
  for _, t in ipairs(TIERS) do if t[1] == v then return t[2] end end
  return v or "?"
end


function UI.builders.settings(p)
  p.keepEdits = true -- roster updates must not wipe what is being typed
  -- the head: Guild Config, Settings / Decay & Backups
  local head = UI.kit.pairHead(p, "INV_Misc_Book_11", "Guild Config", { { "settings", "Settings" }, { "backups", "Decay & Backups" } }, "settings")
  head:Set(nil, "The guild's EPGP rules: saved in the guild info, the same for every officer")
  local cw = (W - 28 - 28) / 3
  local function col(title, i)
    local c = card(p, title)
    c:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (cw + 14), -44)
    c:SetWidth(cw) c:SetHeight(250)
    return c
  end
  local prices, points, raid = col("Prices", 1), col("Points", 2), col("Raid", 3)
  p.v = {}
  local tier = dropdown(prices, cw - 24, function()
    local out = {}
    for _, t in ipairs(TIERS) do table.insert(out, { text = t[2], value = t[1], checked = p.v.tier == t[1] }) end
    return out
  end, function(v) p.v.tier = v p.tier:SetLabel(tierName(v)) end)
  labelled(prices, "Raid tier", tier, 12, -34)
  local offspec = editbox(prices, 70) labelled(prices, "Offspec price %", offspec, 12, -76)
  local minep = editbox(prices, 70) labelled(prices, "Minimum EP", minep, 12, -118)

  local decay = editbox(points, 70) labelled(points, "Decay %", decay, 12, -34)
  local alts = checkbox(points, "Alts earn for their main") alts:SetPoint("TOPLEFT", points, "TOPLEFT", 10, -78)
  local altpct = editbox(points, 70) labelled(points, "Alts EP %", altpct, 12, -106)
  local online = checkbox(points, "Raid EP: online only") online:SetPoint("TOPLEFT", points, "TOPLEFT", 10, -150)

  local timer = editbox(raid, 70) labelled(raid, "Bid timer (seconds)", timer, 12, -34)
  local chan = dropdown(raid, 110, function()
    local out = {}
    for _, c in ipairs(CHANNELS) do table.insert(out, { text = c, value = c, checked = p.v.chan == c }) end
    return out
  end, function(v) p.v.chan = v p.chan:SetLabel(v) end)
  labelled(raid, "Announce in", chan, 12, -76)
  local boss = checkbox(raid, "Boss-kill EP: auto") boss:SetPoint("TOPLEFT", raid, "TOPLEFT", 10, -120)
  local ontime = checkbox(raid, "On-time EP: auto") ontime:SetPoint("TOPLEFT", raid, "TOPLEFT", 10, -146)

  local info = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  info:SetPoint("TOPLEFT", prices, "BOTTOMLEFT", 0, -16)
  info:SetWidth(W - 230) info:SetJustifyH("LEFT")
  local save = UI.kit.primary(p, "Save and Push to Guild", function(this) p:Save() this:Flash() end)
  save:SetPoint("TOPRIGHT", raid, "BOTTOMRIGHT", 0, -12)
  -- do the other officers have the same settings?
  local oc = card(p)
  oc:SetPoint("TOPLEFT", prices, "BOTTOMLEFT", 0, -58)
  oc:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local ot = text(oc, "GameFontNormal") ot:SetPoint("TOPLEFT", oc, "TOPLEFT", 12, -10) ot:SetText("Officers' settings")
  local officers = text(oc, "GameFontHighlightSmall", 0.81, 0.81, 0.81, "LEFT")
  officers:SetPoint("TOPLEFT", ot, "BOTTOMLEFT", 0, -6)
  officers:SetWidth(W - 28 - 24) officers:SetHeight(40)
  if officers.SetJustifyV then officers:SetJustifyV("TOP") end
  local ask = button(oc, "Check officers", function()
    sepgp_toolsMod:QueryOfficers()
    officers:SetText(sepgp_toolsMod:OfficersText())
  end)
  ask:SetPoint("TOPRIGHT", oc, "TOPRIGHT", -12, -8)
  sepgp_toolsMod.onSettings = function() if p:IsShown() then officers:SetText(sepgp_toolsMod:OfficersText()) end end
  p.officers, p.askOfficers = officers, ask
  p.tier, p.chan = tier, chan
  p.boxes = { offspec = offspec, minep = minep, decay = decay, altpct = altpct, timer = timer,
    alts = alts, online = online, boss = boss, ontime = ontime }

  function p:Refresh()
    self.v.tier, self.v.chan = sepgp_progress, sepgp_saychannel
    tier:SetLabel(tierName(sepgp_progress))
    chan:SetLabel(sepgp_saychannel or "GUILD")
    offspec:SetText(pct(sepgp_discount))
    minep:SetText(tostring(sepgp_minep or 0))
    decay:SetText(pct(1 - (sepgp_decay or sepgp.VARS.decay)))
    alts:SetChecked(sepgp_altspool and true or false)
    altpct:SetText(pct(sepgp_altpercent))
    online:SetChecked(sepgp_raid_ep_online_only ~= false)
    timer:SetText(tostring(sepgp_bidtimer or sepgp.VARS.bidtimer))
    boss:SetChecked(sepgp_bossaward_auto and true or false)
    ontime:SetChecked(sepgp_ontime_auto and true or false)
    local last = sepgp_settings_ts and tonumber(sepgp_settings_ts)
    info:SetText("Raid tier, decay, offspec price, minimum EP and alts are pushed to the whole guild."
      .. (last and last > 0 and ("  Last change: " .. date("%b/%d %H:%M", last) .. ".") or ""))
    self.officers:SetText(sepgp_toolsMod:OfficersText())
  end

  local function num(box, lo, hi, what)
    local n = tonumber(box:GetText() or "")
    if not n or n < lo or n > hi then
      say(string.format("%s must be a number from %s to %s.", what, lo, hi))
      return nil
    end
    return n
  end

  function p:Save()
    local o = num(offspec, 0, 100, "Offspec price %") if not o then return end
    local m = num(minep, 0, sepgp.VARS.max - 1, "Minimum EP") if not m then return end
    local d = num(decay, 1, 50, "Decay %") if not d then return end
    local a = num(altpct, 50, 100, "Alts EP %") if not a then return end
    local t = num(timer, 3, 30, "Bid timer") if not t then return end
    local synced = (sepgp_progress ~= self.v.tier) or (pct(sepgp_discount) ~= tostring(o))
      or (sepgp_minep ~= m) or (pct(1 - sepgp_decay) ~= tostring(d))
      or ((sepgp_altspool and true or false) ~= (alts:GetChecked() and true or false))
      or (pct(sepgp_altpercent) ~= tostring(a))
    sepgp_progress = self.v.tier
    sepgp_discount = o / 100
    sepgp_minep = math.floor(m)
    sepgp_decay = 1 - d / 100
    sepgp_altspool = alts:GetChecked() and true or false
    sepgp_altpercent = a / 100
    sepgp_raid_ep_online_only = online:GetChecked() and true or false
    sepgp_bidtimer = math.floor(t)
    sepgp_saychannel = self.v.chan
    sepgp_bossaward_auto = boss:GetChecked() and true or false
    sepgp_ontime_auto = ontime:GetChecked() and true or false
    sepgp:refreshPRTablets()
    if synced then
      sepgp:settingsChanged()
      say("Settings saved and pushed to the guild.")
    else
      say("Settings saved.")
    end
    self:Refresh()
  end
end

---------------------------------------------------------------------------
-- Decay & Backups
---------------------------------------------------------------------------
function UI.builders.backups(p)
  local cw = (W - 28 - 14) / 2
  local head = UI.kit.pairHead(p, "INV_Misc_Book_11", "Guild Config", { { "settings", "Settings" }, { "backups", "Decay & Backups" } }, "backups")
  head:Set(nil, "Decay, reset, and the officer-note backups (a backup is saved before each change)")
  local a = card(p, "Decay")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetWidth(cw) a:SetHeight(330)
  local last = text(a, "GameFontHighlightSmall") last:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -34)
  last:SetWidth(cw - 24) last:SetJustifyH("LEFT")
  local dsub = text(a, "GameFontDisableSmall", 0.66, 0.66, 0.66) dsub:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
  dsub:SetText("A backup is saved first. You will be asked to confirm.")
  local decay = button(a, "Decay", function() sepgp:requestDecay() end)
  decay:SetPoint("TOPLEFT", dsub, "BOTTOMLEFT", 0, -10)
  local preview = button(a, "Preview", function() UI:DecayPreview() end)
  preview:SetPoint("LEFT", decay, "RIGHT", 6, 0)
  p.decay, p.preview = decay, preview
  local rule = a:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(0.15, 0.15, 0.17, 1) rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -130) rule:SetPoint("TOPRIGHT", a, "TOPRIGHT", -12, -130)
  local rt = text(a, "GameFontNormal") rt:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -142) rt:SetText("Reset")
  local rs = text(a, "GameFontDisableSmall", 0.66, 0.66, 0.66) rs:SetPoint("TOPLEFT", rt, "BOTTOMLEFT", 0, -4)
  rs:SetText(string.format("Sets everyone to 0 EP / %d GP. Guild Master only.", sepgp.VARS.basegp))
  local reset = button(a, "Reset all EP/GP", function() StaticPopup_Show("SHOOTY_EPGP_CONFIRM_RESET") end, true)
  reset:SetPoint("TOPLEFT", rs, "BOTTOMLEFT", 0, -10)
  local inactive = button(a, "Inactive players", function() UI:Inactive() end)
  inactive:SetPoint("LEFT", reset, "RIGHT", 6, 0)
  p.inactive = inactive

  local b = card(p, "Backups (last 5)")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetWidth(cw) b:SetHeight(330)
  local now = button(b, "Back up now", function()
    local _, n = sepgp:backupNotes("manual")
    say(string.format("Backed up EPGP of %d members.", n))
    p:Refresh()
  end)
  now:SetPoint("TOPRIGHT", b, "TOPRIGHT", -12, -8)
  local asText = button(b, "As text", function() UI:BackupText() end)
  asText:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 10)
  p.asText = asText
  local space = button(b, "Note space", function() UI:NoteSpace() end)
  space:SetPoint("RIGHT", now, "LEFT", -6, 0)
  p.noteSpace = space
  local check = button(b, "Check notes", function() UI:CheckNotes() end)
  check:SetPoint("RIGHT", asText, "LEFT", -6, 0)
  p.checkNotes = check
  p.slots = {}
  for i = 1, 5 do
    local s = CreateFrame("Frame", nil, b)
    s:SetHeight(44)
    s:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -40 - (i - 1) * 50)
    s:SetPoint("RIGHT", b, "RIGHT", -12, 0)
    s.date = text(s, "GameFontHighlightSmall") s.date:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -6)
    s.sub = text(s, "GameFontDisableSmall", 0.66, 0.66, 0.66) s.sub:SetPoint("TOPLEFT", s.date, "BOTTOMLEFT", 0, -3)
    local n = i
    s.restore = button(s, "Restore", function() sepgp:requestRestore(n) end)
    s.restore:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    p.slots[i] = s
  end
  local none = text(b, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  none:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -44)
  none:SetText("No backups yet.")

  function p:Refresh()
    local d = sepgp_last_decay
    if d and d.t then
      last:SetText(string.format("Last decay: |cffffffff%s%%, %s|r by %s", tostring(d.pct or "?"), ago(d.t), d.by or "?"))
    else
      last:SetText("Last decay: none recorded")
    end
    decay:SetLabel(string.format("Decay everyone by %s%%", pct(1 - (sepgp_decay or sepgp.VARS.decay))))
    reset:SetEnabledState(IsGuildLeader() and true or false)
    local l = sepgp:listBackups()
    for i = 1, 5 do
      local s, e = self.slots[i], l[i]
      if e then
        s.date:SetText(e.backup.date or "?")
        s.sub:SetText(string.format("%s · %d members · by %s", e.backup.reason or "", e.backup.count or 0, e.backup.by or "?"))
        s:Show()
      else
        s:Hide()
      end
    end
    if table.getn(l) == 0 then none:Show() else none:Hide() end
  end
end

---------------------------------------------------------------------------
-- Old windows now open the new one
---------------------------------------------------------------------------
function sepgp_standings:Toggle(forceShow)
  if forceShow then UI:Open("standings") else UI:Toggle("standings") end
end
function sepgp_loot:Toggle(forceShow)
  if forceShow then UI:Open("loot") else UI:Toggle("loot") end
end
function sepgp_logs:Toggle(forceShow)
  if forceShow then UI:Open("log") else UI:Toggle("log") end
end

function sepgp_standings:Refresh()
  if UI:IsShown("standings") then UI:RefreshSoon() end
end
function sepgp_logs:Refresh()
  if UI:IsShown("log") then UI:RefreshSoon() end
  if UI:IsShown("standings") then UI:RefreshSoon() end
end
function sepgp_loot:Refresh()
  if UI:IsShown("loot") then UI:RefreshSoon() end
end
function sepgp:refreshPRTabletsSoon()
  UI:RefreshSoon()
end

---------------------------------------------------------------------------
-- Minimap icon: tooltip, click, right-click menu
---------------------------------------------------------------------------
sepgp.overrideMenu = true        -- our menu only, no FuBar position/hide entries
sepgp.hideWithoutStandby = true  -- hiding the icon must not switch the addon off

-- me: EP, GP, PR and place among the raiders
function UI:MyStanding()
  local me = UnitName("player")
  local holder = sepgp:epgpHolder(me)
  local ep, gp = sepgp:get_ep_v3(holder), sepgp:get_gp_v3(holder)
  if not (ep and gp) then return nil end
  gp = math.max(gp, sepgp.VARS.basegp, 1)
  local pr = ep / gp
  local place, total
  if GetNumRaidMembers() > 0 then
    place, total = 1, 0
    for i = 1, GetNumRaidMembers() do
      local n = GetRaidRosterInfo(i)
      if n then
        local h = sepgp:epgpHolder(n)
        local e2, g2 = sepgp:get_ep_v3(h), sepgp:get_gp_v3(h)
        if e2 and g2 then
          total = total + 1
          if n ~= me and e2 / math.max(g2, sepgp.VARS.basegp, 1) > pr then place = place + 1 end
        end
      end
    end
  end
  return { name = me, ep = ep, gp = gp, pr = pr, place = place, total = total }
end

local function lastChange()
  local H = sepgp_historyMod
  if not H then return nil end
  local me = UnitName("player")
  local l = H:store()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if e.kind ~= "NOTE" then
      local rows = H:rowsFor(e, me)
      if table.getn(rows) > 0 then
        local f = H:forText(e, true)
        -- good for your PR: more EP, less GP
        local good = (e.kind == "GP") == (rows[1][2] < 0)
        return string.format("%+d %s%s", rows[1][2], e.kind, f ~= "" and (", " .. f) or ""), good, e.t
      end
    end
  end
end

-- my place in the guild (everyone with EP), the best PR there, my PR change
-- this week and tonight's EP / GP
function UI:MyCard(s)
  local me = s.name
  local holder = sepgp:epgpHolder(me) or me
  local place, total, best = 1, 0, s.pr
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, _, _, _, onote = GetGuildRosterInfo(i)
    local ep, gp = sepgp:parseEPGP(onote)
    if name and ep and ep > 0 then
      local pr = ep / math.max(gp or 0, sepgp.VARS.basegp, 1)
      total = total + 1
      if name ~= holder and pr > s.pr then place = place + 1 end
      if pr > best then best = pr end
    end
  end
  s.gplace, s.gtotal, s.best = place, total, best
  local I = sepgp_insights
  if I and I.WeekChange then s.week = I:WeekChange({ [holder] = { s.ep, s.gp } })[holder] end
  -- tonight: what the log gave me since the night began
  s.tep, s.tgp, s.titem = 0, 0, nil
  local H = sepgp_historyMod
  if H and I then
    local key = I:NightKey()
    local l = H:store()
    for i = table.getn(l), 1, -1 do
      local e = l[i]
      if I:NightKey(e.t) ~= key then break end
      if (e.kind == "EP" or e.kind == "GP") and not e.undone and not e.undoOf then
        for _, r in ipairs(H:rowsFor(e, me)) do
          if e.kind == "EP" then s.tep = s.tep + (r[2] or 0) else s.tgp = s.tgp + (r[2] or 0) end
          if e.kind == "GP" and e.item and e.item ~= "" and not s.titem then s.titem = e.item end
        end
      end
    end
  end
  return s
end

local function ordinal(n)
  local m = math.mod(n, 100)
  local suf = "th"
  if m < 11 or m > 13 then
    local d = math.mod(n, 10)
    suf = (d == 1 and "st") or (d == 2 and "nd") or (d == 3 and "rd") or "th"
  end
  return n .. suf
end
UI.ordinal = ordinal

-- a text bar for the tooltip: `n` of 24 blocks lit
local function textBar(frac)
  local n = math.max(0, math.min(24, math.floor(24 * frac + 0.5)))
  -- (a bar is "||" in a game text: one alone starts a code, as |r)
  return "|cffffd100" .. string.rep("||", n) .. "|r|cff3a3a3a" .. string.rep("||", 24 - n) .. "|r"
end

-- The tooltip is a small card: EP, GP and PR side by side, your place in the
-- raid and the guild, the week's change, a PR bar and tonight's EP / GP.
function sepgp:OnTooltipUpdate()
  local T = AceLibrary("Tablet-2.0")
  local s = UI:MyStanding()
  if s then
    UI:MyCard(s)
    local tiles = T:AddCategory("columns", 3, "child_justify", "CENTER", "child_justify2", "CENTER", "child_justify3", "CENTER")
    tiles:AddLine("text", "|cffa8a8a8EP|r", "text2", "|cffa8a8a8GP|r", "text3", "|cffa8a8a8PR|r")
    tiles:AddLine("text", "|cffffffff" .. s.ep .. "|r", "text2", "|cffffffff" .. s.gp .. "|r",
      "text3", string.format("|cffffd100%.2f|r", s.pr))
    local cat = T:AddCategory("columns", 1)
    local where = {}
    if s.place and s.total and s.total > 0 then table.insert(where, ordinal(s.place) .. " in the raid") end
    if s.gtotal and s.gtotal > 0 then table.insert(where, ordinal(s.gplace) .. " in the guild") end
    if table.getn(where) > 0 then cat:AddLine("text", table.concat(where, " · ")) end
    if type(s.week) == "number" then
      if s.week >= 0.005 then cat:AddLine("text", string.format("|cff7bd88f+%.2f PR this week|r", s.week))
      elseif s.week <= -0.005 then cat:AddLine("text", string.format("|cffff8a6a%.2f PR this week|r", s.week))
      else cat:AddLine("text", "|cffa8a8a8PR unchanged this week|r") end
    end
    if s.best and s.best > 0 then cat:AddLine("text", textBar(s.pr / s.best)) end
    if s.tep ~= 0 or s.tgp ~= 0 then
      local t = "|cffa8a8a8Tonight:|r"
      if s.tep ~= 0 then t = t .. string.format(" |cff7bd88f%+d EP|r", s.tep) end
      if s.tgp ~= 0 then t = t .. string.format("%s|cffff8a6a%+d GP|r", s.tep ~= 0 and " · " or " ", s.tgp) end
      if s.titem then t = t .. " " .. s.titem end
      cat:AddLine("text", t)
    end
  else
    local cat = T:AddCategory("columns", 1)
    cat:AddLine("text", "|cffa8a8a8No EP/GP yet|r")
  end
  local cat = T:AddCategory("columns", 1)
  local last, good, t = lastChange()
  if last then
    local new = t and time() - t < 600 and "  |cffffd100new|r" or ""
    cat:AddLine("text", (good and "|cff7bd88f" or "|cffff8a6a") .. "Last: " .. last .. "|r" .. new)
  end
  local need = sepgp_fx and sepgp_fx:Attention() or {}
  if table.getn(need) > 0 then
    cat:AddLine("text", "|cffffd100Needs you:|r " .. table.concat(need, ", "))
  end
  T:SetHint("Click: window · Shift+click: log · Right-click: menu · Drag: move")
end

function sepgp:OnClick(button)
  if IsShiftKeyDown() then UI:Toggle("log") else UI:Toggle() end
end

-- The right-click menu as data (also used by the tests). An entry with
-- `sub` opens a submenu; UI:MenuFlat() lists every entry, submenus included.
function UI:MenuItems()
  local officer = admin()
  local items = {}
  local I = "Interface\\Icons\\"
  local function item(label, fn, icon) return { text = label, func = fn, icon = icon and (I .. icon) } end
  local function add(label, fn, icon) table.insert(items, item(label, fn, icon)) end
  local function sep() table.insert(items, { sep = true }) end
  -- a heading: grouped in the order you use them on raid night
  local function head(label) table.insert(items, { text = label, title = true }) end
  local function sub(label, list, icon) table.insert(items, { text = label, sub = list, icon = icon and (I .. icon) }) end
  local errors = sepgp_diag and sepgp_diag:Count() or 0
  local errorsText = errors > 0 and string.format("Errors (%d)", errors) or "Errors"
  local trades = table.getn(sepgp._pendingTrades or {})
  add("Open window", function() UI:Open() end, "INV_Misc_Book_09")
  sep()
  if officer then
    head("RAID NIGHT")
    add("Start of raid checklist", function() UI:Checklist() end, "INV_Misc_Note_05")
    add("Show bid window", function() sepgp:RequestBidPopup() end, "INV_Misc_Coin_04")
    add("Wanted tonight", function() UI:WantedTonight() end, "INV_Scroll_03")
    table.insert(items, { text = string.format("Pending trades (%d)", trades), count = trades,
      func = function() sepgp:listPendingTrades() end, icon = I .. "INV_Misc_Bag_10" })
    add("Undo my last award", function() sepgp:undoLast() end, "Spell_Holy_BorrowedTime")
    add("Raid addon check", function() UI:RaidCheck() end, "INV_Misc_Spyglass_02")
    add("Consumables check", function() UI:Open("raidprep") end, "INV_Potion_41")
    add("Your night", function() sepgp_mynight:Show() end, "Spell_Nature_TimeStop")
    add("End of raid wrap-up", function() UI:Open("raidnight") end, "INV_Misc_PocketWatch_01")
    sep()
    -- the window's menus, each with its pages
    head("PAGES")
    for _, g in ipairs(GROUPS) do
      if not g.noNav then
        local list = {}
        for _, e in ipairs(g.entries) do
          local key = e.key
          table.insert(list, item(e.label, function() UI:Open(key) end, e.icon))
        end
        sub(g.label, list, g.icon)
      end
    end
    add("Settings", function() UI:Open("prefs") end, "INV_Misc_Wrench_01")
    sep()
    head("HELP")
    sub("Help & tools", {
      item("Tour of the window", function() sepgp_tour:Start() end, "INV_Misc_Map_01"),
      item("Rehearse a bid (no raid)", function() sepgp_rehearsal:Start() end, "INV_Misc_Coin_02"),
      item("Self-check", function() sepgp_diag:SelfCheckCommand() end, "INV_Misc_Gear_01"),
      item("Versions in the guild", function() UI:GuildVersions() end, "INV_Misc_Spyglass_02"),
      item(errorsText, function() UI:Errors() end, "Spell_Shadow_Curse"),
      item("Report a problem", function() sepgp_diag:ReportCommand() end, "INV_Letter_01"),
    }, "INV_Misc_QuestionMark")
  else
    head("YOU")
    add("Standings", function() UI:Open("standings") end, "INV_Misc_Book_09")
    add("My EP/GP history", function() UI:OpenLog(UnitName("player")) end, "INV_Misc_Note_02")
    add("My loot", function() UI:OpenLog(UnitName("player"), "LOOT") end, "INV_Misc_Bag_10")
    add("My night", function() sepgp_mynight:Show() end, "Spell_Nature_TimeStop")
    add("Wishlist", function() UI:Open("wishlist") end, "INV_Scroll_03")
    add("Soft-res", function() UI:Open("softres") end, "Spell_Holy_SealOfMight")
    add("Calendar & sign-ups", function() UI:Open("calendar") end, "INV_Misc_PocketWatch_01")
    add("Guild bank", function() UI:OpenGuild("alts") end, "INV_Misc_Bag_08")
    add("Crafters", function() UI:OpenGuild("crafters") end, "Trade_BlackSmithing")
    add("Attunements", function() UI:OpenGuild("attunes") end, "INV_Misc_Key_01")
    sep()
    head("RAID NIGHT")
    add("Show bid window", function() sepgp:RequestBidPopup() end, "INV_Misc_Coin_04")
    sep()
    head("HELP")
    add("Tour", function() sepgp_tour:Start() end, "INV_Misc_Map_01")
    add("Settings", function() UI:Open("prefs") end, "INV_Misc_Wrench_01")
    if errors > 0 then add(errorsText, function() UI:Errors() end, "Spell_Shadow_Curse") end
    add("Report a problem", function() sepgp_diag:ReportCommand() end, "INV_Letter_01")
  end
  sep()
  table.insert(items, { text = "Hide minimap icon", muted = true, func = function()
    sepgp:Hide()
    say("Minimap icon hidden. Type /bowepgp minimap to show it again.")
  end })
  -- no "Close": FuBarPlugin adds one at the bottom of its menu (ours has none)
  return items
end

-- every entry, submenus included, in order
function UI:MenuFlat()
  local out = {}
  for _, it in ipairs(self:MenuItems()) do
    table.insert(out, it)
    for _, s in ipairs(it.sub or {}) do table.insert(out, s) end
  end
  return out
end

---------------------------------------------------------------------------
-- The minimap right-click menu: our own, not the shared dropdown. A header
-- with the addon's icon, icons on every line, gold headings, submenus that
-- open on the side there is room for (their arrow points that way), a
-- hover stripe and a quick fade/slide in.
---------------------------------------------------------------------------
local MM_ROW, MM_HEAD, MM_W = 22, 20, 214
local ARROW = "Interface\\AddOns\\BoW-EPGP\\Textures\\caret"

local mmCatcher
-- the accent (Settings > Colours): the menu's border, header, headings,
-- the row lit and its stripe, the arrows
local function mmA(a) local c = UI:Accent() return c[1], c[2], c[3], a end
local function mmPaint(m)
  local c = UI:Accent()
  m:SetBackdropBorderColor(0.06 + c[1] * 0.5, 0.06 + c[2] * 0.5, 0.06 + c[3] * 0.5, 1)
  if m.headBg then m.headBg:SetTexture(mmA(0.07)) end
  if m.headLine then m.headLine:SetTexture(mmA(0.45)) end
  for _, r in ipairs(m.rows) do
    r.stripe:SetTexture(mmA(0.9))
    r.line:SetTexture(mmA(0.25))
    r.right:SetTextColor(mmA(1))
    r.arrow:SetVertexColor(mmA(1))
  end
end
local function mmBuild(name, withHeader)
  local m = CreateFrame("Frame", name, UIParent)
  if sepgp_scale then sepgp_scale(m, "ui", true) end
  m:SetFrameStrata("TOOLTIP")
  m:SetClampedToScreen(true)
  -- (the Blizzard look: the game's own menus, black in a thin grey border)
  m.blzMenu = true
  flat(m, 0.05, 0.05, 0.06, 0.97, 0.55, 0.45, 0.14)
  m.accentParts = {}
  m:EnableMouse(true)
  m:Hide()
  m.rows = {}
  if withHeader then
    local h = m:CreateTexture(nil, "BACKGROUND")
    h:SetTexture(mmA(0.07))
    m.headBg = h
    local MI = UI.MenuInset()
    h:SetPoint("TOPLEFT", m, "TOPLEFT", 1 + MI, -1 - MI)
    h:SetPoint("TOPRIGHT", m, "TOPRIGHT", -1 - MI, -1 - MI)
    h:SetHeight(38)
    local line = m:CreateTexture(nil, "ARTWORK")
    line:SetTexture(mmA(0.45))
    m.headLine = line
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, 0)
    line:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, 0)
    local ic = m:CreateTexture(nil, "ARTWORK")
    ic:SetWidth(28) ic:SetHeight(28)
    ic:SetPoint("TOPLEFT", m, "TOPLEFT", 8 + MI, -6 - MI)
    ic:SetTexture(sepgp.hasIcon or "Interface\\Icons\\INV_Misc_Coin_04")
    m.logo = ic
    local t = text(m, "GameFontNormal", 1, 0.82, 0, "LEFT")
    m.headTitle = t
    t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, -1)
    t:SetText("BoW-|cff3fa9ffEPGP|r")
    local sub = text(m, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    sub:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
    m.sub = sub
    m.top = 40 + UI.MenuInset()
  else
    m.top = 3 + UI.MenuInset()
  end
  return m
end

local function mmRow(m, i)
  local r = m.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, m)
  r.menu = m
  r:SetHeight(MM_ROW)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints(r)
  r.hl:SetTexture(mmA(0))
  r.stripe = r:CreateTexture(nil, "ARTWORK")
  r.stripe:SetTexture(mmA(0.9))
  r.stripe:SetWidth(2)
  r.stripe:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -2)
  r.stripe:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 2)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetWidth(16) r.icon:SetHeight(16)
  r.icon:SetPoint("LEFT", r, "LEFT", 9, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.label = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
  r.label:SetPoint("LEFT", r, "LEFT", 32, 0)
  r.right = text(r, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  r.right:SetPoint("RIGHT", r, "RIGHT", -8, 0)
  r.arrow = r:CreateTexture(nil, "ARTWORK")
  r.arrow:SetWidth(12) r.arrow:SetHeight(12)
  r.arrow:SetPoint("RIGHT", r, "RIGHT", -6, 0)
  r.arrow:SetTexture(ARROW)
  r.arrow:SetVertexColor(mmA(1))
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetTexture(mmA(0.25))
  r.line:SetHeight(1)
  r.line:SetPoint("LEFT", r.label, "RIGHT", 6, 0)
  r.line:SetPoint("RIGHT", r, "RIGHT", -8, 0)
  r:SetScript("OnEnter", function()
    local it = this.item
    if not it or it.title then return end
    local mm = this.menu
    if mm.hot and mm.hot ~= this then mm.hot.hl:SetTexture(mmA(0)) mm.hot.stripe:Hide() end
    mm.hot = this
    this.hl:SetTexture(mmA(0.13))
    this.stripe:Show()
    this.label:SetTextColor(1, 1, 1)
    if mm.isRoot then
      if it.sub then UI:MinimapSub(this, it) else UI:MinimapSub(nil) end
    end
  end)
  r:SetScript("OnLeave", function()
    local it = this.item
    if not it or it.title then return end
    -- a submenu's row stays lit while its submenu is open
    if it.sub and UI.mmSub and UI.mmSub:IsShown() and UI.mmSub.from == this then return end
    this.hl:SetTexture(mmA(0))
    this.stripe:Hide()
    if it.muted then this.label:SetTextColor(0.6, 0.6, 0.6) else this.label:SetTextColor(0.93, 0.93, 0.93) end
  end)
  r:SetScript("OnClick", function()
    local it = this.item
    if not it or it.title then return end
    if it.sub then UI:MinimapSub(this, it) return end
    UI:CloseMinimapMenu()
    if it.func then it.func() end
  end)
  m.rows[i] = r
  return r
end

-- lay the lines out; returns the menu's height
local function mmFill(m, items, side)
  local y, n = m.top, 0
  m.hot = nil
  for _, it in ipairs(items) do
    if it.sep then
      y = y + 5
    else
      n = n + 1
      local r = mmRow(m, n)
      r.item = it
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", m, "TOPLEFT", 1 + UI.MenuInset(), -y)
      r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -1 - UI.MenuInset(), -y)
      r.hl:SetTexture(mmA(0))
      r.stripe:Hide()
      r.label:ClearAllPoints()
      if it.title then
        r:SetHeight(MM_HEAD)
        r.label:SetPoint("LEFT", r, "LEFT", 10, -2)
        r.label:SetTextColor(mmA(1))
        r.label:SetText(string.upper(it.text or ""))
        r.icon:Hide() r.arrow:Hide() r.right:SetText("")
        r.line:Show()
        y = y + MM_HEAD
      else
        r:SetHeight(MM_ROW)
        -- the menu by the screen's right edge opens its submenus to the left:
        -- its rows mirrored, the arrows on the left (where they open), the
        -- icons on the right
        local left = side == "LEFT"
        r.icon:ClearAllPoints() r.arrow:ClearAllPoints() r.right:ClearAllPoints()
        if left then
          r.arrow:SetPoint("LEFT", r, "LEFT", 6, 0)
          r.icon:SetPoint("RIGHT", r, "RIGHT", -9, 0)
          r.label:SetPoint("LEFT", r, "LEFT", 22, 0)
          r.right:SetPoint("RIGHT", r.icon, "LEFT", -6, 0)
        else
          r.icon:SetPoint("LEFT", r, "LEFT", 9, 0)
          r.arrow:SetPoint("RIGHT", r, "RIGHT", -6, 0)
          r.label:SetPoint("LEFT", r, "LEFT", 32, 0)
          r.right:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        end
        r.label:SetText(it.text or "")
        if it.muted then r.label:SetTextColor(0.6, 0.6, 0.6) else r.label:SetTextColor(0.93, 0.93, 0.93) end
        r.line:Hide()
        if it.icon then r.icon:SetTexture(it.icon) r.icon:Show() else r.icon:Hide() end
        r.right:SetText(it.count and it.count > 0 and tostring(it.count) or "")
        if it.sub then
          r.arrow:Show()
          -- the arrow points where the submenu opens
          -- (the down caret, turned: left or right)
          if side == "LEFT" then r.arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) else r.arrow:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1) end
        else
          r.arrow:Hide()
        end
        y = y + MM_ROW
      end
      r:Show()
    end
  end
  for i = n + 1, table.getn(m.rows) do m.rows[i]:Hide() end
  mmPaint(m)
  return y + 4 + UI.MenuInset()
end

local function mmAppear(m, dx)
  m:SetAlpha(0)
  m:Show()
  local p, rel, rp, x0, y0 = m:GetPoint()
  A:Tween(m, "mmIn", 0, 1, A:Dur("windows", 0.12), function(f, v)
    f:SetAlpha(v)
    if p and dx ~= 0 then
      f:ClearAllPoints()
      f:SetPoint(p, rel, rp, (x0 or 0) + dx * (1 - v), y0 or 0)
    end
  end)
end

function UI:CloseMinimapMenu()
  if self.mmSub then self.mmSub:Hide() end
  if self.mmMenu then self.mmMenu:Hide() end
  if mmCatcher then mmCatcher:Hide() end
end

function UI:MinimapMenuOpen()
  return self.mmMenu and self.mmMenu:IsShown() and true or false
end

-- open (row, item) or close (nil) the submenu
function UI:MinimapSub(row, it)
  local s = self.mmSub
  if not row then if s then s:Hide() end return end
  if not s then
    s = mmBuild("BoWEPGPMiniMenuSub", false)
    self.mmSub = s
  end
  if s:IsShown() and s.from == row then return end
  local prev = s.from
  s.from = row
  if prev and prev ~= row and prev.item and not prev.item.title then
    prev.hl:SetTexture(1, 0.82, 0, 0) prev.stripe:Hide()
    prev.label:SetTextColor(0.93, 0.93, 0.93)
  end
  local side = self.mmMenu and self.mmMenu.side or "RIGHT"
  s:SetWidth(MM_W - 24 + 2 * UI.MenuInset())
  s:SetHeight(mmFill(s, it.sub, side))
  s:ClearAllPoints()
  if side == "LEFT" then
    s:SetPoint("TOPRIGHT", row, "TOPLEFT", -3, 3)
  else
    s:SetPoint("TOPLEFT", row, "TOPRIGHT", 3, 3)
  end
  mmAppear(s, side == "LEFT" and 6 or -6)
end

function UI:MinimapMenu(owner)
  if self:MinimapMenuOpen() then self:CloseMinimapMenu() return end
  if not mmCatcher then
    mmCatcher = CreateFrame("Button", "BoWEPGPMiniMenuCatcher", UIParent)
    mmCatcher:SetAllPoints(UIParent)
    mmCatcher:SetFrameStrata("FULLSCREEN")
    mmCatcher:EnableMouse(true)
    mmCatcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mmCatcher:SetScript("OnClick", function() UI:CloseMinimapMenu() end)
    mmCatcher:Hide()
  end
  local m = self.mmMenu
  if not m then
    m = mmBuild("BoWEPGPMiniMenu", true)
    m.isRoot = true
    m:SetScript("OnHide", function()
      if UI.mmSub then UI.mmSub:Hide() end
      if mmCatcher then mmCatcher:Hide() end
    end)
    table.insert(UISpecialFrames, "BoWEPGPMiniMenu")
    self.mmMenu = m
  end
  pcall(function() AceLibrary("Tablet-2.0"):Close() end)
  pcall(function() AceLibrary("Dewdrop-2.0"):Close() end)
  m.sub:SetText(admin() and "Officer menu" or "Raider menu")
  -- the side with room: away from the screen edge the button is on
  local sw = GetScreenWidth() or 1024
  local ox = owner and owner.GetCenter and owner:GetCenter()
  local onRight = ox and ox > sw / 2
  m.side = onRight and "LEFT" or "RIGHT"
  m:SetWidth(MM_W + 2 * UI.MenuInset())
  m:SetHeight(mmFill(m, self:MenuItems(), m.side))
  m:ClearAllPoints()
  if owner then
    if onRight then
      m:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 4, 4)
    else
      m:SetPoint("TOPLEFT", owner, "BOTTOMRIGHT", -4, 4)
    end
  else
    m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  mmCatcher:Show()
  mmAppear(m, 0)
  return m
end

-- right-click on the minimap / FuBar icon: ours instead of the shared dropdown
function sepgp:OpenMenu(frame)
  UI:MinimapMenu(frame or (self.GetFrame and self:GetFrame()))
end

function sepgp:OnMenuRequest(level, value)
  local list = UI:MenuItems()
  if level and level > 1 then
    local found
    for _, it in ipairs(list) do if it.sub and it.text == value then found = it.sub end end
    if not found then return end
    list = found
  end
  for _, it in ipairs(list) do
    if it.sep then
      D:AddLine()
    elseif it.title then
      D:AddLine("text", it.text, "isTitle", true, "textR", 1, "textG", 0.82, "textB", 0)
    elseif it.sub then
      D:AddLine("text", it.text, "hasArrow", true, "value", it.text)
    else
      local fn = it.func
      local muted = it.text == "Hide minimap icon"
      D:AddLine("text", it.text, "func", function() D:Close() fn() end,
        "textR", muted and 0.66 or 1, "textG", muted and 0.66 or 1, "textB", muted and 0.66 or 1)
    end
  end
end

function UI:ToggleMinimap()
  if (sepgp.minimapFrame and sepgp.minimapFrame:IsShown()) or (sepgp.frame and sepgp.frame:IsShown()) then
    sepgp:Hide()
    say("Minimap icon hidden. Type /bowepgp minimap to show it again.")
  else
    sepgp:Show()
  end
end
