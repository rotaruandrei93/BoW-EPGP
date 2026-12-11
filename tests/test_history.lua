-- EP/GP history: recording, undo, move GP, sharing between officers.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local H = sepgp_historyMod

local function fresh(members)
  setup(members)
  sepgp_history = nil
  wow.advance(5) -- flush anything still queued from earlier tests
  wow.reset()
end

local function last() local l = H:store() return l[table.getn(l)] end

-- everything this client sent on the history channel
local function sent()
  local out = {}
  for _, m in ipairs(wow.addon) do if m[1] == "BoWEPGPLog" then table.insert(out, m[2]) end end
  return out
end

test("a GP charge is recorded with the item, spec and officer", function()
  fresh({ { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  local e = last()
  eq(e.kind, "GP") eq(e.by, "Officer") eq(e.item, SWORD) eq(e.spec, "MS")
  eq(e.rows[1][1], "Bob") eq(e.rows[1][2], 50)
end)

test("raid EP is one entry listing every raider", function()
  fresh({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  sepgp:award_raid_ep(5, "Boss kill: Lucifron")
  eq(table.getn(H:store()), 1, "one entry")
  local e = last()
  eq(e.reason, "Boss kill: Lucifron")
  eq(table.getn(e.rows), 3, "three raiders")
end)

test("undo takes raid EP back off everyone, once", function()
  fresh({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  sepgp:award_raid_ep(5)
  local e = last()
  eq(note("Alice"), "{105:50}")
  sepgp:historyUndo(e)
  eq(note("Alice"), "{100:50}", "Alice back")
  eq(note("Bob"), "{100:20}", "Bob back")
  eq(e.undone, "Officer", "marked undone")
  eq(last().undoOf, e.id, "undo is its own entry")
  sepgp:historyUndo(e)
  eq(note("Alice"), "{100:50}", "second undo refused")
  ok(wow.said("Undone: %+5 EP to 3 players"), "announced")
end)

test("undo of a GP charge after more GP keeps the later charge", function()
  fresh({ { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  local e = last()
  sepgp:givename_gp("Bob", 30, "|cffa335ee|Hitem:1:0:0:0|h[Other]|h|r", "MS")
  sepgp:historyUndo(e)
  eq(note("Bob"), "{100:50}", "only the 50 GP is removed")
end)

test("move GP: the winner gave the item away", function()
  fresh({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  local d = lootData(SWORD, 50)
  d[sepgp.loot_index.player] = "Bob"
  sepgp_looted = { d }
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  sepgp:historyMove(last(), "alice")
  eq(note("Bob"), "{100:20}", "Bob refunded")
  eq(note("Alice"), "{100:100}", "Alice charged")
  eq(last().rows[1][1], "Alice", "new charge logged")
  eq(last().reason, "moved from Bob")
  eq(d[sepgp.loot_index.player], "Alice", "loot history updated")
  sepgp:historyMove(last(), "Nobody")
  eq(note("Alice"), "{100:100}", "unknown player refused")
end)

test("alt pool EP is logged on the main and found by the alt's name", function()
  fresh({ { "Main", 3, "{100:50}" }, { "Altie", 3, "{Main}" } })
  sepgp_altspool, sepgp_altpercent = true, 0.5
  sepgp:givename_ep("Altie", 10, "Manual")
  local e = last()
  eq(e.rows[1][1], "Main") eq(e.rows[1][3], "Altie") eq(e.rows[1][2], 5)
  eq(table.getn(H:rowsFor(e, "Altie")), 1, "found by alt")
  eq(table.getn(H:rowsFor(e, "Main")), 1, "found by main")
  eq(table.getn(H:rowsFor(e, "Bob")), 0, "not someone else's")
end)

test("history prints a player's entries", function()
  fresh({ { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  local printed = {}
  local old = sepgp.defaultPrint
  sepgp.defaultPrint = function(self, m) table.insert(printed, m) end
  sepgp:printHistory("Bob")
  sepgp.defaultPrint = old
  ok(string.find(printed[2] or "", "%+50 GP.*Thunderfury.*%(MS%).*by Officer"), "line: " .. tostring(printed[2]))
end)

test("entries reach other officers, raid EP split over several messages", function()
  local members = { { "Officer2", 1, "{0:10}" }, { "Bob", 3, "{100:20}" } }
  local list = { { "Officer", 60, 1 }, { "Bob", 60, 1 } }
  for i = 1, 30 do
    table.insert(members, { "Raider" .. string.char(96 + math.mod(i, 26) + 1) .. string.char(97 + math.floor(i / 26)), 3, "{10:10}" })
    table.insert(list, { members[table.getn(members)][1], 60, 1 })
  end
  fresh(members)
  raid(list)
  sepgp:award_raid_ep(5, "Boss kill: Lucifron")
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  wow.advance(5)
  local msgs = sent()
  ok(table.getn(msgs) >= 4, "header + rows sent")
  for _, m in ipairs(msgs) do ok(string.len(m) + 10 < 255, "message fits: " .. m) end
  local mine = H:store()
  local ep, gp = mine[1], mine[2]
  -- the other officer's client: empty log, receives our messages
  sepgp_history = nil
  for _, m in ipairs(msgs) do wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", m, "GUILD", "Officer2") end
  local got = H:store()
  eq(table.getn(got), 2, "both entries received")
  eq(got[1].id, ep.id) eq(table.getn(got[1].rows), table.getn(ep.rows), "all raiders")
  eq(got[1].reason, "Boss kill: Lucifron")
  eq(got[2].item, SWORD) eq(got[2].spec, "MS") eq(got[2].rows[1][2], 50)
  -- a non-officer can't inject entries
  sepgp_history = nil
  for _, m in ipairs(msgs) do wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", m, "GUILD", "Bob") end
  eq(table.getn(H:store()), 0, "ignored")
end)

test("an undo made by another officer marks the entry undone here", function()
  fresh({ { "Officer2", 1, "{0:10}" }, { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  local e = last()
  local u = { id = "Officer2:1:1", t = e.t + 1, by = "Officer2", kind = "GP", undoOf = e.id,
    reason = "undo", rows = { { "Bob", -50 } } }
  for _, m in ipairs(H.messagesFor(u)) do wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", m, "GUILD", "Officer2") end
  eq(e.undone, "Officer2")
end)

test("an officer answers a login catch-up request", function()
  fresh({ { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  wow.advance(5)
  wow.reset()
  wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", "Q;0", "GUILD", "Bob")
  wow.advance(10)
  ok(string.find(sent()[1] or "", "^H;"), "entry re-sent")
end)

test("catch-up: an entry I missed is sent even when I have newer ones", function()
  fresh({ { "Bob", 3, "{100:20}" } })
  sepgp:givename_gp("Bob", 50, SWORD, "MS")
  sepgp:givename_gp("Bob", 20, SWORD, "OS")
  local list = H:store()
  local older, newer = list[1], list[2]
  wow.advance(70)
  wow.reset()
  -- Bob has the newer entry but missed the older one (it was made while he
  -- was offline, and the newer reached him live)
  local day = math.floor(older.t / 86400)
  wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", "Q;" .. newer.t, "GUILD", "Bob")
  wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", "C;" .. day .. ":1", "GUILD", "Bob")
  wow.advance(10)
  local ids = {}
  for _, m in ipairs(sent()) do
    local _, _, id = string.find(m, "^H;([^;]+);")
    if id then ids[id] = true end
  end
  ok(ids[older.id], "the missed one")
  -- the same counts as mine: nothing to send
  wow.advance(70)
  wow.reset()
  wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", "Q;" .. newer.t, "GUILD", "Bob")
  wow.fire("CHAT_MSG_ADDON", "BoWEPGPLog", "C;" .. day .. ":2", "GUILD", "Bob")
  wow.advance(10)
  eq(table.getn(sent()), 0, "nothing missing")
end)

runTests()
