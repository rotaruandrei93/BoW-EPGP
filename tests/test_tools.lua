-- Officer and raid tools: raid addon check, decay preview, note space,
-- officers' settings, attendance report, standby from the guild, the
-- soft-reserve checks, Standings sort and remembered state, the bid window's
-- extra lines, and the rehearsal.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local T, UI, I, H = sepgp_toolsMod, sepgp_ui, sepgp_insights, sepgp_historyMod
local DAY = 86400

local function click(b, mouse)
  this, arg1 = b, mouse or "LeftButton"
  b.__scripts.OnClick()
end
local function sent(pattern)
  for _, a in ipairs(wow.addon) do if string.find(a[2] or "", pattern) then return a end end
end
-- what was said in chat (not our own prints)
local function said()
  local n = 0
  for _, c in ipairs(wow.chat) do if c[1] ~= "LOCAL" then n = n + 1 end end
  return n
end
local function sentCount()
  local n = 0
  for _, a in ipairs(wow.addon) do if a[1] == sepgp.VARS.prefix then n = n + 1 end end
  return n
end
local function guild()
  setup({ { "Alice", 1, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" },
          { "Dana", 3, "{50:20}" }, { "Eve", 3, "{8:20}" }, { "Bobalt", 4, "{Bob}" } })
  sepgp_history, sepgp_standby = nil, nil
  T.check, T.officers, T.asked = nil, {}, nil
end
local function raidOf(list)
  local r = {}
  for _, n in ipairs(list) do table.insert(r, { n[1], 60, n[2] ~= false and 1 or nil }) end
  raid(r)
end

test("raid addon check: who has the addon, which version, who has none", function()
  guild()
  raidOf({ { "Officer" }, { "Alice" }, { "Bob", false }, { "Carl" }, { "Dana" } })
  local was = sepgp._versionString
  sepgp._versionString = "5.1"
  local f = UI:RaidCheck()
  ok(sent("^VERQ;"), "asked the raid")
  addonMsg("VERA;5.1", "Alice", "RAID")
  addonMsg("VERA;5.0.3", "Carl", "RAID")
  local states = {}
  for _, r in ipairs(T:CheckRows()) do states[r.name] = r.state end
  eq(states.Officer, "ok") eq(states.Alice, "ok") eq(states.Carl, "old")
  eq(states.Bob, "offline") eq(states.Dana, "waiting", "still waiting for Dana")
  wow.advance(5)
  states = {}
  for _, r in ipairs(T:CheckRows()) do states[r.name] = r.state end
  eq(states.Dana, "none", "no answer = no addon")
  eq(T:CheckRows()[1].name, "Dana", "missing first")
  ok(string.find(f.note:GetText(), "1 without the addon, 1 on an older version"), f.note:GetText())
  eq(table.getn(f.list.data), 5)
  -- a raider's client answers the question
  wow.reset()
  addonMsg("VERQ;0", "Alice", "RAID")
  ok(sent("^VERA;5%.1"), "answered with our version")
  -- not from outside the raid
  wow.reset()
  addonMsg("VERQ;0", "Eve", "RAID")
  ok(not sent("^VERA;"), "Eve is not in the raid")
  sepgp._versionString = was
  eq(T.vernum("5.1") > T.vernum("5.0.3"), true)
end)

test("the raid leader checks the raid by itself and whispers once who has an older version", function()
  guild()
  raidOf({ { "Officer" }, { "Alice" }, { "Carl" }, { "Dana" } })
  local was = sepgp._versionString
  sepgp._versionString = "5.6.5-Blades of Wrynn"
  wow.raidLeader = true
  T.nudged, T.srTold, T.check, T.lastCount = {}, {}, nil, 0
  wow.reset()
  wow.fire("RAID_ROSTER_UPDATE")
  wow.advance(9)
  ok(sent("^VERQ;"), "asked the raid once it settled")
  addonMsg("VERA;5.6.5-Blades of Wrynn", "Alice", "RAID")
  addonMsg("VERA;5.6.2-Blades of Wrynn", "Carl", "RAID")
  wow.advance(6)
  local toCarl
  for _, m in ipairs(wow.chat) do if m[1] == "WHISPER" and m[3] == "Carl" then toCarl = m[2] end end
  ok(toCarl and string.find(toCarl, "You have 5%.6%.2; 5%.6%.5 is out") and string.find(toCarl, T.URL, 1, true), tostring(toCarl))
  for _, m in ipairs(wow.chat) do ok(not (m[1] == "WHISPER" and (m[3] == "Alice" or m[3] == "Dana")), "only Carl: " .. m[2]) end
  -- once: someone joins, the raid is checked again, Carl isn't told twice
  wow.chat = {}
  table.insert(wow.raid, { name = "Eve", class = "Mage", online = true })
  wow.fire("RAID_ROSTER_UPDATE")
  wow.advance(9)
  addonMsg("VERA;5.6.2-Blades of Wrynn", "Carl", "RAID")
  wow.advance(6)
  for _, m in ipairs(wow.chat) do ok(not (m[1] == "WHISPER" and m[3] == "Carl"), "told once") end
  -- off in Settings: no whisper
  sepgp_anim:SetPref("versionNudge", false)
  T.nudged = {}
  T:RaidCheck()
  addonMsg("VERA;5.6.2-Blades of Wrynn", "Carl", "RAID")
  wow.advance(5)
  wow.chat = {}
  T:Nudge()
  eq(table.getn(wow.chat), 0, "off")
  sepgp_anim:SetPref("versionNudge", true)
  -- not the leader nor the master looter: no whispers
  wow.raidLeader = nil
  T.nudged = {}
  T:Nudge()
  eq(table.getn(wow.chat), 0, "only the leader")
  sepgp._versionString = was
end)

test("decay preview: EP, GP and PR after decay, below minimum EP flagged, nothing changed", function()
  guild()
  sepgp_decay, sepgp_minep = 0.9, 95
  local rows = T:DecayPreview()
  local alice
  for _, r in ipairs(rows) do if r.name == "Alice" then alice = r end end
  eq(alice.ep2, 90) eq(alice.gp2, 45)
  eq(alice.belowMin, true, "100 >= 95, then 90 < 95")
  local carl
  for _, r in ipairs(rows) do if r.name == "Carl" then carl = r end end
  eq(carl.belowMin, false, "already below: not newly flagged")
  local f = UI:DecayPreview()
  ok(string.find(f.note:GetText(), "Decay of 10%%.*Minimum EP is 95: 2 would fall below"), f.note:GetText())
  eq(note("Alice"), "{100:50}", "nothing written")
  -- the Preview button on the Decay & Backups tab
  UI:Open("backups")
  ok(UI.pages.backups.preview, "Preview button")
end)

test("officer note space: notes close to 31 characters", function()
  guild()
  wow.member("Grim", 3, "{12345:23456}{X:Grimtoothxyzw}")   -- 30 characters
  wow.member("Ok", 3, "{1:2}")
  local rows = T:NoteSpace()
  eq(table.getn(rows), 1)
  eq(rows[1].name, "Grim") eq(rows[1].left, 1)
  local f = UI:NoteSpace()
  ok(string.find(f.list.data[1].cells[3], "1"), "1 left")
  ok(string.find(f.note:GetText(), "1 notes have 5 or fewer"), f.note:GetText())
end)

test("officers' settings: who has the same settings as you", function()
  guild()
  wow.member("Carla", 1, "")
  UI:Open("settings")
  local p = UI.pages.settings
  click(p.askOfficers)
  ok(sent("^SETQ;"), "asked the officers")
  ok(string.find(p.officers:GetText(), "No officer has answered"), p.officers:GetText())
  -- Alice (officer) has ours; Carla a different decay; Bob is no officer
  addonMsg("SETSTATE;T3:0.25:0.9:0:false:1;0", "Alice")
  addonMsg("SETSTATE;T3:0.25:0.85:0:false:1;50", "Carla")
  addonMsg("SETSTATE;T1:0.5:0.5:0:false:1;0", "Bob")
  local text = p.officers:GetText()
  ok(string.find(text, "Alice: Same"), text)
  ok(string.find(text, "Carla: Decay Differ %(Theirs Is Newer%)"), text)
  ok(not string.find(text, "Bob"), "only officers")
  -- we answer an officer's question
  wow.reset()
  addonMsg("SETQ;0", "Alice")
  ok(sent("^SETSTATE;T3:0%.25:0%.9:0:false:1;"), "answered")
end)

test("attendance report: nights attended and who missed the last nights", function()
  guild()
  local n = 0
  local function put(daysAgo, names)
    n = n + 1
    local rows = {}
    for _, nm in ipairs(names) do table.insert(rows, { nm, 5 }) end
    H:insert({ id = "a" .. n, t = wow.time - daysAgo * DAY, by = "Officer", kind = "EP", reason = "On time", rows = rows })
  end
  put(5, { "Officer", "Alice", "Bob", "Carl", "Eve" })
  put(4, { "Officer", "Alice", "Bob", "Dana", "Eve" })
  put(3, { "Officer", "Alice", "Bob", "Dana", "Eve" })
  put(2, { "Officer", "Alice", "Bob", "Dana", "Eve" })
  local text = table.concat(T:AttendanceLines(3), "\n")
  ok(string.find(text, "last 4 raid nights"), text)
  ok(string.find(text, "Missed the last 3 nights %(1%): Carl"), text)
  ok(string.find(text, " 1/4   25%%  Carl"), text)
  -- on the Raid night tab
  UI:Open("raidnight")
  local p = UI.pages.raidnight
  p.night = "attendance"
  p:Refresh()
  ok(string.find(p.box:GetText(), "Nights attended"), "report shown")
end)

test("standby: add the online guild members who aren't in the raid", function()
  guild()
  wow.find("Dana").online = nil
  wow.find("Carl").level = 58
  raidOf({ { "Officer" }, { "Alice" } })
  local names = T:OnlineNotInRaid()
  eq(table.concat(names, ","), "Bob,Eve", "online, 60, not an alt, not in the raid")
  UI:Open("points")
  click(UI.pages.points.sbOnline)
  eq(table.concat(sepgp_standbyMod:Names(), ","), "Bob,Eve")
  click(UI.pages.points.sbOnline)
  eq(table.getn(sepgp_standbyMod:Names()), 2, "no doubles")
end)

test("soft-reserve checks: wrong raid, raiders without a reserve, reminder", function()
  guild()
  local SR = sepgp_softresMod
  raidOf({ { "Officer" }, { "Alice" }, { "Bob" } })
  sepgp_softres = { id = "ABC", instances = { "Molten Core" }, list = { { name = "Alice", item = 1, items = {} } } }
  wow.zone = "Zul'Gurub"
  ok(SR:WrongRaid(), "the import is for Molten Core")
  wow.zone = "Molten Core"
  ok(not SR:WrongRaid(), "same raid")
  sepgp_softres.instances = { "Karazhan" }
  wow.zone = "Tower of Karazhan"
  ok(not SR:WrongRaid(), "any Karazhan name matches")
  wow.zone = nil
  -- Alice reserved, Bob and you did not: whisper both a reminder
  sepgp_softres = { raid = "ABC", players = { Alice = { 1 } }, items = { [1] = { { name = "Alice", rolls = 1 } } } }
  eq(table.concat(SR:NoReserve(), ","), "Bob,Officer")
  wow.reset()
  eq(SR:Remind(), 2)
  ok(wow.said("Raid ID: ABC", "WHISPER"), "reminder whispered")
  UI:Open("softres")
  local p = UI.pages.softres
  eq(p.remind.label:GetText(), "Remind (2)")
  ok(string.find(p.info:GetText(), "No reserve: Bob, Officer"), p.info:GetText())
  sepgp_softres = nil
end)

test("Standings: click a header to sort, the sort and class filter are remembered", function()
  guild()
  sepgp_ui_state = nil
  UI:Open("standings")
  local p = UI.pages.standings
  p.list.onHeaderClick(3)   -- EP, highest first
  eq(p.list.data[1].ep >= p.list.data[2].ep, true)
  eq(sepgp_ui_state.sortBy, "ep")
  p.list.onHeaderClick(1)   -- name, A to Z
  eq(p.list.data[1].name, "Alice")
  p.list.onHeaderClick(1)   -- Z to A
  eq(p.list.data[1].name, "Eve")
  p.list.onHeaderClick(1)   -- back to PR order
  eq(sepgp_ui_state.sortBy, nil)
  p.list.onHeaderClick(6)   -- attendance
  eq(sepgp_ui_state.sortBy, "att")
  UI:Open("loot")
  eq(sepgp_ui_state.tab, "loot", "last tab remembered")
  UI.frame:Hide()
  UI.current = nil
  UI:Open()
  eq(UI.current, "loot", "opens on the last tab")
end)

local ITEM = "|cffa335ee|Hitem:16921:0:0:0|h[Halo of Transcendence]|h|r"

test("bid window: the item's past, what you wear, below minimum EP", function()
  guild()
  sepgp_minep = 60
  H:insert({ id = "g1", t = wow.time - 14 * DAY, by = "Officer", kind = "GP", item = ITEM, rows = { { "Bob", 50 } } })
  H:insert({ id = "g2", t = wow.time - 30 * DAY, by = "Officer", kind = "GP", item = ITEM, rows = { { "Carl", 50 } } })
  local h = I:ItemHistory(ITEM)
  eq(h.count, 2) eq(h.last, "Bob")
  eq(h.text, "Last won by Bob, 2 weeks ago · 2 in the guild")
  wow.items[16921] = { "Halo of Transcendence", "item:16921:0:0:0", 4, 60, "Armor", "Cloth", 1, "INVTYPE_HEAD", "tex" }
  wow.equipped[1] = "|cff0070dd|Hitem:1:0:0:0|h[Old Hat]|h|r"
  sepgp:ShowBidPopup(ITEM, "[Halo of Transcendence]", 50, "Officer")
  local f = SepgpBidPopup
  eq(f.historyText:GetText(), sepgp_ui.Title(h.text))
  ok(string.find(f.equipped.text:GetText(), "Old Hat"), f.equipped.text:GetText())
  -- below minimum EP: Eve has 8 EP
  bids({ { "Alice", "Warrior", 100, 50, 2 }, { "Eve", "Warrior", 8, 20, 0.4 } })
  sepgp:UpdateBidPopupList()
  local tags = {}
  for _, row in ipairs(f.listRows) do if row.tag and row.tag:GetText() then table.insert(tags, row.tag:GetText()) end end
  ok(string.find(table.concat(tags, "|"), "Below Min EP"), table.concat(tags, " / "))
  -- an item never handed out
  local new = "|cffa335ee|Hitem:99:0:0:0|h[New]|h|r"
  eq(I:ItemHistory(new), nil)
  wow.items[16921], wow.equipped[1] = nil, nil
  bids()
  sepgp:HideBidPopup()
end)

test("rehearsal: a whole bid alone, nothing said in chat, sent or charged", function()
  guild()
  raid({})
  wow.reset()
  sepgp_bidtimer = 10
  sepgp_rehearsal.BIDDERS = 3
  sepgp_rehearsal:Start(ITEM)
  ok(sepgp_rehearsal:Active(), "running")
  ok(sepgp._runningBid, "bid open")
  ok(SepgpBidPopup:IsShown(), "bid window")
  -- you bid in the window: the whisper doesn't leave
  sepgp:PlaceBid("MS")
  local mine
  for _, e in ipairs(sepgp.bids_main) do if e[1] == "Officer" then mine = e end end
  ok(mine, "your bid counted")
  wow.advance(11)
  ok(sepgp._bidsLocked and sepgp._awardInfo, "award box")
  local total = table.getn(sepgp.bids_main) + table.getn(sepgp.bids_flex) + table.getn(sepgp.bids_off) + table.getn(sepgp.bids_tm)
  eq(total, 4, "you and three fake bidders")
  sepgp:AwardPendingLoot()
  ok(not sepgp._runningBid, "bid over")
  -- the roll popup
  ok(sepgp_rollPopup.cur and sepgp_rollPopup.cur.link == ITEM, "roll popup for the item")
  sepgp_rollPopup:Roll("MS")
  wow.roll("Officer", 77, 1, 100)
  wow.advance(13)
  ok(sepgp_rollPopup.result and sepgp_rollPopup.result.winners, "a winner shown")
  ok(not sepgp_rehearsal:Active(), "over")
  eq(said(), 0, "nothing said in chat")
  eq(sentCount(), 0, "nothing sent")
  eq(note("Officer"), "{0:10}", "no GP charged")
  eq(SendChatMessage == sepgp_rehearsal.Bid, false)
  sepgp:addonMessage("X", "GUILD")
  eq(sentCount(), 1, "addon messages work again after")
  sepgp_rehearsal.BIDDERS = 5
end)

test("rehearsal: stopped at once, nothing is said later", function()
  guild()
  raid({})
  wow.reset()
  sepgp_rehearsal:Start(ITEM)
  sepgp_rehearsal:Start("stop")
  ok(not sepgp_rehearsal:Active(), "stopped")
  wow.advance(3)
  eq(said(), 0, "the second bid line never goes out")
end)

test("rehearsal: Cancel ends it, and not in a raid", function()
  guild()
  raidOf({ { "Officer" }, { "Alice" } })
  sepgp_rehearsal:Start(ITEM)
  ok(not sepgp_rehearsal:Active(), "refused in a raid")
  raid({})
  wow.reset()
  sepgp_rehearsal:Start(ITEM)
  wow.advance(11)
  sepgp:SkipPendingLoot()
  ok(not sepgp_rehearsal:Active(), "cancelled")
  eq(said(), 0)
  eq(sentCount(), 0)
end)

test("versions in the guild: heard at login and when asked, older ones first", function()
  guild()
  sepgp_versions = nil
  local was = sepgp._versionString
  sepgp._versionString = "5.6.10"
  addonMsg("VERSION;5.6.9-Blades of Wrynn;5", "Bob", "GUILD")
  addonMsg("VERSION;5.6.10-Blades of Wrynn;5", "Carl", "GUILD")
  local f = UI:GuildVersions()
  wow.reset()
  click(f.buttons[1])
  ok(sent("^VERQ;G$"), "asked the guild")
  addonMsg("VERA;5.6.10", "Dana", "GUILD")
  local rows, without = T:GuildRows()
  eq(rows[1].name, "Bob", "older first") ok(rows[1].old, "Bob is behind")
  local names = {}
  for _, r in ipairs(rows) do names[r.name] = r end
  ok(names.Dana and not names.Dana.old, "Dana answered")
  ok(names.Officer, "me too")
  eq(without, 3, "Alice, Eve and Bobalt never seen")
  wow.advance(7)
  ok(string.find(f.note:GetText(), "1 on an older version"), f.note:GetText())
  -- my client answers the guild's question, after a moment
  wow.reset()
  addonMsg("VERQ;G", "Alice", "GUILD")
  wow.advance(5)
  ok(sent("^VERA;5%.6%.10"), "answered")
  sepgp._versionString = was
end)

test("a guildmate logs in on an older version: one of us tells them a newer one is out", function()
  guild()
  local was = sepgp._versionString
  sepgp._versionString = "5.6.12-Blades of Wrynn"
  T.verReplyAt, T.verReplied = nil, nil
  wow.reset()
  addonMsg("VERSION;5.6.10-Blades of Wrynn;5", "Bob", "GUILD")
  wow.advance(7)
  ok(sent("^VERSION;5%.6%.12"), "answered with mine")
  -- someone as new answered first: I don't
  T.verReplied = nil
  wow.reset()
  addonMsg("VERSION;5.6.10-Blades of Wrynn;5", "Carl", "GUILD")
  addonMsg("VERSION;5.6.12-Blades of Wrynn;5", "Dana", "GUILD")
  wow.advance(7)
  ok(not sent("^VERSION;5%.6%.12"), "Dana told them")
  -- the same or newer: nothing to say
  T.verReplied = nil
  wow.reset()
  addonMsg("VERSION;5.6.12-Blades of Wrynn;5", "Eve", "GUILD")
  wow.advance(7)
  ok(not sent("^VERSION;"), "not older")
  sepgp._versionString = was
end)

runTests()
