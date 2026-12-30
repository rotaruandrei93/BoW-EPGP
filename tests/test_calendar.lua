-- The Calendar: sign-ups through RaidCalendarBot (raidcal.lua), soft-reserve
-- sheets picked in game (srsheet.lua) and the Calendar tab (calendarui.lua).
dofile((arg[1] or ".") .. "/tests/lib.lua")

local RC, SS, UI = sepgp_raidcal, sepgp_srsheet, sepgp_ui

local function fromBot(msg, sender)
  wow.fire("CHAT_MSG_ADDON", "RaidCal", msg, "GUILD", sender or "Calbot")
end
local function sr(msg, sender)
  wow.fire("CHAT_MSG_ADDON", "BoWSR", msg, "GUILD", sender)
end
local function sent(prefix, pattern)
  for _, m in ipairs(wow.addon) do
    if m[1] == prefix and string.find(m[2], pattern) then return m[2] end
  end
end
local function click(b, mouse)
  this, arg1 = b, mouse or "LeftButton"
  b.__scripts.OnClick()
end
local function fresh()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Gm", 0, "{0:0}" } })
  wow.canEditOfficerNote = 1
  sepgp_calendar, sepgp_srsheets, sepgp_softres = nil, nil, nil
  RC.linking, RC.pending = nil, nil
  wow.zone = "Orgrimmar"   -- forming up, outside any raid
end
-- the bot says who it is, in answer to us
local function botKnown()
  fromBot('BSTATUS::{["player"]="Officer",["botName"]="Calbot",["discordBot"]="Raid Bot",["srAdmins"]={}}')
end
local EVENT = '{["i"]="111",["tl"]="<:mc:1234> Molten Core",["s"]=%d,["et"]=%d,["le"]="Gm",["su"]=2,["ci"]="555",' ..
  '["t"]="7",["l"]=10,["cl"]={{["n"]="#40",["ty"]="#41",["sc"]={{["n"]="#3"},{["n"]="#4"}}},' ..
  '{["n"]="#33",["ty"]="#41",["sc"]={{["n"]="#6"}}},{["n"]="#34",["ty"]="default"}},' ..
  '["si"]={{["i"]=1,["u"]="900",["n"]="Alice",["cs"]="#33",["sp"]="#6"},{["i"]=2,["u"]="901",["n"]="Bob",["cs"]="#34"}}}'

test("the parser reads data and refuses code", function()
  local v = RC.parse('{["a"]=1,b="x\\"y",[3]=true,{1,2,nil},c=-2.5,d={}}')
  eq(v.a, 1, "key") eq(v.b, 'x"y', "escaped string") eq(v[3], true, "number key")
  eq(v[1][2], 2, "array") eq(v.c, -2.5, "negative") eq(type(v.d), "table", "empty table")
  eq(RC.parse('{a="\\65\\066"}').a, "AB", "decimal escapes")
  ok(RC.parse("os.exit()") == nil, "a call is refused")
  ok(RC.parse('{a=function() end}') == nil, "a function is refused")
  ok(RC.parse('{a=1} x') == nil, "text after the value is refused")
  ok(RC.parse('{a="open') == nil, "an unfinished string is refused")
  local deep = string.rep("{", 40) .. string.rep("}", 40)
  ok(RC.parse(deep) == nil, "too deep is refused")
  -- and back: what the bot reads
  local t = RC.parse(RC.flatten({ eventId = "1", name = 'a"b', list = { 1, 2 } }))
  eq(t.name, 'a"b', "flatten round trip") eq(t.list[2], 2, "flatten array")
end)

test("the bot is known only from its own answer to us", function()
  fresh()
  fromBot('BSTATUS::{["player"]="Alice",["botName"]="Calbot"}')
  ok(RC:DB().bot == nil, "an answer to someone else isn't taken")
  fromBot('BSTATUS::{["player"]="Officer",["botName"]="Calbot"}', "Mallory")
  ok(RC:DB().bot == nil, "a player naming another as the bot isn't taken")
  botKnown()
  eq(RC:DB().bot, "Calbot", "the bot")
  -- only the bot is listened to after that
  fromBot('EVENTS::{["events"]={{["i"]="1",["tl"]="Fake",["s"]=1}},["player"]="Officer"}', "Mallory")
  ok(next(RC:DB().events) == nil, "a raid list from someone else is ignored")
end)

test("raids: the list, then each raid with its sign-ups, chunked", function()
  fresh()
  botKnown()
  wow.reset()
  local start = time() + 86400
  fromBot('EVENTS::{["events"]={{["i"]="111",["tl"]="Molten Core",["s"]=' .. start .. ',["l"]=5}},["player"]="Officer"}')
  ok(sent("RaidCal", '^REVENT::.*"111"'), "the raid is asked for")
  local msg = "EVENT::" .. string.format(EVENT, start, start + 3 * 3600)
  local n = math.ceil(string.len(msg) / 240)
  fromBot("CT::" .. n)
  for i = 1, n do fromBot("C" .. i .. "::" .. string.sub(msg, (i - 1) * 240 + 1, i * 240)) end
  local e = RC:DB().events["111"]
  eq(e.title, "Molten Core", "emoji code taken off the title")
  eq(e.leaderName, "Gm", "short keys spelled out")
  eq(e.signUps[1].className, "Healer", "values spelled out")
  local main, other = RC:Choices(e)
  eq(main[1].name, "Tank", "roles") eq(main[1].specs[2], "Protection", "specs") eq(other[1], "Late", "other choices")
  eq(table.getn(RC:Upcoming()), 1, "upcoming")
  -- a raid gone from the list is dropped
  fromBot('EVENTS::{["events"]={},["player"]="Officer"}')
  ok(RC:DB().events["111"] == nil, "dropped")
end)

test("linking Discord and signing up", function()
  fresh()
  botKnown()
  RC:FindDiscord("  alice  ")
  ok(sent("RaidCal", '^RDID::{%["name"%]="alice"}'), "find by name")
  fromBot('DID::{["success"]=true,["player"]="Officer",["userId"]="900"}')
  ok(sent("RaidCal", '^RDAUTH::.*"900"'), "asked to confirm on Discord")
  eq(RC.linking.step, "confirm", "waiting for Discord")
  fromBot('DAUTH::{["success"]=true,["player"]="Officer",["userId"]="900"}')
  eq(RC:DB().discordId, "900", "linked")
  local start = time() + 86400
  fromBot("EVENT::" .. string.format(EVENT, start, start + 3600))
  local e = RC:DB().events["111"]
  ok(RC:MySignup(e) and RC:MySignup(e).className == "Healer", "my sign-up found by Discord id")
  wow.reset()
  ok(RC:SignUp("111", "Tank", "Protection"), "sign-up sent")
  local m = sent("RaidCal", "^SIGNUP_EDIT::")
  ok(m and string.find(m, '"signupId"%]=1') and string.find(m, '"className"%]="Tank"'), "an existing sign-up is changed")
  ok(string.len(m) < 250, "fits one message")
  fromBot('SIGNUP_RESULT::{["success"]=true,["eventId"]="111",["player"]="Officer",["signUp"]={["i"]=1,["u"]="900",["cs"]="#40",["sp"]="#4"}}')
  eq(RC:MySignup(e).className, "Tank", "sign-up updated")
  ok(RC.pending == nil, "not pending")
  -- a status goes with itself as its spec (an empty one was refused by
  -- raid-helper: "Invalid Spec Name")
  wow.reset()
  ok(RC:SignUp("111", "Late"), "late sent")
  m = sent("RaidCal", "^SIGNUP_EDIT::")
  ok(m and string.find(m, '"specName"%]="Late"'), m)
  RC.pending = nil
  -- a role this raid doesn't have: asked again, nothing sent
  wow.reset()
  local okS, why = RC:SignUp("111", "Tank", "Guardian")
  ok(not okS and string.find(why, "pick your role again"), why)
  ok(not sent("RaidCal", "^SIGNUP"), "nothing sent")
end)

