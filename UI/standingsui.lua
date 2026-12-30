-- standingsui.lua
-- The Standings page.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local function admin() return sepgp._isAdmin() end
local checkbox, classText, dropdown, flat, itemString, list = shared.checkbox, shared.classText, shared.dropdown, shared.flat, shared.itemString, shared.list
local text = shared.text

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
