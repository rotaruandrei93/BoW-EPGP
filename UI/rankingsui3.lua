-- rankingsui3.lua
-- The Rankings page's third part (rankingsui2.lua hands over to it):
--   * Tanks: a 30-day board of the guild's tanks, by the share of the
--     bosses' swings they avoided (miss, dodge, parry), with blocks, crits
--     taken, damage taken a second and deaths; and the tanks of one raid,
--     boss by boss
--   * a class filter on the 30-day boards
--   * the consumes check (officers): who went without the consumables asked
--     for, and EP for those who had them all
-- Tanks are found in Chronicle's log by the guild's bot: whoever took a
-- quarter or more of a boss's melee swings (chronicle.lua: CH:Tanks).
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local CH = sepgp_chronicle
local RK = sepgp_rankkit
local text, button, card = K.text, K.button, K.card

local R3 = {}
sepgp_rank3 = R3

local W = RK.W
local MINI_H = 54

local function vis(o, on) if on then o:Show() else o:Hide() end end
local function pct(x) return math.floor((x or 0) * 100 + 0.5) .. "%" end

local CLASSES = { "Druid", "Hunter", "Mage", "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior" }

---------------------------------------------------------------------------
-- The class filter (the 30-day boards)
---------------------------------------------------------------------------
-- items whose row isn't of the class picked are taken out (in place)
function R3:Filter(p, items)
  local want = p.classFilter
  if not want then return items end
  for k = table.getn(items), 1, -1 do
    local it = items[k]
    if (it.row and it.row.class or it.class) ~= want then table.remove(items, k) end
  end
  return items
end