test("SR sheets: officers open, raiders pick, the rules hold", function()
  fresh()
  wow.reset()
  local s = SS:New("MC", { per = 2, plus = 10, raidAt = time() + 3600, lockAt = time() + 3000 })
  ok(s and s.zone == "Molten Core", "opened")
  SS:Flush()
  ok(sent("BoWSR", "^P;" .. s.id .. ";1;1;"), "sent to the guild")
  local items = SS:Items("MC")
  ok(table.getn(items) > 20, "Molten Core's items")
  local a, b, c = items[1].id, items[2].id, items[3].id
  ok(SS:Toggle(s, a)) ok(SS:Toggle(s, b))
  ok(SS:Toggle(s, c), "a third pick")
  eq(table.getn(SS:PicksOf(s, "Officer")), 2, "keeps two")
  eq(SS:PicksOf(s, "Officer")[1], b, "the oldest made room")
  local okBad, why = SS:SetPicks(s, { 19019 })
  ok(not okBad and string.find(why, "doesn't drop"), "an item of another raid is refused")
  SS:ToggleHR(s, b)
  eq(table.getn(SS:PicksOf(s, "Officer")), 1, "a hard-reserved pick is dropped")
  ok(not SS:SetPicks(s, { b }), "and can't be picked")
  -- a raider's picks arrive
  sr("K;" .. s.id .. ";" .. time() .. ";" .. a .. "," .. a, "Alice")
  eq(table.getn(SS:PicksOf(s, "Alice")), 2, "Alice reserved one item twice")
  sr("K;" .. s.id .. ";" .. time() .. ";" .. a .. "," .. b, "Bob")
  eq(table.getn(SS:PicksOf(s, "Bob")), 0, "a hard-reserved item from a raider is refused")
  local tbl = SS:Table(s)
  local alice
  for _, r in ipairs(tbl[a]) do if r.name == "Alice" then alice = r end end
  eq(alice.rolls, 2, "two picks: two rolls")
  -- locked
  SS:Edit(s, { locked = true })
  ok(not SS:Toggle(s, c), "locked")
end)

test("SR sheets: any member opens one and manages it (hard-reserves, lock, delete); others can't touch it", function()
  fresh()
  local mk = function(id, by, extra)
    local t = { id = id, raid = "ZG", zone = "Zul'Gurub", title = "ZG", by = by, raidAt = time() + 3600,
      per = 1, plus = 0, rev = 1, picks = {} }
    for k, v in pairs(extra or {}) do t[k] = v end
    return RC.flatten(t)
  end
  -- Bob (a raider) opens a sheet: everyone takes it
  sr("P;1Bob;1;1;1;" .. mk("1Bob", "Bob"), "Bob")
  ok(SS:Get("1Bob"), "Bob's own sheet")
  eq(SS:Get("1Bob").by, "Bob")
  -- Carl can't change or take it over, nor delete it
  sr("P;1Bob;2;1;1;" .. mk("1Bob", "Carl", { rev = 2, locked = true }), "Carl")
  ok(not SS:Get("1Bob").locked and SS:Get("1Bob").by == "Bob", "Carl's copy ignored")
  sr("D;1Bob", "Carl")
  ok(SS:Get("1Bob"), "Carl can't delete it")
  -- Bob changes it (a hard-reserve, locked)
  sr("P;1Bob;2;1;1;" .. mk("1Bob", "Bob", { rev = 2, locked = true, hr = { [19721] = true } }), "Bob")
  ok(SS:Get("1Bob").locked and SS:Get("1Bob").hr[19721], "Bob's change")
  -- a late joiner gets Dee's sheet from Carl when nobody else is on
  sr("P;5Dee;1;1;1;" .. mk("5Dee", "Dee"), "Carl")
  ok(SS:Get("5Dee") and SS:Get("5Dee").by == "Dee", "passed on, still Dee's")
  sr("D;1Bob", "Bob")
  ok(not SS:Get("1Bob"), "Bob deletes it")
  -- here, a raider opens and manages their own
  wow.canEditOfficerNote = nil
  local s = SS:New("ZG", { per = 1, raidAt = time() + 3600 })
  ok(s and SS:CanManage(s), "a raider opens one")
  ok(SS:ToggleHR(s, 19721), "hard-reserves on their own sheet")
  ok(SS:Edit(s, { locked = true }), "locks it")
  ok(not SS:CanManage(SS:Get("5Dee")), "not Dee's")
  ok(not SS:ToggleHR(SS:Get("5Dee"), 19721), "no hard-reserve on Dee's")
  ok(not SS:Delete(SS:Get("5Dee")), "can't delete Dee's")
  ok(SS:Delete(s), "deletes their own")
  wow.canEditOfficerNote = 1
end)

