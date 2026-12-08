-- EP/GP bookkeeping in officer notes: awards, rounding, decay, alts,
-- external mains, and writes that the roster has not caught up with yet.
dofile((arg[1] or ".") .. "/tests/lib.lua")

test("EP award adds to the note", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:givename_ep("Alice", 15)
  eq(note("Alice"), "{115:50}")
end)

test("GP award adds to the note and is audited with old/new GP", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:givename_gp("Alice", 20, "[Sword]", "MS")
  eq(note("Alice"), "{100:70}")
  ok(wow.said("awarded 20 GP to Alice for %[Sword%] %(MS%) %(was 50, now 70%)", "OFFICER"), "audit line")
end)

test("fractional awards are rounded, and the messages show the rounded number", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp:givename_ep("Alice", 1.5)
  eq(note("Alice"), "{102:50}", "EP note")
  sepgp:givename_gp("Alice", 7.6)
  eq(note("Alice"), "{102:58}", "GP note")
  ok(wow.said("awarded 8 GP to Alice", "OFFICER"), "GP audit shows 8")
end)

test("a note without EPGP gets {0:base} first", function()
  setup({ { "Alice", 3, "tank" } })
  sepgp:givename_ep("Alice", 5)
  eq(note("Alice"), "tank{5:10}")
end)

test("a long note is clipped so a wide {EP:GP} block still fits in 31 chars", function()
  setup({ { "Alice", 3, "abcdefghijklmnopqrst{99999:99999}" } })
  sepgp:givename_ep("Alice", 1)
  eq(note("Alice"), "abcdefghijklmnopq{100000:99999}")
  ok(string.len(note("Alice")) <= 31, "fits the note limit")
end)

test("GP below base GP in a hand-edited note reads as base GP (no PR = ep/0)", function()
  local ep, gp = sepgp:parseEPGP("{100:0}")
  eq(ep, 100, "ep")
  eq(gp, 10, "gp")
end)

test("decay scales EP and GP and never goes below base GP", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{7:11}" } })
  sepgp:decay_epgp_v3()
  eq(note("Alice"), "{90:45}", "Alice")
  eq(note("Bob"), "{6:10}", "Bob")
end)

test("alts in the pool earn for their main (at the alts EP %)", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{Alice}" } })
  sepgp_altspool, sepgp_altpercent = true, 0.5
  sepgp:givename_ep("Bob", 10)
  eq(note("Alice"), "{105:50}", "main EP")
  sepgp:givename_gp("Bob", 10)
  eq(note("Alice"), "{105:60}", "main GP")
  eq(note("Bob"), "{Alice}", "alt untouched")
end)

test("external mains are charged on their banker alt", function()
  setup({ { "Bank", 3, "{20:30}{X:Grim}" } })
  sepgp:givename_gp("Grim", 5)
  eq(sepgp:get_gp_v3("Bank"), 35, "banker GP")
  eq(sepgp:get_ep_v3("Bank"), 20, "banker EP")
end)

test("two quick GP charges to one player both count before the roster refreshes", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.delayNoteWrites = true          -- server has not sent the new notes back yet
  sepgp:givename_gp("Alice", 10)
  sepgp:givename_gp("Alice", 10)
  wow.flushNoteWrites()
  eq(note("Alice"), "{100:70}")
end)

test("decay right after an award keeps the award", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.delayNoteWrites = true
  sepgp:givename_ep("Alice", 100)
  sepgp:decay_epgp_v3()
  wow.flushNoteWrites()
  eq(note("Alice"), "{180:45}")
end)

test("a note written by someone else wins once the roster shows it", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.delayNoteWrites = true
  sepgp:givename_ep("Alice", 10)       -- we wrote {110:50}
  wow.flushNoteWrites()
  wow.find("Alice").officernote = "{300:50}"  -- another officer's later edit arrives
  sepgp:rosterChanged()
  eq(sepgp:get_ep_v3("Alice"), 300)
end)

test("raid EP skips members with no level yet and (by default) offline members", function()
  setup({ { "Alice", 3, "{0:10}" }, { "Bob", 3, "{0:10}" }, { "Carl", 3, "{0:10}" } })
  raid({ { "Alice", 60, 1 }, { "Bob", nil, 1 }, { "Carl", 60, nil } })
  sepgp:award_raid_ep(10)
  eq(note("Alice"), "{10:10}", "Alice")
  eq(note("Bob"), "{0:10}", "Bob (no level)")
  eq(note("Carl"), "{0:10}", "Carl (offline)")
  ok(wow.said("Carl", "OFFICER"), "skipped players are listed in officer chat")
end)

test("raid EP includes offline members when that option is off", function()
  setup({ { "Alice", 3, "{0:10}" }, { "Carl", 3, "{0:10}" } })
  raid({ { "Alice", 60, 1 }, { "Carl", 60, nil } })
  sepgp_raid_ep_online_only = false
  sepgp:award_raid_ep(10)
  eq(note("Carl"), "{10:10}")
end)

test("your main is detected from your own officer note", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.find("Officer").officernote = "{Alice}"
  sepgp:rosterChanged()
  sepgp:buildRosterTable()
  eq(sepgp_main, "Alice")
end)

test("winner line shows an alt on its main's points as Main(Alt)", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{Alice}" } })
  sepgp_altspool = true
  raid({ { "Officer", 60, 1 }, { "Bob", 60, 1 } })
  sepgp:announceWinner("Bob", "Main Spec", "[Sword]", 20)
  ok(wow.said("^%[EPGP%] Alice%(Bob%) won %[Sword%].*PR: 2%.00", "RAID"), "Main(Alt) with main's PR")
end)

test("winner line shows a main by name only", function()
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp_altspool = true
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 } })
  sepgp:announceWinner("Alice", "Main Spec", "[Sword]", 20)
  ok(wow.said("^%[EPGP%] Alice won", "RAID"), "plain name")
end)

runTests()
