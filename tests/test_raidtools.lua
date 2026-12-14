-- Officers' raid tools: invites from the Calendar's sign-ups and group
-- sorting (raidinvite.lua), the consumables check (raidprep.lua)
dofile((arg[1] or ".") .. "/tests/lib.lua")

local INV, PREP, UI = sepgp_invite, sepgp_prep, sepgp_ui
PREP.buffNames = function(unit) return wow.buffs[UnitName(unit) or ""] or {} end

local function su(name, className, specName) return { name = name, className = className, specName = specName } end
local function event(signUps, limit)
  return { id = "1", title = "Molten Core", limit = limit, signUps = signUps,
    classes = { { name = "Tank", type = "primary" }, { name = "Healer", type = "primary" },
      { name = "Melee", type = "primary" }, { name = "Ranged", type = "primary" } } }
end
local function fresh()
  setup({ { "Tanky", 3 }, { "Healz", 3, nil, { class = "Priest" } }, { "Stabby", 3, nil, { class = "Rogue" } },
    { "Sleepy", 3, nil, { online = false } }, { "Lately", 3, nil, { class = "Mage" } }, { "Maybee", 3, nil, { class = "Hunter" } },
    { "Benchy", 3 } })
  wow.invited, wow.groupCalls, wow.party, wow.converted = {}, {}, 0, nil
  INV.untilT, INV.roles, INV.queue = nil, nil, nil
  wow.raidLeader = 1
end

test("sign-up names match guild members, even with extra words", function()
  fresh()
  local g = INV:Guild()
  eq(INV.match("Tanky", g).name, "Tanky")
  eq(INV.match("tanky (prot)", g).name, "Tanky", "a note after the name")
  eq(INV.match("Bob / Healz", g).name, "Healz", "the word that is a member")
  ok(not INV.match("Nobody", g), "no such member")
end)

test("Invite sign-ups: In are invited, offline wait for login, Late/Maybe are asked, Bench/Absent skipped", function()
  fresh()
  local e = event({ su("Tanky", "Tank", "Protection"), su("Healz", "Healer", "Holy"), su("Stabby", "Melee", "Combat"),
    su("Sleepy", "Melee", "Fury"), su("Lately", "Late"), su("Maybee", "Tentative"), su("Benchy", "Bench"),
    su("Ghost", "Ranged") }, 10)
  local r = INV:Start(e)
  eq(table.concat(r.invited, ","), "Tanky,Healz,Stabby", "online In sign-ups invited")
  eq(table.concat(wow.invited, ","), "Tanky,Healz,Stabby")
  eq(table.concat(r.offline, ","), "Sleepy", "offline: waits for login")
  eq(table.concat(r.asked, ","), "Lately,Maybee", "room left: Late and Maybe asked")
  ok(wow.said("Whisper me inv", "WHISPER"), "by whisper")
  eq(table.concat(r.unknown, ","), "Ghost", "not in the guild")
  -- Sleepy logs in: invited
  wow.fire("CHAT_MSG_SYSTEM", "|Hplayer:Sleepy|h[Sleepy]|h has come online.")
  eq(wow.invited[4], "Sleepy", "invited at login")
  -- the raid is formed; Lately whispers inv: invited; a stranger's inv is not
  raid({ { "Officer", 60, 1 }, { "Tanky", 60, 1 } })
  wow.fire("CHAT_MSG_WHISPER", "inv", "Lately")
  eq(wow.invited[5], "Lately")
  wow.fire("CHAT_MSG_WHISPER", "inv", "Randomguy")
  eq(table.getn(wow.invited), 5, "only people on the list")
  -- Bench was never invited or asked
  for _, n in ipairs(wow.invited) do ok(n ~= "Benchy", "bench skipped") end
end)