test("SR sheets: an officer's sheet only from an officer; SR+ grows each week", function()
  fresh()
  local week = 7 * 86400
  -- last week's sheet from the guild master, with Alice's pick
  local t1 = { id = "1Gm", raid = "MC", zone = "Molten Core", title = "MC", by = "Gm", raidAt = time() - week,
    per = 1, plus = 10, rev = 1, picks = { Alice = { ids = { 17076 }, t = 5 } } }
  local text = RC.flatten(t1)
  sr("P;1Gm;1;1;1;" .. text, "Bob")
  ok(SS:Get("1Gm") == nil, "Bob can't pass on an officer's sheet")
  sr("P;1Gm;1;1;1;" .. text, "Gm")
  ok(SS:Get("1Gm"), "the guild master's sheet")
  t1.id, t1.raidAt = "2Gm", time() - 2 * week
  sr("P;2Gm;1;1;1;" .. RC.flatten(t1), "Gm")
  local s = SS:New("MC", { per = 1, plus = 10, raidAt = time() + 3600 })
  sr("K;" .. s.id .. ";" .. time() .. ";17076", "Alice")
  eq(SS:Plus(s, "Alice", 17076), 20, "two weeks in a row: +20")
  -- she won it two weeks ago: only last week counts
  SS:Get("2Gm").won = { ["Alice:17076"] = true }
  eq(SS:Plus(s, "Alice", 17076), 10, "won: starts again")
  -- the master looter uses the sheet
  SS:Apply(s)
  local sm = sepgp_softresMod
  ok(sm:HasData(), "soft-reserves in place")
  eq(sepgp_softres.items[17076][1].plus, 10, "with SR+")
  eq(sepgp_softres.instances[1], "Molten Core", "for the zone")
  -- a deleted sheet stays deleted
  sr("D;1Gm", "Bob")
  ok(SS:Get("1Gm"), "Bob can't delete")
  sr("D;1Gm", "Gm")
  ok(SS:Get("1Gm") == nil, "deleted")
  sr("P;1Gm;1;1;1;" .. text, "Gm")
  ok(SS:Get("1Gm") == nil, "and not brought back")
end)

test("the Calendar tab: raids, your sign-up and the item picker", function()
  fresh()
  botKnown()
  fromBot('DAUTH::{["success"]=true,["player"]="Officer",["userId"]="777"}')
  local start = time() + 86400
  fromBot("EVENT::" .. string.format(EVENT, start, start + 3600))
  UI:Open("calendar")
  local p = UI.pages.calendar
  eq(table.getn(p.list.data), 1, "one raid")
  ok(string.find(p.list.data[1].cells[2], "Molten Core"), "its title")
  ok(string.find(p.title:GetText(), "Molten Core"), "chosen")
  ok(string.find(p.roles:GetText(), "Healers |cffffffff1|r", 1, true), p.roles:GetText())
  -- the sign-ups as on Discord: a block per class / role, its players in it
  local names = {}
  for _, r in ipairs(p.roster.rows) do if r.__shown then table.insert(names, r.name:GetText()) end end
  ok(string.find(table.concat(names, ","), "Alice"), "Alice listed: " .. table.concat(names, ","))
  local heads = {}
  for _, h in ipairs(p.roster.heads) do if h.__shown then table.insert(heads, h.label:GetText()) end end
  ok(table.getn(heads) >= 1 and string.find(heads[1], "%(1%)"), table.concat(heads, ","))
  ok(string.find(p.mine:GetText(), "haven't signed up"), "not signed up")
  -- no sheet yet: one is opened on the Soft-res page, for this raid
  ok(not p.raidDrop.__shown and not p.choose.__shown, "no sheet tools in the Calendar")
  ok(p.go.__shown and string.find(p.go.label:GetText(), "Open a Soft"), "a button to open one")
  click(p.go)
  eq(UI.current, "softres", "on the Soft-res page")
  local cal = p
  p = UI.pages.softres.reserve
  ok(string.find(p.sub:GetText(), "Molten Core"), "for the raid: " .. p.sub:GetText())
  ok(p.raidDrop.__shown and string.find(p.raidDrop.label:GetText(), "Molten Core"), "officer: open a sheet, raid guessed")
  click(p.open)
  local s = SS:ForEvent("111")
  ok(s and s.lockAt == start, "the sheet locks when the raid starts")
  ok(p.choose.__shown, "choose items")
  click(p.choose)
  ok(p.picker.__shown, "the picker")
  local first = p.picker.data[2]
  -- a heading per boss, before its items
  local boss, heads, seen = nil, 0, {}
  for _, r in ipairs(p.picker.data) do
    if r.header then
      ok(not seen[r.header], "one heading each: " .. r.header)
      boss, heads, seen[r.header] = r.header, heads + 1, true
    else eq(r.cells[3], boss, "under its boss") end
  end
  ok(heads > 1, "more than one boss")
  local hr = p.picker.rows[1]
  eq(hr.head:GetText(), p.picker.data[1].header, "the boss's name on it")
  ok(hr.head.__shown and hr.headLine.__shown and not hr.icon.__shown, "a heading, no icon")
  ok(not p.picker.rows[2].head.__shown and p.picker.rows[2].icon.__shown, "an item is no heading")
  this = hr hr.__scripts.OnEnter()
  p.picker.onClick(hr, p.picker.data[1])
  eq(table.getn(SS:PicksOf(s, "Officer")), 0, "a click on a heading picks nothing")
  -- each item: its icon, its name in its rarity's colour (epic until known)
  ok(string.find(first.cells[2], "^|cffa335ee"), "epic until the game knows it: " .. first.cells[2])
  eq(first.icon, "Interface\\Icons\\INV_Misc_QuestionMark", "a ? icon until known")
  wow.items[first.id] = { "Blue Thing", "|cff0070dd|Hitem:" .. first.id .. ":0:0:0|h[Blue Thing]|h|r", 3,
    60, "Armor", "Cloth", 1, "INVTYPE_HEAD", "Interface\\Icons\\INV_Helmet_01" }
  wow.advance(1.2)
  first = p.picker.data[2]
  ok(string.find(first.cells[2], "^|cff0070ddBlue Thing"), "rare, once known: " .. first.cells[2])
  eq(first.icon, "Interface\\Icons\\INV_Helmet_01", "its icon")
  -- find an item: by name, or its boss
  local all = table.getn(p.picker.data)
  -- typing doesn't hide the box (that takes its focus: the next keys went to the game)
  local hides, hide = 0, p.find.Hide
  p.find.Hide = function(self) hides = hides + 1 return hide(self) end
  p.find:SetText("b")
  p.find.__scripts.OnTextChanged()
  eq(hides, 0, "the box stays while typing")
  p.find.Hide = nil
  p.find:SetText("blue th")
  p:Refresh()
  eq(table.getn(p.picker.data), 2, "found by name, under its boss")
  eq(p.picker.data[2].id, first.id, "that item")
  p.find:SetText(string.lower(first.cells[3]))
  p:Refresh()
  ok(table.getn(p.picker.data) >= 1 and table.getn(p.picker.data) < all, "found by boss")
  p.find:SetText("")
  p:Refresh()
  eq(table.getn(p.picker.data), all, "all again")
  p.picker.onClick(p.picker.rows[2], first)
  eq(SS:PicksOf(s, "Officer")[1], first.id, "picked")
  ok(string.find(p.pickHead:GetText(), "PICK 1 OF 1"), "count")
  click(p.done)
  ok(string.find(p.picks[1]:GetText(), "item:" .. first.id), "your pick shown")
  -- the Calendar shows it too, with the way back to it
  UI:Open("calendar")
  p = cal
  p:Refresh()
  ok(string.find(p.picks[1]:GetText(), "item:" .. first.id), "your pick in the Calendar")
  ok(p.go.__shown and p.go.label:GetText() == "Soft-Reserve", "Soft-reserve button")
  -- the role and sign-up
  p.role = "Healer|Holy"
  wow.reset()
  p:Refresh()
  click(p.sign)
  ok(sent("RaidCal", '^SIGNUP::.*"Healer"'), "signed up")
  for _, b in pairs(p.statusBtns) do ok(b.__shown, "status buttons") end
  UI.frame:Hide()
end)

