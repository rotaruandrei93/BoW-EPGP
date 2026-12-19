-- The world calendar (worldcal.lua): raid resets, the day's battleground,
-- the Darkmoon Faire, Edge of Madness, world bosses and world buffs, and the
-- Resets view of the Calendar tab.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local WC, UI = sepgp_worldcal, sepgp_ui
local DAY = 86400

local function wc(msg, sender, channel) wow.fire("CHAT_MSG_ADDON", "BoWWC", msg, channel or "GUILD", sender) end
local function sent(pattern)
  for _, m in ipairs(wow.addon) do if m[1] == "BoWWC" and string.find(m[2], pattern) then return m end end
end
local function click(b) this, arg1 = b, "LeftButton" b.__scripts.OnClick() end
local function fresh()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp_worldcal_db = nil
  wow.time = WC.utc(2026, 12, 9, 12)   -- a Wednesday
end

test("utc dates", function()
  eq(WC.utc(1970, 1, 1, 0), 0, "the epoch")
  eq(WC.utc(2000, 3, 1, 0), 951868800, "after a leap day")
  eq(WC.utc(2026, 12, 9, 12), 1796817600, "today")
end)

test("raid resets follow the realm's anchors", function()
  fresh()
  local now = wow.time
  eq(WC:Realm(), "Eversong Wilds", "an unknown realm: Eversong Wilds")
  local real = GetRealmName
  GetRealmName = function() return "Nordanaar" end
  eq(WC:Realm(), "Nordanaar", "a known realm")
  eq(WC:NextReset("raid40", now), WC.utc(2026, 12, 16, 3), "Nordanaar: Wednesday 03:00 UTC")
  GetRealmName = real
  local t = WC:NextReset("raid40", now)
  ok(t > now and t - now <= 7 * DAY, "the next one, not a past one")
  local z = WC:NextReset("zg", now)
  ok(z > now and z - now <= 3 * DAY, "ZG every 3 days")
  eq(WC:NextReset("nope", now), nil, "unknown group")
end)

test("the day's battleground, the faire and Edge of Madness rotate", function()
  fresh()
  local now = wow.time
  local bg, nxt, at = WC:Battleground(now)
  local bg2 = WC:Battleground(now + DAY)
  eq(nxt, bg2, "tomorrow's is tomorrow's")
  ok(bg ~= bg2, "it changes every day")
  eq(at, (math.floor(now / DAY) + 1) * DAY, "at midnight UTC")
  eq(WC:Battleground(now + 5 * DAY), bg, "five in the cycle")
  local place, moves, off = WC:Faire(now)
  ok(place == "Thunder Bluff" or place == "Goldshire", "a place")
  ok(off, "closed on Wednesday")
  ok(not ({ WC:Faire(now + DAY) })[3], "open on Thursday")
  ok(moves > now and moves - now <= 7 * DAY, "moves within a week")
  ok(({ WC:Faire(moves) })[1] ~= place, "and then it is elsewhere")
  local boss, change = WC:EdgeOfMadness(now)
  ok(boss, "a boss")
  ok(change > now and change - now <= 12 * DAY, "changes every 12 days (Eversong Wilds)")
  ok(WC:EdgeOfMadness(change) ~= boss, "the next one")
end)