test("a full raid asks no Late/Maybe; officers only; a party turns into a raid for the rest", function()
  fresh()
  local e = event({ su("Tanky", "Tank"), su("Healz", "Healer"), su("Lately", "Late") }, 2)
  local r = INV:Start(e)
  eq(table.getn(r.asked), 0, "no room")
  -- more than 4 while not in a raid: the rest wait for the raid
  fresh()
  for i = 1, 6 do wow.member("Extra" .. i, 3) end
  local list = {}
  for i = 1, 6 do table.insert(list, su("Extra" .. i, "Ranged")) end
  INV:Start(event(list))
  eq(table.getn(wow.invited), 4, "a party holds 4")
  wow.party = 1
  wow.fire("PARTY_MEMBERS_CHANGED")
  ok(wow.converted, "turned into a raid")
  raid({ { "Officer", 60, 1 }, { "Extra1", 60, 1 } })
  wow.fire("RAID_ROSTER_UPDATE")
  eq(table.getn(wow.invited), 6, "then the rest")
  -- a raider can't
  fresh()
  wow.canEditOfficerNote = nil
  local okI, err = INV:Start(event({ su("Tanky", "Tank") }))
  ok(not okI and string.find(err, "officers"), "officers only")
  eq(table.getn(wow.invited), 0)
  wow.canEditOfficerNote = 1
end)

test("group plan: tanks in group 1, healers spread, melee then ranged", function()
  local m = {}
  for i = 1, 3 do table.insert(m, { name = "T" .. i, role = "Tank" }) end
  for i = 1, 4 do table.insert(m, { name = "H" .. i, role = "Healer" }) end
  for i = 1, 6 do table.insert(m, { name = "M" .. i, role = "Melee" }) end
  for i = 1, 7 do table.insert(m, { name = "R" .. i, role = "Ranged" }) end
  local p = INV.plan(m)                               -- 20 people: 4 groups
  eq(p.T1, 1) eq(p.T2, 1) eq(p.T3, 1)
  local heal = {}
  for i = 1, 4 do heal[p["H" .. i]] = true end
  for g = 1, 4 do ok(heal[g], "a healer in group " .. g) end
  local count = {}
  for _, g in pairs(p) do count[g] = (count[g] or 0) + 1 end
  for g = 1, 4 do eq(count[g], 5, "group " .. g .. " full") end
  eq(p.M1, 1, "melee fill up from group 1")
  eq(p.R7, 4, "ranged last")
end)

test("Sort groups moves raiders, swapping when a group is full", function()
  fresh()
  -- 10 people, all in group 1 and 2, roles by class
  local names = { { "Stabby", "Rogue" }, { "Rogue2", "Rogue" }, { "Mage1", "Mage" }, { "Mage2", "Mage" }, { "Mage3", "Mage" },
    { "Tanky", "Warrior" }, { "Healz", "Priest" }, { "Priest2", "Priest" }, { "Hunter1", "Hunter" }, { "Officer", "Warrior" } }
  wow.raid = {}
  for i, n in ipairs(names) do
    table.insert(wow.raid, { name = n[1], class = n[2], level = 60, online = 1, group = i <= 5 and 1 or 2 })
  end
  INV.roles = { tanky = "Tank", officer = "Tank" }
  local moves = INV:SortGroups()
  ok(table.getn(moves) > 0, "moves made")
  local at = {}
  for _, m in ipairs(wow.raid) do at[m.name] = m.group end
  eq(at.Tanky, 1, "tank to group 1") eq(at.Officer, 1)
  ok(at.Healz ~= at.Priest2, "healers in different groups")
  local count = {}
  for _, g in pairs(at) do count[g] = (count[g] or 0) + 1 end
  for g, c in pairs(count) do ok(c <= 5, "group " .. g .. " has at most 5") end
  -- again: nothing to do
  eq(table.getn(INV:SortGroups()), 0, "already sorted")
end)