test("RaidCalendar's Discord link and roles are taken over once", function()
  fresh()
  RaidCalendarDB = { user_settings = { discord_id = "321", use_character_name = true,
    ["7_className"] = "Healer", ["7_specName"] = "Holy" } }
  ok(RC:ImportOld(), "imported")
  eq(RC:DB().discordId, "321", "Discord id")
  eq(RC:DB().useCharName, true, "character name setting")
  local c, sp = RC:Role({ templateId = 7 })
  eq(c, "Healer", "role") eq(sp, "Holy", "spec")
  RaidCalendarDB.user_settings.discord_id = "999"
  ok(not RC:ImportOld(), "only once")
  RaidCalendarDB = nil
end)

test("the Soft-res tab uses a local SR sheet, and follows its picks", function()
  fresh()
  local s = SS:New("MC", { per = 1, plus = 10, raidAt = time() + 3600 })
  sr("K;" .. s.id .. ";" .. time() .. ";17076", "Alice")
  UI:Open("softres")
  local p = UI.pages.softres
  ok(string.find(p.localSR.label:GetText(), "Local SR"), "not used yet")
  -- the dropdown lists the sheets; pick this one
  local items
  local was = UI.OpenMenu
  UI.OpenMenu = function(_, _, list) items = list end
  this = p.localSR p.localSR.__scripts.OnClick()
  UI.OpenMenu = was
  ok(items and string.find(items[1].text, "Molten Core"), "the sheet is listed: " .. tostring(items and items[1].text))
  ok(string.find(items[table.getn(items)].text, "New sheet"), "and a new one")
  items[1].func()
  ok(sepgp_softresMod:HasData(), "the rolls use it")
  eq(sepgp_softres.items[17076][1].name, "Alice", "Alice's pick")
  ok(string.find(p.info:GetText(), "local SR sheet"), "says where from")
  ok(string.find(p.localSR.label:GetText(), "Local: Molten Core"), p.localSR.label:GetText())
  -- a name matched by hand stays, and a new pick shows up
  sepgp_softresMod:Match("Alice", "Bob")
  sr("K;" .. s.id .. ";" .. (time() + 1) .. ";18814", "Bob")
  ok(sepgp_softres.items[18814], "Bob's new pick is in")
  eq(sepgp_softres.manual.Alice, "Bob", "the match kept")
  UI.frame:Hide()
end)

test("the next raid under the Raid menu: started or to come, on your clock", function()
  local d = RC:DB()
  local was = d.events
  d.events = { a = { id = "a", title = "Hyjal Farm", startTime = time() - 55 * 60 } }
  local ic, label, value, sub, tip = UI.summaries.raid()
  ok(string.find(label, "Raid now"), "started: not called the next raid")
  eq(value, "Hyjal Farm")
  ok(string.find(sub, "started 55m ago", 1, true), sub)
  ok(string.find(tip[2], "your clock", 1, true), "the tooltip says whose clock")
  d.events = { b = { id = "b", title = "MC", startTime = time() + 2 * 86400 + 4 * 3600 + 30 } }
  ic, label, value, sub = UI.summaries.raid()
  eq(label, "Next raid")
  ok(string.find(sub, "in 2d 4h", 1, true), sub)
  d.events = was
end)

test("the parser still refuses bad data when another addon makes error() do nothing", function()
  local real = error
  error = function() end -- ShaguTweaks' Hide Errors
  local ok1, v = pcall(RC.parse, "{ title = \"x\", ")
  error = real
  ok(not ok1 or v == nil, "refused, not half-read")
end)

test("the sheet card lists what is reserved, by whom: icons, rarity, class colour and spec", function()
  fresh()
  botKnown()
  fromBot('DAUTH::{["success"]=true,["player"]="Officer",["userId"]="777"}')
  -- a sheet with no Discord raid: the list under it
  local s = SS:New("MC", { per = 2, plus = 10, raidAt = time() + 3600 })
  local items = SS:Items("MC")
  local a, b = items[1].id, items[2].id
  sr("K;" .. s.id .. ";" .. time() .. ";" .. a .. "," .. b, "Alice")
  sr("K;" .. s.id .. ";" .. time() .. ";" .. a, "Bob")
  wow.items[a] = { "Epic Thing", "item:" .. a, 4, 60, "Armor", "Plate", 1, "INVTYPE_HEAD", "Interface\\Icons\\INV_Helmet_01" }
  UI:Open("softres")
  local p = UI.pages.softres.reserve
  p.sel = "s:" .. s.id
  p:Refresh()
  ok(p.resList.__shown, "the list under the sheet")
  ok(string.find(p.resHead:GetText(), "2 Items · 2 Raiders"), p.resHead:GetText())
  local d = p.resList.data
  eq(table.getn(d), 2, "a card per item")
  ok(string.find(d[1].name, "^|cffa335eeEpic Thing"), "the item in its rarity colour: " .. d[1].name)
  eq(d[1].icon, "Interface\\Icons\\INV_Helmet_01", "its icon")
  eq(table.getn(d[1].who), 2, "both on the one card, side by side")
  eq(d[1].who[1].name .. "," .. d[1].who[2].name, "Alice,Bob", "who")
  ok(string.find(d[1].who[1].hex, "^|cff"), "class colour")
  ok(d[1].who[1].icon, "a class / spec icon")
  local card = p.resList.cards[1]
  ok(card:IsShown() and card.chips[1]:IsShown() and card.chips[2]:IsShown(), "the chips are shown")
  ok(string.find(card.sub:GetText(), "2 Reserved"), card.sub:GetText())
  local _, _, _, _, y1 = card.chips[1]:GetPoint(1)
  local _, _, _, _, y2 = card.chips[2]:GetPoint(1)
  eq(y1, y2, "on one line, not stacked")
  ok(not p.resBtn.__shown, "no button: it's on the card")
  -- a Discord raid's sheet: the specs from the sign-ups
  local start = time() + 86400
  fromBot("EVENT::" .. string.format(EVENT, start, start + 3600))
  local s2 = SS:New("MC", { per = 1, raidAt = start, eventId = "111" })
  sr("K;" .. s2.id .. ";" .. time() .. ";" .. a, "Alice")
  p.sel = "s:" .. s2.id
  p:Refresh()
  ok(p.resList.__shown, "the list under it")
  local row = p.resList.data[1]
  local spec = RC:DB().events["111"].signUps[1].specName
  ok(spec and string.find(row.who[1].spec, spec, 1, true), "the spec from the sign-up: " .. tostring(row.who[1].spec) .. " / " .. tostring(spec))
  UI.frame:Hide()
end)

