-- The guild bank (guildbank.lua, guildbankui.lua): bank alts' stock going
-- round the guild, requests, the boards, Turtle's vault, templates, Restock,
-- and what GuildBankViewer / GuildBankster had saved.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local GB, UI = sepgp_gbank, sepgp_ui

-- bags: bags[bag][slot] = { link, count }
local bags = {}
function GetContainerNumSlots(b) return bags[b] and 16 or 0 end
function GetContainerItemLink(b, s) local x = bags[b] and bags[b][s] return x and x[1] end
function GetContainerItemInfo(b, s) local x = bags[b] and bags[b][s] return nil, x and x[2], nil end
function GetMoney() return 1234567 end
local function link(id, suffix, name)
  return "|cff1eff00|Hitem:" .. id .. ":0:" .. (suffix or 0) .. ":0|h[" .. (name or ("Item" .. id)) .. "]|h|r"
end

local function gb(msg, sender) wow.fire("CHAT_MSG_ADDON", "BoWGB", msg, "GUILD", sender) end
local function sent(pattern)
  for _, m in ipairs(wow.addon) do if m[1] == "BoWGB" and string.find(m[2], pattern) then return m[2] end end
end
local function fresh()
  setup({ { "Alice", 3, "{100:50}" }, { "Banky", 3, "{0:0}" }, { "Gm", 0, "{0:0}" } })
  wow.canEditOfficerNote = 1
  sepgp_gbank_db, sepgp_gbank_char = nil, nil
  GB.lastSig, GB.restock, GB.relays, GB.answered, GB.relayed = nil, nil, nil, nil, nil
  GB.syncAt, GB.lastSync, GB.syncSeen, GB.syncGot, GB.lastBoards = nil, nil, nil, nil, nil
  sepgp_versions = nil
  bags = {}
  wow.items[2589] = { "Linen Cloth", nil, 1 }
end

test("a bank alt sends its bags and bank; others keep a copy", function()
  fresh()
  bags[0] = {}
  bags[0][1] = { link(2589, 0, "Linen Cloth"), 20 }
  bags[0][2] = { link(10504, 1422, "Green Lens"), 1 }
  bags[-1] = { { link(2589, 0, "Linen Cloth"), 15 }, { link(10504, 1975, "Green Lens"), 1 } }
  GB:SetBankAlt(true)
  GB:Flush()
  local mine = GB:DB().banks.Officer
  eq(mine.items["2589:0"], 35, "stacks added up")
  ok(mine.items["10504:1422"] and mine.items["10504:1975"], "random suffixes kept apart")
  ok(sent("^S;Officer;1;%d+;%d+~1234567~"), "sent to the guild")
  -- what another member receives
  local stock = "1000~500~2589:0:40;7076:0:3"
  gb("S;Banky;1;1;" .. stock, "Banky")
  eq(GB:DB().banks.Banky.items["7076:0"], 3, "Banky's stock")
  gb("S;Banky;1;1;1001~0~2589:0:1", "Alice")
  eq(GB:DB().banks.Banky.at, 1000, "only Banky sends Banky's own stock")
  -- passed on by someone else: only when newer
  gb("R;Banky;1;1;999~0~2589:0:1", "Alice")
  eq(GB:DB().banks.Banky.items["2589:0"], 40, "an older copy isn't taken")
  gb("R;Banky;1;1;2000~0~2589:0:1", "Alice")
  eq(GB:DB().banks.Banky.relayedBy, "Alice", "a newer one is, marked as passed on")
  local s = GB:Stock("linen")
  eq(table.getn(s), 1, "find") eq(s[1].count, 36, "all alts together")
  -- forget: the alt or an officer
  gb("F;Banky", "Alice")
  ok(GB:DB().banks.Banky, "Alice can't")
  gb("F;Banky", "Gm")
  ok(GB:DB().banks.Banky == nil, "an officer can")
end)

test("asked for the stock: the alt answers; a copy is passed on when it's offline", function()
  fresh()
  gb("S;Banky;1;1;1000~0~2589:0:40", "Banky")
  wow.reset()
  gb("Q", "Alice")
  ok(GB.relays and table.getn(GB.relays) == 1, "a pass-on waits")
  wow.advance(9)
  ok(sent("^R;Banky;1;1;1000~"), "nobody answered: passed on")
  -- the alt answers in time: nothing passed on
  wow.reset()
  GB.relayed = nil
  gb("Q", "Alice")
  wow.advance(1)
  gb("S;Banky;1;1;3000~0~2589:0:41", "Banky")
  wow.advance(9)
  ok(not sent("^R;Banky"), "the alt answered: no pass-on")
end)

