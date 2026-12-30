-- rankingsui2.lua
-- The Rankings page's second half (rankingsui.lua builds the page and calls
-- in here through p.ext):
--   * the details card: hover a player in a raid for what they did, ability
--     by ability (DPS / HPS, share, hits, crits), like Chronicle's own
--   * Records: the guild's best on each boss, the fastest kill and the kill
--     times; click one to open that fight
--   * Consumes: who used what in a raid, from Chronicle's log
--   * the boards: a trend arrow against the 30 days before; click a player
--     to open their best fight; "your best per boss" opens the fight too
--   * a copyable link to the raid on Chronicle, and (officers) an EP check:
--     who was in the log without raid EP that night, and the other way round
-- The details come from the guild's bot (chronicle.lua: CH:AskDetails).
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local CH = sepgp_chronicle
local RK = sepgp_rankkit
local text, button, card = K.text, K.button, K.card

local R2 = {}
sepgp_rank2 = R2

local METRIC = RK.METRIC
local W = RK.W

local function short(n)
  if n >= 10000 then return string.format("%.1fK", n / 1000) end
  return string.format("%d", n)
end

local function mmss(s) return string.format("%d:%02d", math.floor((s or 0) / 60), math.mod(s or 0, 60)) end

local function vis(o, on) if on then o:Show() else o:Hide() end end

---------------------------------------------------------------------------
-- The details card
---------------------------------------------------------------------------
local TIP_W, TIP_ROWS = 400, 9
local COLS = { { "Ability", 168, "LEFT" }, { "DPS", 62, "RIGHT" }, { "%", 52, "RIGHT" }, { "Hits", 44, "RIGHT" }, { "Crit%", 50, "RIGHT" } }

local function tipCard()
  if R2.tip then return R2.tip end
  -- in the window (it hides and scales with it), above everything
  local f = CreateFrame("Frame", nil, UI.frame or UIParent)
  f:SetFrameStrata("TOOLTIP")
  f:SetWidth(TIP_W) f:SetHeight(100)
  K.flat(f, 0.06, 0.055, 0.05, 0.97, 0.45, 0.37, 0.2)
  f.icon = RK.iconBox(f, 18)
  f.icon.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
  f.name = text(f, "GameFontNormal", 1, 1, 1, "LEFT")
  f.name:SetPoint("LEFT", f.icon.frame, "RIGHT", 8, 0)
  f.spec = text(f, "GameFontNormalSmall", 0.7, 0.66, 0.6, "RIGHT")
  f.spec:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -14)
  f.sub = text(f, "GameFontHighlightSmall", 0.8, 0.8, 0.8, "LEFT")
  f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -38)
  f.total = text(f, "GameFontHighlightSmall", 0.8, 0.8, 0.8, "RIGHT")
  f.total:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -38)
  f.head = CreateFrame("Frame", nil, f)
  f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -56)
  f.head:SetWidth(TIP_W - 12) f.head:SetHeight(18)
  f.headBg = RK.tex(f.head, "BACKGROUND", 0.45, 0.37, 0.2, 0.35)
  f.headBg:SetAllPoints(f.head)
  local function cells(parent, y, font, r, g, b)
    local out, x = {}, 6
    for k, c in ipairs(COLS) do
      local t = text(parent, font, r, g, b, c[3])
      t:SetWidth(c[2]) t:SetHeight(14)
      t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
      out[k] = t
      x = x + c[2]
    end
    return out
  end
  f.heads = cells(f.head, -2, "GameFontNormalSmall", 1, 0.82, 0.45)
  for k, c in ipairs(COLS) do f.heads[k]:SetText(c[1]) end
  f.rows = {}
  for i = 1, TIP_ROWS do
    local row = CreateFrame("Frame", nil, f)
    row:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -76 - (i - 1) * 18)
    row:SetWidth(TIP_W - 12) row:SetHeight(17)
    row.bar = RK.tex(row, "BACKGROUND", 1, 1, 1, 0.12)
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.bar:SetHeight(17) row.bar:SetWidth(1)
    row.cells = cells(row, -2, "GameFontHighlightSmall", 0.93, 0.93, 0.93)
    f.rows[i] = row
  end
  f.foot = CreateFrame("Frame", nil, f)
  f.foot:SetWidth(TIP_W - 12) f.foot:SetHeight(18)
  f.footBg = RK.tex(f.foot, "BACKGROUND", 1, 1, 1, 0.05)
  f.footBg:SetAllPoints(f.foot)
  f.foots = cells(f.foot, -2, "GameFontNormalSmall", 0.9, 0.9, 0.9)
  f.note = text(f, "GameFontHighlightSmall", 0.75, 0.75, 0.75, "LEFT")
  f.note:SetWidth(TIP_W - 24)
  -- the Blizzard look: the game's tooltip (its dark body and grey border),
  -- the column heads over a thin gold rule, the bars the game's status bar
  if UI.Blizz() then
    f:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f.blzOwnBg = { 0.03, 0.03, 0.05, 0.94 }
    local setBg = f.blzSetBg or f.SetBackdropColor
    setBg(f, 0.03, 0.03, 0.05, 0.94)
    if f.blzSetBorder then f:blzSetBorder(1, 1, 1, 1) else f:SetBackdropBorderColor(1, 1, 1, 1) end
    f.blzStoneOff = true
    if f.blzTile then f.blzTile() end
    if f.blzDepth then for _, d in ipairs(f.blzDepth) do d:Hide() end end
    f.headBg:SetTexture(1, 0.82, 0, 0.6)
    f.headBg:ClearAllPoints()
    f.headBg:SetPoint("BOTTOMLEFT", f.head, "BOTTOMLEFT", 0, 0)
    f.headBg:SetPoint("BOTTOMRIGHT", f.head, "BOTTOMRIGHT", 0, 0)
    f.headBg:SetHeight(1)
    for k in ipairs(COLS) do f.heads[k]:SetTextColor(1, 0.82, 0) end
    for _, row in ipairs(f.rows) do row.bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar") end
    f.footBg:SetTexture(1, 1, 1, 0.08)
  end
  f:Hide()
  R2.tip = f
  return f
end