test("SR for someone else: the opener reserves for a player without BoW-EPGP, by hand or by their whisper", function()
  fresh()
  wow.canEditOfficerNote = nil            -- a raider opens the sheet
  local s = SS:New("ZG", { per = 2, raidAt = time() + 3600 })
  local items = SS:Items("ZG")
  local a, b, c = items[1].id, items[2].id, items[3].id
  -- by hand: the picker's Reserve for
  UI:Open("softres")
  local p = UI.pages.softres.reserve
  p.sel = "s:" .. s.id p.picking = true
  p:Refresh()
  ok(p.forBox:IsShown(), "Reserve for, for the opener")
  p.forBox:SetText("katy")
  p:Refresh()
  ok(string.find(p.pickHead:GetText(), "FOR KATY"), p.pickHead:GetText())
  local row
  for _, r in ipairs(p.picker.data) do if r.id == a then row = r end end
  p.picker.onClick(nil, row)
  eq(SS:PicksOf(s, "Katy")[1], a, "reserved for Katy")
  eq(table.getn(SS:PicksOf(s, UnitName("player"))), 0, "not for me")
  for _ = 1, 20 do wow.advance(1) end
  ok(sent("BoWSR", "^F;" .. s.id .. ";%d+;Katy;" .. a .. "$"), "the guild hears it")
  -- someone else's sheet: no Reserve for, and the F message from a stranger is ignored
  sr("F;" .. s.id .. ";" .. (time() + 50) .. ";Katy;" .. b, "Mallory")
  eq(SS:PicksOf(s, "Katy")[1], a, "a stranger can't set Katy's")
  -- by whisper
  wow.chat = {}
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(b), "Zed")
  eq(SS:PicksOf(s, "Zed")[1], b, "whispered: reserved for Zed")
  ok(wow.chat[1] and wow.chat[1][1] == "WHISPER" and wow.chat[1][3] == "Zed" and string.find(wow.chat[1][2], "^%[SR%] Reserved"), "the answer: " .. tostring(wow.chat[1] and wow.chat[1][2]))
  wow.fire("CHAT_MSG_WHISPER", "!sr item:" .. c .. ":0:0:0", "Zed")
  eq(table.getn(SS:PicksOf(s, "Zed")), 2, "a link works too")
  wow.fire("CHAT_MSG_WHISPER", "!sr nothing like this", "Zed")
  ok(string.find(wow.chat[table.getn(wow.chat)][2], "No item like that"), wow.chat[table.getn(wow.chat)][2])
  wow.fire("CHAT_MSG_WHISPER", "!sr clear", "Zed")
  eq(table.getn(SS:PicksOf(s, "Zed")), 0, "cleared")
  -- off in Settings: whispers are left alone
  sepgp_anim:SetPref("calWhisper", false)
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(b), "Zed")
  eq(table.getn(SS:PicksOf(s, "Zed")), 0, "off")
  sepgp_anim:SetPref("calWhisper", true)
  -- the Reservations list: right-click takes a pick off
  p.picking = false p.forBox:SetText("")
  p:Refresh()
  local card = p.resList.cards[1]
  ok(card and card.chips[1].w.name == "Katy", "Katy on the list")
  this = card.chips[1] arg1 = "RightButton" card.chips[1].__scripts.OnMouseUp() arg1 = nil
  eq(table.getn(SS:PicksOf(s, "Katy")), 0, "taken off")
  wow.canEditOfficerNote = 1
  UI.frame:Hide()
end)

test("pugs: the raid's sheet goes over the raid too; Announce; it locks at the first pull", function()
  fresh()
  raid({ { "Officer", 60, 1 }, { "Pugger", 60, 1 }, { "Zed", 60, 1 } })
  local s = SS:New("ZG", { per = 2, raidAt = time() + 1800 })
  SS:UseForRaid(s)
  for _ = 1, 30 do wow.advance(1) end
  local onRaid = false
  for _, m in ipairs(wow.addon) do if m[1] == "BoWSR" and m[3] == "RAID" and string.find(m[2], "^P;" .. s.id) then onRaid = true end end
  ok(onRaid, "the sheet went over the raid")
  -- a pick from a raider outside the guild, over the raid
  local a = SS:Items("ZG")[1].id
  wow.fire("CHAT_MSG_ADDON", "BoWSR", "K;" .. s.id .. ";" .. time() .. ";" .. a, "RAID", "Pugger")
  eq(SS:PicksOf(s, "Pugger")[1], a, "the pug's pick counts")
  wow.fire("CHAT_MSG_ADDON", "BoWSR", "K;" .. s.id .. ";" .. time() .. ";" .. a, "RAID", "Stranger")
  eq(table.getn(SS:PicksOf(s, "Stranger")), 0, "not from outside the raid")
  -- Announce: the rules and the whisper, in raid chat
  wow.chat = {}
  local text, chan = SS:Announce(s)
  eq(chan, "RAID")
  ok(string.find(text, "2 each") and string.find(text, "BoW%-EPGP/releases") and not string.find(text, "!sr"), "the addon, not whispers: " .. text)
  -- the first boss pulled: locked, and the raid hears it
  wow.chat = {}
  SS:OnPull()
  ok(SS:IsLocked(s), "locked")
  ok(wow.chat[1] and wow.chat[1][1] == "RAID" and string.find(wow.chat[1][2], "locked"), "the raid hears it")
  -- locked: a whisper doesn't change it
  local before = table.getn(SS:PicksOf(s, "Latey"))
  wow.chat = {}
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(a), "Latey")
  eq(table.getn(SS:PicksOf(s, "Latey")), before, "not reserved while locked")
  ok(wow.chat[1] and string.find(wow.chat[1][2], "locked"), "told it's locked: " .. tostring(wow.chat[1] and wow.chat[1][2]))
  -- unlocked by hand for a late joiner: the next boss doesn't lock it again
  SS:Edit(s, { locked = false })
  SS:OnPull()
  ok(not SS:IsLocked(s), "stays unlocked after the next pull")
  sepgp_srsheets.pullLocked = nil
  -- off in Settings
  sepgp_anim:SetPref("srAutoLock", false)
  SS:OnPull()
  ok(not SS:IsLocked(s), "not locked")
  sepgp_anim:SetPref("srAutoLock", true)
  -- someone else's sheet in use: not locked by me
  wow.canEditOfficerNote = nil
  local t2 = { id = "9Dee", raid = "ZG", zone = "Zul'Gurub", title = "ZG", by = "Dee", raidAt = time(), per = 1, plus = 0, rev = 1, picks = {} }
  sr("P;9Dee;1;1;1;" .. RC.flatten(t2), "Dee")
  SS:Apply(SS:Get("9Dee"))
  SS:OnPull()
  ok(not SS:IsLocked(SS:Get("9Dee")), "not mine to lock")
  wow.canEditOfficerNote = 1
  -- the raid leader tells those without BoW-EPGP how to reserve by whisper
  SS:Apply(s)
  local T = sepgp_toolsMod
  wow.raidLeader = true
  T.nudged, T.srTold = {}, {}
  T:RaidCheck()
  addonMsg("VERA;" .. sepgp._versionString, "Pugger", "RAID")
  wow.advance(5)
  wow.chat = {}
  T:Nudge()
  local toZed
  for _, m in ipairs(wow.chat) do if m[1] == "WHISPER" and m[3] == "Zed" then toZed = m[2] end end
  ok(toZed and string.find(toZed, "BoW%-EPGP/releases") and string.find(toZed, "!sr") > string.find(toZed, "releases"),
    "Zed has no addon: told where to get it, a whisper only as the last resort: " .. tostring(toZed))
  wow.raidLeader = nil
  wow.raid = {}