test("requests: raiders ask, officers answer, the raider is whispered", function()
  fresh()
  gb("S;Banky;1;1;1000~0~2589:0:40", "Banky")
  local rid = GB:Request(2589, 0, 5, "Banky", "for; bandages %")
  GB:Flush()
  local m = sent("^K;")
  ok(m and string.find(m, ";2589:0;5;Banky;for bandages $"), "sent, note cleaned")
  gb("K;Alice-1-1;7076:0;2;Banky;please", "Alice")
  local r = GB:DB().requests["Alice-1-1"]
  eq(r.by, "Alice", "the requester is the sender")
  ok(GB:Answer("Alice-1-1", "approved"), "answered")
  ok(wow.said("was approved", "WHISPER"), "Alice whispered")
  -- only an officer's answer counts
  gb("A;" .. rid .. ";approved", "Alice")
  eq(GB:DB().requests[rid].status, "pending", "Alice can't approve")
  gb("A;" .. rid .. ";denied", "Gm")
  eq(GB:DB().requests[rid].status, "denied", "the guild master can")
  GB:Request(7076, 0, 1, "Banky")
  eq(GB:Requests()[1].status, "pending", "pending first")
end)

test("boards: officers post, only the poster takes it down", function()
  fresh()
  ok(GB:Post("sell", 2589, 0, 20, 5000), "posted")
  GB:Flush()
  ok(sent("^M;sell;Officer%-%d+%-%d+;2589:0;20;5000$"), "sent")
  gb("M;want;Gm-1-1;7076:0;3;20000", "Gm")
  gb("M;want;Alice-1-1;7076:0;3;20000", "Alice")
  eq(table.getn(GB:Board("want")), 1, "only an officer's post")
  gb("X;Gm-1-1", "Alice")
  eq(table.getn(GB:Board("want")), 1, "Alice can't take it down")
  gb("X;Gm-1-1", "Gm")
  eq(table.getn(GB:Board("want")), 0, "its poster can")
  wow.canEditOfficerNote = nil
  ok(not GB:Post("sell", 2589, 0, 1, 1), "raiders can't post")
end)

-- Turtle WoW's guild bank, as far as BoW-EPGP uses it
local deposits
local function vault()
  deposits = {}
  GuildBankFrame = CreateFrame("Frame")
  GuildBankFrame:Show()
  GuildBank = { items = { {}, {}, {}, {}, {} }, currentTab = 1,
    tabs = { numTabs = 2, info = { { name = "Mats" }, { name = "Gear" } } } }
  function GuildBank:Send(m)
    table.insert(deposits, m)
    local _, _, b, s, tab, slot, n = string.find(m, "^DepositItem:(%-?%d+):(%d+):(%d+):(%d+):(%d+)$")
    b, s, tab, slot, n = tonumber(b), tonumber(s), tonumber(tab), tonumber(slot), tonumber(n)
    local x = bags[b][s]
    local id = GB.parseLink(x[1])
    local it = GuildBank.items[tab][slot] or { itemID = id, count = 0 }
    it.count = it.count + n
    GuildBank.items[tab][slot] = it
    x[2] = x[2] - n
    if x[2] <= 0 then bags[b][s] = nil end
  end
end

