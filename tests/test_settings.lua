-- Guild settings sync: who may push them, range checks, newest change wins.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local function settings(decay, ts) return string.format("SETTINGS;T2:0.5:%s:0:false:1;%d", decay, ts) end

test("settings from the Guild Master are applied", function()
  setup({ { "Boss", 0, "" } })
  addonMsg(settings("0.8", 100), "Boss")
  eq(sepgp_decay, 0.8, "decay")
  eq(sepgp_progress, "T2", "progress")
  eq(sepgp_discount, 0.5, "discount")
end)

test("settings from an officer are applied", function()
  setup({ { "Offy", 1, "" } })
  addonMsg(settings("0.8", 100), "Offy")
  eq(sepgp_decay, 0.8)
end)

test("settings from a rank that cannot edit officer notes are ignored", function()
  setup({ { "Squire", 2, "" }, { "Joe", 3, "" } })
  addonMsg(settings("0.5", 100), "Squire")
  addonMsg(settings("0.5", 100), "Joe")
  eq(sepgp_decay, 0.9)
end)

test("out-of-range values are ignored, the rest applied", function()
  setup({ { "Boss", 0, "" } })
  addonMsg(settings("0", 100), "Boss")
  eq(sepgp_decay, 0.9, "decay kept")
  eq(sepgp_progress, "T2", "progress applied")
end)

test("older settings do not overwrite newer ones", function()
  setup({ { "Boss", 0, "" }, { "Offy", 1, "" } })
  addonMsg(settings("0.8", 200), "Offy")
  addonMsg(settings("0.7", 100), "Boss")
  eq(sepgp_decay, 0.8)
end)

test("a local change is stamped and pushed by an officer", function()
  setup({})
  sepgp_settings_ts = wow.time + 50   -- someone's clock ran ahead
  sepgp:settingsChanged()
  eq(sepgp_settings_ts, wow.time + 51, "never goes backwards")
  local sent = wow.addon[table.getn(wow.addon)]
  ok(sent and string.find(sent[2], "^SETTINGS;.*;" .. (wow.time + 51) .. "$"), "broadcast with timestamp")
end)

runTests()