-- fill and place the card: raid, boss (0 = whole raid), metric, row = the Rows entry
function R2:Tip(owner, raid, b, metric, row)
  local f = tipCard()
  self.tipArgs = { owner, raid, b, metric, row }
  f.icon:SetTexture(RK.classIcon(row.class))
  f.name:SetText(K.classText(row.name, row.class))
  f.spec:SetText(string.upper(((row.spec and (row.spec .. " ")) or "") .. (row.class or "")))
  -- what the number shows: a boss, the bosses, the trash, with the wipes,
  -- a boss wiped on only, one wipe (chronicle.lua: CH:Picked)
  local v = CH:Picked(raid, b)
  local wipes = v.wipes or v.m
  local boss = (not v.m) and v.boss and raid.b[v.boss]
  local scope = v.scope
  f.heads[2]:SetText(METRIC[metric])
  local list, secs, total = CH:Abilities(raid, b, metric, row.i)
  local notes = {}
  -- when they died and to what (from the log), else how often
  local died
  for k, d in ipairs(boss and CH:DeathList(raid, boss) or {}) do
    if d.i == row.i and not died then
      died = true
      table.insert(notes, "|cffff6666Died at " .. mmss(d.sec) .. (d.by ~= "" and (" to " .. d.by) or "") ..
        (k == 1 and " (first to die)" or "") .. "|r")
    end
  end
  if not died and (row.deaths or 0) > 0 then table.insert(notes, "|cffff6666Died " .. row.deaths .. (row.deaths == 1 and " time" or " times") .. "|r") end
  -- what hit them hardest
  local hits = CH:Abilities(raid, b, "taken", row.i)
  if hits and hits[1] then
    local parts = {}
    for k = 1, math.min(3, table.getn(hits)) do table.insert(parts, hits[k].name .. " " .. short(hits[k].amount)) end
    table.insert(notes, "Took most from: " .. table.concat(parts, ", "))
  end
  -- the best of their class in this fight
  if row.class then
    for _, o in ipairs(CH:PickedRows(raid, b, metric) or {}) do
      if o.class == row.class then
        if o.name ~= row.name then
          table.insert(notes, string.format("Top %s here: %s %d (%d)", row.class, o.name, o.value, row.value - o.value))
        end
        break
      end
    end
  end
  local pb = boss and not wipes and CH:PB(row.name, boss.n, metric)
  if pb and pb.id == raid.id then table.insert(notes, "|cffffd100Personal best on " .. boss.n .. "|r") end
  f.sub:SetText(v.label .. "  ·  " .. row.value .. " " .. METRIC[metric] ..
    (row.score and ("  ·  score " .. row.score) or ""))
  local n = 0
  if list then
    secs = math.max(1, secs or 1)
    -- one boss: the abilities' shares of the number on the meter (Chronicle's),
    -- so they add up to it where the log reads a little differently
    -- (Razorgore's healing, a pet the log doesn't tie to its owner)
    local per = total / secs
    if boss and not wipes and total > 0 and (row.value or 0) > 0 and math.abs(per - row.value) > row.value * 0.02 then
      total = row.value * secs
      for _, a in ipairs(list) do a.amount = a.share * total end
    end
    -- the trash: the meter's time is the fights won, the log's details can
    -- have a few more; the amounts are the log's, a second as on the meter
    -- (with the wipes: the kills' numbers are Chronicle's, the wipes' the log's)
    if (scope or wipes) and total > 0 and (row.value or 0) > 0 then secs = total / row.value end
    f.total:SetText("Total: " .. short(total))
    local cr, cg, cb = RK.classRGB(row.class)
    -- (the biggest row sets the full width: "Other" can be bigger than the top ability)
    local most = 1
    for _, a in ipairs(list) do if a.amount > most then most = a.amount end end
    for i, rw in ipairs(f.rows) do
      local a = list[i]
      if a then
        n = i
        rw:Show()
        rw.cells[1]:SetText(a.name)
        rw.cells[2]:SetText(string.format("%.1f", a.amount / secs))
        rw.cells[3]:SetText(string.format("%.1f%%", a.share * 100))
        rw.cells[4]:SetText(a.hits)
        rw.cells[5]:SetText(a.hits > 0 and string.format("%d%%", math.floor(a.crits / a.hits * 100 + 0.5)) or "-")
        rw.bar:SetVertexColor(cr, cg, cb, 0.22)
        rw.bar:SetWidth(math.max(1, (TIP_W - 12) * math.min(1, a.amount / most)))
      else
        rw:Hide()
      end
    end
    local hits, crits = 0, 0
    for _, a in ipairs(list) do hits, crits = hits + a.hits, crits + a.crits end
    f.foots[1]:SetText("Total") f.foots[2]:SetText(string.format("%.1f", total / secs))
    f.foots[3]:SetText(total > 0 and "100%" or "") f.foots[4]:SetText(hits)
    f.foots[5]:SetText(hits > 0 and string.format("%d%%", math.floor(crits / hits * 100 + 0.5)) or "-")
    if n == 0 then table.insert(notes, 1, "Nothing logged for this one.") end
  else
    f.total:SetText("")
    for _, rw in ipairs(f.rows) do rw:Hide() end
    local asked = CH:AskDetails(raid, b) or (CH.detAsked and CH.detAsked[raid.id .. "#" .. b])
    table.insert(notes, 1, (CH:Bot() and asked) and "Getting the abilities from WrynnPost..."
      or "The abilities come from the guild's bot, WrynnPost: it isn't online right now.")
  end
  vis(f.head, n > 0) vis(f.foot, n > 0)
  local y = -76 - n * 18
  if n > 0 then
    f.foot:ClearAllPoints()
    f.foot:SetPoint("TOPLEFT", f, "TOPLEFT", 6, y - 2)
    y = y - 22
  else
    y = -56
  end
  f.note:ClearAllPoints()
  f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 12, y - 4)
  f.note:SetText(table.concat(notes, "\n"))
  local noteH = table.getn(notes) * 14
  f:SetHeight(-y + 10 + noteH)
  -- by the mouse, on its right (on its left only when there's no room
  -- there), and it follows the mouse along the row
  R2.PlaceTip(f)
  if not f.follows then
    f.follows = true
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetScript("OnUpdate", function() R2.PlaceTip(this) end)
  end
  f:Show()
end

-- the card's top left just right of and below the mouse pointer
function R2.PlaceTip(f)
  local x, y = GetCursorPosition()
  local sc = (f.GetEffectiveScale and f:GetEffectiveScale()) or 1
  x, y = (x or 0) / sc, (y or 0) / sc
  if x == f.atX and y == f.atY then return end
  f.atX, f.atY = x, y
  local w = f:GetWidth() or 300
  local screenW = (UIParent:GetWidth() or 1024) * ((UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1) / sc
  f:ClearAllPoints()
  if x + 22 + w > screenW then
    f:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x - 12, y + 12)
  else
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x + 22, y + 12)
  end
end

function R2:HideTip()
  self.tipArgs = nil
  if self.tip then self.tip:Hide() end
end

---------------------------------------------------------------------------
-- Hooks from rankingsui.lua
---------------------------------------------------------------------------
-- the raid view's rows: the details card on hover
function R2:RaidItems(p, raid, items, metric, b)
  for _, it in ipairs(items) do
    local row = it.row
    if row and row.i then
      it.onTip = function(owner) R2:Tip(owner, raid, b, metric, row) end
      it.offTip = function() R2:HideTip() end
    end
  end
end