test("the vault: read when open, templates, Restock from the bags", function()
  fresh()
  vault()
  GuildBank.items[1][1] = { itemID = 2589, count = 10 }
  GuildBank.items[1][2] = { itemID = 4306, count = 5 }
  GB:ReadVault()
  GB:Flush()
  eq(GB:DB().vault.items["2589:0"], 10, "read")
  ok(sent("^V;1;1;"), "an officer sends it to the guild")
  eq(GB:CopyLayout(1), 2, "layout copied")
  GB:SetSlot(1, 1, 2589, 20)
  GB:SetSlot(1, 3, 14047, 10)
  GB:SetActive(1, true)
  local short = GB:Shortfall()
  eq(table.getn(short), 2, "two slots short")
  bags[0] = { { link(2589), 6 }, { link(2589), 6 }, { link(14047), 4 } }
  ok(GB:Restock(), "started")
  wow.advance(4)
  ok(GB.restock == nil, "finished")
  eq(GuildBank.items[1][1].count, 20, "linen filled to 20 from two stacks")
  eq(GuildBank.items[1][3].count, 4, "runecloth: what there was")
  eq(deposits[1], "DepositItem:0:1:1:1:6", "a whole stack first")
  eq(deposits[2], "DepositItem:0:2:1:1:4", "then just what's missing")
  -- a slot holding another item is left alone
  GuildBank.items[1][3] = { itemID = 1, count = 1 }
  local okR, why = GB:Restock()
  ok(not okR and string.find(why, "another item"), "nothing else to do, and why")
  -- members get the vault from an officer only
  sepgp_gbank_db = nil
  gb("V;1;1;5000~0~2589:0:99", "Alice")
  ok(GB:DB().vault == nil, "not from Alice")
  gb("V;1;1;5000~0~2589:0:99", "Gm")
  eq(GB:DB().vault.items["2589:0"], 99, "from the guild master")
  GuildBank, GuildBankFrame = nil, nil
end)

test("GuildBankViewer's and GuildBankster's saved data come over once", function()
  fresh()
  GuildBankViewerDB = { banks = { Banky = { items = { ["2589:0"] = 7, ["7076"] = 2 }, gold = 50, lastUpdate = 100, guild = "TestRealm-Blades of Wrynn" } },
    tickets = { t1 = { itemID = 2589, qty = 2, altName = "Banky", requester = "Alice", status = "pending", ts = 5 } },
    listings = { l1 = { itemID = 7076, qty = 1, price = 100, seller = "Gm", ts = 6 } }, bounties = {} }
  GuildBankViewerCharDB = { isBankAlt = true }
  GuildBanksterDB = { ["Blades of Wrynn"] = { templates = { [2] = { [5] = { itemID = 2589, count = 20 } } },
    templateActiveStates = { false, true } } }
  ok(GB:ImportOld() >= 4, "imported")
  eq(GB:DB().banks.Banky.items["7076:0"], 2, "an old-style key")
  eq(GB:DB().requests.t1.by, "Alice", "a request")
  eq(GB:Board("sell")[1].price, 100, "a listing")
  ok(GB:IsBankAlt(), "this character's bank alt mark")
  eq(GB:Template(2)[5].count, 20, "a template slot") ok(GB:IsActive(2), "active")
  eq(GB:ImportOld(), 0, "only once")
  GuildBankViewerDB, GuildBankViewerCharDB, GuildBanksterDB = nil, nil, nil
end)

test("the Guild tab: views, asking for an item, shift-click into a box", function()
  fresh()
  gb("S;Banky;1;1;" .. time() .. "~10000~2589:0:40;7076:0:3", "Banky")
  UI:Open("gbank")
  local p = UI.pages.gbank
  p.view = "alts" p:Refresh()
  eq(table.getn(p.lists.alts.data), 2, "the stock")
  ok(string.find(p.info:GetText(), "Banky: 2 items, 1g 0s"), "the alt, its gold: " .. tostring(p.info:GetText()))
  p.lists.alts.onClick(p.lists.alts.rows[1], p.lists.alts.data[1])
  ok(p.ask.enabledState, "Ask enabled")
  p.qty:SetText("3")
  wow.reset()
  this = p.ask p.ask.__scripts.OnClick()
  GB:Flush()
  ok(sent("^K;.*;3;Banky;$"), "asked Banky")
  -- boards: shift-click an item into the box
  p.view = "boards" p:Refresh()
  this = p.boardItem p.boardItem.__scripts.OnEditFocusGained()
  ok(UI:TakeLink(link(14047, 0, "Runecloth")), "taken")
  ok(string.find(p.boardItem:GetText(), "14047"), "into the box")
  UI:ShowTab("templates")
  ok(p.view == "templates" and p.seg.btns.templates.__shown, "officers see Templates (the bank's switch)")
  ok(UI.tabButtons.gbank.stripe.__shown, "Guild bank lit in the side menu")
  wow.canEditOfficerNote = nil
  UI:LayoutTabs()
  ok(not UI.groupButtons.officer.__shown, "raiders have no Officer menu")
  UI:ShowTab("templates")
  ok(UI.current == "standings", "nor Templates")
  p.view = "templates" p:Refresh()
  ok(p.view == "alts", "the page won't show it either")
  ok(not p:More("This Is a Bank Alt"), "raiders don't get the bank alt tick")
  wow.canEditOfficerNote = 1
  p:Refresh()
  ok(p:More("This Is a Bank Alt"), "officers do (in ...)")
  UI.frame:Hide()
end)

