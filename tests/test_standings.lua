-- Standings window data, export/import, and the standings sync for players
-- from other guilds (hidden channel).
dofile((arg[1] or ".") .. "/tests/lib.lua")

local CHAN = "5. BoWEPGPSync"
local function channelMsg(text, sender) wow.fire("CHAT_MSG_CHANNEL", "SEPGPX;" .. text, sender, "", CHAN) end
local function lastSent(pattern)
  for i = table.getn(wow.chat), 1, -1 do
    local c = wow.chat[i]
    if c[1] == "CHANNEL" then
      local _, _, m = string.find(c[2], "^SEPGPX;(.*)$")
      if m and string.find(m, pattern) then return m end
    end
  end
end

test("standings list members with EP, highest PR first, minimum EP rule applied", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Low", 3, "{20:2}" }, { "Zero", 3, "{0:10}" } })
  sepgp_raidonly = nil
  sepgp_minep = 50
  local t = sepgp_standings:BuildStandingsTable()
  local names = {}
  for _, r in ipairs(t) do table.insert(names, r[1]) end
  eq(table.concat(names, ","), "Bob,Alice,Low", "order (Low is below min EP; Zero has no EP)")
  sepgp_minep = 0
end)

test("import writes EP/GP, saves a backup first, and reports names it can't find", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.myRank = 0
  getglobal("shooty_exportframe").edit:SetText("Alice;10;20;0.5\nGhost;1;10;0.1\n")
  sepgp_standings.import()
  eq(note("Alice"), "{10:20}", "imported")
  eq(sepgp:listBackups()[1].backup.reason, "before import", "backup")
  wow.myRank = 1
end)

test("a guild member serves the standings to a registered external main", function()
  setup({ { "Alice", 3, "{100:50}" }, { "Bank", 3, "{30:10}{X:Grim}" } })
  wow.advance(40)                      -- joins the hidden channel after login
  channelMsg("XQ;123", "Grim")
  wow.advance(1)
  ok(lastSent("^XA;123;Grim$"), "offers to serve")
  channelMsg("XR;123;Officer", "Grim")
  wow.advance(2)
  local list = lastSent("^XL;123;1;1;")
  ok(list and string.find(list, "Alice:Warrior:100:50:%-"), "list sent")
  ok(string.find(list, "Bank:Warrior:30:10:Grim"), "banker row names the external main")
end)

test("nobody who isn't a registered external main gets the list", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.advance(40)
  wow.chat = {}
  channelMsg("XQ;124", "Stranger")
  wow.advance(1)
  eq(lastSent("^XA;124"), nil)
end)

local function requestAsExternal()
  wow.guildName = "Other Guild"
  sepgp.extRemote:OnOpen()
  wow.advance(2)
  local q = lastSent("^XQ;%d+$")
  local _, _, id = string.find(q or "", "^XQ;(%d+)$")
  return id
end

test("an external main accepts a sane standings list", function()
  setup({})
  sepgp_external_snapshot = nil
  local id = requestAsExternal()
  ok(id, "asked")
  channelMsg("XA;" .. id .. ";Officer", "Server")
  ok(lastSent("^XR;" .. id .. ";Server$"), "picked the server")
  channelMsg("XL;" .. id .. ";1;1;Alice:Warrior:100:50:-,Bank:Mage:30:10:Grim", "Server")
  eq(table.getn(sepgp_external_snapshot.rows), 2, "rows saved")
  eq(sepgp_external_snapshot.rows[2][5], "Grim", "external tag")
  wow.guildName = "Blades of Wrynn"
end)

test("an external main rejects a fake-looking list and keeps the saved one", function()
  setup({})
  sepgp_external_snapshot = { rows = { { "Alice", "Warrior", 100, 50 } }, ts = 1, got = 1 }
  local id = requestAsExternal()
  channelMsg("XA;" .. id .. ";Officer", "Faker")
  channelMsg("XL;" .. id .. ";1;1;Faker:Wizard:99999:1:-,Bob:Warrior:5:0:-", "Faker")
  eq(sepgp_external_snapshot.rows[1][1], "Alice", "saved list kept")
  ok(wow.said("does not look right"), "told the player")
  wow.guildName = "Blades of Wrynn"
end)

runTests()