-- the guild board: click opens their best fight; a trend against the 30 days before
function R2:BoardItems(p, c, items, metric)
  local before = CH:Before(metric)
  for _, it in ipairs(items) do
    local row = it.row
    if row then
      local was = before[row.name]
      it.trend = was and (row.value - was) or nil
      if was then table.insert(it.tip, string.format("The 30 days before: %d %s (%s%d)", was, METRIC[metric],
        row.value >= was and "+" or "", row.value - was)) end
      if (row.deaths or 0) > 0 then table.insert(it.tip, "Deaths: " .. row.deaths .. " in " .. row.n .. " kills") end
      if row.bestRaid then
        table.insert(it.tip, "|cff999999Click: open their best fight|r")
        it.go = function() p:Go(row.bestRaid, row.bestBoss, metric) end
      end
    end
  end
  if sepgp_rank3 then sepgp_rank3:Filter(p, items) end
end

-- your best per boss: click opens the fight; the best of your class there beside it
function R2:YouItems(p, items, metric)
  local me = UnitName("player")
  local _, class = UnitClass("player")
  class = class and (string.upper(string.sub(class, 1, 1)) .. string.lower(string.sub(class, 2)))
  for _, it in ipairs(items) do
    local b = it.row
    local top = b and class and CH:ClassBest(b.boss, metric, class)
    if top and top.name == me then
      table.insert(it.tip, "|cffffd100The best " .. class .. " here (30 days)|r")
    elseif top then
      table.insert(it.tip, string.format("Best %s (30 days): %s %d %s (you %s%d)", class, top.name, top.value,
        METRIC[metric], b.value >= top.value and "+" or "", b.value - top.value))
    end
    if b and b.id then
      table.insert(it.tip, "|cff999999Click: open this fight|r")
      it.go = function() p:Go(b.id, b.b, metric) end
    end
  end
end

-- a small arrow by the score: up (green) or down (red) against the 30 days before
local function trendArrow(r)
  if r.trendTex then return r.trendTex end
  local t = r:CreateTexture(nil, "OVERLAY")
  t:SetTexture(RK.TEX .. "caret")
  t:SetWidth(9) t:SetHeight(9)
  t:SetPoint("RIGHT", r.score, "LEFT", 8, 0)
  r.trendTex = t
  return t
end