test("C'Thun groups: every group alike, healers, tanks, melee and ranged spread evenly", function()
  local m = {}
  for i = 1, 4 do table.insert(m, { name = "T" .. i, role = "Tank" }) end
  for i = 1, 10 do table.insert(m, { name = "H" .. i, role = "Healer" }) end
  for i = 1, 12 do table.insert(m, { name = "M" .. i, role = "Melee" }) end
  for i = 1, 14 do table.insert(m, { name = "R" .. i, role = "Ranged" }) end
  local p = INV.planCthun(m)                          -- 40 people: 8 groups
  local per = {}
  for g = 1, 8 do per[g] = { n = 0, Healer = 0, Tank = 0, Melee = 0, Ranged = 0 } end
  for _, x in ipairs(m) do
    local g = p[x.name]
    ok(g and g >= 1 and g <= 8, x.name .. " placed")
    per[g].n = per[g].n + 1
    per[g][x.role] = per[g][x.role] + 1
  end
  for g = 1, 8 do
    eq(per[g].n, 5, "group " .. g .. " full")
    ok(per[g].Healer >= 1 and per[g].Healer <= 2, "group " .. g .. ": a healer or two")
    ok(per[g].Melee >= 1 and per[g].Melee <= 2, "group " .. g .. ": melee spread")
    ok(per[g].Tank <= 1, "group " .. g .. ": at most one tank")
  end
  -- in the raid: sorted that way, then nothing more to do
  fresh()
  wow.raid = {}
  local classes = { "Warrior", "Priest", "Rogue", "Mage", "Druid", "Hunter", "Warlock", "Paladin", "Rogue", "Mage" }
  for i = 1, 20 do
    table.insert(wow.raid, { name = "P" .. i, class = classes[math.mod(i - 1, 10) + 1], level = 60, online = 1, group = math.ceil(i / 5) })
  end
  INV.roles = {}
  ok(table.getn(INV:SortGroups("cthun")) > 0, "moves made")
  local heal = {}
  for _, x in ipairs(wow.raid) do
    if x.class == "Priest" or x.class == "Druid" or x.class == "Paladin" then heal[x.group] = (heal[x.group] or 0) + 1 end
  end
  for g = 1, 4 do ok(heal[g] and heal[g] >= 1 and heal[g] <= 2, "a healer or two in group " .. g) end
  eq(table.getn(INV:SortGroups("cthun")), 0, "already sorted")
end)

test("C'Thun groups: each group's biggest DPS gets the group's mark (1 skull ... 8 star)", function()
  -- the pick: the best DPS among damage dealers, never a healer
  local members = {
    { name = "Heal", role = "Healer", dps = 900 }, { name = "Tank", role = "Tank", dps = 800 },
    { name = "Low", role = "Ranged", dps = 400 }, { name = "High", role = "Melee", dps = 700 },
    { name = "New", role = "Ranged" },
    { name = "OnlyHeal", role = "Healer" }, { name = "Hunter", role = "Ranged" }, { name = "Rogue", role = "Melee" },
  }
  local groups = { Heal = 1, Tank = 1, Low = 1, High = 1, New = 1, OnlyHeal = 2, Hunter = 2, Rogue = 2 }
  local p = INV.cthunMarks(members, groups)
  eq(p[1], "High", "the biggest DPS of group 1")
  eq(p[2], "Rogue", "no DPS known: a damage dealer, melee first")
  -- in the raid: sorted and marked
  fresh()
  wow.raid = {}
  local classes = { "Warrior", "Priest", "Rogue", "Mage", "Druid", "Hunter", "Warlock", "Paladin", "Rogue", "Mage" }
  for i = 1, 20 do
    table.insert(wow.raid, { name = "P" .. i, class = classes[math.mod(i - 1, 10) + 1], level = 60, online = 1, group = 1 + math.mod(i, 4) })
  end
  INV.roles = {}
  local CH = sepgp_chronicle
  local board = CH.Board
  CH.Board = function() return { { name = "P4", value = 1200 }, { name = "P14", value = 1100 }, { name = "P3", value = 900 } } end
  local marks = {}
  SetRaidTarget = function(unit, i) marks[unit] = i end
  INV:SortGroups("cthun")
  CH.Board = board
  SetRaidTarget = nil
  local byIcon = {}
  for unit, i in pairs(marks) do
    local _, _, n = string.find(unit, "raid(%d+)")
    byIcon[i] = wow.raid[tonumber(n)]
  end
  for g = 1, 4 do
    local m = byIcon[INV.CTHUN_MARK[g]]
    ok(m, "group " .. g .. " marked")
    if m then
      eq(m.group, g, "the mark is in its own group")
      ok(m.class ~= "Priest" and m.class ~= "Druid" and m.class ~= "Paladin", "not a healer: " .. m.name)
    end
  end
  eq(INV.CTHUN_MARK[1], 8, "group 1: skull") eq(INV.CTHUN_MARK[8], 1, "group 8: star")
  local top = byIcon[INV.CTHUN_MARK[wow.raid[4].group]]
  eq(top and top.name, "P4", "the biggest DPS marked in their group")
end)