test("Edge of Madness on Eversong Wilds: 12 days a boss; one seen or set puts it right, the guild hears", function()
  fresh()
  -- (TurtleCalendar's kill logs, and Gri'lek on Dec 17)
  eq(WC:EdgeOfMadness(WC.utc(2026, 10, 6, 12)), "Hazza'rah", "Oct 6")
  eq(WC:EdgeOfMadness(WC.utc(2026, 10, 26, 12)), "Gri'lek", "Oct 26")
  eq(WC:EdgeOfMadness(WC.utc(2026, 11, 4, 12)), "Wushoolay", "Nov 4")
  local b, at, how = WC:EdgeOfMadness(WC.utc(2026, 12, 17, 12))
  eq(b, "Gri'lek", "Dec 17")
  eq(at, WC.utc(2026, 12, 22, 4), "next on Dec 22, 04:00 UTC")
  eq(how, nil, "from the rotation")
  eq(WC:EdgeOfMadness(at), "Wushoolay", "then Wushoolay")
  -- another realm: the canonical 14 days
  local real = GetRealmName
  GetRealmName = function() return "Nordanaar" end
  local _, at2, _, every = WC:EdgeOfMadness(WC.utc(2026, 12, 17, 12))
  eq(every, 14 * DAY, "14 days elsewhere")
  GetRealmName = real
  -- seen in Zul'Gurub: that's the boss, and the rotation moves with it
  wow.time = WC.utc(2026, 12, 18, 12)
  wow.addon = {}
  WC:SawEom("Renataki")
  local b2, _, how2 = WC:EdgeOfMadness(wow.time)
  eq(b2, "Renataki", "seen")
  eq(how2, "seen", "and says so")
  ok(sent("^E;4;%d+;e$"), "the guild hears")
  eq(WC:EdgeOfMadness(WC.utc(2026, 12, 24, 12)), "Gri'lek", "the next turn moves along with it")
  -- an older sighting from a guildie doesn't undo a newer one
  wc("E;1;" .. (wow.time - 3600) .. ";e", "Bob")
  eq(WC:EdgeOfMadness(wow.time), "Renataki", "the newest counts")
  -- an officer sets it
  WC:SawEom("Gri'lek", wow.time + 60, "set")
  local b3, _, how3 = WC:EdgeOfMadness(wow.time + 120)
  eq(b3, "Gri'lek", "set")
  eq(how3, "set", "says set")
  -- a guildie's newer sighting
  wc("E;2;" .. (wow.time + 600) .. ";e", "Bob")
  eq(WC:EdgeOfMadness(wow.time + 700), "Wushoolay", "a guildie's sighting")
  -- nothing from a whisper, nor a far future time
  wc("E;3;" .. (wow.time + 900) .. ";e", "Bob", "WHISPER")
  eq(WC:EdgeOfMadness(wow.time + 1000), "Wushoolay", "not from a whisper")
end)

test("a world boss dies near me: I'm locked, the guild and group hear", function()
  fresh()
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 } })
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Shade of Taerar dies.")
  eq(WC:BossLock("taerar"), nil, "a shade is not Taerar")
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Azuregos dies.")
  eq(WC:BossLock("azuregos"), wow.time + 7 * DAY, "a week's lockout")
  local m = sent("^K;azuregos;")
  ok(m, "told")
  ok(sent("^K;azuregos;") and (function()
    local raidSent, guildSent
    for _, a in ipairs(wow.addon) do
      if a[1] == "BoWWC" and string.find(a[2], "^K;azuregos") then
        if a[3] == "RAID" then raidSent = true end
        if a[3] == "GUILD" then guildSent = true end
      end
    end
    return raidSent and guildSent
  end)(), "to the raid and the guild")
  wow.addon = {}
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Azuregos dies.")
  ok(not sent("^K;"), "only once")
end)

test("my group's kill locks me too; the guild's is only heard of", function()
  fresh()
  wc("K;kazzak;" .. wow.time, "Alice", "GUILD")
  eq(WC:BossLock("kazzak"), nil, "a guild kill: not mine")
  eq(WC:DB().seen.kazzak, wow.time, "but heard of")
  wc("K;kazzak;" .. (wow.time - 500), "Alice", "RAID")
  eq(WC:BossLock("kazzak"), nil, "my raid's, but too long ago")
  wc("K;kazzak;" .. (wow.time - 30), "Alice", "RAID")
  eq(WC:BossLock("kazzak"), wow.time - 30 + 7 * DAY, "my raid's, just now")
  wc("K;kazzak;" .. (wow.time + 99999), "Alice", "GUILD")
  eq(WC:DB().seen.kazzak, wow.time, "the future is ignored")
  wc("K;bogus;" .. wow.time, "Alice", "GUILD")
  eq(WC:DB().seen.bogus, nil, "an unknown boss")
end)

test("a head goes up: the guild hears, the next buff time shows", function()
  fresh()
  wow.fire("CHAT_MSG_MONSTER_YELL", "Citizens of the Alliance, the Lord of Blackrock is slain! Behold his head!")
  ok(sent("^B;N;A;" .. wow.time .. "$"), "told the guild")
  local h = WC:Heads()
  eq(table.getn(h), 1, "one head")
  eq(h[1].ready, wow.time + 7200, "two hours")
  wow.addon = {}
  wow.fire("CHAT_MSG_MONSTER_YELL", "Citizens of the Alliance, the Lord of Blackrock is slain!")
  ok(not sent("^B;"), "the same head once")
  wc("B;O;H;" .. (wow.time - 60), "Alice")
  eq(table.getn(WC:Heads()), 2, "heard from the guild")
  eq(WC:Heads()[2].by, "Alice", "by whom")
  wc("B;O;A;" .. (wow.time - 3 * 3600), "Alice")
  eq(table.getn(WC:Heads()), 2, "an old one is ignored")
end)