end)

test("a pug outside the guild asks the raid for its sheet when they join", function()
  fresh()
  local was = IsInGuild
  IsInGuild = function() return nil end
  SS.raidAsked = nil
  raid({ { "Officer", 60, 1 }, { "Lead", 60, 1 } })
  wow.addon = {}
  wow.fire("RAID_ROSTER_UPDATE")
  local asked = false
  for _, m in ipairs(wow.addon) do if m[1] == "BoWSR" and m[3] == "RAID" and string.sub(m[2], 1, 2) == "Q;" then asked = true end end
  ok(asked, "asked over the raid")
  IsInGuild = was
  wow.raid = {}
  wow.fire("RAID_ROSTER_UPDATE")
end)

test("one place for soft-reserves: the Soft-res page; the Calendar sends you there", function()
  fresh()
  sepgp_ui_state = nil
  local s = SS:New("MC", { per = 1, plus = 0, raidAt = time() + 3600 })
  -- a raider (not an officer, didn't open it)
  wow.canEditOfficerNote = nil
  wow.raidLeader = nil
  SS:DB().sheets[s.id].by = "Gm"
  UI:Open("softres")
  local page = UI.pages.softres
  eq(page.view, "reserve", "reserving")
  ok(page.reserve:IsShown() and not page.setup:IsShown(), "the reserve view shown")
  local p = page.reserve
  ok(p:More("Loot Master Tools"), "loot master tools for everyone (set up before a raid)")
  eq(table.getn(p.list.data), 1, "the sheet listed")
  ok(string.find(p.title:GetText(), "Molten Core"), p.title:GetText())
  ok(p.choose.__shown, "choose items")
  ok(not p:More("Unlink Discord"), "nothing of Discord here")
  click(p.choose)
  ok(p.picker.__shown, "the picker")
  local first = p.picker.data[2]
  p.picker.onClick(p.picker.rows[2], first)
  eq(SS:PicksOf(s, UnitName("player"))[1], first.id, "reserved from the Soft-res page")
  click(p.done)
  ok(string.find(p.list.data[1].cells[3], "SR"), "marked as reserved in the list")
  -- the Calendar: no sheets in its list, no picker; its button goes to Soft-res
  page.reserve.sel = nil
  UI:Open("calendar")
  local cp = UI.pages.calendar
  for _, r in ipairs(cp.list.data) do ok(not r.sheetId, "no sheet rows in the Calendar") end
  ok(not cp:More("New SR Sheet"), "no New SR sheet in the Calendar")
  cp.sheet = s
  click(cp.go)
  eq(UI.current, "softres", "went to the Soft-res page")
  eq(page.reserve.sel, "s:" .. s.id, "on that sheet")
  ok(page.reserve.picking, "picking straight away")
  p:More("Loot Master Tools").func()
  ok(page.setup:IsShown() and not page.reserve:IsShown(), "the loot master side")
  ok(page.mode and page.localSR, "its parts on the page")
  page.setup.back.click()
  ok(page.reserve:IsShown() and not page.setup:IsShown(), "back")
  UI.frame:Hide()
  wow.canEditOfficerNote = 1
end)

test("in a raid with an open sheet and nothing reserved: a reminder, Choose items opens it", function()
  fresh()
  local P = sepgp_srPrompts
  P.later = {}
  local s = SS:New("ZG", { per = 1, raidAt = time() + 1800 })
  -- not in a raid: nothing
  P:Check()
  ok(not (P.remind and P.remind:IsShown()), "not in a raid")
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 } })
  P:Check()
  ok(P.remind and P.remind:IsShown(), "the reminder")
  ok(string.find(P.remind.text:GetText(), "Haven't Soft%-Reserved"), P.remind.text:GetText())
  click(P.remind.yes)
  ok(not P.remind:IsShown(), "gone")
  eq(UI.current, "softres", "the Soft-res page")
  eq(UI.pages.softres.reserve.sel, "s:" .. s.id, "on the sheet")
  ok(UI.pages.softres.reserve.picking, "picking")
  -- reserved: no reminder
  SS:Toggle(s, SS:Items("ZG")[1].id)
  P:Check()
  ok(not P.remind:IsShown(), "reserved: none")
  -- Later: not again for that sheet
  SS:SetPicks(s, {})
  P:Check()
  ok(P.remind:IsShown(), "again with nothing reserved")
  click(P.remind.no)
  P:Check()
  ok(not P.remind:IsShown(), "Later: not again")
  -- off in Settings
  P.later = {}
  sepgp_anim:SetPref("srRemind", false)
  P:Check()
  ok(not P.remind:IsShown(), "off")
  sepgp_anim:SetPref("srRemind", true)
  UI.frame:Hide()
  wow.raid = {}
  P.later = {}
end)

test("a late joiner on a locked sheet: the opener lets them pick, for them only", function()
  fresh()
  local P = sepgp_srPrompts
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 } })
  local s = SS:New("ZG", { per = 1, raidAt = time() + 1800 })
  SS:UseForRaid(s)
  SS.roster, SS.lateAsked = nil, {}
  wow.fire("RAID_ROSTER_UPDATE")
  SS:Edit(s, { locked = true })
  -- Katy joins
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 }, { "Katy", 60, 1 } })
  wow.fire("RAID_ROSTER_UPDATE")
  ok(P.late and P.late:IsShown(), "asked")
  ok(string.find(P.late.text:GetText(), "Katy"), P.late.text:GetText())
  wow.chat = {}
  click(P.late.yes)
  ok(not P.late:IsShown(), "answered")
  ok(s.late and s.late.Katy, "Katy let in")
  ok(wow.chat[1] and wow.chat[1][1] == "WHISPER" and wow.chat[1][3] == "Katy" and string.find(wow.chat[1][2], "15 minutes"), "Katy told how")
  -- her pick (from her addon) counts; Bob's doesn't
  local id = SS:Items("ZG")[1].id
  for _ = 1, 30 do wow.advance(1) end
  sr("K;" .. s.id .. ";" .. time() .. ";" .. id, "Katy")
  eq(SS:PicksOf(s, "Katy")[1], id, "Katy reserved")
  ok(SS:IsLockedFor(s, "Bob") and not SS:IsLockedFor(s, "Katy"), "locked for the rest")
  -- by whisper too
  SS:SetPicks(s, {}, "Katy")
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(id), "Katy")
  eq(SS:PicksOf(s, "Katy")[1], id, "by whisper")
  -- the window ends
  s.late.Katy = time() - 1
  ok(SS:IsLockedFor(s, "Katy"), "15 minutes on: locked for her too")
  -- someone who joins and No: not asked again
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 }, { "Katy", 60, 1 }, { "Zed", 60, 1 } })
  wow.fire("RAID_ROSTER_UPDATE")
  ok(P.late:IsShown() and string.find(P.late.text:GetText(), "Zed"), "Zed asked")
  click(P.late.no)
  wow.fire("RAID_ROSTER_UPDATE")
  ok(not P.late:IsShown(), "not again")
  wow.raid = {}
  wow.fire("RAID_ROSTER_UPDATE")