test("C'Thun groups with a short raid: all 8 spots used, groups of 1 or 2, each marked", function()
  local m = {}
  for i = 1, 3 do table.insert(m, { name = "H" .. i, role = "Healer" }) end
  for i = 1, 4 do table.insert(m, { name = "M" .. i, role = "Melee" }) end
  for i = 1, 5 do table.insert(m, { name = "R" .. i, role = "Ranged" }) end
  local p = INV.planCthun(m)                          -- 12 people over 8 spots
  local count = {}
  for _, g in pairs(p) do count[g] = (count[g] or 0) + 1 end
  for g = 1, 8 do ok(count[g] and count[g] >= 1 and count[g] <= 2, "group " .. g .. ": " .. tostring(count[g])) end
  local marks = INV.cthunMarks(m, p)
  for g = 1, 8 do ok(marks[g], "group " .. g .. " marked") end
  local healers = 0
  for g = 1, 8 do if string.find(marks[g] or "", "^H") then healers = healers + 1 end end
  ok(healers <= 3, "a healer only where the group has no one else")
  -- 5 people: 5 spots of one
  local few = {}
  for i = 1, 5 do table.insert(few, { name = "X" .. i, role = "Ranged" }) end
  local q = INV.planCthun(few)
  local seen = {}
  for _, g in pairs(q) do ok(not seen[g], "one each") seen[g] = true end
end)

test("Undo C'Thun: everyone back in their group, the C'Thun marks off", function()
  fresh()
  wow.raid = {}
  local classes = { "Warrior", "Priest", "Rogue", "Mage", "Druid", "Hunter", "Warlock", "Paladin", "Rogue", "Mage" }
  for i = 1, 20 do
    table.insert(wow.raid, { name = "P" .. i, class = classes[math.mod(i - 1, 10) + 1], level = 60, online = 1, group = math.ceil(i / 5) })
  end
  local was = {}
  for _, m in ipairs(wow.raid) do was[m.name] = m.group end
  INV.roles, INV.beforeCthun, INV.cthunMarked = {}, nil, nil
  local marks = {}
  SetRaidTarget = function(unit, i) marks[unit] = (i ~= 0) and i or nil end
  GetRaidTargetIndex = function(unit) return marks[unit] end
  ok(INV:SortGroups("cthun"), "sorted")
  local moved = false
  for _, m in ipairs(wow.raid) do if m.group ~= was[m.name] then moved = true end end
  ok(moved, "C'Thun moved people")
  local n = 0
  for _ in pairs(marks) do n = n + 1 end
  eq(n, 8, "8 marks")
  -- someone else's skull on one of them stays
  marks["raid1"] = marks["raid1"] and 8 or marks["raid1"]
  ok(INV:UndoCthun(), "undone")
  for _, m in ipairs(wow.raid) do eq(m.group, was[m.name], m.name .. " back in group " .. was[m.name]) end
  n = 0
  for _ in pairs(marks) do n = n + 1 end
  ok(n <= 1, "the marks off")
  local okU, err = INV:UndoCthun()
  ok(not okU and string.find(err, "Nothing to undo"), tostring(err))
  SetRaidTarget, GetRaidTargetIndex = nil, nil
end)

test("consumables: buffs sorted into flask / elixirs / food", function()
  eq(PREP.kind("Flask of the Titans"), "flask")
  eq(PREP.kind("Elixir of the Mongoose"), "elixir")
  eq(PREP.kind("Concoction of the Emerald Mongoose"), "elixir", "Turtle's concoctions")
  eq(PREP.kind("Juju Power"), "elixir")
  eq(PREP.kind("Well Fed"), "food")
  ok(not PREP.kind("Rallying Cry of the Dragonslayer"), "world buffs aren't counted")
  ok(not PREP.kind("Power Word: Fortitude"), "class buffs aren't either")
  local r = PREP.classify({ "Power Word: Fortitude", "Greater Arcane Elixir", "Well Fed" })
  ok(PREP.prepared(r), "an elixir and food")
  ok(not PREP.prepared(PREP.classify({ "Flask of the Titans" })), "no food")
end)

