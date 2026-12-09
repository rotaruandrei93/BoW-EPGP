-- Start of raid checklist, end of raid wrap-up (tools.lua, insights.lua)
dofile((arg[1] or ".") .. "/tests/lib.lua")

local T, I, UI = sepgp_toolsMod, sepgp_insights, sepgp_ui
local function find(rows, what)
  for _, r in ipairs(rows) do if r.what == what then return r end end
end

test("checklist: not in a raid", function()
  setup({})
  local rows = T:Checklist()
  eq(rows[1].state, "warn")
  ok(string.find(rows[1].text, "not in a raid"))
end)

test("checklist: loot method, offline raiders, outsiders, standby, boss EP", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{80:50}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, nil }, { "Pugzor", 60, 1 } })
  sepgp_lootmode = "epgp"
  wow.lootMethod = "group"
  local rows = T:Checklist()
  eq(find(rows, "Raid").text, "4 in the raid.")
  eq(find(rows, "Loot method").state, "warn")
  ok(string.find(find(rows, "Offline").text, "Bob"), "offline")
  ok(string.find(find(rows, "Not in the guild").text, "Pugzor"), "outsider")
  ok(find(rows, "Standby"), "standby line")
  ok(find(rows, "Boss-kill EP"), "boss EP line")
  wow.lootMethod, wow.lootMasterRaidID = "master", 1
  eq(find(T:Checklist(), "Loot method").state, "ok")
  sepgp_lootmode = nil
end)

test("checklist: soft-reserve raid without an import", function()
  setup({ { "Alice", 3, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 } })
  sepgp_lootmode = "sr"
  sepgp_softres = nil
  local r = find(T:Checklist(), "Soft-reserves")
  eq(r.state, "warn")
  sepgp_lootmode = nil
end)

test("checklist window: lists the checks and counts what to look at", function()
  setup({ { "Alice", 3, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, nil } })
  sepgp_lootmode = "epgp"
  wow.lootMethod = "group"
  local f = UI:Checklist()
  ok(f:IsShown())
  ok(string.find(f.note:GetText(), "to look at"), f.note:GetText())
  f:Hide()
  sepgp_lootmode = nil
end)

test("a long list of names is cut to one line", function()
  eq(T.few({ "A", "B", "C", "D", "E", "F" }), "A, B, C, D and 2 more")
  eq(T.few({ "A", "B" }), "A, B")
end)

test("wrap-up: the night's standings, before and after, and one line for raid chat", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:40}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  sepgp_history = nil
  sepgp:givename_ep("Alice", 50)          -- 150:50 -> PR 3.0 (was 2.0)
  sepgp:givename_gp("Bob", 40)            -- 100:80 -> PR 1.25 (was 2.5)
  local rows = I:NightStandings()
  local by = {}
  for _, r in ipairs(rows) do by[r.name] = r end
  eq(by.Alice.place, 1) eq(by.Alice.place0, 2)
  eq(by.Bob.place, 2) eq(by.Bob.place0, 1)
  local text = table.concat(I:WrapUp(), "\n")
  ok(string.find(text, "Standings after tonight %(2 players%)"), text)
  ok(string.find(text, "1%. Alice  PR 3%.00 %(was 2%.00, up 1%)  %+50 EP  %+0 GP"), text)
  local line = I:WrapUpLine()
  ok(string.find(line, "^BoW%-EPGP tonight: "), line)
end)

test("Your night: shown once when you leave the raid, with EP, items, PR and place", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:40}" } })
  sepgp_history = nil
  wow.player.name = "Alice"
  sepgp._playerName = "Alice"
  raid({ { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  wow.fire("RAID_ROSTER_UPDATE")
  -- an officer's awards reach Alice's log
  local H = sepgp_historyMod
  H:insert({ id = "O:1", t = time(), by = "Officer", kind = "EP", reason = "Raid EP", rows = { { "Alice", 50 }, { "Bob", 50 } } })
  H:insert({ id = "O:2", t = time(), by = "Officer", kind = "GP", item = "[Choker]", spec = "MS", rows = { { "Alice", 20 } } })
  wow.find("Alice").officernote = "{150:70}"
  wow.find("Bob").officernote = "{150:40}"
  sepgp:rosterChanged()
  UI:State().nightShown = nil
  raid({})
  wow.fire("RAID_ROSTER_UPDATE")
  local f = sepgp_mynight.frame
  ok(f and f:IsShown(), "shown")
  local text = {}
  for _, fs in ipairs(f.lines) do if fs:IsShown() then table.insert(text, fs:GetText()) end end
  text = table.concat(text, "\n")
  ok(string.find(text, "%+50 EP"), text)
  ok(string.find(text, "Won %[Choker%] %(MS%), 20 GP"), text)
  ok(string.find(text, "PR 2%.14"), text)
  ok(string.find(text, "Place 2 of 2"), text)
  -- once a night
  f:Hide()
  raid({ { "Alice", 60, 1 } }) wow.fire("RAID_ROSTER_UPDATE")
  raid({}) wow.fire("RAID_ROSTER_UPDATE")
  ok(not f:IsShown(), "not again tonight")
  -- off in Settings
  UI:State().nightShown = nil
  sepgp_anim:SetPref("nightSummary", false)
  raid({ { "Alice", 60, 1 } }) wow.fire("RAID_ROSTER_UPDATE")
  raid({}) wow.fire("RAID_ROSTER_UPDATE")
  ok(not f:IsShown(), "turned off")
  sepgp_anim:SetPref("nightSummary", true)
  wow.player.name, sepgp._playerName = "Officer", "Officer"
end)

test("PR over time: worked back from the points now through the log", function()
  setup({ { "Alice", 3, "{90:50}" } })
  sepgp_history = nil
  local H = sepgp_historyMod
  local now, wk = time(), 7 * 86400
  H:insert({ id = "a", t = now - 2.5 * wk, by = "Officer", kind = "EP", rows = { { "Alice", 50 } } })
  H:insert({ id = "b", t = now - 1.5 * wk, by = "Officer", kind = "NOTE", reason = "Decay 10%", rows = {} })
  H:insert({ id = "c", t = now - 0.5 * wk, by = "Officer", kind = "GP", item = "[X]", rows = { { "Alice", 5 } } })
  local pts = I:PRTrend("Alice", 3)
  eq(table.getn(pts), 4)
  -- now: 90/50; before the GP: 90/45; before the decay: 100/50; before the EP: 50/50
  eq(string.format("%.2f", pts[4].pr), "1.80")
  eq(string.format("%.2f", pts[3].pr), "2.00")
  eq(string.format("%.2f", pts[2].pr), "2.00")
  eq(string.format("%.2f", pts[1].pr), "1.00")
  -- a reset is as far back as it goes
  H:insert({ id = "d", t = now - 2.2 * wk, by = "Officer", kind = "NOTE", reason = "Reset to 0/10", rows = {} })
  pts = I:PRTrend("Alice", 3)
  eq(pts[1].pr, nil, "before the reset: unknown")
  -- the EP/GP Log tab shows it for one player
  UI:Open("log")
  local p = UI.pages.log
  p.filter:SetText("Alice") p:Refresh()
  ok(p.trend:IsShown(), "shown for a player")
  p.filter:SetText("") p:Refresh()
  ok(not p.trend:IsShown(), "not for everyone")
  UI.frame:Hide()
end)

runTests()
