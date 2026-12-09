-- Crafters (crafters.lua) and attunements (attune.lua), and their views on
-- the Guild tab.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local CR, AT, UI = sepgp_crafters, sepgp_attune, sepgp_ui

local function cr(msg, sender) wow.fire("CHAT_MSG_ADDON", "BoWCR", msg, "GUILD", sender) end
local function at(msg, sender) wow.fire("CHAT_MSG_ADDON", "ATTUNE", msg, "GUILD", sender) end
local function sent(prefix, pattern)
  for _, m in ipairs(wow.addon) do if m[1] == prefix and string.find(m[2], pattern) then return m[2] end end
end
local function fresh()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Gm", 0, "{0:0}" } })
  wow.canEditOfficerNote = 1
  sepgp_craft_db, sepgp_attune_db = nil, nil
  wow.items[14152] = { "Robe of the Archmage", "|cffa335ee|Hitem:14152:0:0:0|h[Robe of the Archmage]|h|r", 4 }
  wow.items[14513] = { "Pattern: Robe of the Archmage", "|cffa335ee|Hitem:14513:0:0:0|h[Pattern: Robe of the Archmage]|h|r", 4 }
end

-- a profession window, as the client shows it
local skills
function GetNumTradeSkills() return table.getn(skills) end
function GetTradeSkillInfo(i) return skills[i][1], skills[i][2] end
function GetTradeSkillItemLink(i) return skills[i][3] end
function GetTradeSkillLine() return "Tailoring" end

test("a profession window is read and goes to the guild", function()
  fresh()
  skills = { { "Robes", "header" }, { "Robe of the Archmage", "optimal", "|Hitem:14152:0:0:0|h" },
    { "Bolt of Linen Cloth", "trivial", "|Hitem:2996:0:0:0|h" } }
  ok(CR:Scan(false), "read")
  local c = CR:DB().chars.Officer
  eq(c.recipes["i:14152"], "Tailoring", "with its profession")
  ok(c.recipes["i:2996"], "every recipe")
  wow.reset()
  CR:Share("Officer")
  CR:Flush()
  local m = sent("BoWCR", "^D;Officer;%d+;1;1;Tailoring=i:14152,i:2996$")
  ok(m, "sent")
  -- a recipe unlearned: gone at the next read
  skills = { { "Robe of the Archmage", "optimal", "|Hitem:14152:0:0:0|h" } }
  CR:Scan(false)
  ok(not CR:DB().chars.Officer.recipes["i:2996"], "unlearned")
end)

test("others' lists: kept, newer wins, and the tooltip says who", function()
  fresh()
  cr("D;Alice;100;1;2;Tailoring=i:14152;Ench", "Alice")
  ok(CR:DB().chars.Alice == nil, "waits for every part")
  cr("D;Alice;100;2;2;anting=s:13890^s:13890=Enchant Boots - Minor Speed", "Alice")
  eq(CR:DB().chars.Alice.recipes["s:13890"], "Enchanting", "joined")
  eq(CR:Name("s:13890"), "Enchant Boots - Minor Speed", "spell names come along")
  cr("D;Alice;50;1;1;Tailoring=i:1", "Bob")
  ok(CR:DB().chars.Alice.recipes["i:14152"], "an older list is ignored")
  eq(CR:TooltipLine(wow.items[14152][2]), "Crafted by: Alice", "item tooltip")
  eq(CR:TooltipLine(wow.items[14513][2]), "Already known by: Alice", "the recipe item's tooltip")
  -- GameTooltip shows it
  local tip = CreateFrame("GameTooltip")
  local lines = {}
  function tip:SetHyperlink() end
  function tip:AddLine(t) table.insert(lines, t) end
  CR:HookTooltip(tip)
  tip:SetHyperlink(wow.items[14152][2])
  eq(lines[1], "Crafted by: Alice", "hooked")
  -- someone who left the guild isn't listed
  cr("D;Zed;100;1;1;Tailoring=i:14152", "Alice")
  eq(table.getn((CR:Who("i:14152"))), 1, "not in the guild: not listed")
  eq(CR:Purge(), 1, "purged")
end)

