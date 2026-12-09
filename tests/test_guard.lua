-- Two officers changing one player's points at the same moment (guard.lua):
-- a change written over by the other officer's is put back, once.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local H = sepgp_historyMod
local UI = sepgp_ui
local function click(b) this = b b.__scripts.OnClick() end
local n = 0
-- another officer's award reaching us on the shared log
local function logged(by, kind, name, delta)
  n = n + 1
  local id = by .. ":" .. time() .. ":" .. n
  H:receive(string.format("H;%s;%d;%s;%s;;1;;;Manual", id, time(), by, kind), by)
  H:receive(string.format("R;%s;%s:%d:", id, name, delta), by)
end
local function said(pat)
  for _, c in ipairs(wow.chat) do if string.find(c[2] or "", pat) then return true end end
end
local function guild()
  setup({ { "Alice", 3, "{100:50}" }, { "Bossman", 1, "{0:10}" } })
  wow.chat = {}
end

test("my change written over by another officer's is put back, and said in officer chat", function()
  guild()
  wow.delayNoteWrites = true
  sepgp:givename_ep("Alice", 5)                     -- I write {105:50}
  wow.flushNoteWrites()
  logged("Bossman", "EP", "Alice", 10)              -- they gave +10 from the old {100:50}...
  wow.find("Alice").officernote = "{110:50}"         -- ...and their write landed last
  sepgp:rosterChanged()
  wow.advance(9)
  wow.flushNoteWrites()
  eq(note("Alice"), "{115:50}", "both")
  ok(said("Alice: another officer's change at the same moment wrote over mine; put back %+5 EP"), "told")
  -- put back once only
  wow.advance(20)
  wow.flushNoteWrites()
  eq(note("Alice"), "{115:50}")
end)

test("their change written over by mine: theirs to put back, not mine", function()
  guild()
  logged("Bossman", "EP", "Alice", 10)              -- they gave +10, not in my roster yet
  wow.delayNoteWrites = true
  sepgp:givename_ep("Alice", 5)                     -- from {100:50}: mine lands last
  wow.flushNoteWrites()
  wow.advance(9)
  wow.flushNoteWrites()
  eq(note("Alice"), "{105:50}", "nothing written again here")
  ok(not said("wrote over"), "quiet")
end)

test("both changes kept: nothing to do", function()
  guild()
  sepgp:givename_ep("Alice", 5)                     -- {105:50}
  logged("Bossman", "GP", "Alice", 20)
  wow.find("Alice").officernote = "{105:70}"         -- theirs on top of mine
  sepgp:rosterChanged()
  local writes = table.getn(wow.notes_written)
  wow.advance(9)
  eq(table.getn(wow.notes_written), writes, "no write")
  ok(not said("Check the EP/GP Log"), "no warning")
end)

test("a write the roster is slow to show is waited for, not written twice", function()
  guild()
  wow.delayNoteWrites = true
  sepgp:givename_ep("Alice", 5)
  wow.advance(10)                                    -- still {100:50} in the roster
  wow.flushNoteWrites()
  wow.advance(10)
  eq(note("Alice"), "{105:50}")
  ok(not said("wrote over") and not said("Check the EP/GP Log"), "quiet")
end)

test("a change nobody logged: nothing written, the officer is told to check", function()
  guild()
  sepgp:givename_ep("Alice", 5)
  wow.find("Alice").officernote = "{300:50}"         -- edited by hand somewhere
  sepgp:rosterChanged()
  wow.advance(9)
  eq(note("Alice"), "{300:50}")
  ok(said("Alice's EP/GP is 300:50, not the 105:50 expected"), "told to check")
end)

test("the same amount from another officer that had already landed is no false alarm", function()
  guild()
  logged("Bossman", "EP", "Alice", 10)              -- arrives while the roster shows {100:50}
  wow.find("Alice").officernote = "{110:50}"         -- then shows it
  sepgp:rosterChanged()
  sepgp:givename_ep("Alice", 10)                    -- {120:50}
  wow.advance(9)
  eq(note("Alice"), "{120:50}")
  ok(not said("wrote over") and not said("Check the EP/GP Log"), "quiet")
end)

test("a decay from another officer: notes aren't judged", function()
  guild()
  sepgp:givename_ep("Alice", 10)
  H:receive(string.format("H;Bossman:%d:99;%d;Bossman;NOTE;;0;;;Decay 10%%", time(), time()), "Bossman")
  wow.find("Alice").officernote = "{99:45}"
  sepgp:rosterChanged()
  wow.advance(9)
  eq(note("Alice"), "{99:45}")
  ok(not said("Check the EP/GP Log"), "quiet")
end)

test("Check notes: notes against the log since the starting point", function()
  guild()
  sepgp_checkpoint = nil
  local G = sepgp_guard
  G:Mark()
  sepgp:givename_ep("Alice", 15)
  sepgp:givename_gp("Alice", 5)
  local r = G:Compare()
  eq(table.getn(r.rows), 0, "all match")
  eq(r.entries, 2)
  -- a hand edit
  wow.find("Alice").officernote = "{130:55}"
  sepgp:rosterChanged()
  r = G:Compare()
  eq(table.getn(r.rows), 1)
  eq(r.rows[1].name, "Alice")
  eq(r.rows[1].ep, 130) eq(r.rows[1].lep, 115) eq(r.rows[1].lgp, 55)
  -- the window lists it
  local f = UI:CheckNotes()
  ok(string.find(f.note:GetText(), "1 notes don't match"), f.note:GetText())
  -- start again: matches from here
  click(f.buttons[1])
  eq(table.getn(G:Compare().rows), 0)
  f:Hide()
end)

test("Check notes: a decay starts it again; another officer's says so until then", function()
  guild()
  sepgp_checkpoint = nil
  local G = sepgp_guard
  G:Mark()
  local t0 = G:Checkpoint().t
  sepgp:decay_epgp_v3()                                 -- ours: a new starting point soon
  wow.advance(3)
  ok(G:Checkpoint().t >= t0)
  eq(table.getn(G:Compare().rows), 0, "matches after our decay")
  -- another officer's decay: noticed, then a new starting point
  wow.now = wow.now + 1
  local tt = time() + 5
  H:receive(string.format("H;Bossman:%d:7;%d;Bossman;NOTE;;0;;;Decay 10%%", tt, tt), "Bossman")
  local r, why = G:Compare()
  eq(why, "everyone")
end)

runTests()