test("Check raid: addon users answer with buffs and resistances; others are read from here", function()
  fresh()
  raid({ { "Officer", 60, 1 }, { "Tanky", 60, 1 }, { "Healz", 60, 1 } })
  wow.buffs = { Officer = { "Flask of the Titans", "Well Fed" }, Tanky = { "Elixir of the Mongoose" }, Healz = {} }
  wow.res = { [2] = 120, [5] = 40 }
  ok(PREP:Check(), "checked")
  local q
  for _, a in ipairs(wow.addon) do if a[1] == "BoWPrep" then q = a[2] end end
  ok(q and string.find(q, "^Q;"), "asked the raid")
  local me = PREP.rows.Officer
  eq(me.flask, "Flask of the Titans") eq(me.food, "Well Fed") eq(me.res.fire, 120) eq(me.res.shadow, 40)
  eq(PREP.rows.Tanky.src, "scan", "read from here until they answer")
  ok(PREP.rows.Tanky.res.fire == nil, "resistances unknown")
  -- Tanky's addon answers
  local id = string.sub(q, 3)
  wow.fire("CHAT_MSG_ADDON", "BoWPrep", "A;" .. id .. ";;Elixir of the Mongoose/Juju Power;Well Fed;50,10,0,90", "RAID", "Tanky")
  local t = PREP.rows.Tanky
  eq(t.src, "addon") eq(table.getn(t.elixirs), 2) eq(t.res.shadow, 90)
  ok(PREP.prepared(t), "prepared")
  -- a raider answers a question with their own buffs
  wow.reset()
  wow.player.name = "Healz"
  wow.buffs.Healz = { "Well Fed" }
  wow.fire("CHAT_MSG_ADDON", "BoWPrep", "Q;77", "RAID", "Officer")
  local ans
  for _, a in ipairs(wow.addon) do if a[1] == "BoWPrep" then ans = a[2] end end
  eq(ans, "A;77;;;Well Fed;120,0,0,40", "a raider's answer")
  wow.player.name = "Officer"
  -- who's missing what, to raid chat; EP for the prepared
  local noFlask, noFood = PREP:Missing()
  eq(table.concat(noFlask, ","), "Healz") eq(table.concat(noFood, ","), "Healz")
  PREP:Announce()
  ok(wow.said("No flask or elixir: Healz", "RAID"), "told")
  local got = PREP:Reward(5)
  eq(table.concat(got, ","), "Officer,Tanky", "EP for the prepared")
  ok(wow.said("5 EP for coming prepared", "RAID"))
  ok(not PREP:Reward(0), "no amount, no EP")
end)

test("officer pages: Raid prep shows the check; the Calendar's invite buttons are officer-only", function()
  fresh()
  raid({ { "Officer", 60, 1 }, { "Tanky", 60, 1 } })
  wow.buffs = { Officer = { "Flask of the Titans", "Well Fed" } }
  PREP:Check()
  UI:Open("raidprep")
  local p = UI.pages.raidprep
  ok(p and p:IsShown(), "the page")
  eq(table.getn(p.list.data), 2, "a row each")
  -- the Calendar: officers see Invite sign-ups and Sort groups on a raid
  local d = sepgp_raidcal:DB()
  d.events["1"] = event({ su("Tanky", "Tank") })
  d.events["1"].startTime = time() + 3600
  UI:Open("calendar")
  local c = UI.pages.calendar
  c.sel = "e:1" c:Refresh()
  ok(c.inviteB:IsShown() and c.sortB:IsShown(), "officer sees them")
  wow.canEditOfficerNote = nil
  local lead = wow.raidLeader
  wow.raidLeader = nil
  c:Refresh()
  ok(not c.inviteB:IsShown(), "a raider who doesn't lead and didn't open its sheet doesn't")
  -- the raider who opened the raid's SR sheet does
  local sh = sepgp_srsheet:New("ZG", { per = 1, raidAt = time() + 3600, eventId = "1" })
  c:Refresh()
  ok(c.inviteB:IsShown(), "its SR sheet's opener does")
  sepgp_srsheet:Delete(sh)
  wow.raidLeader = lead
  wow.canEditOfficerNote = 1
end)
runTests()
