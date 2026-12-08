-- Boss-kill EP: kill -> loot handed out -> prompt (or auto award).
dofile((arg[1] or ".") .. "/tests/lib.lua")

local BA = sepgp_bossaward
local EPIC = "|cffa335ee|Hitem:16800:0:0:0|h[Arcanist Boots]|h|r"

-- officer is master looter of a raid with Alice
local function mlRaid(auto)
  setup({ { "Alice", 3, "{100:50}" } })
  raid({ { "Officer", 60, 1, nil, 2 }, { "Alice", 60, 1 } })
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp_bossaward_auto = auto
  BA.pending, BA.prompt, BA.awarded, BA.dead, BA.engaged = nil, nil, {}, {}, {}
  BA.tracking, BA.remaining, BA.slots = false, 0, {}
  wow.advance(2) -- let any old timer run out
  wow.lastPopup = nil
end

-- ML loots the corpse and hands every item out
local function lootAll(n)
  wow.loot = {}
  for i = 1, n do wow.loot[i] = EPIC end
  wow.fire("LOOT_OPENED")
  for i = 1, n do wow.fire("LOOT_SLOT_CLEARED", i) end
  wow.fire("LOOT_CLOSED")
end

test("prompts only after the boss's loot is handed out", function()
  mlRaid(false)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  wow.loot = { EPIC, EPIC }
  wow.fire("LOOT_OPENED")
  wow.fire("LOOT_SLOT_CLEARED", 1)
  wow.advance(3)
  eq(wow.lastPopup, nil, "no prompt while an item is still on the corpse")
  wow.fire("LOOT_SLOT_CLEARED", 2)
  wow.advance(3)
  eq(wow.lastPopup, "SEPGP_BOSS_AWARD", "prompt shown")
  eq(BA.prompt.name, "Lucifron", "prompt is for Lucifron")
  eq(BA.prompt.ep, 2, "preset EP")
  eq(note("Alice"), "{100:50}", "nothing awarded before the ML answers")
end)

test("auto mode awards the preset EP to the raid once", function()
  mlRaid(true)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  lootAll(1)
  wow.advance(3)
  eq(note("Alice"), "{102:50}", "2 EP awarded")
  eq(wow.lastPopup, nil, "no prompt in auto mode")
  -- the same boss again (duplicate death message / reopened corpse) is ignored
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  lootAll(1)
  wow.advance(3)
  eq(note("Alice"), "{102:50}", "not awarded twice")
end)

test("a boss with nothing to hand out prompts when the loot window closes", function()
  mlRaid(true)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{102:50}", "awarded")
end)

test("trash loot windows don't count as the boss's loot", function()
  mlRaid(true)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  wow.target = { name = "Flamewaker", dead = true }
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{100:50}", "trash corpse ignored")
end)

test("non-boss deaths and non-ML players do nothing", function()
  mlRaid(true)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Flamewaker dies.")
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{100:50}", "trash death ignored")
  wow.lootMasterPartyID = 1 -- someone else is master looter
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Lucifron dies.")
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{100:50}", "only the master looter awards")
end)

test("multi-boss encounter waits for every boss", function()
  mlRaid(true)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Basalthar dies.")
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{100:50}", "one of two dead: nothing yet")
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Smoldaris dies.")
  lootAll(0)
  wow.advance(3)
  eq(note("Alice"), "{102:50}", "awarded once for the encounter")
end)

test("hard mode: Solnius killed while Erennius is engaged", function()
  mlRaid(false)
  BA.engaged["Erennius"] = GetTime()
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Solnius dies.")
  lootAll(0)
  wow.advance(3)
  eq(BA.prompt.ep, 20, "hard mode EP")
  eq(BA.prompt.name, "Solnius (Hard Mode)", "labelled hard mode")
  mlRaid(false)
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Solnius dies.")
  lootAll(0)
  wow.advance(3)
  eq(BA.prompt.ep, 10, "normal EP when Erennius isn't engaged")
end)

test("loot-window fallback catches a missed death message", function()
  mlRaid(true)
  wow.target = { name = "Lucifron", dead = true }
  lootAll(1)
  wow.advance(3)
  eq(note("Alice"), "{102:50}", "awarded from the corpse")
end)

test("/bowepgpboss now prompts for the targeted boss", function()
  mlRaid(false)
  wow.target = { name = "Ragnaros", dead = true }
  SlashCmdList["SEPGPBOSSAWARD"]("now")
  eq(wow.lastPopup, "SEPGP_BOSS_AWARD", "prompt shown")
  eq(BA.prompt.name, "Ragnaros", "for the target")
end)

runTests()