---------------------------------------------------------------------------
-- Tanks
---------------------------------------------------------------------------
local TK_ROWS = 14 + math.floor(RK.GROW / 18)
-- (the last column ends 20 short of the card's edge: room for the scroll bar)
local TK_COLS = { { "Boss", 8, 124, "LEFT" }, { "Tank", 136, 90, "LEFT" }, { "Score", 228, 40, "RIGHT" },
  { "Avoided", 272, 48, "RIGHT" }, { "TPS", 322, 44, "RIGHT" }, { "DTPS", 370, 46, "RIGHT" } }

local function tipLines(b)
  if not b.tip then return end
  GameTooltip:SetOwner(b, "ANCHOR_CURSOR")
  for k, l in ipairs(b.tip) do
    if k == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
  end
  GameTooltip:Show()
end

local function tankCards(p)
  local L = card(p, "Tanks  ·  30 days  ·  boss swings avoided")
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -58)
  L:SetWidth(RK.LEFT_W) L:SetHeight(310 + RK.GROW)
  -- the best 3 on a podium, like Damage and Healing; the rest under it
  p.tkPodium = RK.podium(L)
  -- under the podium: the rest of the tanks, then (where there's room) the
  -- raid's top damage and top healer, like the other views' card
  local H = 310 + RK.GROW
  local room = H - 250 - (MINI_H + 10) - 4
  L.stripFits = room >= RK.ROW
  L.rows = RK.barList(L, RK.LEFT_W - 10, L.stripFits and math.floor(room / RK.ROW) or (3 + RK.MORE), -250)
  L.strip = {}
  local half = math.floor((RK.LEFT_W - 20 - 6) / 2)
  for k, kind in ipairs({ "dps", "hps" }) do
    local c = CreateFrame("Frame", nil, L)
    c:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", 10 + (k - 1) * (half + 6), 10)
    c:SetWidth(half) c:SetHeight(MINI_H)
    K.flat(c, 0.08, 0.08, 0.09, 0.95, 0.22, 0.22, 0.24)
    c.icon = RK.iconBox(c, 28)
    c.icon.frame:SetPoint("LEFT", c, "LEFT", 9, 0)
    c.head = UI.AccentText(text(c, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    c.head:SetPoint("TOPLEFT", c, "TOPLEFT", 46, -7)
    c.head:SetWidth(half - 52)
    c.name = text(c, "GameFontHighlight", 1, 1, 1, "LEFT")
    c.name:SetPoint("TOPLEFT", c.head, "BOTTOMLEFT", 0, -2)
    c.name:SetWidth(half - 52)
    -- three lines, each the card's whole width: the head, the name, the number
    c.value = text(c, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT")
    c.value:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
    c.value:SetWidth(half - 52)
    c.kind = kind
    c:Hide()
    L.strip[k] = c
  end
  local function restTo(v)
    local most = math.max(0, table.getn(p.tkItems or {}) - 3 - table.getn(L.rows))
    p.tkRest = math.max(0, math.min(most, v))
    R3:PaintRest(p)
  end
  L.bar = UI.ScrollBar(L, restTo, -250)
  L:EnableMouseWheel(true)
  L:SetScript("OnMouseWheel", function() restTo((p.tkRest or 0) - arg1) end)
  L.none = text(L, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  L.none:SetPoint("CENTER", L, "CENTER", 0, 0)
  L.none:SetWidth(RK.LEFT_W - 30)
  -- on You: your own tanking over 30 days, in place of the guild's board
  local Y = CreateFrame("Frame", nil, L)
  Y:SetPoint("TOPLEFT", L, "TOPLEFT", 0, -30)
  Y:SetPoint("BOTTOMRIGHT", L, "BOTTOMRIGHT", 0, 0)
  Y.big = text(Y, "GameFontNormalHuge", 1, 1, 1, "LEFT")
  if Y.big.SetFont then Y.big:SetFont("Fonts\\FRIZQT__.TTF", 40, "OUTLINE") end
  Y.big:SetPoint("TOPLEFT", Y, "TOPLEFT", 14, -6)
  Y.sub = text(Y, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
  Y.sub:SetPoint("TOPLEFT", Y, "TOPLEFT", 14, -54)
  Y.sub:SetWidth(RK.LEFT_W - 28)
  Y.lines = {}
  for i = 1, 6 do
    local k = text(Y, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    k:SetPoint("TOPLEFT", Y, "TOPLEFT", 14, -88 - (i - 1) * 22)
    k:SetWidth(150)
    local v = text(Y, "GameFontHighlightSmall", 1, 1, 1, "RIGHT")
    v:SetPoint("TOPRIGHT", Y, "TOPRIGHT", -14, -88 - (i - 1) * 22)
    v:SetWidth(120)
    Y.lines[i] = { k = k, v = v }
  end
  Y:Hide()
  L.you = Y
  p.tLeft = L
  local R = card(p, "Tanks")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", RK.LEFT_W + 8, -58)
  R:SetWidth(RK.RIGHT_W) R:SetHeight(310 + RK.GROW)
  R.heads = {}
  for k, c in ipairs(TK_COLS) do
    local t = UI.AccentText(text(R, "GameFontNormalSmall", 1, 0.72, 0.3, c[4]))
    t:SetPoint("TOPLEFT", R, "TOPLEFT", c[2], -34)
    t:SetWidth(c[3]) t:SetHeight(14)
    t:SetText(c[1])
    R.heads[k] = t
  end
  R.rows = {}
  for i = 1, TK_ROWS do
    local r = CreateFrame("Button", nil, R)
    r:SetPoint("TOPLEFT", R, "TOPLEFT", 0, -52 - (i - 1) * 18)
    r:SetWidth(RK.RIGHT_W) r:SetHeight(17)
    r.hl = RK.tex(r, "BACKGROUND", 1, 1, 1, math.mod(i, 2) == 0 and 0.025 or 0)
    r.hl:SetAllPoints(r)
    r.cells = {}
    for k, c in ipairs(TK_COLS) do
      local t = text(r, "GameFontHighlightSmall", k == 1 and 1 or 0.93, k == 1 and 0.86 or 0.93, k == 1 and 0.5 or 0.93, c[4])
      t:SetPoint("LEFT", r, "LEFT", c[2], 0)
      t:SetWidth(c[3]) t:SetHeight(14)
      t.sepgpTruncates = true
      r.cells[k] = t
    end
    r:SetScript("OnClick", function() if this.go then this.go() end end)
    r:SetScript("OnEnter", function() this.hl:SetVertexColor(1, 1, 1, 0.07) tipLines(this) end)
    r:SetScript("OnLeave", function()
      this.hl:SetVertexColor(1, 1, 1, math.mod(this.n or 1, 2) == 0 and 0.025 or 0)
      GameTooltip:Hide()
    end)
    r.n = i
    R.rows[i] = r
  end
  R.none = text(R, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  R.none:SetPoint("CENTER", R, "CENTER", 0, -10)
  R.none:SetWidth(RK.RIGHT_W - 40)
  local function tkTo(v)
    local most = math.max(0, (p.tkCount or 0) - TK_ROWS)
    p.tkOffset = math.max(0, math.min(most, v))
    R3:PaintTanks(p)
  end
  R.bar = UI.ScrollBar(R, tkTo, -52)
  R:EnableMouseWheel(true)
  R:SetScript("OnMouseWheel", function() tkTo((p.tkOffset or 0) - arg1 * 3) end)
  p.tRight = R
end

-- the score's parts, in its own groups: "threat 22/30 ..."
local PART_GROUPS = { { "Threat", { "rank", "lead", "pulls" } }, { "Damage per hit", { "hit" } },
  { "Raid safety", { "cleaves" } }, { "Mitigation", { "mitig", "crits" } }, { "Debuffs", { "debuffs" } } }
local function partsLine(parts)
  if not parts then return nil end
  local out = {}
  for _, g in ipairs(PART_GROUPS) do
    local got, of = 0, 0
    for _, k in ipairs(g[2]) do
      local w = CH.TANK_WEIGHTS[k] or 0
      got, of = got + (parts[k] or 0.5) * w, of + w
    end
    table.insert(out, g[1] .. " " .. math.floor(got + 0.5) .. "/" .. of)
  end
  -- deaths shrink the whole score
  local lived = parts.deaths or 1
  if lived < 0.995 then table.insert(out, "|cffff6666Died: x" .. string.format("%.2f", lived) .. "|cff999999") end
  return "|cff999999" .. table.concat(out, "  ·  ") .. "|r"
end

-- the tip for a tank: on one boss (t; e: its score entry) or over 30 days (row)
local function tankTip(name, t, extra, e)
  local score = e and e.score or t.score
  local tip = { name }
  if score then
    local role = e and (e.role == "off" and "Off-tank" or "Main tank")
    table.insert(tip, "|cff" .. CH.hex(score) .. "Tank score " .. score .. "|r" .. (t.style and ("  ·  " .. t.style) or "") ..
      (role and ("  ·  " .. role) or ""))
    table.insert(tip, partsLine(e and e.parts or t.parts))
  end
  local rank = e and e.v and e.v.rank
  if rank then
    table.insert(tip, "Chronicle's rank: |cff" .. CH.hex(rank) .. rank .. "|r (their damage, against everyone of their spec on the server)")
  end
  if t.tps then table.insert(tip, "Threat: about " .. t.tps .. " a second (an estimate from the log)") end
  local m = e and e.live
  if m then
    table.insert(tip, "|cff66ccffLive threat (from the server): " .. m.tps .. " a second" ..
      (m.lead and string.format(", %d%% of the top other's", math.floor(m.lead * 100 + 0.5)) or "") ..
      "  ·  others took the boss " .. m.pulls .. "x|r")
  end
  table.insert(tip, string.format("Avoided %s of %d boss swings (miss, dodge, parry)", pct(t.avoid), t.swings))
  table.insert(tip, string.format("Blocked: %d  ·  crits taken: %d", t.blocked, t.crits))
  local hit = e and e.v and e.v.hit or t.hit
  table.insert(tip, string.format("Damage taken: %d a second", t.dtps) ..
    (hit and ("  ·  " .. hit .. " per hit that landed") or ""))
  if not e and t.avg and t.avg ~= t.score then
    table.insert(tip, string.format("|cff999999Average %d over %d fight%s (few fights lean toward 50)|r",
      t.avg, t.n, t.n == 1 and "" or "s"))
  end
  local b = e and e.boss
  if b and m then
    table.insert(tip, string.format("The raid: %d frontal hits on others (cleaves)", b.cl or 0))
  elseif b and (b.pu or b.cl) then
    table.insert(tip, string.format("The raid: %d boss swings on others (aggro lost)  ·  %d frontal hits (cleaves)", b.pu or 0, b.cl or 0))
  end
  local db = b and b.db
  if db then
    local _, _, a, ap, sp = string.find(db, "^(%d+):(%d+):(%d+)$")
    if a then
      table.insert(tip, string.format("The boss's debuffs: Sunder Armor (5) %s%%  ·  attack power %s%%  ·  attack speed %s%% of the fight", a, ap, sp))
    end
  end
  if (t.deaths or 0) > 0 then
    table.insert(tip, "|cffff6666Deaths: " .. t.deaths .. (e and e.died and string.format(" (first at %d:%02d)", math.floor(e.died / 60), math.mod(e.died, 60)) or "") .. "|r")
  end
  for _, l in ipairs(extra or {}) do table.insert(tip, l) end
  local out = {}
  for _, l in ipairs(tip) do if l then table.insert(out, l) end end
  return out
end

-- You: your own numbers from the 30-day board (rows: all of it, unfiltered)
function R3:PaintYou(p, rows, grow)
  local L, Y = p.tLeft, p.tLeft.you
  local me = UnitName("player")
  local mine, place
  for i, r in ipairs(rows) do if r.name == me then mine, place = r, i end end
  L.title:SetText("You  ·  " .. CH.BOARD_DAYS .. " Days")
  if not mine then
    Y:Hide()
    L.none:SetText("You aren't on the tanks' board: tanking " .. CH.TANK_MIN .. " boss kills in the last "
      .. CH.BOARD_DAYS .. " days puts you there.")
    L.none:Show()
    return
  end
  L.none:Hide()
  -- the score counts up, its colour climbing through the score colours
  local score = mine.score
  local function bigAt(o, q)
    local n = math.floor(score * q + 0.5)
    o:SetText("|cff" .. CH.hex(n) .. n .. "|r")
  end
  if grow then RK.play(Y.big, "count", 0.1, 1.1, bigAt) else RK.settle(Y.big, "count", bigAt) end
  Y.sub:SetText("Tank score  ·  " .. RK.ord(place) .. " of " .. table.getn(rows) .. " tanks" ..
    (mine.style and ("  ·  " .. RK.ord(mine.stylePlace) .. " of " .. mine.styleOf .. " " .. mine.style) or ""))
  local lines = {
    { "Threat", mine.tps and ("about " .. mine.tps .. " a second") or "-" },
    { "Avoided or blocked", pct((mine.avoided + mine.blocked) / math.max(1, mine.swings)) },
    { "Damage taken", mine.dtps .. " a second" .. (mine.hit and ("  ·  " .. mine.hit .. " a hit") or "") },
    { "Boss kills tanked", mine.n },
    { "Deaths", (mine.deaths or 0) > 0 and ("|cffff6666" .. mine.deaths .. "|r") or "0" },
  }
  local best = mine.bestRaid and CH:Raid(mine.bestRaid)
  local bb = best and best.b[mine.bestBoss]
  if bb then table.insert(lines, { "Best fight", bb.n .. "  ·  score " .. mine.bestScore }) end
  -- the lines fade in one after another
  local function lineAt(o, q) o.k:SetAlpha(q) o.v:SetAlpha(q) end
  for i, l in ipairs(Y.lines) do
    local e = lines[i]
    l.k:SetText(e and e[1] or "") l.v:SetText(e and tostring(e[2]) or "")
    if grow then RK.play(l, "in", 0.2 + (i - 1) * 0.07, 0.4, lineAt) else RK.settle(l, "in", lineAt) end
  end
  Y:Show()
end

-- the tanks after the podium's 3 (4th, 5th, ...), scrolled by p.tkRest
function R3:PaintRest(p, grow)
  local L, items = p.tLeft, p.tkItems or {}
  local off = 3 + (p.tkRest or 0)
  RK.paintRows(L.rows, items, off, grow)
  L.bar:Update(p.tkRest or 0, math.max(0, table.getn(items) - 3), table.getn(L.rows))
end

-- open a fight from the tanks: a boss (bi from 1), the trash (0), or a
-- wipe (bi its details number, above CH.ATTEMPT_B)
function R3.Open(p, rid, bi)
  local raid = CH:Raid(rid)
  if raid and bi and bi > CH.ATTEMPT_B then
    local v = CH:Picked(raid, bi)
    p:Go(rid, v.boss, "dps")
    if not v.boss then p.wipeK = v.k end
    p.attempt = v.m
    p:Refresh()
  elseif bi == 0 then
    p:Go(rid, nil, "dps")
    p.scope = "trash"
    p:Refresh()
  else
    p:Go(rid, bi, "dps")
  end
end

function R3:PaintTanks(p, grow)
  local raid = CH:Raid(p.raidId)
  p.raidDrop:SetLabel(RK.raidLabel(raid))
  -- the 30-day board; Last raids: that raid's tanks
  local L = p.tLeft
  local perRaid = p.view == "raids" and p.shown ~= "youtanks" and raid
  -- all the bosses, the bosses and trash, or the trash (its fights together);
  -- with the wipes; or one boss (its kill, its wipes, one pull)
  local scope, wipes, pick
  if perRaid then scope, wipes, pick = RK.tankPick(p, raid) end
  local pickName = pick and string.gsub(pick, "#%d+$", "")
  local SCOPE = { all = "Bosses + Trash", trash = "Trash" }
  local shown = pickName or SCOPE[scope or ""] or "Bosses"
  if perRaid then p.bossDrop:SetLabel(shown) end
  local _, _, pickM = string.find(pick or "", "#(%d+)$")
  pickM = tonumber(pickM)
  local what = (pickM and pickM > 0 and ("Wipe " .. pickM)) or (pickM == 0 and "Kill") or (pick and wipes and "All Pulls")
    or (wipes and "+ Wipes") or nil
  if what then shown = shown .. (string.sub(what, 1, 1) == "+" and " " or "  ·  ") .. what end
  local rows = perRaid and CH:TankBoard(nil, raid, scope, wipes, pick) or CH:TankBoard()
  local most = rows[1] and rows[1].score or 1
  local items = {}
  for _, r in ipairs(rows) do
    local place = r.style and (RK.ord(r.stylePlace) .. " of " .. r.styleOf .. " " .. r.style .. " tanks") or nil
    table.insert(items, { name = r.name, class = r.class, row = r, share = r.score / math.max(1, most),
      label = tostring(r.score), noScore = true,
      tip = tankTip(r.name, r, { (scope == "trash" and "The trash, all its fights together"
          or scope == "all" and (r.n .. " tanked: the bosses, the trash as one")
          or wipes and (r.n .. " pulls tanked, kills and wipes")
          or pick and (r.n == 1 and "1 pull tanked" or (r.n .. " pulls tanked"))
          or (r.n .. " boss kills tanked")) .. (place and ("  ·  " .. place) or "")
        .. (perRaid and "  ·  this raid" or ""),
        "|cff999999Click: open their best fight|r" }),
      go = r.bestRaid and function() R3.Open(p, r.bestRaid, r.bestBoss) end or nil })
  end
  self:Filter(p, items)
  -- the podium: their threat a second (or, from an older bot, the share
  -- avoided), the score on its chip
  local top = {}
  for i = 1, 3 do
    local it = items[i]
    if it then
      local r = it.row
      top[i] = { name = it.name, class = it.class, score = r.score,
        value = r.tps or math.floor((r.avoid or 0) * 100 + 0.5) }
    end
  end
  local mine = p.shown == "youtanks"
  RK.paintPodium(p.tkPodium, mine and {} or top, (rows[1] and rows[1].tps) and "TPS" or "%", grow)
  -- the raid's (or the 30 days') top damage and top healer
  for _, c in ipairs(L.strip) do
    local best
    if not mine and L.stripFits then
      if perRaid then best = (CH:PickedRows(raid, RK.pickedB(p, raid), c.kind) or {})[1] else best = CH:Board(c.kind)[1] end
    end
    if best then
      c.icon:SetTexture(RK.classIcon(best.class))
      c.head:SetText(c.kind == "hps" and "TOP HEALER" or "TOP DAMAGE")
      c.value:SetText(best.value .. " " .. RK.METRIC[c.kind])
      c.name:SetText(K.classText(best.name, best.class))
      c:Show()
    else
      c:Hide()
    end
  end
  p.tkItems = mine and {} or items
  p.tkRest = 0
  self:PaintRest(p, grow)
  if mine then
    self:PaintYou(p, rows, grow)
  else
    L.you:Hide()
    -- (kept inside its own panel: the right one's title starts just past it)
    L.title:SetText(perRaid and ("Tanks  ·  " .. RK.shortName(raid.n) .. ((pick or scope or wipes) and ("  ·  " .. shown) or ""))
      or ("Tanks  ·  " .. CH.BOARD_DAYS .. " Days  ·  Tank Score"))
    L.title:SetWidth(RK.LEFT_W - 24) L.title:SetHeight(16)
    UI.FitText(L.title)
  end
  if mine then
    -- (PaintYou says when there's nothing)
  elseif table.getn(items) == 0 then
    L.none:SetText(p.classFilter and ("No " .. p.classFilter .. " tanks on the board.")
      or perRaid and "Nobody's tanking was read in this raid."
      or ("Nobody yet: tanking " .. CH.TANK_MIN .. " boss kills in the last " .. CH.BOARD_DAYS .. " days puts you here."))
    L.none:Show()
  else
    L.none:Hide()
  end
  local R = p.tRight
  local list, any = {}, false
  mine = p.shown == "youtanks"
  if mine then
    -- yours: every boss you tanked in the last 30 days, newest raid first
    local me = UnitName("player")
    R.title:SetText("Your Tanking  ·  " .. CH.BOARD_DAYS .. " Days")
    R.heads[2]:SetText("Raid")
    local cut = time() - CH.BOARD_DAYS * 86400
    for _, r in ipairs(CH:Raids()) do
      if (r.t or 0) >= cut then
        for bi, b in ipairs(r.b) do
          if b.tk and b.tk ~= "" then any = true end
          for _, t in ipairs(CH:Tanks(r, b)) do
            if t.name == me then
              table.insert(list, { boss = b.n, who = RK.shortName(r.n) .. "  ·  " .. date("%a %d %b", r.t), t = t, bi = bi, bossName = b.n, raid = r })
            end
          end
        end
      end
    end
  elseif p.view == "guild" then
    -- the guild's last 30 days, boss by boss: the best 3 tankings of each
    R.title:SetText("Tanks  ·  " .. CH.BOARD_DAYS .. " Days  ·  Best on Each Boss")
    R.heads[2]:SetText("Tank")
    local groups, order = {}, {}
    for _, e in ipairs(CH:TankEntries()) do
      if e.boss.tk and e.boss.tk ~= "" then any = true end
      if not e.trash and not e.wipe and (not p.classFilter or e.t.class == p.classFilter) then
        local g = groups[e.boss.n]
        if not g then g = {} groups[e.boss.n] = g table.insert(order, e.boss.n) end
        table.insert(g, e)
      end
    end
    for _, bn in ipairs(order) do
      local g = groups[bn]
      table.sort(g, function(x, y) return (x.score or 0) > (y.score or 0) end)
      for k = 1, math.min(3, table.getn(g)) do
        local e = g[k]
        table.insert(list, { boss = k == 1 and bn or "", t = e.t, bi = e.bi, bossName = bn, raid = e.raid,
          when = RK.shortName(e.raid.n) .. "  ·  " .. date("%a %d %b", e.raid.t) })
      end
    end
  else
    -- the raid's tanks, boss by boss
    R.title:SetText("Tanks  ·  " .. (raid and raid.n or ""))
    R.heads[2]:SetText("Tank")
    -- (each wipe after its boss's kill; a boss never killed after the kills)
    local fights, wiped = {}, {}
    for _, f in ipairs(CH:WipeFights(raid)) do
      wiped[f.n] = wiped[f.n] or {}
      table.insert(wiped[f.n], f)
    end
    local function fits(b)
      if b.trash then return scope and not pick end
      if pick then
        if b.n ~= pickName then return false end
        if pickM then return (pickM == 0 and not b.wipe) or (pickM > 0 and b.wipe == pickM) end
        return not b.wipe or wipes
      end
      if b.wipe then return wipes and scope ~= "trash" end
      return scope ~= "trash"
    end
    local killed = {}
    for bi, b in ipairs(raid and raid.b or {}) do
      killed[b.n] = true
      table.insert(fights, { bi, b })
      for _, f in ipairs(wiped[b.n] or {}) do table.insert(fights, { f.bi, f }) end
    end
    for _, w in ipairs(raid and raid.wp or {}) do
      if not killed[w.n] then
        killed[w.n] = true
        for _, f in ipairs(wiped[w.n] or {}) do table.insert(fights, { f.bi, f }) end
      end
    end
    local tb = CH:TrashBoss(raid)
    if tb then table.insert(fights, { 0, tb }) end
    local kills, lastName = {}, nil
    for _, b in ipairs(raid and raid.b or {}) do kills[b.n] = true end
    for _, f in ipairs(fights) do
      local bi, b = f[1], f[2]
      if fits(b) then
        if b.tk and b.tk ~= "" then any = true end
        local tanks = CH:Tanks(raid, b)
        -- (a wipe follows its boss's kill: "Wipe 2 · 1:00"; a boss never
        -- killed is named on its first)
        local label = b.n
        if b.wipe then
          label = "Wipe " .. b.wipe .. "  ·  " .. RK.mmss(b.s)
          if not kills[b.n] and b.n ~= lastName then label = b.n .. "  ·  Wipe " .. b.wipe end
        end
        lastName = b.n
        for k, t in ipairs(tanks) do
          table.insert(list, { boss = k == 1 and label or "", t = t, bi = bi, bossName = label, raid = raid })
        end
      end
    end
  end
  p.tkCount = table.getn(list)
  -- (scrolled down a longer list, another raid or view: back within this one)
  local off = math.max(0, math.min(p.tkOffset or 0, p.tkCount - TK_ROWS))
  local key = mine and "you" or p.view == "guild" and ("guild" .. (p.classFilter or "")) or (raid and raid.id or "")
  if p.tkKey ~= key then off = 0 end
  p.tkKey = key
  p.tkOffset = off
  if p.tRight.bar then p.tRight.bar:Update(off, p.tkCount or 0, TK_ROWS) end
  for i, r in ipairs(R.rows) do
    local e = list[i + off]
    if not e then r:Hide() else
      r:Show()
      local t = e.t
      r.cells[1]:SetText(e.boss)
      r.cells[2]:SetText(e.who or K.classText(t.name, t.class))
      local score, se = CH:TankScore(e.raid, e.bi, t.name)
      if score then
        local cr, cg, cb = CH.color(score)
        r.cells[3]:SetText(score) r.cells[3]:SetTextColor(cr, cg, cb)
      else
        r.cells[3]:SetText("-") r.cells[3]:SetTextColor(0.5, 0.5, 0.5)
      end
      r.cells[4]:SetText(pct(t.avoid))
      r.cells[5]:SetText(t.tps or "-")
      r.cells[6]:SetText(t.dtps)
      r.tip = tankTip(t.name .. "  ·  " .. e.bossName, t, e.when and { e.when, "|cff999999Click: open the fight|r" } or { "|cff999999Click: open the fight|r" }, se)
      local bi, rid = e.bi, e.raid.id
      r.go = function() R3.Open(p, rid, bi) end
    end
  end
  if p.tkCount == 0 then
    R.none:SetText(mine and (any and "You haven't tanked a boss in the last " .. CH.BOARD_DAYS .. " days."
        or "The tanks come from the guild's bot, WrynnPost: these raids came before it read them.")
      or p.view == "guild" and (p.classFilter and ("No " .. p.classFilter .. " tanks in the last " .. CH.BOARD_DAYS .. " days.")
        or ("No boss tanking read in the last " .. CH.BOARD_DAYS .. " days."))
      or any and "No tanks found in this raid." or
      "WrynnPost hasn't read this raid's tanks yet. It reads them again on its next update, and they show up here.")
    R.none:Show()
  else
    R.none:Hide()
  end
end

---------------------------------------------------------------------------
-- The consumes check (officers)
---------------------------------------------------------------------------
local function need()
  local d = CH:DB()
  d.need = d.need or { elixir = true, food = true }
  return d.need
end

local function guildSet()
  local out = {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
    local n = GetGuildRosterInfo(i)
    if n then out[n] = true end
  end
  return out
end

local function checkPopup(p)
  if p.cpop then return p.cpop end
  local f = CreateFrame("Frame", nil, p)
  f:SetFrameStrata("DIALOG")
  f:SetWidth(520) f:SetHeight(260)
  f:SetPoint("CENTER", p, "CENTER", 0, 20)
  K.flat(f, 0.06, 0.055, 0.05, 0.98, 0.45, 0.37, 0.2)
  f:EnableMouse(true)
  f.title = text(f, "GameFontNormal", 1, 0.82, 0, "LEFT")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  f.close = K.closeButton and K.closeButton(f, function() f:Hide() end)
  if f.close then f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6) end
  f.ask = UI.AccentText(text(f, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  f.ask:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
  f.ask:SetText("Needed:")
  f.checks = {}
  local x = 70
  for _, g in ipairs(CH.CONSUME_GROUPS) do
    local key = g.key
    local c = K.checkbox(f, g.label, function(_, on)
      need()[key] = on or nil
      f.armed = nil
      R3:ShowConsumeCheck(p)
    end)
    c:SetPoint("TOPLEFT", f, "TOPLEFT", x, -29)
    f.checks[key] = c
    x = x + 34 + string.len(g.label) * 6
  end
  f.body = text(f, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -58)
  f.body:SetWidth(496)
  f.epLabel = UI.AccentText(text(f, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  f.epLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 16)
  f.epLabel:SetText("EP for those with all of it:")
  f.ep = K.editbox(f, 50, function() f.armed = nil R3:PaintGive(f) end)
  f.ep:SetPoint("LEFT", f.epLabel, "RIGHT", 8, 0)
  f.give = button(f, "Give EP", function() R3:Give(p) end)
  f.give:SetPoint("LEFT", f.ep, "RIGHT", 8, 0)
  f:Hide()
  p.cpop = f
  return f
end

function R3:PaintGive(f)
  local n = table.getn(f.passed or {})
  local ep = tonumber(f.ep:GetText() or "")
  if f.armed then f.give:SetLabel("Confirm: " .. (ep or 0) .. " EP to " .. n)
  else f.give:SetLabel("Give EP") end
end

-- the popup: the groups asked for, who went without, EP for the rest
function R3:ShowConsumeCheck(p)
  local raid = CH:Raid(p.raidId)
  if not raid then return end
  local f = checkPopup(p)
  local want = need()
  for key, c in pairs(f.checks) do c:SetChecked(want[key] and true or false) end
  f.title:SetText("Consumes check  ·  " .. RK.raidLabel(raid))
  local rows = CH:ConsumeCheck(raid, want)
  local guild = guildSet()
  local lines, passed, short = {}, {}, {}
  if not rows then
    CH:AskDetails(raid, 0)
    table.insert(lines, "The consumables aren't here yet: they come from the guild's bot, WrynnPost.")
  else
    for _, r in ipairs(rows) do
      if table.getn(r.missing) > 0 then
        table.insert(short, K.classText(r.name, r.class) .. " |cff999999(no " .. string.lower(table.concat(r.missing, ", ")) .. ")|r")
      elseif guild[r.name] then
        table.insert(passed, r.name)
      end
    end
    if not next(want) then
      table.insert(lines, "Tick what everyone should have used.")
    else
      table.insert(lines, "|cffffd100Went without (" .. table.getn(short) .. "):|r " ..
        (table.getn(short) > 0 and table.concat(short, ", ") or "|cff66dd66nobody|r"))
      table.insert(lines, "")
      table.insert(lines, "|cffffd100Had it all (" .. table.getn(passed) .. "):|r " ..
        (table.getn(passed) > 0 and table.concat(passed, ", ") or "|cff999999nobody|r"))
    end
    table.insert(lines, "|cff999999From Chronicle's log: buffs up at a pull count. EP goes to guild members only.|r")
  end
  f.passed = (rows and next(want)) and passed or {}
  f.body:SetText(table.concat(lines, "\n"))
  local h = f.body.GetHeight and f.body:GetHeight() or 80
  f:SetHeight(math.max(160, 58 + h + 50))
  vis(f.give, table.getn(f.passed) > 0) vis(f.ep, table.getn(f.passed) > 0) vis(f.epLabel, table.getn(f.passed) > 0)
  self:PaintGive(f)
  f:Show()
  return rows, passed, short
end

-- two clicks: the first arms it, the second gives
function R3:Give(p)
  local f = p.cpop
  if not f then return end
  local ep = tonumber(f.ep:GetText() or "")
  if not ep or ep <= 0 or table.getn(f.passed or {}) == 0 then return end
  if not (sepgp and sepgp._isAdmin and sepgp._isAdmin()) then return end
  if not f.armed then f.armed = true self:PaintGive(f) return end
  f.armed = nil
  local raid = CH:Raid(p.raidId)
  local reason = "Consumes" .. (raid and (" (" .. raid.n .. ")") or "")
  if sepgp.historyBegin then sepgp:historyBegin("EP", reason) end
  for _, name in ipairs(f.passed) do sepgp:givename_ep(name, ep, reason) end
  if sepgp.historyEnd then sepgp:historyEnd() end
  if sepgp.adminSay then
    sepgp:adminSay(string.format("[EPGP-AUDIT] %s gave %d EP for consumes to %d: %s", UnitName("player"), ep,
      table.getn(f.passed), string.sub(table.concat(f.passed, ", "), 1, 160)))
  end
  if sepgp.refreshPRTablets then sepgp:refreshPRTablets() end
  f.give:SetLabel("Given")
  self.given = { ep = ep, names = f.passed }
  return true
end

---------------------------------------------------------------------------
-- Hooks (from rankingsui2.lua)
---------------------------------------------------------------------------
function R3:Paints(view) return view == "tanks" or view == "youtanks" end

function R3:Paint(p, view, grow) if view == "tanks" or view == "youtanks" then self:PaintTanks(p, grow) end end

function R3:ShowOnly(p, view)
  local tanks = view == "tanks" or view == "youtanks"
  vis(p.tLeft, tanks) vis(p.tRight, tanks)
  vis(p.classDrop, view == "guild" or view == "tanks")
  p.canCCheck = view == "consumes" and p.cScope == "raid" and sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false
  vis(p.cCheckBtn, false)
  if p.cpop and view ~= "consumes" then p.cpop:Hide() end
end

function R3:After(p)
  if p.classDrop then p.classDrop:SetLabel(p.classFilter or "All classes") end
  -- the bar's "..." menu: the actions that apply here
  local acts = {}
  if p.canLink then table.insert(acts, { "Chronicle Link", function() sepgp_rank2:ShowLink(p) end }) end
  if p.canCheck then table.insert(acts, { "Check EP", function() sepgp_rank2:ShowCheck(p) end }) end
  if p.canCCheck then table.insert(acts, { "Consumes Check", function() R3:ShowConsumeCheck(p) end }) end
  p.actions = acts
  vis(p.moreBtn, p.barOn and table.getn(acts) > 0)
  -- the class: at the bar's right end (before "..."), or by the views on Guild
  if p.classDrop then
    p.classDrop:ClearAllPoints()
    if p.barOn then
      p.classDrop:SetPoint("RIGHT", p.moreBtn:IsShown() and p.moreBtn or p.bar, p.moreBtn:IsShown() and "LEFT" or "RIGHT", p.moreBtn:IsShown() and -6 or (UI.Blizz() and -14 or -2), 0)
    else
      p.classDrop:SetPoint("LEFT", p.views.you, "RIGHT", 10, 0)
    end
  end
end

function R3:Build(p)
  tankCards(p)
  p.classDrop = K.dropdown(p, 96, function()
    local out = { { text = "All classes", value = "" } }
    for _, c in ipairs(CLASSES) do table.insert(out, { text = K.classText(c, c), value = c }) end
    return out
  end, function(v) p.classFilter = (v ~= "" and v) or nil p.grow = true p:Refresh() end)
  p.classDrop:SetPoint("LEFT", p.views.you, "RIGHT", 10, 0)
  p.cCheckBtn = button(p, "Check", function() R3:ShowConsumeCheck(p) end)
  p.cCheckBtn:SetPoint("LEFT", p.linkBtn, "RIGHT", 6, 0)
  p.tLeft:Hide() p.tRight:Hide() p.classDrop:Hide() p.cCheckBtn:Hide()
end

-- GLOBALS: sepgp_ui, sepgp_chronicle, sepgp_rankkit, sepgp_rank3, sepgp, GameTooltip