test("login: lists compared, only newer or missing ones sent back", function()
  fresh()
  CR:DB().chars.Alice = { t = 200, recipes = { ["i:14152"] = "Tailoring" } }
  CR:DB().chars.Bob = { t = 100, recipes = { ["i:2996"] = "Tailoring" } }
  CR:DB().chars.Officer = { t = 300, recipes = { ["i:1"] = "Cooking" } }
  CR:DB().mine.Officer = true
  wow.reset()
  cr("L;Alice:200,Bob:50,", "Gm")
  wow.advance(14)
  ok(sent("BoWCR", "^D;Officer;300"), "mine: missing there")
  ok(sent("BoWCR", "^D;Bob;100"), "Bob's: newer here")
  ok(not sent("BoWCR", "^D;Alice"), "Alice's: they have it")
  -- someone else sends it first: I don't
  wow.reset()
  CR.sentAt = nil
  cr("L;Alice:200,Officer:300,", "Gm")
  wow.advance(2.5)
  cr("D;Bob;100;1;1;Tailoring=i:2996", "Alice")
  wow.advance(12)
  ok(not sent("BoWCR", "^D;Bob"), "Alice sent Bob's")
end)

test("?prof in guild chat: one answer", function()
  fresh()
  CR:DB().chars.Alice = { t = 200, recipes = { ["i:14152"] = "Tailoring" } }
  wow.reset()
  wow.fire("CHAT_MSG_GUILD", "?prof robe of the archmage", "Bob")
  wow.advance(4)
  ok(wow.said("^%[BoW%] .*Robe of the Archmage.*: Alice %(Tailoring%)$", "GUILD"), "answered")
  wow.reset()
  wow.fire("CHAT_MSG_GUILD", "?prof archmage", "Bob")
  wow.fire("CHAT_MSG_GUILD", "[BoW] Robe of the Archmage: Alice (Tailoring)", "Gm")
  wow.advance(4)
  ok(not wow.said("^%[BoW%]", "GUILD"), "someone else answered")
end)

test("Profesjonell's saved recipes come over once", function()
  fresh()
  ProfesjonellDB = { ["i:14152"] = { Alice = true, Bob = true }, ["s:13890"] = { Bob = true } }
  ProfesjonellConfig = { recipeProfessions = { ["i:14152"] = "Tailoring", ["s:13890"] = "Enchanting" },
    nameCache = { ["s:13890"] = "Enchant Boots - Minor Speed" } }
  eq(CR:ImportOld(), 3, "imported")
  eq(CR:DB().chars.Bob.recipes["s:13890"], "Enchanting", "profession")
  eq(CR:Name("s:13890"), "Enchant Boots - Minor Speed", "name")
  eq(CR:ImportOld(), 0, "once")
  -- a real list later replaces the imported one
  cr("D;Bob;100;1;1;Tailoring=i:2996", "Bob")
  ok(not CR:DB().chars.Bob.recipes["s:13890"], "replaced")
  ProfesjonellDB, ProfesjonellConfig = nil, nil
end)

test("attunements: found, sent, and an officer's mark accepted", function()
  fresh()
  wow.zone = nil
  local bag = { [1] = "|cffa335ee|Hitem:16309:0:0:0|h[Drakefire Amulet]|h|r" }
  local old1, old2 = GetContainerNumSlots, GetContainerItemLink
  function GetContainerNumSlots(b) return b == 0 and 16 or 0 end
  function GetContainerItemLink(b, s) return b == 0 and bag[s] or nil end
  pfQuest_history = { [7848] = { 1, 1 } }
  AT:ScanAll()
  local d = AT:Of("Officer")
  ok(d.ony, "Onyxia from the amulet") ok(d.mc, "Molten Core from pfQuest's history") ok(not d.bwl, "not BWL")
  wow.reset()
  AT:Broadcast(true)
  ok(sent("ATTUNE", "^S~ony:1,mc:1,bwl:0"), "Attunely's message")
  at("S~ony:1,mc:0,bwl:0,es:0,nax:0,kut:0,ksm:0", "Alice")
  eq(AT:Of("Alice").mc, false, "Alice's")
  local miss = AT:Missing("mc", { "Officer", "Alice", "Bob" })
  eq(table.concat(miss, ","), "Alice", "missing MC")
  at("O~Officer~bwl:1", "Alice")
  ok(not AT:Of("Officer").bwl, "Alice isn't an officer")
  at("O~Officer~bwl:1", "Gm")
  ok(AT:Of("Officer").bwl, "the guild master is")
  wow.reset()
  ok(AT:Set("Alice", "nax", true), "an officer marks Alice")
  ok(sent("ATTUNE", "^O~Alice~nax:1$"), "sent to her addon")
  local text, ch = AT:PostMissing("mc", { "Officer", "Alice" })
  eq(ch, "GUILD", "not in a group: guild chat")
  eq(text, "Not attuned to Molten Core: Alice", "posted")
  GetContainerNumSlots, GetContainerItemLink, pfQuest_history = old1, old2, nil
end)

