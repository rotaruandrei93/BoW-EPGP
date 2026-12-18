-- The main window (ui.lua): tabs, what officers and raiders see, and that each
-- tab's buttons do the real thing.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI = sepgp_ui

local function click(b, mouse)
  this, arg1 = b, mouse or "LeftButton"
  b.__scripts.OnClick()
end
local function type_(box, t)
  box:SetText(t)
  this = box
  if box.__scripts.OnTextChanged then box.__scripts.OnTextChanged() end
end
local function shown(key) return UI.tabButtons[key].__shown end
local function cellsOf(p)
  local out = {}
  for _, item in ipairs(p.list.data) do table.insert(out, table.concat(item.cells, " | ")) end
  return out
end
local function anyRow(p, pattern)
  for _, c in ipairs(cellsOf(p)) do if string.find(c, pattern) then return c end end
end

local function officerRaid()
  setup({ { "Alice", 3, "{100:50}", { class = "Mage" } }, { "Bob", 3, "{100:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  sepgp_history = nil
  wow.canEditOfficerNote = 1
end

test("standings fill the list area even when GetHeight() comes back short", function()
  officerRaid()
  local m = {}
  for i = 1, 38 do table.insert(m, { "Player" .. i, 3, "{" .. i .. ":10}" }) end
  setup(m)
  UI:Open()
  UI:ShowTab("standings")
  local L = UI.pages.standings.list
  -- what the client gave: a scaled 0.8 GetHeight (275 for a 344 tall list),
  -- while the edges are consistent with each other
  -- (0.8 = sqrt of the player's UI scale 0.64, which gives their 14 rows)
  for _, scale in ipairs({ 0.8, 0.64, 1 }) do
    L.GetHeight = function() return 344 * scale end
    L.GetTop = function() return 500 * scale end
    L.GetBottom = function() return (500 - 344) * scale end
    for r, row in ipairs(L.rows) do
      row.GetTop = function() return (500 - 18 - (r - 1) * 18) * scale end
    end
    L:SetData(L.data)
    eq(L.nrows, 18, "rows shown at scale " .. scale)
    local shownRows = 0
    for _, row in ipairs(L.rows) do if row:IsShown() then shownRows = shownRows + 1 end end
    eq(shownRows, 18, "rows drawn at scale " .. scale)
  end
end)

test("officers get all six tabs and each one opens", function()
  officerRaid()
  UI:Open()
  for _, k in ipairs({ "standings", "points", "log", "loot", "settings", "backups" }) do
    UI:ShowTab(k)
    -- (Decay & Backups: Guild Config's other view, lit as Guild Config)
    local nav = (k == "backups") and "settings" or k
    ok(shown(nav), nav .. " tab shown")
    eq(UI.current, k)
    ok(UI.pages[k].__shown, k .. " page shown")
  end
  UI.frame:Hide()
end)

test("raiders only get Standings and the EP/GP Log", function()
  officerRaid()
  wow.canEditOfficerNote = nil
  UI:Open("points")
  eq(UI.current, "standings", "officer tab refused")
  ok(not shown("points") and not shown("settings") and not shown("backups") and not shown("loot"), "officer tabs hidden")
  ok(shown("standings") and shown("log"), "raider tabs shown")
  UI.frame:Hide()
  wow.canEditOfficerNote = 1
end)

test("standings list the guild by PR, with search", function()
  officerRaid()
  UI:Open("standings")
  local p = UI.pages.standings
  ok(anyRow(p, "Bob.*5%.00"), "Bob at PR 5.00")
  ok(anyRow(p, "Alice.*2%.00"), "Alice at PR 2.00")
  ok(string.find(cellsOf(p)[1], "Bob"), "highest PR first")
  type_(p.find, "ali")
  eq(table.getn(p.list.data), 1, "search")
  type_(p.find, "")
  UI.frame:Hide()
end)

test("standings: In the raid / Guild / Alts, your row pinned, PR bars, the week's change, below min EP", function()
  setup({ { "Alice", 3, "{100:50}", { class = "Mage" } }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{5:10}" },
    { "Altie", 3, "{Alice}", { class = "Priest" } } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  sepgp_history = nil
  sepgp_minep = 10
  wow.player.name = "Alice"
  local day = 86400
  sepgp_historyMod:insert({ id = "w1", t = time() - 2 * day, kind = "EP", rows = { { "Alice", 50 } } })
  sepgp_historyMod:insert({ id = "w2", t = time() - 3 * day, kind = "EP", rows = { { "Carl", 5 } } })
  sepgp_historyMod:insert({ id = "w3", t = time() - 20 * day, kind = "EP", rows = { { "Bob", 40 } } })
  sepgp_ui_state = nil
  UI:Open("standings")
  local p = UI.pages.standings
  click(p.seg.btns.guild)
  eq(p.view, "guild")
  eq(table.getn(p.list.data), 3, "Alice, Bob, Carl")
  local by = {}
  for _, d in ipairs(p.list.data) do by[d.name] = d end
  -- place, the week's change
  eq(by.Bob.place, 1) eq(by.Alice.place, 2)
  ok(string.find(by.Alice.cells[7], "%+1%.00"), "Alice +1.00 this week: " .. by.Alice.cells[7])
  ok(string.find(by.Bob.cells[7], "0"), "Bob unchanged: " .. by.Bob.cells[7])
  ok(string.find(by.Carl.cells[7], "new"), "Carl is new: " .. by.Carl.cells[7])
  -- below min EP: greyed in place, with a note
  ok(by.Carl.lowEP and by.Carl.alpha < 1 and string.find(by.Carl.cells[1], "below min EP"), "Carl greyed")
  -- the PR bar: the best PR fills it
  local r1 = p.list.rows[1]
  eq(r1.item.name, "Bob")
  ok(r1.prBar:IsShown(), "a PR bar")
  eq(r1.num:GetText(), "1")
  -- your row, pinned on top
  ok(string.find(p.pin.cells[1]:GetText(), "You.*Alice"), p.pin.cells[1]:GetText())
  eq(p.pin.num:GetText(), "2")
  ok(by.Alice.bg, "your row is marked in the list too")
  -- In the raid: Carl isn't in it
  click(p.seg.btns.raid)
  eq(sepgp_raidonly, true)
  eq(table.getn(p.list.data), 2, "the raid only")
  -- Alts: each alt with its main's points
  click(p.seg.btns.alts)
  eq(table.getn(p.list.data), 1)
  eq(p.list.data[1].name, "Altie")
  ok(string.find(p.list.data[1].cells[1], "Altie.*Alice"), p.list.data[1].cells[1])
  eq(p.list.data[1].ep, 100)
  eq(sepgp_ui_state.standView, "alts", "the view is remembered")
  -- the header line: the find box and class filter on the same line as the tabs
  local _, _, _, _, fy = p.find:GetPoint(1)
  ok(fy > -10, "find on the top line")
  click(p.seg.btns.guild)
  sepgp_minep = 0
  wow.player.name = "Officer"
  UI.frame:Hide()
end)

test("Points: EP to the raid with a reason", function()
  officerRaid()
  UI:Open("points")
  local p = UI.pages.points
  type_(p.amount, "5")
  eq(p.award.label:GetText(), "Award 5 EP to 3 Raiders", "button says what it does")
  click(p.award)
  eq(note("Alice"), "{105:50}")
  local l = sepgp_historyMod:store()
  eq(l[table.getn(l)].reason, "Raid EP")
  UI.frame:Hide()
end)

test("Points: GP to one player is logged with its reason, not the bid item", function()
  officerRaid()
  sepgp.bid_item = { name = "Thunderfury" }
  UI:Open("points")
  local p = UI.pages.points
  type_(p.player, "bob")
  click(p.gpBox)
  type_(p.amt, "30")
  type_(p.why, "Bought consumables")
  eq(p.give.label:GetText(), "Give +30 GP to Bob")
  click(p.give)
  eq(note("Bob"), "{100:50}")
  local l = sepgp_historyMod:store()
  local e = l[table.getn(l)]
  eq(e.reason, "Bought consumables")
  eq(e.item, "", "not charged for the bid item")
  ok(not wow.said("for Thunderfury"), "audit line doesn't name the bid item")
  sepgp.bid_item = {}
  UI.frame:Hide()
end)

test("Points: an unknown player is refused", function()
  officerRaid()
  UI:Open("points")
  local p = UI.pages.points
  type_(p.player, "Nobody")
  type_(p.amt, "5")
  click(p.give)
  eq(table.getn(sepgp_historyMod:store()), 0, "nothing given")
  UI.frame:Hide()
end)

test("EP/GP Log: entries, filter, and Undo for officers", function()
  officerRaid()
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  sepgp:givename_ep("Alice", 5, "Manual")
  UI:Open("log")
  local p = UI.pages.log
  eq(table.getn(p.list.data), 2)
  type_(p.filter, "Bob")
  eq(table.getn(p.list.data), 1, "filtered to Bob")
  ok(p.undo.enabledState == false, "nothing picked: Undo waits")
  local row = p.list.rows[1]
  click(row)
  ok(p.undo.enabledState and p.move.enabledState, "Undo and Move on a GP charge")
  ok(string.find(p.strip.sel:GetText(), "Bob"), "the strip says which")
  click(p.undo)
  eq(wow.lastPopup, "SEPGP_HISTORY_UNDO")
  wow.canEditOfficerNote = nil
  p:Refresh()
  ok(not p.undo.__shown, "raiders get no Undo")
  wow.canEditOfficerNote = 1
  UI.frame:Hide()
end)

test("Settings: Save applies the values and pushes them to the guild", function()
  officerRaid()
  sepgp_progress, sepgp_decay, sepgp_discount = "T3", 0.9, 0.25
  UI:Open("settings")
  local p = UI.pages.settings
  local b = p.boxes
  eq(b.decay:GetText(), "10", "decay shown as a %")
  eq(b.offspec:GetText(), "25", "offspec shown as a %")
  wow.reset()
  p.v.tier = "T2"
  b.decay:SetText("20")
  b.offspec:SetText("50")
  b.boss:SetChecked(true)
  p:Save()
  eq(sepgp_progress, "T2", "tier saved")
  eq(sepgp_decay, 0.8, "decay saved")
  eq(sepgp_discount, 0.5, "offspec saved")
  eq(sepgp_bossaward_auto, true, "boss auto saved")
  local pushed = false
  for _, m in ipairs(wow.addon) do if string.find(m[2] or "", "^SETTINGS;T2") then pushed = true end end
  ok(pushed, "pushed to the guild")
  sepgp_bossaward_auto = nil
  UI.frame:Hide()
end)

test("Settings: a roster update doesn't wipe unsaved edits", function()
  officerRaid()
  UI:Open("settings")
  local b = UI.pages.settings.boxes
  b.decay:SetText("33")
  UI:RefreshSoon()
  wow.advance(2)
  eq(b.decay:GetText(), "33", "edit kept")
  UI.frame:Hide()
end)

test("Settings: out-of-range values are refused", function()
  officerRaid()
  sepgp_progress = "T3"
  UI:Open("settings")
  local p = UI.pages.settings
  p.v.tier = "T1"
  sepgp_bidtimer = 500 -- shows 500 in the box, outside 3-30
  p:Refresh()
  p.v.tier = "T1"
  p:Save()
  eq(sepgp_progress, "T3", "nothing saved")
  sepgp_bidtimer = 10
  UI.frame:Hide()
end)

test("Decay & Backups: backups listed with Restore", function()
  officerRaid()
  sepgp:backupNotes("manual")
  UI:Open("backups")
  local p = UI.pages.backups
  ok(p.slots[1].__shown, "backup shown")
  ok(not p.slots[2].__shown, "only one")
  click(p.slots[1].restore)
  eq(wow.lastPopup, "SEPGP_CONFIRM_RESTORE")
  UI.frame:Hide()
end)

test("Loot tab lists the loot with the GP charged", function()
  officerRaid()
  local d = lootData(SWORD, 50)
  d[sepgp.loot_index.player] = "Bob"
  d[sepgp.loot_index.action] = sepgp.VARS.osgp
  sepgp_looted = { d }
  UI:Open("loot")
  local lp = UI.pages.loot
  ok(lp.list.data[1].header and string.find(lp.list.data[1].cells[2], "1 item · 12 GP"), "day: " .. tostring(cellsOf(lp)[1]))
  ok(anyRow(lp, "Thunderfury.*OS|r | .*12"), "row: " .. tostring(cellsOf(lp)[2]))
  ok(string.find(lp.sumText:GetText(), "OS|r 1"), lp.sumText:GetText())
  -- find and the bid filter
  lp.find:SetText("alice") lp:Refresh()
  eq(table.getn(lp.list.data), 0, "nobody called Alice")
  ok(lp.empty.__shown, "says nothing matches")
  lp.find:SetText("") lp.bidFilter = "MS" lp:Refresh()
  eq(table.getn(lp.list.data), 0, "no MS")
  lp.bidFilter = "OS" lp:Refresh()
  eq(table.getn(lp.list.data), 2, "the OS one")
  lp.bidFilter = nil
  -- two nights: the night's weekday and zone, a D/E tag, "to trade"
  local thisYear = tonumber(date("%Y", time()))
  local function at(m, dd, hm) return string.format("%s/%02d %s:00", m, dd, hm) end
  local a = lootData(SWORD, 50)
  a[sepgp.loot_index.player] = "Alice" a[sepgp.loot_index.action] = sepgp.VARS.msgp
  a[sepgp.loot_index.time] = at("Jan", 2, "21:10")
  sepgp:addOrUpdateLoot(a)
  local b = lootData(SWORD, 50)
  b[sepgp.loot_index.player] = "Bob" b[sepgp.loot_index.action] = sepgp.VARS.bankde
  b[sepgp.loot_index.time] = at("Jan", 1, "20:00")
  b[sepgp.loot_index.zone] = "Blackwing Lair"
  sepgp_looted = { a, b }
  sepgp._pendingTrades = { { to = "Alice", link = SWORD } }
  lp:Refresh()
  local heads = {}
  for _, it in ipairs(lp.list.data) do if it.header then table.insert(heads, it.cells[2]) end end
  eq(table.getn(heads), 2, "two nights")
  local wd = date("%a", time({ year = thisYear, month = 1, day = 2, hour = 12 }))
  if time({ year = thisYear, month = 1, day = 2, hour = 12 }) > time() + 86400 then
    wd = date("%a", time({ year = thisYear - 1, month = 1, day = 2, hour = 12 }))
  end
  ok(string.find(heads[1], wd .. " Jan 02.-Molten Core · 1 item · 50 GP"), heads[1])
  ok(string.find(heads[2], "Jan 01.-Blackwing Lair · 1 item · 0 GP"), heads[2])
  ok(anyRow(lp, "Alice.-to trade.-MS"), "to trade: " .. tostring(cellsOf(lp)[2]))
  ok(anyRow(lp, "Bob.-D/E"), "the D/E tag")
  ok(string.find(lp.sumText:GetText(), "D/E|r 1"), lp.sumText:GetText())
  sepgp._pendingTrades = nil
  sepgp_looted = {} lp:Refresh()
  ok(lp.empty.__shown and string.find(lp.empty:GetText(), "No loot yet"), "empty")
  UI.frame:Hide()
end)

test("minimap: click opens the window, Shift+Click the log, menu fits the role", function()
  officerRaid()
  sepgp:OnClick("LeftButton")
  ok(UI.frame.__shown, "opened")
  sepgp:OnClick("LeftButton")
  ok(not UI.frame.__shown, "closed again")
  wow.shift = 1
  sepgp:OnClick("LeftButton")
  wow.shift = nil
  eq(UI.current, "log")
  UI.frame:Hide()
  local function texts()
    local t = {}
    for _, it in ipairs(UI:MenuFlat()) do if it.text then t[it.text] = true end end
    return t
  end
  local o = texts()
  ok(o["Points"] and o["Settings"] and o["Guild config"] and o["Undo my last award"], "officer entries")
  wow.canEditOfficerNote = nil
  local r = texts()
  ok(not r["Points"] and not r["Guild config"] and r["Settings"] and r["My EP/GP history"], "raider entries")
  wow.canEditOfficerNote = 1
end)

test("minimap tooltip: your points and place in the raid", function()
  officerRaid()
  wow.find("Officer").officernote = "{300:100}"
  sepgp:rosterChanged()
  local s = UI:MyStanding()
  eq(s.ep, 300) eq(s.gp, 100)
  eq(s.place, 2, "behind Bob (PR 5), ahead of Alice (PR 2)")
  eq(s.total, 3)
  -- the card: place in the guild, the week's change, tonight
  sepgp_historyMod:insert({ id = "c1", t = time() - 60, kind = "EP", rows = { { "Officer", 40 } } })
  sepgp_historyMod:insert({ id = "c2", t = time() - 30, kind = "GP", rows = { { "Officer", 20 } }, item = "[Sword]" })
  UI:MyCard(s)
  eq(s.gplace, 2) eq(s.gtotal, 3)
  eq(s.tep, 40) eq(s.tgp, 20) eq(s.titem, "[Sword]")
  eq(string.format("%.2f", s.week), "-0.25", "3.25 a week ago (260/80), 3.00 now")
  eq(UI.ordinal(1), "1st") eq(UI.ordinal(2), "2nd") eq(UI.ordinal(13), "13th") eq(UI.ordinal(22), "22nd")
  -- the tooltip builds without errors
  local lines = {}
  local cat = { AddLine = function(_, ...) for i = 1, table.getn(arg) do table.insert(lines, tostring(arg[i])) end end }
  local T = AceLibrary("Tablet-2.0")
  local oldAdd, oldHint = T.AddCategory, T.SetHint
  T.AddCategory = function() return cat end
  T.SetHint = function(_, h) table.insert(lines, h) end
  sepgp:OnTooltipUpdate()
  T.AddCategory, T.SetHint = oldAdd, oldHint
  local all = table.concat(lines, "\n")
  ok(string.find(all, "2nd in the raid · 2nd in the guild"), all)
  ok(string.find(all, "Tonight:.-%+40 EP.-%+20 GP.-%[Sword%]"), "tonight")
  ok(string.find(all, "%-0%.25 PR this week"), "the week")
  ok(string.find(all, "Click: window · Shift%+click: log · Right%-click: menu"), "hint")
end)

test("old entry points open the new window", function()
  officerRaid()
  sepgp_standings:Toggle(true)
  eq(UI.current, "standings")
  sepgp_loot:Toggle(true)
  eq(UI.current, "loot")
  sepgp_logs:Toggle(true)
  eq(UI.current, "log")
  UI.frame:Hide()
end)

test("a list text too wide for its column is written smaller, not cut off", function()
  local size, sets = 10, 0
  local fs = { fontObject = "GameFontHighlightSmall", text = "Ironshield the Long" }
  function fs:GetWidth() return 80 end
  function fs:GetStringWidth() return string.len(self.text) * size * 0.5 end
  function fs:SetFont(_, s) size = s sets = sets + 1 end
  function fs:GetText() return self.text end
  function fs:SetText(t) self.text = t end
  getglobal("GameFontHighlightSmall").GetFont = function() return "F", 10, "" end
  UI.FitText(fs)
  ok(fs.fitSize and fs.fitSize < 10 and fs.fitSize >= 7.5, tostring(fs.fitSize))
  -- a short text in the same cell: back to the full size
  fs.text = "Ann"
  UI.FitText(fs)
  eq(fs.fitSize, nil) eq(size, 10)
  -- never below three quarters
  fs.text = string.rep("x", 60)
  UI.FitText(fs)
  eq(fs.fitSize, 7.5)
end)

test("a long menu is one column that scrolls, opening on the entry ticked", function()
  local items = {}
  for i = 1, 30 do table.insert(items, { text = "Raid " .. i, checked = i == 25, func = function() end }) end
  local m = UI:OpenMenu(UIParent, items, 150)
  local shown, xs = {}, {}
  for i = 1, 30 do
    local r = m.rows[i]
    if r:IsShown() then table.insert(shown, i) local _, _, _, x = r:GetPoint(1) xs[x] = true end
  end
  eq(table.getn(shown), 16, "16 rows shown")
  local n = 0 for _ in pairs(xs) do n = n + 1 end
  eq(n, 1, "one column")
  ok(shown[1] <= 25 and shown[16] >= 25, "the ticked one in view")
  ok(m.sbar and m.sbar:IsShown(), "a scroll bar")
  -- the wheel
  this, arg1 = m, 10 m.__scripts.OnMouseWheel()
  ok(m.rows[1]:IsShown() and not m.rows[17]:IsShown(), "up to the top")
  this, arg1 = m, -20 m.__scripts.OnMouseWheel()
  ok(m.rows[30]:IsShown() and not m.rows[14]:IsShown(), "down to the end")
  UI:CloseMenu()
  -- a short one: no bar
  m = UI:OpenMenu(UIParent, { { text = "A" }, { text = "B" } }, 100)
  ok(not (m.sbar and m.sbar:IsShown()), "no bar when it fits")
  UI:CloseMenu()
end)

test("the raid list's dates are in three parts that line up", function()
  local row = CreateFrame("Button", nil, UIParent)
  row.cells = { row:CreateFontString(nil, "OVERLAY") }
  local t = time({ year = 2026, month = 12, day = 5, hour = 21, min = 0 })
  UI.WhenParts(row, { when = t, cells = { "" } })
  ok(row.when[1]:GetText() == date("%a", t), "the day name alone: " .. tostring(row.when[1]:GetText()))
  ok(row.when[2]:GetText() == "5", "the day without a leading 0: " .. tostring(row.when[2]:GetText()))
  ok(row.when[3]:GetText() == "21:00", "the time alone")
  ok(row.when[1].__justify == "LEFT" and row.when[2].__justify == "RIGHT" and row.when[3].__justify == "RIGHT",
    "names start together, numbers and times end together")
  UI.WhenParts(row, { cells = { "" } })
  ok(row.when[1]:GetText() == "" and row.when[3]:GetText() == "", "no date: empty")
end)

runTests()