test("my characters' raid lockouts", function()
  fresh()
  GetNumSavedInstances = function() return 2 end
  GetSavedInstanceInfo = function(i)
    if i == 1 then return "Molten Core", 1234, 3 * DAY end
    return "Zul'Gurub", 99, 3600
  end
  wow.fire("UPDATE_INSTANCE_INFO")
  local raid40 = WC:SavedFor(WC.GROUPS[1])
  eq(raid40[1], "you (Molten Core)", "saved to MC")
  eq(WC:SavedFor(WC.GROUPS[2])[1], nil, "not to Onyxia")
  eq(WC:SavedFor(WC.GROUPS[4])[1], "you (Zul'Gurub)", "ZG")
  eq(WC:SavedFor(WC.GROUPS[4], wow.time + 7200)[1], nil, "until it resets")
  WC:DB().saved.Altie = { ["Onyxia's Lair"] = { id = 5, ends = wow.time + DAY } }
  eq(WC:SavedFor(WC.GROUPS[2])[1], "Altie", "an alt")
  GetNumSavedInstances, GetSavedInstanceInfo = nil, nil
end)

test("the Resets page: cards with countdowns, bars, heads and boss lockouts", function()
  fresh()
  WC:Head("O", "A", wow.time - 600, "Alice")
  WC:Killed("ostarius", wow.time - DAY, true)
  WC:DB().saved.Officer = { ["Molten Core"] = { id = 1, ends = wow.time + DAY } }
  UI:Open("calendar")
  local p = UI.pages.calendar
  ok(UI.tabButtons.resets.__shown, "Resets in the Raid menu")
  UI:ShowTab("resets")
  local RS = p.resets
  ok(RS.__shown and not p.list.__shown, "the resets, not the raids")
  eq(UI:State().calView, "resets", "remembered")
  local mc = RS.raids.raid40
  ok(string.find(mc.chip:GetText(), "SAVED"), "saved to MC")
  ok(string.find(RS.raids.ony.chip:GetText(), "FREE"), "free for Onyxia")
  ok(string.find(mc.big:GetText(), "%d"), "a countdown: " .. mc.big:GetText())
  ok(mc.fill.__shown, "the lockout's bar")
  ok(string.find(table.concat(mc.tip, " "), "Saved: you"), "the tooltip says who")
  eq(RS.bg.big:GetText(), (WC:Battleground(wow.time)), "the battleground of the day")
  ok(string.find(RS.faire.chip:GetText(), "CLOSED"), "the faire is closed on Wednesdays")
  ok(string.find(RS.heads.O.big:GetText(), "Can Drop in 1h 50m"), RS.heads.O.big:GetText())
  ok(string.find(RS.heads.N.big:GetText(), "Can Drop Now"), "Nefarian's Can Drop")
  ok(string.find(RS.bosses.ostarius.big:GetText(), "Locked"), "my Ostarius lockout")
  ok(string.find(RS.bosses.azuregos.big:GetText(), "Can Kill"), "a Free One")
  ok(string.find(p.status:GetText(), "Realm"), "the realm")
  -- the countdowns tick
  wow.time = wow.time + 60
  this, arg1 = RS, 1.1 RS.__scripts.OnUpdate()
  ok(string.find(RS.heads.O.big:GetText(), "1h 49m"), "a minute later: " .. RS.heads.O.big:GetText())
  -- a hovered card keeps its highlight through the ticks
  local border
  mc.SetBackdropBorderColor = function(_, r, g, b) border = { r, g, b } end
  this = mc mc.__scripts.OnEnter()
  local lit = border
  this, arg1 = RS, 1.1 RS.__scripts.OnUpdate()
  eq(border, lit, "still lit after a tick")
  this = mc mc.__scripts.OnLeave()
  ok(border ~= lit, "back to its own colour")
  mc.SetBackdropBorderColor = nil
  UI:ShowTab("calendar")
  ok(p.list.__shown and not RS.__shown, "back to the raids")
  UI.frame:Hide()
end)

runTests()