test("Attunely's saved data comes over once", function()
  fresh()
  AttuneDB = { chars = { Officer = { mc = 1, bwl = 1 } }, cache = { Alice = { t = 5, d = { mc = true } } } }
  eq(AT:ImportOld(), 3, "imported")
  ok(AT:Of("Officer").bwl, "mine") ok(AT:Of("Alice").mc, "Alice's")
  eq(AT:ImportOld(), 0, "once")
  AttuneDB = nil
end)

test("the Guild tab: Crafters and Attunements", function()
  fresh()
  CR:DB().chars.Alice = { t = 200, recipes = { ["i:14152"] = "Tailoring" } }
  at("S~ony:1,mc:0,bwl:0,es:0,nax:0,kut:0,ksm:0", "Alice")
  UI:Open("gbank")
  local p = UI.pages.gbank
  p.view = "crafters" p:Refresh()
  eq(table.getn(p.lists.crafters.data), 1, "one recipe")
  ok(string.find(p.lists.crafters.data[1].cells[3], "Alice"), "who")
  p.lists.crafters.onClick(nil, p.lists.crafters.data[1])
  ok(p.askCraft.enabledState, "whisper a crafter")
  p.view = "attunes" p:Refresh()
  local alice
  for _, r in ipairs(p.lists.attunes.data) do if r.key == "Alice" then alice = r end end
  ok(alice and string.find(alice.cells[2], "Yes") and string.find(alice.cells[3], "No"), "Alice: Ony yes, MC no")
  ok(string.find(p.info:GetText(), "not attuned to Molten Core"), "the count")
  UI.frame:Hide()
end)

test("one row per recipe: the item and its spell merged; professions guessed", function()
  fresh()
  ProfesjonellDB = { ["i:14152"] = { Alice = true }, ["s:18457"] = { Bob = true }, ["s:13890"] = { Bob = true } }
  ProfesjonellConfig = { nameCache = { ["s:18457"] = "Robe of the Archmage", ["s:13890"] = "Enchant Boots - Minor Speed" } }
  CR:ImportOld()
  local all = CR:All()
  eq(table.getn(all), 2, "two recipes, not three")
  local robe, boots
  for _, e in ipairs(all) do if e.key == "i:14152" then robe = e elseif e.key == "s:13890" then boots = e end end
  ok(robe and table.getn(robe.who) == 2, "the robe: the item's row, both crafters")
  eq(boots and boots.prof, "Enchanting", "guessed from the name")
  eq(CR:Professions()[table.getn(CR:Professions())], "Other", "Other last")
  ProfesjonellDB, ProfesjonellConfig = nil, nil
end)

test("the Guild tab: a side menu with icons, counts and the bank's gold", function()
  fresh()
  wow.fire("CHAT_MSG_ADDON", "BoWGB", "S;Banky;1;1;" .. time() .. "~10000~2589:0:40", "GUILD", "Banky")
  UI:Open("gbank")
  local p = UI.pages.gbank
  local T = UI.tabButtons
  this = T.crafters T.crafters.__scripts.OnClick()
  eq(p.view, "crafters", "chosen from the menu")
  ok(T.crafters.stripe.__shown and not T.gbank.stripe.__shown, "the chosen one is marked")
  eq(p.title:GetText(), "Crafters", "the header")
  eq(T.gbank.badge:GetText(), "1", "one bank alt")
  ok(UI.summary.__shown and string.find(UI.summary.value:GetText(), "1g"), "the bank's gold")
  ok(not T.points.__shown, "the Officer menu's entries aren't shown")
  this = T.gbank T.gbank.__scripts.OnClick()
  ok(p.lists.alts.data[1].icon, "items have icons")
  UI.frame:Hide()
end)

runTests()
