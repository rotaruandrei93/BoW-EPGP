-- Raid Night > After: the night as cards (sepgp_nightui), in place of the
-- plain text: four tiles (bosses, EP, loot, players), the bosses with their
-- wipes, the EP awards, the loot with its icons, and how the standings moved.
-- The text for Discord is still there: the switch on the bar (Text).
-- The data: sepgp_insights:Night(key) (insights.lua), sepgp_bossLog:Night.

local N = {}
sepgp_nightui = N

local UI = sepgp_ui
local ROW = 18
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function K() return UI.kit end
local function A() return sepgp_anim end

local function classOf(name)
  if not (sepgp and sepgp.bidderClass) then return nil end
  local okC, c = pcall(sepgp.bidderClass, sepgp, name)
  return okC and c or nil
end
local function who(name) return K().classText(name, classOf(name)) end
local function grey(s) return "|cff8c8c8c" .. s .. "|r" end

local function itemString(link)
  if not link then return nil end
  local _, _, s = string.find(link, "|H(item:[%-%d:]+)|h")
  return s
end
local function itemIcon(link)
  local s = itemString(link)
  if not (s and GetItemInfo) then return nil end
  local _, _, _, _, _, _, _, _, tex = GetItemInfo(s)
  return tex
end

---------------------------------------------------------------------------
-- pieces: a tile, a card with rows
---------------------------------------------------------------------------
local function tile(parent)
  local k = K()
  local t = CreateFrame("Frame", nil, parent)
  t:SetHeight(52)
  k.flat(t, 0.08, 0.08, 0.09, 0.95, 0.22, 0.22, 0.24)
  t.head = UI.AccentText(k.text(t, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  t.head:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -6) t.head:SetPoint("RIGHT", t, "RIGHT", -8, 0)
  t.head:SetHeight(12) t.head.sepgpTruncates = true
  t.val = k.text(t, "GameFontHighlightLarge", 1, 1, 1, "LEFT")
  t.val:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -20) t.val:SetPoint("RIGHT", t, "RIGHT", -8, 0)
  t.sub = k.text(t, "GameFontDisableSmall", 0.65, 0.65, 0.65, "LEFT")
  t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -37) t.sub:SetPoint("RIGHT", t, "RIGHT", -8, 0)
  t.sub:SetHeight(12) t.sub.sepgpTruncates = true
  -- a thin bar of the accent on the left
  local edge = t:CreateTexture(nil, "ARTWORK")
  edge:SetTexture(WHITE)
  edge:SetWidth(2)
  edge:SetPoint("TOPLEFT", t, "TOPLEFT", 1, -1) edge:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 1, 1)
  t.edge = edge
  -- (the Blizzard look: no stripe; the game's boxes have none)
  if UI.Blizz() then edge:Hide() edge.Show = function() end end
  return t
end

-- a card whose rows are laid out by `cols`: { {x=, w=, justify=} }
-- (x from the card's left; w nil: to the card's right edge)
local function section(parent, title)
  local c = K().card(parent, title)
  c.rows, c.pips = {}, {}
  c.note = K().text(c, "GameFontDisableSmall", 0.6, 0.6, 0.6, "RIGHT")
  c.note:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -12)
  c.foot = K().text(c, "GameFontHighlightSmall", 0.7, 0.7, 0.7, "LEFT")
  c.foot:SetPoint("LEFT", c, "LEFT", 12, 0) c.foot:SetPoint("RIGHT", c, "RIGHT", -12, 0)
  c.foot.sepgpTruncates = true
  return c
end

