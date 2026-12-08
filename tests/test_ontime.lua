-- On-time EP: awarded once per calendar raid, even when the master looter changes.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local function calendar()
  RaidCalendar = { db = { events = { ev1 = { title = "Molten Core Tuesday", startTime = wow.time - 60 } } } }
end

test("the master looter auto-awards on-time EP and tells raid and guild", function()
  setup({ { "Alice", 3, "{0:10}" } })
  calendar()
  raid({ { "Officer", 60, 1, "Molten Core", 2 }, { "Alice", 60, 1, "Molten Core" } })
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp_ontime_auto, sepgp_ontime_done = true, {}
  sepgp_ontime:Check()
  eq(note("Alice"), "{2:10}", "on-time EP paid")
  local raidMsg, guildMsg
  for _, m in ipairs(wow.addon) do
    if m[1] == "BoWOnTime" and m[2] == "DONE;ev1" then
      if m[3] == "RAID" then raidMsg = true elseif m[3] == "GUILD" then guildMsg = true end
    end
  end
  ok(raidMsg and guildMsg, "DONE sent to raid and guild")
  sepgp_ontime:Check()
  eq(note("Alice"), "{2:10}", "not paid twice")
end)

test("an officer outside the raid learns the raid was handled; others can't block it", function()
  setup({ { "Offy", 1, "" }, { "Joe", 3, "" } })
  sepgp_ontime_done = {}
  wow.fire("CHAT_MSG_ADDON", "BoWOnTime", "DONE;ev2", "GUILD", "Joe")
  eq(sepgp_ontime_done.ev2, nil, "ignored from a member outside the raid")
  wow.fire("CHAT_MSG_ADDON", "BoWOnTime", "DONE;ev2", "GUILD", "Offy")
  ok(sepgp_ontime_done.ev2, "accepted from an officer")
end)

test("raiders in nearby zones and dungeons count as on time (UBRS buff before BWL)", function()
  setup({ { "Alice", 3, "{0:10}" }, { "Bob", 3, "{0:10}" }, { "Cara", 3, "{0:10}" }, { "Dan", 3, "{0:10}" } })
  RaidCalendar = { db = { events = { ev3 = { title = "BWL Thursday", startTime = wow.time - 60 } } } }
  raid({ { "Officer", 60, 1, "Blackwing Lair", 2 }, { "Alice", 60, 1, "Blackrock Spire" },
    { "Bob", 60, 1, "Burning Steppes" }, { "Cara", 60, 1, "Stormwind City" }, { "Dan", 60, nil, "Blackwing Lair" } })
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp_ontime_auto, sepgp_ontime_done = true, {}
  sepgp_ontime:Check()
  eq(note("Alice"), "{4:10}", "in UBRS: paid")
  eq(note("Bob"), "{4:10}", "in Burning Steppes: paid")
  eq(note("Cara"), "{0:10}", "in Stormwind: not paid")
  eq(note("Dan"), "{0:10}", "offline: not paid")
  local line = wow.said("On%-time EP")
  ok(line and string.len(line) < 255 and string.find(line, "Blackwing Lair and nearby zones"), "short raid line: " .. tostring(line))
end)

runTests()