test("Guild bank: the vault and the bank alts in one list, with where each item is", function()
  fresh()
  gb("S;Banky;1;1;" .. time() .. "~10000~2589:0:40;7076:0:3", "Banky")
  vault()
  GuildBank.items[1][1] = { itemID = 2589, count = 10 }
  GuildBank.items[1][2] = { itemID = 4306, count = 50 }
  GB:ReadVault()
  local all = GB:BankStock("")
  eq(table.getn(all), 3, "each item once")
  local by = {}
  for _, e in ipairs(all) do by[e.id] = e end
  eq(by[2589].count, 50, "the vault's and the alt's together")
  eq(by[2589].vault, 10) eq(by[2589].alts.Banky, 40)
  eq(GB.bestSource(by[2589]), "Banky", "asked of the place with the most")
  eq(GB.bestSource(by[4306]), GB.VAULT, "the vault's own: the officers")
  eq(table.getn(GB:BankStock("", GB.VAULT)), 2, "the vault only")
  eq(table.getn(GB:BankStock("", "Banky")), 2, "one bank alt only")
  UI:Open("gbank")
  local p = UI.pages.gbank
  p.view = "alts" p.alt = nil p:Refresh()
  eq(table.getn(p.lists.alts.data), 3, "the page lists all three")
  local where
  for _, r in ipairs(p.lists.alts.data) do if r.id == 2589 then where = r.cells[3] end end
  ok(string.find(where, "Guild vault|r 10, Banky 40", 1, true), "where: the vault first, then the alts")
  -- the old Vault entry opens the Guild bank on the vault
  UI:ShowTab("vault")
  ok(UI.current == "gbank" and p.alt == GB.VAULT, "the vault, as a filter")
  p:Refresh()
  eq(table.getn(p.lists.alts.data), 2)
  p.lists.alts.onClick(p.lists.alts.rows[1], p.lists.alts.data[1])
  wow.reset()
  this = p.ask p.ask.__scripts.OnClick()
  GB:Flush()
  ok(sent(";Guild vault;"), "asked the officers (the vault)")
  UI.frame:Hide()
end)

test("Turtle's vault: emptied slots (itemID 0) aren't items; Shift+click a slot fills Templates", function()
  fresh()
  vault()
  GuildBank.tabs.numTabs = 3
  GuildBank.tabs.info[3] = { name = "Consumables" }
  GuildBank.items[3][1] = { itemID = 13446, count = 10, randomProperty = 0 }
  GuildBank.items[3][2] = { tab = 3, slot = 2, itemID = 0, count = 0 } -- withdrawn
  GuildBank.items[3][4] = { itemID = 13444, count = 5 }
  eq(GB:CopyLayout(3), 2, "only the real items")
  local rows = GB:TemplateRows(3)
  eq(rows[1].id, 13446) eq(rows[2].slot, 4)
  -- an old copy with a broken slot is dropped, not shown
  GB:Template(3)[7] = { count = 3 }
  eq(table.getn(GB:TemplateRows(3)), 2)
  -- the Templates page lists them
  UI:Open("templates")
  local p = UI.pages.gbank
  p.tab = 3 p:Refresh()
  eq(table.getn(p.lists.templates.data), 2, "listed")
  -- Turtle's slot buttons
  local orig = 0
  GuildBankSlot_OnClick = function() orig = orig + 1 end
  for i = 1, 4 do
    local b = CreateFrame("Button", "GuildBankFrameItem" .. i)
    b.slot = i
    b.GetID = function() return i end
  end
  GB:HookVault()
  GuildBank.currentTab = 3
  wow.shift = 1
  this = GuildBankFrameItem4 GuildBankSlot_OnClick("LeftButton")
  ok(string.find(p.tItem:GetText(), "13444"), "the item")
  eq(p.tSlot:GetText(), "4") eq(p.tCount:GetText(), "5")
  this = GuildBankFrameItem2 GuildBankSlot_OnClick("LeftButton")
  eq(p.tItem:GetText(), "", "an empty slot: no item")
  eq(p.tSlot:GetText(), "2", "just its number")
  eq(orig, 0, "the game's click didn't run")
  wow.shift = nil
  this = GuildBankFrameItem4 GuildBankSlot_OnClick("LeftButton")
  eq(orig, 1, "without Shift: the game's own click")
  -- a bag item shift-clicked with no box focused goes to the page's box
  UI.linkTarget = nil
  ok(UI:TakeLink(link(14047, 0, "Runecloth")), "taken without focus")
  ok(string.find(p.tItem:GetText(), "14047"))
  UI.frame:Hide()
  GuildBank, GuildBankFrame, GuildBankSlot_OnClick = nil, nil, nil
end)