function R2:After(p)
  local view = p.shown or p.view
  -- the card follows new details in
  if self.tipArgs and self.tip and self.tip:IsShown() then
    local a = self.tipArgs
    if view == "raids" then self:Tip(a[1], a[2], a[3], a[4], a[5]) else self:HideTip() end
  end
  if p.board then
    for _, c in pairs(p.board) do
      for _, r in ipairs(c.rows) do
        local t = r.trendTex
        local d = view == "guild" and r.item and r.item.trend
        if d and d ~= 0 then
          t = trendArrow(r)
          if d > 0 then t:SetTexCoord(0, 1, 1, 0) t:SetVertexColor(0.3, 0.9, 0.35)
          else t:SetTexCoord(0, 1, 0, 1) t:SetVertexColor(0.95, 0.35, 0.3) end
          t:Show()
        elseif t then t:Hide() end
      end
    end
  end
  -- the details of the raid on screen, asked ahead so hovering is quick
  if view == "raids" or (view == "consumes" and p.cScope == "raid") then
    local raid = CH:Raid(p.raidId)
    if raid then
      CH:AskDetails(raid, view == "raids" and RK.pickedB(p, raid) or 0)
    end
  end
  local raid = CH:Raid(p.raidId)
  -- (the actions are in the bar's "..." menu now: rankingsui3.lua R3:After)
  p.canLink = raid and (view == "raids" or (view == "consumes" and p.cScope == "raid")) and true or false
  p.canCheck = raid and view == "raids" and sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false
  vis(p.linkBtn, false) vis(p.checkBtn, false)
  if sepgp_rank3 then sepgp_rank3:After(p) end
end

function R2:Paints(view)
  return view == "records" or view == "consumes" or (sepgp_rank3 and sepgp_rank3:Paints(view)) and true or false
end

function R2:Paint(p, view, grow)
  if view == "records" then self:PaintRecords(p, grow)
  elseif view == "consumes" then self:PaintConsumes(p, grow)
  elseif sepgp_rank3 then sepgp_rank3:Paint(p, view, grow) end
end

function R2:ShowOnly(p, view)
  vis(p.records, view == "records")
  vis(p.cLeft, view == "consumes") vis(p.cRight, view == "consumes")
  -- (under the bar on a raid; up in its place on Guild and You)
  local top = (view == "consumes" and p.cScope ~= "raid") and -30 or -58
  p.cLeft:ClearAllPoints() p.cLeft:SetPoint("TOPLEFT", p, "TOPLEFT", 0, top)
  p.cRight:ClearAllPoints() p.cRight:SetPoint("TOPLEFT", p, "TOPLEFT", RK.LEFT_W + 8, top)
  -- (moved up: taller, its foot where it was)
  p.cLeft:SetHeight(310 + RK.GROW + 58 + top) p.cRight:SetHeight(310 + RK.GROW + 58 + top)
  vis(p.linkBtn, false) vis(p.checkBtn, false)
  if view ~= "raids" then self:HideTip() end
  if p.popup and view ~= "raids" and view ~= "consumes" then p.popup:Hide() end
  if sepgp_rank3 then sepgp_rank3:ShowOnly(p, view) end
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
local REC_ROWS = 14 + math.floor(RK.GROW / 20)
local REC_COLS = { boss = 12, fast = 196, spark = 262, dps = 400, hps = 590 }

local function recordRow(parent, i)
  local r = CreateFrame("Frame", nil, parent)
  r:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -52 - (i - 1) * 20)
  r:SetWidth(W) r:SetHeight(19)
  r.hl = RK.tex(r, "BACKGROUND", 1, 1, 1, math.mod(i, 2) == 0 and 0.025 or 0)
  r.hl:SetAllPoints(r)
  r.boss = text(r, "GameFontHighlightSmall", 1, 0.86, 0.5, "LEFT")
  r.boss:SetPoint("LEFT", r, "LEFT", REC_COLS.boss, 0) r.boss:SetWidth(178) r.boss:SetHeight(14)
  r.boss.sepgpTruncates = true
  -- clickable bits: the fastest kill, the best damage, the best healing
  local function link(x, w)
    local b = CreateFrame("Button", nil, r)
    b:SetPoint("LEFT", r, "LEFT", x, 0)
    b:SetWidth(w) b:SetHeight(18)
    b.t = text(b, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    b.t:SetPoint("LEFT", b, "LEFT", 0, 0) b.t:SetWidth(w) b.t:SetHeight(14)
    b.t.sepgpTruncates = true
    b:SetScript("OnClick", function() if this.go then this.go() end end)
    b:SetScript("OnEnter", function()
      if not this.tip then return end
      GameTooltip:SetOwner(this, "ANCHOR_CURSOR")
      for k, l in ipairs(this.tip) do
        if k == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end
  r.fast = link(REC_COLS.fast, 60)
  r.dps = link(REC_COLS.dps, 180)
  r.hps = link(REC_COLS.hps, 136) -- (clear of the scroll bar)
  -- kill times, oldest on the left, the fastest in gold
  r.spark = {}
  for k = 1, 8 do
    local t = RK.tex(r, "ARTWORK", 0.6, 0.6, 0.6, 0.8)
    t:SetWidth(10) t:SetHeight(2)
    t:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", REC_COLS.spark + (k - 1) * 13, 2)
    r.spark[k] = t
  end
  return r
end

local function recordCard(p)
  local c = card(p, "Records  ·  the guild's best on each boss")
  c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -30)
  c:SetWidth(W) c:SetHeight(338 + RK.GROW)
  local heads = { { "Boss", REC_COLS.boss }, { "Fastest", REC_COLS.fast }, { "Kill times", REC_COLS.spark },
    { "Most damage", REC_COLS.dps }, { "Most healing", REC_COLS.hps } }
  c.heads = {}
  for k, h in ipairs(heads) do
    local t = UI.AccentText(text(c, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    t:SetPoint("TOPLEFT", c, "TOPLEFT", h[2], -34)
    t:SetText(h[1])
    c.heads[k] = t
  end
  c.rows = {}
  for i = 1, REC_ROWS do c.rows[i] = recordRow(c, i) end
  c.none = text(c, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  c.none:SetPoint("CENTER", c, "CENTER", 0, 0)
  local function recTo(v)
    local most = math.max(0, (p.recCount or 0) - REC_ROWS)
    p.recOffset = math.max(0, math.min(most, v))
    R2:PaintRecords(p)
  end
  c.bar = UI.ScrollBar(c, recTo, -52)
  c:EnableMouseWheel(true)
  c:SetScript("OnMouseWheel", function() recTo((p.recOffset or 0) - arg1 * 3) end)
  p.records = c
end

local function holder(b, rec, metric, p, mine)
  if not rec then b.t:SetText("|cff777777-|r") b.go, b.tip = nil, nil return end
  local raid = CH:Raid(rec.raid)
  if mine then
    -- yours: the number and your place in that fight
    b.t:SetText(rec.value .. " " .. METRIC[metric] .. (rec.place and ("  |cff999999" .. RK.ord(rec.place) .. "|r") or ""))
  else
    b.t:SetText(K.classText(rec.name, rec.class) .. "  " .. rec.value .. " " .. METRIC[metric])
  end
  b.tip = { mine and ("Your best " .. (metric == "dps" and "damage" or "healing")) or rec.name,
    rec.value .. " " .. METRIC[metric] .. (raid and (", " .. raid.n .. ", " .. date("%a %d %b", raid.t)) or ""),
    (mine and rec.place) and (RK.ord(rec.place) .. " of " .. rec.of .. " in that fight") or nil,
    "|cff999999Click: open the fight|r" }
  if not b.tip[3] then b.tip[3], b.tip[4] = b.tip[4], nil end
  b.go = function() p:Go(rec.raid, rec.b, metric) end
end

-- a record row on its way in: it fades in and its kill times rise
local function recordAt(o, q)
  o:SetAlpha(q)
  for _, t in ipairs(o.spark) do if t.h then t:SetHeight(math.max(1, t.h * q)) end end
end

function R2:PaintRecords(p, grow)
  local c = p.records
  -- You: only the raids you were in, and your own bests
  local mine = p.view == "you" and UnitName("player") or nil
  local recs = CH:Records(mine)
  c.title:SetText(mine and "Records  ·  Your Best on Each Boss" or "Records  ·  The Guild's Best on Each Boss")
  c.heads[4]:SetText(mine and "Your Best Damage" or "Most Damage")
  c.heads[5]:SetText(mine and "Your Best Healing" or "Most Healing")
  p.recCount = table.getn(recs)
  local off = math.max(0, math.min(p.recOffset or 0, p.recCount - REC_ROWS))
  p.recOffset = off
  if c.bar then c.bar:Update(off, p.recCount, table.getn(c.rows)) end
  for i, r in ipairs(c.rows) do
    local rec = recs[i + off]
    if not rec then r:Hide() else
      r:Show()
      local wipes = rec.wipes or 0
      local killed = table.getn(rec.kills) > 0
      r.boss:SetText((killed and rec.boss or ("|cff999999" .. rec.boss .. "|r")) ..
        (wipes > 0 and ("  |cff999999" .. wipes .. " wipe" .. (wipes == 1 and "" or "s") .. "|r") or ""))
      -- the fight: fastest kill, pulls to the first kill, wipes, who died first most
      local more = {}
      if killed and rec.pull then
        table.insert(more, rec.pull == 1 and "First kill on the first pull" or ("First kill on pull " .. rec.pull))
      end
      if wipes > 0 then table.insert(more, wipes .. " wipe" .. (wipes == 1 and "" or "s") .. " kept") end
      if rec.first then
        table.insert(more, "First to die most: " .. K.classText(rec.first.name, rec.first.class) ..
          " (" .. rec.first.n .. "×)")
      end
      local f = rec.fastest
      if f then
        local raid = CH:Raid(f.raid)
        r.fast.t:SetText(mmss(f.s))
        r.fast.tip = { rec.boss, "Fastest kill: " .. mmss(f.s) .. (raid and (", " .. date("%a %d %b", raid.t)) or ""),
          table.getn(rec.kills) .. " kills kept" }
        for _, l in ipairs(more) do table.insert(r.fast.tip, l) end
        table.insert(r.fast.tip, "|cff999999Click: open the fight|r")
        r.fast.go = function() p:Go(f.raid, f.b) end
      elseif not killed then
        r.fast.t:SetText("|cffff8866not yet|r")
        r.fast.tip = { rec.boss, "Not killed yet", wipes .. " wipe" .. (wipes == 1 and "" or "s") .. " kept" }
        r.fast.go = nil
      else
        r.fast.t:SetText("-") r.fast.tip, r.fast.go = { rec.boss }, nil
        for _, l in ipairs(more) do table.insert(r.fast.tip, l) end
      end
      holder(r.dps, rec.dps, "dps", p, mine)
      holder(r.hps, rec.hps, "hps", p, mine)
      -- the last 8 kill times, as columns: lower is faster
      local kills, most = {}, 1
      for k = math.max(1, table.getn(rec.kills) - 7), table.getn(rec.kills) do
        table.insert(kills, rec.kills[k])
        most = math.max(most, rec.kills[k].s or 0)
      end
      for k, t in ipairs(r.spark) do
        local kill = kills[k]
        if kill and (kill.s or 0) > 0 then
          t:Show()
          t.h = math.max(2, 14 * kill.s / most)
          t:SetHeight(t.h)
          if f and kill.raid == f.raid and kill.b == f.b then t:SetVertexColor(1, 0.82, 0.2, 1)
          else t:SetVertexColor(0.55, 0.6, 0.7, 0.8) end
        else
          t.h = nil
          t:Hide()
        end
      end
      -- one after another, top down (scrolling just shows them)
      if grow then RK.play(r, "in", 0.05 + math.min(i - 1, 14) * 0.04, 0.45, recordAt) else RK.settle(r, "in", recordAt) end
    end
  end
  if p.recCount == 0 then
    c.none:SetText(mine and "None of the raids kept has you in it yet." or "No boss kills kept yet.")
    c.none:Show()
  else c.none:Hide() end
end

---------------------------------------------------------------------------
-- Consumes
---------------------------------------------------------------------------
-- an icon for each: the game's own item icon (when the game knows the item)
local ITEM = {
  ["Elixir of the Mongoose"] = 13452, ["Elixir of Greater Agility"] = 9187, ["Elixir of Giants"] = 9206,
  ["Greater Arcane Elixir"] = 13454, ["Arcane Elixir"] = 9155, ["Elixir of the Sages"] = 13447,
  ["Elixir of Greater Firepower"] = 21546, ["Elixir of Firepower"] = 6373, ["Elixir of Shadow Power"] = 9264,
  ["Elixir of Frost Power"] = 17708, ["Elixir of Superior Defense"] = 13445, ["Elixir of Fortitude"] = 3825,
  ["Mageblood Potion"] = 20007, ["Juju Power"] = 12451, ["Juju Might"] = 12460, ["Juju Flurry"] = 12450,
  ["Juju Guile"] = 12458, ["Juju Ember"] = 12455, ["Juju Chill"] = 12457, ["Juju Escape"] = 12459,
  ["Winterfall Firewater"] = 12820, ["Spirit of Zanza"] = 20079, ["Swiftness of Zanza"] = 20081,
  ["Sheen of Zanza"] = 20080, ["Ground Scorpok Assay"] = 8412, ["Lung Juice Cocktail"] = 8411,
  ["Cerebral Cortex Compound"] = 8423, ["R.O.I.D.S."] = 8410, ["Flask of Supreme Power"] = 13512,
  ["Flask of Distilled Wisdom"] = 13511, ["Flask of the Titans"] = 13510, ["Flask of Chromatic Resistance"] = 13513,
  ["Greater Fire Protection Potion"] = 13457, ["Greater Frost Protection Potion"] = 13456,
  ["Greater Shadow Protection Potion"] = 13459, ["Greater Nature Protection Potion"] = 13458,
  ["Greater Arcane Protection Potion"] = 13461, ["Greater Holy Protection Potion"] = 13460,
  ["Fire Protection Potion"] = 6049, ["Frost Protection Potion"] = 6050, ["Shadow Protection Potion"] = 6048,
  ["Nature Protection Potion"] = 6052, ["Holy Protection Potion"] = 6051,
  ["Limited Invulnerability Potion"] = 3387, ["Free Action Potion"] = 5634, ["Living Action Potion"] = 20008,
  ["Gift of Arthas"] = 9088, ["Rumsey Rum Black Label"] = 21151, ["Major Healthstone"] = 9421,
  ["Greater Healthstone"] = 5510, ["Healthstone"] = 5509, ["Healing Potion"] = 13446, ["Mana Potion"] = 13444,
  ["Dark Rune"] = 20520, ["Demonic Rune"] = 12662, ["Thistle Tea"] = 7676, ["Mighty Rage Potion"] = 13442,
  ["Great Rage Potion"] = 5633, ["Goblin Sapper Charge"] = 10646, ["Thorium Grenade"] = 15993,
  ["Dense Dynamite"] = 18641, ["Iron Grenade"] = 4390, ["Stratholme Holy Water"] = 13180,
  ["Whipper Root Tuber"] = 11951, ["Night Dragon's Breath"] = 11952, ["Blessed Sunfruit Juice"] = 13813,
  ["Concoction of the Emerald Mongoose"] = 47410, ["Concoction of the Arcane Giant"] = 47412,
  ["Concoction of the Dreamwater"] = 47414, ["Elixir of Greater Nature Power"] = 50237,
  ["Potion of Quickness"] = 61181, ["Blackroot Brew"] = 42014, ["Elixir of Rapid Growth"] = 56113,
  ["Crystal Ward"] = 11564, ["Crystal Force"] = 11563,
}
R2.ITEM = ITEM

-- the same icons by name, for when the game hasn't seen the item yet
-- (GetItemInfo gives nothing for an item not in the client's cache)
local ICON = {
  ["Greater Fire Protection Potion"] = "INV_Potion_24", ["Fire Protection Potion"] = "INV_Potion_16",
  ["Greater Frost Protection Potion"] = "INV_Potion_20", ["Frost Protection Potion"] = "INV_Potion_13",
  ["Greater Nature Protection Potion"] = "INV_Potion_22", ["Nature Protection Potion"] = "INV_Potion_06",
  ["Greater Shadow Protection Potion"] = "INV_Potion_23", ["Shadow Protection Potion"] = "INV_Potion_44",
  ["Greater Holy Protection Potion"] = "INV_Potion_09", ["Holy Protection Potion"] = "INV_Potion_09",
  ["Greater Arcane Protection Potion"] = "INV_Potion_83",
  ["Healing Potion"] = "INV_Potion_54", ["Mana Potion"] = "INV_Potion_76",
  ["Limited Invulnerability Potion"] = "INV_Potion_62", ["Free Action Potion"] = "INV_Potion_04",
  ["Mighty Rage Potion"] = "INV_Potion_41", ["Great Rage Potion"] = "INV_Potion_21",
  ["Gift of Arthas"] = "INV_Potion_28", ["Thistle Tea"] = "INV_Drink_Milk_05",
  ["Demonic Rune"] = "INV_Misc_Rune_04", ["Dark Rune"] = "INV_Misc_Rune_04",
  ["Major Healthstone"] = "INV_Stone_04", ["Greater Healthstone"] = "INV_Stone_04", ["Healthstone"] = "INV_Stone_04",
  ["Thorium Grenade"] = "INV_Misc_Bomb_08", ["Iron Grenade"] = "INV_Misc_Bomb_08", ["Dense Dynamite"] = "INV_Misc_Bomb_06",
  ["Flask of the Titans"] = "INV_Potion_62", ["Flask of Supreme Power"] = "INV_Potion_41",
  ["Flask of Distilled Wisdom"] = "INV_Potion_97", ["Flask of Chromatic Resistance"] = "INV_Potion_48",
  ["Winterfall Firewater"] = "INV_Potion_92", ["Juju Might"] = "INV_Misc_MonsterScales_07",
  ["Juju Power"] = "INV_Misc_MonsterScales_11", ["Elixir of Giants"] = "INV_Potion_61",
  ["Elixir of the Mongoose"] = "INV_Potion_32", ["Elixir of Greater Agility"] = "INV_Potion_94",
  ["R.O.I.D.S."] = "INV_Stone_15", ["Ground Scorpok Assay"] = "INV_Misc_Dust_02",
  ["Lung Juice Cocktail"] = "INV_Drink_12", ["Cerebral Cortex Compound"] = "INV_Potion_32",
  ["Spirit of Zanza"] = "INV_Potion_30", ["Greater Arcane Elixir"] = "INV_Potion_25",
  ["Arcane Elixir"] = "INV_Potion_30", ["Elixir of the Sages"] = "INV_Potion_29",
  ["Elixir of Shadow Power"] = "INV_Potion_46", ["Elixir of Frost Power"] = "INV_Potion_03",
  ["Elixir of Greater Firepower"] = "INV_Potion_60", ["Elixir of Firepower"] = "INV_Potion_33",
  ["Mageblood Potion"] = "INV_Potion_45", ["Elixir of Superior Defense"] = "INV_Potion_66",
  ["Elixir of Fortitude"] = "INV_Potion_43",
  -- Turtle WoW's own
  ["Concoction of the Emerald Mongoose"] = "INV_Blue_Gold_Elixir_2",
  ["Concoction of the Arcane Giant"] = "INV_Yellow_Purple_Elixir_2",
  ["Concoction of the Dreamwater"] = "INV_Green_Pink_Elixir_1",
  ["Elixir of Greater Nature Power"] = "INV_Potion_106", ["Potion of Quickness"] = "INV_Potion_08",
  ["Blackroot Brew"] = "INV_Drink_04",
}
local function itemIcon(name)
  local id = ITEM[name]
  if id and GetItemInfo then
    local _, _, _, _, _, _, _, _, tex = GetItemInfo(id)
    if tex then return tex end
  end
  if ICON[name] then return RK.ICONS .. ICON[name] end
  if string.find(name, "Food") then return RK.ICONS .. "INV_Misc_Food_14" end
  if string.find(name, "Juju") then return RK.ICONS .. "INV_Misc_MonsterScales_11" end
  if string.find(name, "Flask") then return RK.ICONS .. "INV_Potion_62" end
  return RK.ICONS .. "INV_Potion_51"
end
R2.itemIcon = itemIcon

local function consumeCards(p)
  local L = card(p, "Players")
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -58)
  L:SetWidth(RK.LEFT_W) L:SetHeight(310 + RK.GROW)
  L.rows = RK.barList(L, RK.LEFT_W - 10, 14 + RK.MORE, -34)
  local function leftTo(v)
    local most = math.max(0, table.getn(p.cItems or {}) - table.getn(L.rows))
    p.cOffset = math.max(0, math.min(most, v))
    RK.paintRows(L.rows, p.cItems or {}, p.cOffset)
  end
  L.rows.bar = UI.ScrollBar(L, leftTo)
  L:EnableMouseWheel(true)
  L:SetScript("OnMouseWheel", function() leftTo((p.cOffset or 0) - arg1 * 3) end)
  p.cLeft = L
  local R = card(p, "Consumables")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", RK.LEFT_W + 8, -58)
  R:SetWidth(RK.RIGHT_W) R:SetHeight(310 + RK.GROW)
  -- (item names are long: a wider name, a shorter bar)
  R.rows = RK.barList(R, RK.RIGHT_W - 10, 14 + RK.MORE, -34, 176)
  local function rightTo(v)
    local most = math.max(0, table.getn(p.cRItems or {}) - table.getn(R.rows))
    p.cROffset = math.max(0, math.min(most, v))
    RK.paintRows(R.rows, p.cRItems or {}, p.cROffset)
  end
  R.rows.bar = UI.ScrollBar(R, rightTo)
  R:EnableMouseWheel(true)
  R:SetScript("OnMouseWheel", function() rightTo((p.cROffset or 0) - arg1 * 3) end)
  R.none = text(R, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  R.none:SetPoint("CENTER", R, "CENTER", 0, 0)
  R.none:SetWidth(RK.RIGHT_W - 40)
  R.all = button(R, "Raid wide", function()
    p.cAll = not p.cAll
    p:Refresh()
  end)
  R.all:SetPoint("TOPRIGHT", R, "TOPRIGHT", -8, -6)
  p.cRight = R
end

-- the consumables of several raids added up, as CH:Consumes gives one raid's
local function merged(raids)
  local byName, out = {}, {}
  for _, raid in ipairs(raids) do
    for _, pl in ipairs(CH:Consumes(raid) or {}) do
      local a = byName[pl.name]
      if not a then
        a = { name = pl.name, class = pl.class, total = 0, pre = 0, items = {}, byItem = {}, raids = 0 }
        byName[pl.name] = a
        table.insert(out, a)
      end
      a.total, a.pre, a.raids = a.total + pl.total, a.pre + pl.pre, a.raids + 1
      if pl.gold then a.gold = (a.gold or 0) + pl.gold end
      for _, it in ipairs(pl.items) do
        local m = a.byItem[it.name]
        if not m then m = { name = it.name, uses = 0, pre = 0, price = it.price } a.byItem[it.name] = m table.insert(a.items, m) end
        m.uses, m.pre = m.uses + it.uses, m.pre + it.pre
        if it.gold then m.gold = (m.gold or 0) + it.gold end
      end
    end
  end
  for _, a in ipairs(out) do
    table.sort(a.items, function(x, y) if x.uses ~= y.uses then return x.uses > y.uses end return x.name < y.name end)
  end
  table.sort(out, function(x, y) if x.total ~= y.total then return x.total > y.total end return x.name < y.name end)
  return out
end

-- the last 30 days' raids whose consumables are here; the ones not here yet
-- are asked for, two at a time
local function keptRaids()
  local cut = time() - CH.BOARD_DAYS * 86400
  local have, asked = {}, 0
  for _, raid in ipairs(CH:Raids()) do
    if (raid.t or 0) >= cut then
      if CH:Consumes(raid) then table.insert(have, raid)
      elseif asked < 2 then if CH:AskDetails(raid, 0) then asked = asked + 1 end end
    end
  end
  return have
end

local function shortRaid(r) return r.n .. "  ·  " .. date("%a %d %b", r.t) end

-- the item list on the right (theirs, or everyone's)
local function paintItems(p, rows, sel, grow)
  local R = p.cRight
  local top = rows[1] and rows[1].uses or 1
  local out = {}
  for _, it in ipairs(rows) do
    local tip = { it.name, it.uses .. " used" .. (it.pre > 0 and (", " .. it.pre .. " before a pull") or "") }
    if it.price then
      table.insert(tip, "About " .. CH.gold(it.price) .. " each, " .. CH.gold(it.gold or 0) .. " in all")
      table.insert(tip, "|cff999999The auction house's 30-day average, from WrynnPost's price check|r")
    end
    if it.who then table.insert(tip, "By: " .. table.concat(it.who, ", ")) end
    table.insert(out, { name = it.name, iconPath = itemIcon(it.name), share = it.uses / math.max(1, top),
      label = it.uses .. "×", noScore = true,
      scoreLabel = it.pre > 0 and ("|cff999999" .. it.pre .. " pre|r") or "",
      barClass = sel and sel.class or nil, tip = tip })
  end
  -- another player or the whole raid: back to the top
  local which = (p.cAll and "*" or (sel and sel.name or "")) .. "|" .. (p.cScope or "") .. "|" .. (p.raidId or "") .. "|" .. (p.cYouRaid or "")
  if which ~= p.cRWhich then p.cRWhich, p.cROffset = which, 0 end
  p.cRItems = out
  local most = math.max(0, table.getn(out) - table.getn(R.rows))
  if (p.cROffset or 0) > most then p.cROffset = most end
  RK.paintRows(R.rows, out, p.cROffset or 0, grow)
  if table.getn(out) == 0 then R.none:SetText("No consumables logged.") R.none:Show() else R.none:Hide() end
end

-- everyone's, item by item
local function raidWide(list)
  local byItem, order = {}, {}
  for _, pl in ipairs(list) do
    for _, it in ipairs(pl.items) do
      local a = byItem[it.name]
      if not a then a = { name = it.name, uses = 0, pre = 0, who = {}, price = it.price } byItem[it.name] = a table.insert(order, a) end
      a.uses, a.pre = a.uses + it.uses, a.pre + it.pre
      if it.gold then a.gold = (a.gold or 0) + it.gold end
      table.insert(a.who, pl.name)
    end
  end
  table.sort(order, function(x, y) if x.uses ~= y.uses then return x.uses > y.uses end return x.name < y.name end)
  local spent = 0
  for _, a in ipairs(order) do spent = spent + (a.gold or 0) end
  return order, spent
end

local function goldText(g) return (g and g > 0) and ("  ·  ~" .. CH.gold(g)) or "" end

function R2:PaintConsumes(p, grow)
  local scope = p.cScope or "raid"
  local L, R = p.cLeft, p.cRight
  K.paintViewTab(R.all, p.cAll and true or false)
  local list, where, nRaids
  if scope == "raid" then
    local raid = CH:Raid(p.raidId)
    p.raidDrop:SetLabel(RK.raidLabel(raid))
    list = CH:Consumes(raid)
    if not list then
      RK.paintRows(L.rows, {}, 0)
      RK.paintRows(R.rows, {}, 0)
      local asked = CH:AskDetails(raid, 0) or (CH.detAsked and CH.detAsked[raid.id .. "#0"])
      R.none:SetText((CH:Bot() and asked) and "Getting the consumables from WrynnPost..."
        or "The consumables come from the guild's bot, WrynnPost: it isn't online right now.")
      R.none:Show()
      L.title:SetText("Players")
      R.title:SetText("Consumables")
      return
    end
    where = raid.n
    L.title:SetText("Players")
  else
    local raids = keptRaids()
    nRaids = table.getn(raids)
    if nRaids == 0 then
      RK.paintRows(L.rows, {}, 0)
      RK.paintRows(R.rows, {}, 0)
      R.none:SetText(CH:Bot() and "Getting the consumables from WrynnPost..."
        or "The consumables come from the guild's bot, WrynnPost: it isn't online right now.")
      R.none:Show()
      L.title:SetText(scope == "you" and "Your Raids" or "Players")
      R.title:SetText("Consumables")
      return
    end
    local ofRaids = nRaids .. " raid" .. (nRaids == 1 and "" or "s")
    if scope == "you" then
      -- yours: raid by raid on the left, all of them (or the one clicked) on the right
      local me = UnitName("player")
      local items, mine, most = {}, nil, 1
      local per = {}
      for _, raid in ipairs(raids) do
        for _, pl in ipairs(CH:Consumes(raid)) do
          if pl.name == me then table.insert(per, { raid = raid, pl = pl }) most = math.max(most, pl.total) end
        end
      end
      for _, e in ipairs(per) do
        local raid, pl = e.raid, e.pl
        if raid.id == p.cYouRaid then mine = pl end
        table.insert(items, { name = RK.shortName(raid.n) .. "  ·  " .. date("%a %d %b", raid.t), class = nil, barClass = pl.class, icon = "INV_Potion_51",
          share = pl.total / most, num = pl.total, unit = "used", noScore = true,
          tip = { shortRaid(raid), pl.total .. " used, " .. pl.pre .. " of them before a pull",
            pl.gold and ("Worth about " .. CH.gold(pl.gold)) or nil, "|cff999999Click: that raid's (again: all of them)|r" },
          go = function() p.cYouRaid = (p.cYouRaid ~= raid.id) and raid.id or nil p:Refresh() end })
      end
      for _, it in ipairs(items) do
        local t = {} for _, l in ipairs(it.tip) do if l then table.insert(t, l) end end it.tip = t
      end
      p.cItems = items
      -- (raids by their short names, with room for them: no score column)
      RK.layoutRows(L.rows, 120, true)
      p.cOffset = math.max(0, math.min(p.cOffset or 0, table.getn(items) - table.getn(L.rows)))
      RK.paintRows(L.rows, items, p.cOffset, grow)
      L.title:SetText("Your Raids  ·  " .. ofRaids)
      if not mine then
        p.cYouRaid = nil
        local all = {}
        for _, e in ipairs(per) do table.insert(all, e.raid) end
        local m = merged(all)
        for _, pl in ipairs(m) do if pl.name == me then mine = pl end end
        R.title:SetText(K.classText(me, mine and mine.class) .. "  ·  " .. ofRaids .. goldText(mine and mine.gold))
      else
        local raid = CH:Raid(p.cYouRaid)
        R.title:SetText(K.classText(me, mine.class) .. "  ·  " .. (raid and shortRaid(raid) or "") .. goldText(mine.gold))
      end
      R.all:Hide()
      paintItems(p, mine and mine.items or {}, mine, grow)
      return
    end
    list = merged(raids)
    where = "Guild  ·  " .. ofRaids
    L.title:SetText("Players  ·  " .. ofRaids)
  end
  R.all:Show()
  RK.layoutRows(L.rows, 96, true)
  -- the players, most used first; click one for theirs
  local most = list[1] and list[1].total or 1
  local items = {}
  local sel
  for _, pl in ipairs(list) do
    if pl.name == p.cPlayer then sel = pl end
    local tip = { pl.name, pl.total .. " used, " .. pl.pre .. " of them before a pull" }
    if pl.raids then table.insert(tip, "In " .. pl.raids .. " raid" .. (pl.raids == 1 and "" or "s")) end
    if pl.gold then table.insert(tip, "Worth about " .. CH.gold(pl.gold) .. " at auction-house prices") end
    table.insert(tip, "|cff999999Click: see theirs|r")
    table.insert(items, { name = pl.name, class = pl.class, share = pl.total / math.max(1, most), num = pl.total,
      unit = "used", noScore = true, tip = tip,
      go = function() p.cPlayer, p.cAll = pl.name, false p:Refresh() end })
  end
  sel = sel or list[1]
  p.cItems = items
  p.cOffset = math.max(0, math.min(p.cOffset or 0, table.getn(items) - table.getn(L.rows)))
      RK.paintRows(L.rows, items, p.cOffset, grow)
  -- theirs, or everyone's
  if p.cAll then
    local order, spent = raidWide(list)
    R.title:SetText((scope == "raid" and "Raid Wide  ·  " or "") .. where .. goldText(spent))
    paintItems(p, order, nil, grow)
  elseif sel then
    R.title:SetText(K.classText(sel.name, sel.class) .. "  ·  consumables" .. (nRaids and ("  ·  " .. nRaids .. " raids") or "") .. goldText(sel.gold))
    paintItems(p, sel.items, sel, grow)
  else
    paintItems(p, {}, nil, grow)
  end
end

---------------------------------------------------------------------------
-- The link box, and the EP check (officers)
---------------------------------------------------------------------------
local function popup(p)
  if p.popup then return p.popup end
  local f = CreateFrame("Frame", nil, p)
  f:SetFrameStrata("DIALOG")
  f:SetWidth(460) f:SetHeight(110)
  f:SetPoint("CENTER", p, "CENTER", 0, 40)
  K.flat(f, 0.06, 0.055, 0.05, 0.98, 0.45, 0.37, 0.2)
  f:EnableMouse(true)
  f.title = text(f, "GameFontNormal", 1, 0.82, 0, "LEFT")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  f.body = text(f, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -32)
  f.body:SetWidth(436)
  f.edit = K.editbox(f, 436)
  f.edit:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -50)
  f.edit:SetScript("OnEscapePressed", function() this:ClearFocus() f:Hide() end)
  f.close = K.closeButton and K.closeButton(f, function() f:Hide() end)
  if f.close then f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6) end
  -- the Blizzard look: the game's own popup (the dialog border on its
  -- dark background) and its plain close X in the corner
  if UI.Blizz() then
    f.blzSkip = true
    f.SetBackdropColor, f.SetBackdropBorderColor = nil, nil
    f:SetBackdrop(UI.Forever() and UI.BLZ_SOLID_IN or UI.BLZ_WIN)
    if UI.Forever() then f:SetBackdropColor(0.05, 0.045, 0.04, 1) UI.MetalFrame(f) else f:SetBackdropColor(1, 1, 1, 1) end
    f:SetBackdropBorderColor(1, 1, 1, 1)
    f.SetBackdropColor, f.SetBackdropBorderColor = function() end, function() end
    if f.close then f.close:Hide() end
    local c = CreateFrame("Button", nil, f)
    c:SetWidth(32) c:SetHeight(32)
    c:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
    c:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    c:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
    c:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    if UI.Forever() then UI.forever.Close(c) end
    c:SetScript("OnClick", function() f:Hide() end)
    f.close = c
    f.title:ClearAllPoints() f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -18)
    f.body:ClearAllPoints() f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -40)
    f.body:SetWidth(420)
    f.edit:ClearAllPoints() f.edit:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -60)
    f.edit:SetWidth(416)
    f.blzExtra = 18
  end
  f:Hide()
  p.popup = f
  return f
