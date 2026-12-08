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

runTests()