end)

test("!sr whispered to any guildmate: passed on, kept until the opener logs in, hidden from their chat", function()
  fresh()
  wow.canEditOfficerNote = nil            -- a raider, not running the sheet
  local sh = { id = "7Gm", raid = "ZG", zone = "Zul'Gurub", title = "ZG", by = "Gm", raidAt = time() + 3600,
    per = 1, plus = 0, rev = 1, picks = {} }
  sr("P;7Gm;1;1;1;" .. RC.flatten(sh), "Gm")
  local s = SS:Get("7Gm")
  ok(s, "the guild master's sheet")
  local item = SS:Items("ZG")[1].id
  -- the opener is offline
  for _, m in ipairs(wow.guild) do if m.name == "Gm" then m.online = nil end end
  -- a pug whispers me
  wow.chat, wow.addon = {}, {}
  ok(SS:HideWhisper("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(item), "Pugz"), "the whisper hidden from my chat")
  ok(not SS:HideWhisper("CHAT_MSG_WHISPER", "hi there", "Pugz"), "other whispers aren't")
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(item), "Pugz")
  local last = wow.chat[table.getn(wow.chat)]
  ok(last and last[1] == "WHISPER" and last[3] == "Pugz" and string.find(last[2], "Got it") and string.find(last[2], "offline"),
    "answered: got it, Gm is offline: " .. tostring(last and last[2]))
  ok(SS:HideWhisper("CHAT_MSG_WHISPER_INFORM", last[2], "Pugz"), "my answer hidden too")
  eq(table.getn(SS:PicksOf(s, "Pugz")), 0, "not on the sheet: I don't run it")
  local r = SS:Held(s, "Pugz")
  ok(r and r.ids[1] == item and r.via == UnitName("player"), "kept, through me")
  for _ = 1, 20 do wow.advance(1) end
  ok(sent("BoWSR", "^R;7Gm;%d+;Pugz;" .. item .. ";" .. UnitName("player") .. "$"), "passed on to the guild")
  -- the opener online: they'll confirm
  for _, m in ipairs(wow.guild) do if m.name == "Gm" then m.online = 1 end end
  wow.fire("CHAT_MSG_WHISPER", "!sr clear", "Pugz")
  last = wow.chat[table.getn(wow.chat)]
  ok(string.find(last[2], "Passed to Gm") and string.find(last[2], "confirm"), last[2])
  eq(table.getn(SS:Held(s, "Pugz").ids), 0, "cleared, waiting")
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(item), "Pugz")
  -- "!sr" alone: what they have, waiting
  wow.fire("CHAT_MSG_WHISPER", "!sr", "Pugz")
  last = wow.chat[table.getn(wow.chat)]
  ok(string.find(last[2], "Gm runs the sheet"), last[2])
  -- the opener logs in and asks for sheets: it goes again
  wow.addon = {}
  sr("Q;7Gm:1,", "Gm")
  for _ = 1, 10 do wow.advance(1) end
  ok(sent("BoWSR", "^R;7Gm;%d+;Pugz;" .. item .. ";" .. UnitName("player") .. "$"), "sent again for the opener")
  -- the opener puts it on: nobody keeps it any more
  sr("F;7Gm;" .. (time() + 5) .. ";Pugz;" .. item .. ";" .. UnitName("player"), "Gm")
  eq(SS:PicksOf(s, "Pugz")[1], item, "on the sheet")
  eq(s.picks.Pugz.via, UnitName("player"), "through whom")
  ok(SS:Held(s, "Pugz") == nil, "not kept any more")
  -- the opener's side: an officer gets one and puts it on, whispering the pug
  wow.canEditOfficerNote = 1
  wow.chat, wow.addon = {}, {}
  local item2 = SS:Items("ZG")[2].id
  sr("R;7Gm;" .. (time() + 10) .. ";Katy;" .. item2 .. ";Benji", "Benji")
  eq(SS:PicksOf(s, "Katy")[1], item2, "put on by the officer")
  eq(s.picks.Katy.via, "Benji", "through Benji")
  ok(wow.chat[1] and wow.chat[1][3] == "Katy" and string.find(wow.chat[1][2], "asked through Benji"), "Katy told: " .. tostring(wow.chat[1] and wow.chat[1][2]))
  for _ = 1, 20 do wow.advance(1) end
  ok(sent("BoWSR", "^F;7Gm;%d+;Katy;" .. item2 .. ";Benji$"), "the guild hears it, with who it came through")
  -- the sheet's card says it came by whisper
  local tbl = SS:Table(s)
  eq(tbl[item2][1].via, "Benji", "on the card")
  -- a locked sheet: the whisperer is told, nothing passed on
  wow.canEditOfficerNote = nil
  s.locked = true
  wow.chat, wow.addon = {}, {}
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(item), "Zed")
  ok(wow.chat[1] and string.find(wow.chat[1][2], "locked") and string.find(wow.chat[1][2], "Ask Gm"), tostring(wow.chat[1] and wow.chat[1][2]))
  ok(SS:Held(s, "Zed") == nil, "not kept")
  s.locked = false
  -- off in Settings: the whisper is left alone
  sepgp_anim:SetPref("srRelay", false)
  ok(not SS:HideWhisper("CHAT_MSG_WHISPER", "!sr x", "Zed"), "not taken, not hidden")
  wow.chat = {}
  wow.fire("CHAT_MSG_WHISPER", "!sr " .. SS:ItemName(item), "Zed")
  eq(table.getn(wow.chat), 0, "no answer")
  sepgp_anim:SetPref("srRelay", true)
  wow.canEditOfficerNote = 1
end)