end

-- the raid's Chronicle address, ready to copy
function R2:ShowLink(p)
  local raid = CH:Raid(p.raidId)
  if not raid then return end
  local f = popup(p)
  local url = CH:Link(raid)
  f.title:SetText("This raid on Chronicle")
  f.body:SetText("Press Ctrl+C to copy, then paste it in your browser.")
  f.edit:Show()
  f.edit:SetText(url)
  f.edit:SetFocus()
  f.edit:HighlightText()
  f.edit:SetScript("OnTextChanged", function() if this:GetText() ~= url then this:SetText(url) this:HighlightText() end end)
  f:SetHeight(86 + (f.blzExtra or 0))
  f:Show()
end

-- who was in the log without raid EP that night, and who got it without being in the log
function R2:Attendance(raid)
  local H = sepgp_historyMod
  local got = {}
  if H and H.store then
    for _, e in ipairs(H:store()) do
      if e.kind == "EP" and not e.undone and e.t and e.t >= raid.t - 2 * 3600 and e.t <= raid.t + 8 * 3600 then
        for _, row in ipairs(e.rows or {}) do
          if (row[2] or 0) > 0 then
            if row[1] then got[row[1]] = true end
            if row[3] then got[row[3]] = true end
          end
        end
      end
    end
  end
  local guild = {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
    local n = GetGuildRosterInfo(i)
    if n then guild[n] = true end
  end
  local inLog, missing, extra = {}, {}, {}
  for i in ipairs(raid.pl) do
    local name = CH.who(raid, i)
    if name then
      inLog[name] = true
      if guild[name] and not got[name] then table.insert(missing, name) end
    end
  end
  for name in pairs(got) do if not inLog[name] and guild[name] then table.insert(extra, name) end end
  table.sort(missing) table.sort(extra)
  return missing, extra
end

function R2:ShowCheck(p)
  local raid = CH:Raid(p.raidId)
  if not raid then return end
  local missing, extra = self:Attendance(raid)
  local f = popup(p)
  f.title:SetText("EP check  ·  " .. RK.raidLabel(raid))
  f.edit:Hide()
  local lines = {}
  table.insert(lines, "|cffffd100In the log, no EP that night:|r " ..
    (table.getn(missing) > 0 and table.concat(missing, ", ") or "|cff66dd66nobody|r"))
  table.insert(lines, "")
  table.insert(lines, "|cffffd100EP that night, not in the log:|r " ..
    (table.getn(extra) > 0 and table.concat(extra, ", ") or "|cff66dd66nobody|r"))
  table.insert(lines, "|cff999999(Standby and late joiners show here too. Guild members only.)|r")
  f.body:SetText(table.concat(lines, "\n"))
  f:SetHeight(math.max(110, 50 + (f.blzExtra or 0) + (f.body.GetHeight and f.body:GetHeight() or 60)))
  f:Show()
  return missing, extra
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
function R2:Build(p)
  recordCard(p)
  consumeCards(p)
  p.linkBtn = button(p, "Chronicle Link", function() R2:ShowLink(p) end)
  p.linkBtn:SetPoint("LEFT", p.bossDrop, "RIGHT", 8, 0)
  p.checkBtn = button(p, "Check EP", function() R2:ShowCheck(p) end)
  p.checkBtn:SetPoint("LEFT", p.linkBtn, "RIGHT", 6, 0)
  p.records:Hide() p.cLeft:Hide() p.cRight:Hide() p.linkBtn:Hide() p.checkBtn:Hide()
  if sepgp_rank3 then sepgp_rank3:Build(p) end
end

-- GLOBALS: sepgp_ui, sepgp_chronicle, sepgp_rankkit, sepgp_rank2, sepgp_rank3, sepgp_historyMod, sepgp, GameTooltip, UIParent