test("GuildBankster's editor in the guild bank window: same templates, its Restock deposits", function()
  fresh()
  vault()
  -- the parts of Turtle's guild bank window it hooks
  GuildBankFrameSlots = CreateFrame("Frame", "GuildBankFrameSlots")
  GuildBankFrameTab3 = CreateFrame("Button", "GuildBankFrameTab3")
  GuildBankFrameTabTitle = CreateFrame("Frame", "GuildBankFrameTabTitle")
  for i = 1, 5 do
    local t = CreateFrame("CheckButton", "GuildBankFrameGuildTab" .. i)
    t.GetPushedTexture = function() return nil end -- as Turtle's tabs: no pushed texture
  end
  NUM_BAG_SLOTS = 4
  PanelTemplates_SetNumTabs = function() end
  PanelTemplates_SetTab = function() end
  SetDesaturation = function() end
  local shown, bottom = 0, nil
  GuildBankFrame_OnShow = function() shown = shown + 1 end
  GuildBankFrame_OnHide = function() end
  GuildBankFrameBottomTab_OnClick = function(id) bottom = id end
  GuildBankFrameTab_OnClick = function() end
  GuildBank.guildInfo = { name = "Blades of Wrynn" }
  GuildBank.UpdateSlot = function() end
  sepgp_gbankster = nil
  sepgp_gbankster_start()
  ok(sepgp_gbankster, "started")
  ok(getglobal("GuildBankFrameTab4"), "a Templates tab on the guild bank")
  GuildBankFrame_OnShow()
  eq(shown, 1, "the game's own OnShow still runs")
  GuildBankFrameBottomTab_OnClick(2)
  eq(bottom, 2, "the other bottom tabs work as before")
  -- one set of templates: set on BoW-EPGP's page, seen by the editor
  GB:SetSlot(1, 1, 2589, 20)
  GB:SetActive(1, true)
  GuildBankFrameBottomTab_OnClick(4) -- the Templates tab: no error on tabs without a pushed texture
  GuildBankFrameTab_OnClick(1)
  ok(getglobal("GuildBankFrameTemplateSlots"), "the template grid")
  -- BoW-EPGP's card beside it: the tab, ON, the counts; the slot's border
  local card = getglobal("BoWEPGPGuildTemplateCard")
  ok(card, "the card")
  ok(string.find(card.tab:GetText(), "Mats"), card.tab:GetText())
  ok(string.find(card.switch.label:GetText(), "ON"), "on")
  eq(card.rows.empty:GetText(), "1", "one slot empty in the bank")
  ok(GuildBankTemplateSlot1.bowEdges[1].__shown, "its border shows")
  -- the switch turns it off (and the page's tick follows)
  this = card.switch card.switch.__scripts.OnClick()
  ok(not GB:IsActive(1), "off")
  ok(string.find(card.switch.label:GetText(), "OFF"))
  this = card.switch card.switch.__scripts.OnClick()
  ok(GB:IsActive(1), "on again")
  local _, all = GB:Template(1)
  eq(all.tabs[1][1].itemID, 2589, "itemID for the editor")
  ok(string.find(all.tabs[1][1].itemLink, "2589"), "and its link")
  -- with no template on, Restock says so
  GB:SetActive(1, false)
  wow.reset()
  sepgp_gbankster.Restock()
  local said
  for _, c in ipairs(wow.chat) do if string.find(c[2] or "", "no template is on", 1, true) then said = true end end
  ok(said, "says no template is on")
  eq(table.getn(deposits), 0, "nothing deposited")
  GB:SetActive(1, true)
  -- its Restock: a deposit from the bags into the slot
  bags[0] = { { link(2589), 20 } }
  sepgp_gbankster.Restock()
  ok(string.find(deposits[1] or "", "^DepositItem:0:1:1:1:"), "deposited: " .. tostring(deposits[1]))
  -- a slot holding another item: never taken out of the bank, only reported
  GuildBank.items[1][2] = { itemID = 999, count = 17 }
  GB:SetSlot(1, 2, 14047, 10)
  deposits = {}
  wow.reset()
  sepgp_gbankster.Restock()
  for _, m in ipairs(deposits) do ok(not string.find(m, "^Withdraw"), "no withdraw: " .. m) end
  eq(GuildBank.items[1][2].itemID, 999, "the guild's item stays")
  local told
  for _, c in ipairs(wow.chat) do if string.find(c[2] or "", "left alone", 1, true) then told = true end end
  ok(told, "and the slot is named")
  GuildBank, GuildBankFrame, sepgp_gbankster = nil, nil, nil
end)

test("items the client hasn't seen are fetched, a few a second, and the page redrawn", function()
  fresh()
  local GB = sepgp_gbank
  wow.advance(60) -- (what earlier tests asked for: given up on)
  eq(table.getn(GB.WantQueue()), 0, "empty to start")
  wow.items[11370] = nil
  ok(string.find(GB.linkOf(11370), "%[item 11370%]"), "unknown for now")
  GB.Want(11370) GB.Want(11370)
  eq(table.getn(GB.WantQueue()), 1, "asked once")
  local redraws = 0
  local was = GB.Changed
  GB.Changed = function() redraws = redraws + 1 end
  wow.advance(0.3)
  -- the server answers
  wow.items[11370] = { "Black Diamond", "|cffffffff|Hitem:11370:0:0:0|h[Black Diamond]|h|r", 1, 0, "Trade Goods", "", 20, "", "Interface\\Icons\\INV_Misc_Gem_Diamond_01" }
  wow.advance(1)
  ok(redraws >= 1, "redrawn")
  eq(table.getn(GB.WantQueue()), 0, "done")
  ok(string.find(GB.linkOf(11370), "Black Diamond"), "named")
  GB.Want(11370)
  eq(table.getn(GB.WantQueue()), 0, "known items aren't asked again")
  -- one the server never answers: asked a few times, then left
  GB.Want(99999)
  wow.advance(5)
  eq(table.getn(GB.WantQueue()), 0, "given up")
  GB.Want(99999)
  eq(table.getn(GB.WantQueue()), 0, "not again")
  GB.Changed = was
end)

test("names and icons are kept for the next session", function()
  fresh()
  local GB = sepgp_gbank
  sepgp_itemcache = nil
  wow.items[11370] = { "Black Diamond", "|cffffffff|Hitem:11370:0:0:0|h[Black Diamond]|h|r", 1, 0, "Trade Goods", "", 20, "", "Interface\\Icons\\INV_Misc_Gem_Diamond_01" }
  eq(GB.Info(11370), "Black Diamond")
  -- next login: the game's own cache forgot it
  wow.items[11370] = nil
  local name, q, tex, cached = GB.Info(11370)
  eq(name, "Black Diamond") eq(tex, "Interface\\Icons\\INV_Misc_Gem_Diamond_01") ok(cached, "from our cache")
  ok(string.find(GB.linkOf(11370), "%[Black Diamond%]"), "named at once")
  wow.advance(10)
end)

test("catch-up: answers, board entries and take-downs made while someone was offline reach them", function()
  fresh()
  local now = time()
  -- a raider's request, answered by Gm while I (an officer) was away
  wow.reset()
  gb("W;Alice-1-1;7076:0;2;Banky;Alice;" .. now .. ";approved;Gm;" .. (now + 5) .. ";x", "Alice")
  local r = GB:DB().requests["Alice-1-1"]
  ok(r and r.status == "approved" and r.by2 == "Gm", "a request I never saw, with its answer")
  -- an answer from someone who isn't an officer doesn't count
  gb("W;Alice-1-2;7076:0;1;Banky;Alice;" .. now .. ";denied;Alice;" .. now .. ";", "Alice")
  eq(GB:DB().requests["Alice-1-2"].status, "pending", "Alice can't answer her own")
  -- my own request, answered while I was offline: I'm told
  GB:DB().requests["Officer-1-1"] = { id = "Officer-1-1", item = "2589:0", qty = 3, alt = "Banky", by = "Officer",
    status = "pending", at = now, guild = GB:GuildKey() }
  wow.reset()
  gb("W;Officer-1-1;2589:0;3;Banky;Officer;" .. now .. ";approved;Gm;" .. (now + 9) .. ";", "Alice")
  eq(GB:DB().requests["Officer-1-1"].status, "approved", "the answer reached me")
  -- a newer answer wins, an older doesn't
  gb("W;Officer-1-1;2589:0;3;Banky;Officer;" .. now .. ";denied;Gm;" .. (now + 1) .. ";", "Alice")
  eq(GB:DB().requests["Officer-1-1"].status, "approved", "older answer ignored")
  gb("W;Officer-1-1;2589:0;3;Banky;Officer;" .. now .. ";done;Gm;" .. (now + 20) .. ";", "Alice")
  eq(GB:DB().requests["Officer-1-1"].status, "done", "newer answer taken")
  -- board: an entry posted while I was away, passed on by a raider
  gb("N;Gm;sell;Gm-5-100;2589:0;20;50;" .. now, "Alice")
  ok(GB:DB().board["Gm-5-100"], "the entry arrives")
  gb("N;Alice;sell;Alice-5-100;2589:0;20;50;" .. now, "Alice")
  ok(not GB:DB().board["Alice-5-100"], "only officers' entries")
  -- taken down while I was away: only its poster or an officer can say so
  gb("Y;Gm;Gm-5-100;" .. now, "Alice")
  ok(GB:DB().board["Gm-5-100"], "a raider can't take it down")
  gb("Y;Gm;Gm-5-100;" .. now, "Gm")
  ok(not GB:DB().board["Gm-5-100"], "taken down")
  gb("N;Gm;sell;Gm-5-100;2589:0;20;50;" .. now, "Alice")
  gb("M;sell;Gm-5-100;2589:0;20;50", "Gm")
  ok(not GB:DB().board["Gm-5-100"], "an old copy doesn't bring it back")
end)

test("catch-up: on a login an officer sends what it knows; others only if no officer did", function()
  fresh()
  local now = time()
  GB:DB().requests["Alice-1-1"] = { id = "Alice-1-1", item = "7076:0", qty = 2, alt = "Banky", by = "Alice",
    status = "denied", by2 = "Officer", at2 = now, at = now, guild = GB:GuildKey() }
  GB:Post("want", 2589, 0, 10, 5)
  local eid = GB:Post("sell", 7076, 0, 1, 9)
  GB:TakeDown(eid)
  GB:Flush()
  wow.reset()
  gb("Q", "Alice")
  wow.advance(5)
  ok(sent("^W;Alice%-1%-1;.*;denied;Officer;"), "the request and its answer")
  ok(sent("^N;Officer;want;"), "the board entry")
  ok(sent("^Y;Officer;" .. string.gsub(eid, "%-", "%%-") .. ";"), "the take-down")
  -- a raider waits, and sends only its own once an officer answered
  wow.canEditOfficerNote = nil
  GB.lastSync = nil
  GB:DB().requests["Officer-2-2"] = { id = "Officer-2-2", item = "2589:0", qty = 1, alt = "Banky", by = "Officer",
    status = "pending", at = now, guild = GB:GuildKey() }
  wow.reset()
  gb("Q", "Banky")
  wow.advance(2)
  gb("W;Alice-1-1;7076:0;2;Banky;Alice;" .. now .. ";denied;Gm;" .. now .. ";", "Gm")
  wow.advance(12)
  ok(sent("^W;Officer%-2%-2;"), "my own request goes")
  ok(not sent("^W;Alice%-1%-1;"), "what the officer sent doesn't")
  -- a forgotten bank alt isn't brought back by an old copy
  gb("S;Banky;1;1;1000~0~2589:0:40", "Banky")
  gb("F;Banky", "Gm")
  gb("R;Banky;1;1;1000~0~2589:0:40", "Alice")
  ok(not GB:DB().banks.Banky, "still forgotten")
  gb("S;Banky;1;1;2000~0~2589:0:40", "Banky")
  ok(GB:DB().banks.Banky, "until the alt itself sends again")
end)

test("a raider cancels their own request; ones nobody answered go after 60 days", function()
  fresh()
  local rid = GB:Request(2589, 0, 5, "Banky", "")
  GB:Flush()
  wow.reset()
  ok(GB:Cancel(rid), "cancelled")
  GB:Flush()
  ok(sent("^C;" .. string.gsub(rid, "%-", "%%-") .. "$"), "the guild hears")
  eq(GB:DB().requests[rid].status, "cancelled")
  ok(not GB:Answer(rid, "approved"), "an officer can't answer it now")
  -- someone else's: only they can cancel it
  gb("K;Alice-1-1;7076:0;2;Banky;please", "Alice")
  ok(not GB:Cancel("Alice-1-1"), "not mine")
  gb("C;Alice-1-1", "Bob")
  eq(GB:DB().requests["Alice-1-1"].status, "pending", "Bob can't cancel Alice's")
  gb("C;Alice-1-1", "Alice")
  eq(GB:DB().requests["Alice-1-1"].status, "cancelled", "Alice can")
  -- passed on later: the cancel stays, and only counts if the requester made it
  gb("W;Alice-2-2;7076:0;2;Banky;Alice;" .. time() .. ";cancelled;Bob;" .. time() .. ";", "Bob")
  eq(GB:DB().requests["Alice-2-2"].status, "pending", "Bob's cancel of Alice's request doesn't count")
  gb("W;Alice-2-2;7076:0;2;Banky;Alice;" .. time() .. ";cancelled;Alice;" .. time() .. ";", "Bob")
  eq(GB:DB().requests["Alice-2-2"].status, "cancelled", "Alice's does")
  -- 60 days without an answer: gone, and I'm told about mine
  local old = time() - 61 * 86400
  GB:DB().requests["Officer-9-9"] = { id = "Officer-9-9", item = "2589:0", qty = 1, alt = "Banky", by = "Officer",
    status = "pending", at = old, guild = GB:GuildKey() }
  wow.reset()
  GB:Requests()
  ok(not GB:DB().requests["Officer-9-9"], "taken off")
  local told
  for _, c in ipairs(wow.chat) do if string.find(c[2] or "", "no officer answered it in 60 days") then told = true end end
  ok(told, "the requester is told")
  gb("W;Officer-9-9;2589:0;1;Banky;Officer;" .. old .. ";pending;;0;", "Alice")
  ok(not GB:DB().requests["Officer-9-9"], "an old copy doesn't bring it back")
end)

test("Requests page: Cancel for your own pending request", function()
  fresh()
  wow.canEditOfficerNote = nil
  local rid = GB:Request(2589, 0, 1, "Banky", "")
  UI:OpenGuild("requests")
  local p = UI.pages.gbank
  ok(p.cancel:IsShown(), "raiders see it")
  ok(not p.cancel:IsEnabled() or p.cancel.disabled, "nothing picked: off")
  p.sel = rid
  p:Refresh()
  this, arg1 = p.cancel, "LeftButton"
  p.cancel.__scripts.OnClick()
  eq(GB:DB().requests[rid].status, "cancelled", "cancelled from the page")
  wow.canEditOfficerNote = 1
end)

test("answers: a whisper only for requesters without the addon, out of the officer's chat", function()
  fresh()
  gb("K;Alice-1-1;7076:0;2;Banky;", "Alice")
  gb("K;Bob-1-1;7076:0;1;Banky;", "Bob")
  sepgp_versions = { Alice = { v = "5.6.11", t = time() } }
  wow.reset()
  GB:Answer("Alice-1-1", "approved")
  ok(not wow.said("was approved", "WHISPER"), "Alice has the addon: no whisper")
  GB:Answer("Bob-1-1", "denied")
  ok(wow.said("was denied", "WHISPER"), "Bob isn't known to have it: whispered")
  gb("K;Banky-1-2;7076:0;1;Banky;", "Banky")
  for _, m in ipairs(wow.guild) do if m.name == "Banky" then m.online = nil end end
  wow.reset()
  GB:Answer("Banky-1-2", "approved")
  ok(not wow.said("was approved", "WHISPER"), "Banky is offline: no whisper (it would only fail)")
  ok(sepgp_srsheet:HideWhisper("CHAT_MSG_WHISPER_INFORM", "[BoW-EPGP] Your guild bank request for 1x X was denied.", "Bob"),
    "kept out of the officer's chat")
  -- my own request answered while I'm online: the addon says so
  GB:DB().requests["Officer-1-1"] = { id = "Officer-1-1", item = "2589:0", qty = 3, alt = "Banky", by = "Officer",
    status = "pending", at = time(), guild = GB:GuildKey() }
  wow.reset()
  gb("A;Officer-1-1;approved", "Gm")
  local told
  for _, c in ipairs(wow.chat) do if string.find(c[2] or "", "was approved by Gm") then told = true end end
  ok(told, "told in my chat")
  sepgp_versions = nil
end)

runTests()