test("picks made while the opener was offline reach them when they log in (in the background)", function()
  fresh()
  wow.canEditOfficerNote = nil            -- a raider, not running the sheet
  local sh = { id = "8Gm", raid = "ZG", zone = "Zul'Gurub", title = "ZG", by = "Gm", raidAt = time() + 3600,
    per = 1, plus = 0, rev = 3, picks = {} }
  sr("P;8Gm;3;1;1;" .. RC.flatten(sh), "Gm")
  local s = SS:Get("8Gm")
  local a, b = SS:Items("ZG")[1].id, SS:Items("ZG")[2].id
  -- Alice picks while Gm is offline: I hear it, Gm doesn't
  sr("K;8Gm;" .. time() .. ";" .. a, "Alice")
  eq(SS:PicksOf(s, "Alice")[1], a, "I have Alice's pick")
  -- Gm logs in and asks (their copy is the same version, without the pick)
  for _ = 1, 30 do wow.advance(1) end
  wow.addon = {}
  sr("Q;8Gm:3,", "Gm")
  for _ = 1, 10 do wow.advance(1) end
  ok(sent("BoWSR", "^P;8Gm;3;"), "my copy goes to Gm")
  -- someone else answered first: mine isn't sent again
  wow.addon = {}
  sr("Q;8Gm:3,", "Gm")
  sr("P;8Gm;3;1;1;" .. RC.flatten(sh), "Bob")
  for _ = 1, 10 do wow.advance(1) end
  ok(not sent("BoWSR", "^P;8Gm;3;"), "not twice")
  -- the opener's side (an officer here): a guildmate's copy brings the picks
  wow.canEditOfficerNote = 1
  local mineS = SS:Get("8Gm")
  mineS.picks = { Bob = { ids = { b }, t = time() - 50 } }
  local theirs = { id = "8Gm", raid = "ZG", zone = "Zul'Gurub", title = "ZG", by = "Gm", raidAt = time() + 3600,
    per = 1, plus = 0, rev = 3, picks = { Alice = { ids = { a }, t = time() - 10 }, Bob = { ids = { a }, t = time() - 100 } } }
  sr("P;8Gm;3;1;1;" .. RC.flatten(theirs), "Stranger")
  ok(SS:PicksOf(mineS, "Alice")[1] == nil, "not from outside the guild")
  sr("P;8Gm;3;1;1;" .. RC.flatten(theirs), "Alice")
  eq(SS:PicksOf(mineS, "Alice")[1], a, "Alice's pick taken")
  eq(SS:PicksOf(mineS, "Bob")[1], b, "Bob's newer one kept")
  ok((mineS.rev or 0) > 3, "the sheet goes round again")
  eq(mineS.zone, "Zul'Gurub", "the sheet itself unchanged")
end)

test("a sheet deleted while someone was offline goes from their list too", function()
  fresh()
  local s = SS:New("ZG", { per = 1, raidAt = time() + 3600 })
  SS:Delete(s)
  wow.reset()
  -- Bob was away: he still has it and says so when he logs in
  sr("Q;" .. s.id .. ":1", "Bob")
  wow.advance(3)
  ok(sent("BoWSR", "^D;" .. s.id .. "$"), "told it's deleted")
  -- a raider who isn't its opener doesn't say so
  wow.canEditOfficerNote = nil
  local id2 = time() .. "Gm"
  SS:DB().gone[id2] = time()
  wow.reset()
  sr("Q;" .. id2 .. ":1", "Bob")
  wow.advance(3)
  ok(not sent("BoWSR", "^D;"), "not mine to tell")
  wow.canEditOfficerNote = 1
end)

test("the reserved list scrolls by itself: whole cards only, a card per wheel step, no further than its end", function()
  fresh()
  botKnown()
  local s = SS:New("MC", { per = 2, plus = 10, raidAt = time() + 3600 })
  UI:Open("softres")
  local p = UI.pages.softres.reserve
  p.sel = "s:" .. s.id
  p:Refresh()
  local SL = p.resList
  SL.GetHeight = function() return 130 end
  local who = { { name = "Alice", hex = "|cffffffff", cc = { 1, 1, 1 }, icon = "Interface\\Icons\\INV_Sword_27", spec = "Warrior" } }
  local data = {}
  for i = 1, 6 do
    table.insert(data, { id = 1000 + i, boss = "Boss " .. i, icon = "Interface\\Icons\\INV_Helmet_01", qc = { 1, 1, 1 },
      name = "Item " .. i, who = who })
  end
  SL:SetData(data, true)
  local function shown()
    local out = {}
    for i, c in ipairs(SL.cards) do if c:IsShown() then table.insert(out, i) end end
    return table.concat(out, ",")
  end
  eq(shown(), "1,2,3", "the cards that fit, from the top")
  ok(SL.thumb:IsShown(), "a thumb: there's more")
  local function wheel(d) this, arg1 = SL, d SL.__scripts.OnMouseWheel() end
  wheel(-1)
  eq(shown(), "2,3,4", "one card down")
  wheel(-1) wheel(-1) wheel(-1) wheel(-1)
  eq(shown(), "4,5,6", "stops with the last card at the bottom")
  wheel(1) wheel(1) wheel(1) wheel(1)
  eq(shown(), "1,2,3", "and back to the top")
  local _, _, _, _, y = SL.content:GetPoint(1)
  eq(y, 0, "the list at its top")
  SL.GetHeight = nil
end)

test("in Molten Core a Zul'Gurub sheet stays quiet: no reminder, no late-joiner ask, no lock on the pull", function()
  fresh()
  local P = sepgp_srPrompts
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 } })
  -- ZG earlier today, its sheet locked and still in use for the rolls
  local zg = SS:New("ZG", { per = 1, raidAt = time() - 2 * 3600 })
  SS:UseForRaid(zg)
  SS:Edit(zg, { locked = true })
  -- tonight's ZG-to-come sheet, open, nothing reserved
  local zg2 = SS:New("ZG", { per = 1, raidAt = time() + 3600 })
  wow.zone = "Molten Core"
  wow.chat = {}
  SS.roster, SS.lateAsked = nil, {}
  wow.fire("RAID_ROSTER_UPDATE")
  for _ = 1, 5 do wow.advance(1) end
  ok(not (P.remind and P.remind:IsShown()), "no reminder")
  ok(not SS:RaidSheet(), "no sheet for this raid")
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 }, { "Katy", 60, 1 } })
  wow.fire("RAID_ROSTER_UPDATE")
  ok(not (P.late and P.late:IsShown()), "not asked about Katy")
  SS:Edit(zg, { locked = false })
  SS:OnPull()
  ok(not SS:IsLocked(zg), "not locked by a Molten Core pull")
  for _, m in ipairs(wow.chat) do ok(m[2] == nil or not string.find(m[2], "%[SR%]"), "no [SR] line: " .. tostring(m[2])) end
  -- in Zul'Gurub the sheet counts again
  wow.zone = "Zul'Gurub"
  ok(SS:Current(zg2), "tonight's ZG sheet in Zul'Gurub")
  wow.zone = nil
end)

runTests()
