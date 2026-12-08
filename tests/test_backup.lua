-- Backups before guild-wide changes, restoring them, and the decay confirmation.
dofile((arg[1] or ".") .. "/tests/lib.lua")

test("decay asks first and does nothing until confirmed", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:requestDecay()
  eq(wow.lastPopup, "SEPGP_CONFIRM_DECAY", "confirmation shown")
  eq(note("Alice"), "{100:50}", "not decayed yet")
  StaticPopupDialogs["SEPGP_CONFIRM_DECAY"].OnAccept()
  eq(note("Alice"), "{90:45}", "decayed after OK")
end)

test("a recent decay is pointed out in the confirmation", function()
  setup({ { "Alice", 3, "{100:50}" } })
  eq(select(2, sepgp:lastDecayText()), false, "no decay yet")
  sepgp:decay_epgp_v3()
  local txt, recent = sepgp:lastDecayText()
  eq(recent, true, "recent")
  ok(string.find(txt, "Last decay: 10%% by Officer"), "says who and how much")
  wow.time = wow.time + 8 * 24 * 3600
  eq(select(2, sepgp:lastDecayText()), false, "a week later it's fine")
end)

test("another officer's decay announcement is remembered", function()
  setup({ { "Offy", 1, "" }, { "Joe", 3, "" } })
  addonMsg("ALL;DECAY;10", "Joe")
  eq(sepgp_last_decay, nil, "ignored from a member")
  addonMsg("ALL;DECAY;10", "Offy")
  eq(sepgp_last_decay.by, "Offy", "remembered from an officer")
end)

test("decay and reset save a backup first", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:decay_epgp_v3()
  local list = sepgp:listBackups()
  eq(table.getn(list), 1, "one backup")
  eq(list[1].backup.notes.Alice[1], 100, "pre-decay EP")
  eq(list[1].backup.notes.Alice[2], 50, "pre-decay GP")
  ok(string.find(list[1].backup.reason, "before decay"), "reason")
end)

test("restore puts everyone back and keeps a copy of what it replaced", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{40:20}" }, { "New", 3, "{5:10}" } })
  wow.find("New").officernote = ""          -- joined after the backup
  sepgp:rosterChanged()
  sepgp:backupNotes("manual")
  wow.find("New").officernote = "{5:10}"
  sepgp:rosterChanged()
  sepgp:decay_epgp_v3()
  sepgp:givename_gp("Alice", 30)
  sepgp:requestRestore("2")                 -- 1 = before decay, 2 = manual
  eq(wow.lastPopup, "SEPGP_CONFIRM_RESTORE", "asks first")
  eq(note("Alice"), "{90:75}", "nothing restored yet")
  StaticPopupDialogs["SEPGP_CONFIRM_RESTORE"].OnAccept()
  eq(note("Alice"), "{100:50}", "Alice back")
  eq(note("Bob"), "{40:20}", "Bob back")
  eq(note("New"), "{5:10}", "member not in the backup untouched")
  eq(sepgp:listBackups()[1].backup.reason, "before restore", "copy of the replaced values")
  ok(wow.said("restored the EPGP backup", "OFFICER"), "audited")
end)

test("only the last 5 backups are kept", function()
  setup({ { "Alice", 3, "{100:50}" } })
  for i = 1, 7 do sepgp:backupNotes("b" .. i) end
  eq(table.getn(sepgp_backups), 5, "kept")
  eq(sepgp:listBackups()[1].backup.reason, "b7", "newest first")
end)

test("restore is refused for non-officers", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:backupNotes("manual")
  wow.canEditOfficerNote = nil
  wow.lastPopup = nil
  sepgp:requestRestore("1")
  eq(wow.lastPopup, nil, "no confirmation")
  wow.canEditOfficerNote = 1
end)

runTests()