local function row(c, i)
  local r = c.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, c)
  r:SetHeight(ROW)
  local bg = r:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(r)
  bg:SetTexture(1, 1, 1, 0)
  r.bg = bg
  r.cells = {}
  local icon = r:CreateTexture(nil, "ARTWORK")
  icon:SetWidth(14) icon:SetHeight(14)
  if icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  icon:Hide()
  r.icon = icon
  r.pips = {}
  r:SetScript("OnEnter", function()
    this.bg:SetTexture(1, 1, 1, 0.05)
    local s = itemString(this.link)
    if s then
      GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(s)
      GameTooltip:Show()
    elseif this.tip then
      GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
      GameTooltip:SetText(this.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() this.bg:SetTexture(1, 1, 1, 0) GameTooltip:Hide() end)
  r:SetScript("OnClick", function()
    if this.link and IsShiftKeyDown and IsShiftKeyDown() and ChatFrameEditBox and ChatFrameEditBox:IsShown() then
      ChatFrameEditBox:Insert(this.link)
    end
  end)
  c.rows[i] = r
  return r
end

local function cell(r, k)
  local fs = r.cells[k]
  if not fs then
    fs = K().text(r, "GameFontHighlightSmall", 0.9, 0.9, 0.9, "LEFT")
    fs:SetHeight(ROW)
    fs.sepgpTruncates = true
    r.cells[k] = fs
  end
  return fs
end

-- wipes as small red squares (up to 10, then "+n")
local function pips(r, x, n)
  local blzPips = sepgp_ui.Blizz()
  local step = blzPips and 11 or 9
  for k = 1, math.max(table.getn(r.pips), math.min(n, 10)) do
    local p = r.pips[k]
    if not p then
      p = r:CreateTexture(nil, "ARTWORK")
      if blzPips then
        -- (the Blizzard look: the game's skull raid mark, not a red square)
        p:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        p:SetTexCoord(0.75, 1, 0.25, 0.5)
        p:SetWidth(11) p:SetHeight(11)
      else
        p:SetTexture(WHITE)
        p:SetWidth(6) p:SetHeight(6)
        p:SetVertexColor(0.86, 0.3, 0.26, 1)
      end
      r.pips[k] = p
    end
    if k <= math.min(n, 10) then
      p:ClearAllPoints()
      p:SetPoint("LEFT", r, "LEFT", x + (k - 1) * step, 0)
      p:Show()
    else
      p:Hide()
    end
  end
  return x + math.min(n, 10) * step
end

-- fill c with `items` (each { cells = { text, ... }, icon=, link=, alpha=, wipes= })
-- laid out by cols, from y `top`; returns the height used
local function fill(c, cols, items, top, x0)
  x0 = x0 or 0
  local used = 0
  for i, it in ipairs(items) do
    local r = row(c, (c.rowBase or 0) + i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", c, "TOPLEFT", 6 + x0, top - (i - 1) * ROW)
    r:SetWidth(it.width or (c.colW or 200))
    r.link, r.tip = it.link, it.tip
    for k, col in ipairs(cols) do
      local fs = cell(r, k)
      fs:ClearAllPoints()
      fs:SetPoint("LEFT", r, "LEFT", col.x, 0)
      fs:SetWidth(col.w or math.max(10, (it.width or c.colW or 200) - col.x - 6))
      fs:SetJustifyH(col.justify or "LEFT")
      fs:SetText(it.cells[k] or "")
      if UI.FitText then UI.FitText(fs) end
      fs:Show()
    end
    for k = table.getn(cols) + 1, table.getn(r.cells) do r.cells[k]:Hide() end
    if it.icon then
      r.icon:ClearAllPoints()
      r.icon:SetPoint("LEFT", r, "LEFT", it.iconX or 0, 0)
      r.icon:SetTexture(it.icon)
      r.icon:Show()
    else
      r.icon:Hide()
    end
    pips(r, it.pipX or 0, it.wipes or 0)
    r:SetAlpha(it.alpha or 1)
    r:Show()
    used = i * ROW
  end
  c.rowBase = (c.rowBase or 0) + table.getn(items)
  return used
end

local function hideRows(c, from)
  for k = from, table.getn(c.rows) do c.rows[k]:Hide() end
end

---------------------------------------------------------------------------
-- Build: the cards in a scrolling frame under the bar
---------------------------------------------------------------------------
function N:Build(p)
  local ov = CreateFrame("Frame", nil, p)
  ov:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -78)
  ov:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local sf = CreateFrame("ScrollFrame", K().uname("NightScroll"), ov)
  sf:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
  -- (room for the scroll bar on the right: the Blizzard look's is wider)
  local gut = UI.Blizz() and 26 or 12
  sf:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", -gut, 0)
  local body = CreateFrame("Frame", nil, sf)
  body:SetWidth(K().W - 28 - gut)
  body:SetHeight(400)
  sf:SetScrollChild(body)
  local bar = UI.ScrollBar(ov, function(v)
    ov.offset = v
    sf:SetVerticalScroll(v)
  end, 0, 0)
  ov.offset = 0
  local function scrollTo(v)
    local most = math.max(0, (body:GetHeight() or 0) - (sf:GetHeight() or 0))
    v = math.max(0, math.min(most, v))
    ov.offset = v
    UI.ScrollTo(sf, v)
    bar:Update(v, body:GetHeight() or 0, sf:GetHeight() or 0)
  end
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function() scrollTo((ov.offset or 0) - (arg1 or 0) * 40) end)
  ov.sf, ov.body, ov.bar, ov.scrollTo = sf, body, bar, scrollTo

  ov.tiles = {}
  for k = 1, 4 do ov.tiles[k] = tile(body) end
  ov.bosses = section(body, "Bosses")
  ov.ep = section(body, "EP Awards")
  ov.loot = section(body, "Loot")
  ov.stand = section(body, "Standings After Tonight")
  ov.none = K().text(body, "GameFontDisable", 0.6, 0.6, 0.6, "CENTER")
  ov.none:SetPoint("TOP", body, "TOP", 0, -60)
  ov.none:SetWidth(400)
  p.overview = ov
  return ov
end

---------------------------------------------------------------------------
-- Paint: one night
---------------------------------------------------------------------------
local function specText(spec)
  if not spec or spec == "" then return "" end
  local s = string.lower(spec)
  if string.find(s, "main") or s == "ms" then return "|cffffd100" .. spec .. "|r" end
  if string.find(s, "off") or s == "os" then return "|cff7fb2ff" .. spec .. "|r" end
  return "|cffb0b0b0" .. spec .. "|r"
end

local function rollHow(w)
  return (w.type == "SR" and "Soft-Res") or (w.type == "RAID" and "Raid Roll") or (w.type == "OS" and "Off Spec")
    or (w.type == "TM" and "Transmog") or "Main Spec"
end

function N:Paint(p, key)
  local ov = p.overview
  local I = sepgp_insights
  local d = I:Night(key)
  local body = ov.body
  local BW = body:GetWidth() or (K().W - 40)
  local GAP = 8
  for _, c in ipairs({ ov.bosses, ov.ep, ov.loot, ov.stand }) do c.rowBase = 0 end
  if d.empty then
    for _, t in ipairs(ov.tiles) do t:Hide() end
    for _, c in ipairs({ ov.bosses, ov.ep, ov.loot, ov.stand }) do c:Hide() end
    ov.none:SetText("Nothing in the EP/GP log for that night.")
    ov.none:Show()
    body:SetHeight(120)
    ov.scrollTo(0)
    return
  end
  ov.none:Hide()
  local ac = UI:Accent()

  -- the tiles
  local b = d.bosses
  local kills = b and table.getn(b.kills) or 0
  local tried = kills + (b and table.getn(b.unkilled) or 0)
  local gp = 0
  for _, l in ipairs(d.loot) do if not l.undone then gp = gp + (l.gp or 0) end end
  local gone = b and table.getn(b.gone) or 0
  local missed = d.missed and table.getn(d.missed) or 0
  local playerSub = gone > 0 and (gone .. " Left Early") or (missed > 0 and (missed .. " Missed On-Time EP")) or "Everyone Stayed"
  local tiles = {
    { "BOSSES", b and (kills .. " / " .. tried) or "-", b and (b.wipes > 0 and ("|cffe06a5a" .. b.wipes .. (b.wipes == 1 and " Wipe" or " Wipes") .. "|r") or "|cff7bd88fNo Wipes|r") or "No boss log" },
    { "EP PER RAIDER", "+" .. d.perRaider, d.awards .. (d.awards == 1 and " Award" or " Awards") },
    { "LOOT", tostring(table.getn(d.loot) + table.getn(d.rolled)), gp .. " GP" .. (table.getn(d.rolled) > 0 and ("  ·  " .. table.getn(d.rolled) .. " Rolled") or "") },
    { "PLAYERS", tostring(d.players), playerSub },
  }
  local tw = math.floor((BW - 3 * GAP) / 4)
  for k, t in ipairs(ov.tiles) do
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", body, "TOPLEFT", (k - 1) * (tw + GAP), 0)
    t:SetWidth(tw)
    t.edge:SetVertexColor(ac[1], ac[2], ac[3], 0.9)
    t.head:SetText(tiles[k][1])
    t.val:SetText(tiles[k][2])
    t.sub:SetText(tiles[k][3])
    if UI.FitText then UI.FitText(t.sub) end
    t:Show()
  end
  local y = -(52 + GAP)

  -- the bosses (left) and the EP awards (right)
  local half = math.floor((BW - GAP) / 2)
  local L, R = ov.bosses, ov.ep
  L.colW, R.colW = half - 12, half - 12
  local bItems = {}
  if b then
    for _, k in ipairs(b.kills) do
      table.insert(bItems, { cells = { grey(date("%H:%M", k.t)), k.boss, "", "|cff7bd88fKilled|r" },
        wipes = k.wipes, pipX = half - 150, tip = k.wipes > 0 and (k.wipes .. (k.wipes == 1 and " wipe" or " wipes") .. " before the kill") or "First try" })
    end
    for _, u in ipairs(b.unkilled) do
      table.insert(bItems, { cells = { grey(u.t and date("%H:%M", u.t) or "-"), "|cffd0a0a0" .. u.boss .. "|r", "", "|cffe06a5aNot Killed|r" },
        wipes = u.wipes, pipX = half - 150, tip = u.wipes .. (u.wipes == 1 and " wipe" or " wipes") })
    end
  end
  local bCols = { { x = 0, w = 38 }, { x = 44, w = half - 200 }, { x = half - 150, w = 1 }, { x = half - 80, w = 62, justify = "RIGHT" } }
  local lh
  if table.getn(bItems) > 0 then
    lh = fill(L, bCols, bItems, -32)
  else
    lh = fill(L, { { x = 0 } }, { { cells = { grey("No bosses logged that night.") } } }, -32)
  end
  hideRows(L, L.rowBase + 1)
  L.note:SetText(b and (kills .. " Killed") or "")
  if gone > 0 then
    local names = {}
    for _, n in ipairs(b.gone) do table.insert(names, who(n)) end
    L.foot:SetText(grey("Left early: ") .. table.concat(names, ", "))
    L.foot:Show()
  else
    L.foot:Hide()
  end

  local eItems = {}
  for _, e in ipairs(d.ep) do
    local amount = (e.ep >= 0 and "|cff7bd88f+" or "|cffe06a5a") .. e.ep .. " EP|r"
    if e.undone then amount = grey(e.ep .. " EP") end
    table.insert(eItems, { cells = { grey(date("%H:%M", e.t)), amount, e.reason .. (e.undone and grey("  (Undone)") or ""),
      e.who and who(e.who) or grey(e.raiders .. " Raiders") }, alpha = e.undone and 0.55 or 1 })
  end
  local eCols = { { x = 0, w = 38 }, { x = 44, w = 50 }, { x = 100, w = half - 200 }, { x = half - 100, w = 82, justify = "RIGHT" } }
  local rh
  if table.getn(eItems) > 0 then
    rh = fill(R, eCols, eItems, -32)
  else
    rh = fill(R, { { x = 0 } }, { { cells = { grey("No EP awarded that night.") } } }, -32)
  end
  hideRows(R, R.rowBase + 1)
  R.note:SetText(d.awards > 0 and ("Up to +" .. d.perRaider .. " EP") or "")
  if d.missed then
    if missed > 0 then
      local names = {}
      for _, n in ipairs(d.missed) do table.insert(names, who(n)) end
      R.foot:SetText(grey("Missed on-time EP: ") .. table.concat(names, ", "))
    else
      R.foot:SetText(grey("Missed on-time EP: ") .. "|cff7bd88fNobody|r")
    end
    R.foot:Show()
  else
    R.foot:Hide()
  end
  local footL, footR = L.foot:IsShown() and 18 or 0, R.foot:IsShown() and 18 or 0
  local h = 32 + math.max(lh + footL, rh + footR) + 10
  for _, c in ipairs({ L, R }) do
    c:ClearAllPoints()
    c:SetWidth(half) c:SetHeight(h)
  end
  L:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
  R:SetPoint("TOPLEFT", body, "TOPLEFT", half + GAP, y)
  L.foot:ClearAllPoints() L.foot:SetPoint("TOPLEFT", L, "TOPLEFT", 12, -32 - lh - 2) L.foot:SetWidth(half - 24) L.foot:SetHeight(16)
  R.foot:ClearAllPoints() R.foot:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -32 - rh - 2) R.foot:SetWidth(half - 24) R.foot:SetHeight(16)
  L:Show() R:Show()
  y = y - h - GAP

  -- the loot: icon, item, who, how, GP
  local C = ov.loot
  C.colW = BW - 12
  local lItems = {}
  for _, l in ipairs(d.loot) do
    table.insert(lItems, { cells = { grey(date("%H:%M", l.t)), l.item or l.what, who(l.who), specText(l.spec) .. (l.reason and grey("  " .. l.reason) or ""),
      (l.undone and grey(l.gp .. " GP  (Undone)") or ("|cffffd100" .. l.gp .. " GP|r")) },
      icon = l.item and itemIcon(l.item) or nil, iconX = 44, link = l.item, alpha = l.undone and 0.55 or 1 })
  end
  for _, hst in ipairs(d.rolled) do
    local names, how = {}, nil
    for _, w in ipairs(hst.winners or {}) do
      table.insert(names, who(w.name))
      how = how or (rollHow(w) .. ((w.roll and w.type ~= "RAID") and (" " .. w.roll) or ""))
    end
    table.insert(lItems, { cells = { grey(date("%H:%M", hst.t)), hst.link, table.concat(names, ", "), "|cffb0b0b0" .. (how or "Rolled") .. "|r", grey("Rolled") },
      icon = itemIcon(hst.link), iconX = 44, link = hst.link })
  end
  local wide = BW - 12
  local lCols = { { x = 0, w = 38 }, { x = 64, w = math.floor(wide * 0.42) }, { x = 70 + math.floor(wide * 0.42), w = 110 },
    { x = 186 + math.floor(wide * 0.42), w = wide - 186 - math.floor(wide * 0.42) - 96 }, { x = wide - 90, w = 80, justify = "RIGHT" } }
  local ch
  if table.getn(lItems) > 0 then
    ch = fill(C, lCols, lItems, -32)
  else
    ch = fill(C, { { x = 0 } }, { { cells = { grey("No loot that night.") } } }, -32)
  end
  hideRows(C, C.rowBase + 1)
  C.note:SetText(gp > 0 and (gp .. " GP Charged") or "")
  C.foot:Hide()
  C:ClearAllPoints()
  C:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
  C:SetWidth(BW) C:SetHeight(32 + ch + 10)
  C:Show()
  y = y - (32 + ch + 10) - GAP

  -- the standings (the latest night): two columns side by side
  local S = ov.stand
  if d.standings and table.getn(d.standings) > 0 then
    local rows = d.standings
    local n = table.getn(rows)
    local per = math.ceil(n / 2)
    local cw = math.floor((BW - 12 - 16) / 2)
    S.colW = cw
    local sCols = { { x = 0, w = 20, justify = "RIGHT" }, { x = 26, w = cw - 26 - 196 }, { x = cw - 166, w = 44, justify = "RIGHT" },
      { x = cw - 118, w = 44, justify = "RIGHT" }, { x = cw - 70, w = 32, justify = "RIGHT" }, { x = cw - 36, w = 32, justify = "RIGHT" } }
    local function items(from, to)
      local out = {}
      for i = from, to do
        local r = rows[i]
        if r then
          local move = r.place0 - r.place
          local mv = (move > 0 and ("|cff7bd88f+" .. move .. "|r")) or (move < 0 and ("|cffe06a5a" .. move .. "|r")) or grey("=")
          table.insert(out, { width = cw, cells = { grey(r.place .. "."), who(r.name), "|cffffd100" .. string.format("%.2f", r.pr) .. "|r", mv,
            "|cff7bd88f+" .. (r.got.ep or 0) .. "|r", (r.got.gp or 0) > 0 and ("|cffe8a050+" .. r.got.gp .. "|r") or grey("0") },
            tip = string.format("PR %.2f, was %.2f (place %d, was %d)\n+%d EP, +%d GP tonight", r.pr, r.pr0, r.place, r.place0, r.got.ep or 0, r.got.gp or 0) })
        end
      end
      return out
    end
    local h1 = fill(S, sCols, items(1, per), -48, 0)
    fill(S, sCols, items(per + 1, n), -48, cw + 16)
    hideRows(S, S.rowBase + 1)
    -- the column titles, once per side
    if not S.heads then
      S.heads = {}
      for k = 1, 2 do
        local hrow = {}
        for j, t in ipairs({ "", "Player", "PR", "Move", "EP", "GP" }) do
          local fs = UI.AccentText(K().text(S, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
          fs:SetText(t) fs:SetHeight(14)
          hrow[j] = fs
        end
        S.heads[k] = hrow
      end
    end
    for k = 1, 2 do
      for j, fs in ipairs(S.heads[k]) do
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", S, "TOPLEFT", 6 + (k - 1) * (cw + 16) + sCols[j].x, -32)
        fs:SetWidth(sCols[j].w or 40)
        fs:SetJustifyH(sCols[j].justify or "LEFT")
        fs:Show()
      end
    end
    S.note:SetText(n .. " Players")
    S:ClearAllPoints()
    S:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    S:SetWidth(BW) S:SetHeight(48 + h1 + 10)
    S:Show()
    y = y - (48 + h1 + 10)
  else
    S:Hide()
  end
  body:SetHeight(-y + 4)
  ov.scrollTo(0)
end

-- GLOBALS: sepgp, sepgp_ui, sepgp_anim, sepgp_insights, sepgp_nightui, GameTooltip, GetItemInfo
-- GLOBALS: IsShiftKeyDown, ChatFrameEditBox
