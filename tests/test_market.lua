-- AH prices and the realm census from the guild's bot (botextras.lua) and
-- their pages (marketui.lua). Names are made up.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local BX, RC, UI = sepgp_botextras, sepgp_raidcal, sepgp_ui

local function fromBot(msg, sender)
  wow.fire("CHAT_MSG_ADDON", "RaidCal", msg, "GUILD", sender or "Calbot")
end
-- long answers come in 240-letter pieces, as the bot sends them
local function send(msg, sender)
  if string.len(msg) <= 240 then fromBot(msg, sender) return end
  local n = math.ceil(string.len(msg) / 240)
  fromBot("CT::" .. n, sender)
  for i = 1, n do fromBot("C" .. i .. "::" .. string.sub(msg, (i - 1) * 240 + 1, i * 240), sender) end
end
local function sent(pattern)
  for _, m in ipairs(wow.addon) do
    if m[1] == "RaidCal" and string.find(m[2], pattern) then return m[2] end
  end
end
local function click(b)
  this, arg1 = b, "LeftButton"
  b.__scripts.OnClick()
end
local function fresh()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  sepgp_market_db = nil
  BX.waiting, BX.last, BX.priceAt, BX.censusAt, BX.censusAsked, BX.scanning, BX.note = nil, nil, nil, nil, nil, nil, nil
  fromBot('BSTATUS::{["player"]="' .. UnitName("player") .. '",["botName"]="Calbot",["discordBot"]="Raid Bot",["srAdmins"]={}}')
  wow.reset()
end
local me = function() return UnitName("player") end

test("money: gold, silver and copper, the parts that aren't zero", function()
  ok(string.find(BX.money(123456), "12g") and string.find(BX.money(123456), "34s") and string.find(BX.money(123456), "56c"))
  ok(not string.find(BX.money(120000), "s|r"), "no 0s")
  ok(string.find(BX.money(0), "0c"), "nothing: 0c")
  eq(BX.itemId("|cff1eff00|Hitem:13452:0:0:0|h[Elixir of the Mongoose]|h|r"), 13452)
  eq(BX.itemName("|cff1eff00|Hitem:13452:0:0:0|h[Elixir of the Mongoose]|h|r"), "Elixir of the Mongoose")
  eq(BX.itemId(" 2589 "), 2589) eq(BX.itemId("Linen Cloth"), nil)
end)

test("a price: asked by name, the bot's answer kept and shown; heard by everyone", function()
  fresh()
  UI:Open("market")
  local p = UI.pages.market
  ok(p:IsShown(), "the AH Prices page")
  p.box:SetText("mongoose")
  click(p.go)
  ok(sent('^RPRICE::.*"q"%]="mongoose"'), "asks the bot by name")
  ok(BX:Waiting(), "waiting for it")
  send('PRICE::{player="' .. me() .. '",q="mongoose",r={{i=13452,n="Elixir of the Mongoose"},{i=13491,n="Recipe: Elixir of the Mongoose"}}}')
  ok(not BX:Waiting(), "answered")
  eq(table.getn(BX.last.matches), 2, "two items match")
  p:Refresh()
  ok(p.left.matches[1]:IsShown() and string.find(p.left.matches[1].name:GetText(), "Elixir of the Mongoose"), "listed")
  ok(string.find(string.lower(p.left.matches[1].value:GetText()), "click to price"))
  -- a click asks for that one by id
  wow.reset()
  BX.priceAt = nil
  click(p.left.matches[1])
  ok(sent('^RPRICE::.*"i"%]=13452'), "asked by id")
  send('PRICE::{player="' .. me() .. '",q="",i=13452,n="Elixir of the Mongoose",a=25500,lo=21000,hi=31000,d=27}')
  p:Refresh()
  eq(BX:Price(13452).a, 25500, "kept")
  ok(string.find(p.left.big:GetText(), "2g") and string.find(p.left.big:GetText(), "55s"), "the average, big: " .. p.left.big:GetText())
  ok(string.find(p.left.tiles[1].val:GetText(), "2g") and string.find(p.left.tiles[2].val:GetText(), "3g"), "lowest and highest day")
  ok(string.find(string.lower(p.left.when:GetText()), "27 days"), "days of sales")
  ok(p.right.rows[1]:IsShown() and string.find(p.right.rows[1].name:GetText(), "Mongoose"), "in the guild's list")
  -- someone else's price: kept too, not taken as ours
  send('PRICE::{player="Bob",q="lionheart helm",i=12640,n="Lionheart Helm",a=9000000,lo=8000000,hi=9900000,d=4}')
  eq(BX:Price(12640).a, 9000000, "a guildmate's price is kept")
  eq(BX.last.i, 13452, "and doesn't replace what we looked up")
  p:Refresh()
  ok(string.find(p.right.rows[1].name:GetText(), "Lionheart"), "newest first")
end)

test("a price: the exact name priced at once; no sales; off; nothing matches; not from the bot", function()
  fresh()
  UI:Open("market")
  local p = UI.pages.market
  p:Search("Linen Cloth")
  send('PRICE::{player="' .. me() .. '",q="Linen Cloth",r={{i=2589,n="Linen Cloth"},{i=2996,n="Bolt of Linen Cloth"}},i=2589,n="Linen Cloth",a=45,lo=30,hi=80,d=30}')
  p:Refresh()
  ok(string.find(p.left.name:GetText(), "Linen Cloth"), "the exact match shown")
  ok(string.find(p.left.big:GetText(), "45c"))
  ok(string.find(p.left.matches[1].name:GetText(), ">"), "marked in the list")
  -- no sales
  BX.priceAt = nil
  p:Search("Some Rare Thing")
  send('PRICE::{player="' .. me() .. '",q="Some Rare Thing",r={{i=99999,n="Some Rare Thing"}},i=99999,n="Some Rare Thing",none=1}')
  p:Refresh()
  ok(string.find(string.lower(p.left.big:GetText()), "no sales"), "no sales in 30 days")
  -- nothing matches
  BX.priceAt = nil
  p:Search("zzzz")
  send('PRICE::{player="' .. me() .. '",q="zzzz"}')
  p:Refresh()
  ok(p.left.none:IsShown() and string.find(string.lower(p.left.none:GetText()), "no item matches"), p.left.none:GetText())
  -- turned off
  BX.priceAt = nil
  p:Search("abc")
  send('PRICE::{player="' .. me() .. '",q="abc",off=1}')
  p:Refresh()
  ok(string.find(string.lower(p.left.none:GetText()), "turned off"))
  -- too soon after the last ask: says so, sends nothing
  wow.reset()
  local okAsk, why = BX:AskPrice("abc")
  ok(not okAsk and why, "one ask at a time")
  ok(not sent("RPRICE"), "nothing sent")
  -- one letter: not asked
  BX.priceAt = nil
  okAsk, why = BX:AskPrice("a")
  ok(not okAsk and string.find(why, "two letters"))
  -- a price from someone who isn't the bot: ignored
  send('PRICE::{player="Bob",i=1,n="Fake",a=1}', "Prankster")
  eq(BX:Price(1), nil, "only the bot's answers count")
  -- no answer: says the bot may be offline
  BX.priceAt = nil
  p:Search("silk cloth")
  BX.waiting.at = GetTime() - 20
  p:Refresh()
  ok(string.find(string.lower(p.left.none:GetText()), "didn't answer"), p.left.none:GetText())
end)

test("a price: Shift-click an item into the box, asked by its id", function()
  fresh()
  UI:Open("market")
  local p = UI.pages.market
  ok(UI:TakeLink("|cff1eff00|Hitem:13452:0:0:0|h[Elixir of the Mongoose]|h|r"), "the box takes the link")
  click(p.go)
  ok(sent('^RPRICE::.*"i"%]=13452'), "by id")
end)

test("the search box completes names: grey rest, Tab or Enter takes it; learns names the bot sends", function()
  fresh()
  BX.names = nil
  UI:Open("market")
  local p = UI.pages.market
  eq(BX:Complete("flask of t"), "Flask of the Titans", "a common item")
  eq(BX:Complete("FLASK OF SUP"), "Flask of Supreme Power", "any case")
  eq(BX:Complete("fl"), nil, "three letters at least")
  eq(BX:Complete("Flask of the Titans"), nil, "nothing past a whole name")
  eq(BX:Complete("|cff|Hitem:1|h[Fla"), nil, "not inside a link")
  -- the box: focused, typing shows the rest in grey
  p.box.hasFocus = true
  p.box:SetText("flask of t")
  this = p.box p.box.__scripts.OnTextChanged()
  ok(p.ghost:IsShown(), "the rest shows")
  eq(p.ghost:GetText(), "he Titans")
  -- Tab takes it
  this = p.box p.box.__scripts.OnTabPressed()
  eq(p.box:GetText(), "Flask of the Titans")
  -- Enter takes it and searches the whole name
  p.box:SetText("elixir of the mon")
  this = p.box p.box.__scripts.OnTextChanged()
  wow.reset()
  this = p.box p.box.__scripts.OnEnterPressed()
  ok(sent('"q"%]="Elixir of the Mongoose"'), "searched with the whole name")
  -- not focused: no grey text
  p.box.hasFocus = nil
  p.box:SetText("juju p")
  this = p.box p.box.__scripts.OnTextChanged()
  ok(not p.ghost:IsShown(), "only while typing in it")
  -- a name from the bot is learned (and kept)
  eq(BX:Complete("zanzil's sea"), nil)
  send('PRICE::{player="Bob",q="zanzil",r={{i=50001,n="Zanzil\'s Seal"}}}')
  eq(BX:Complete("zanzil's sea"), "Zanzil's Seal", "learned from the answer")
  BX.names = nil
  eq(BX:Complete("zanzil's sea"), "Zanzil's Seal", "and kept")
  -- names from the GP list and the item cache count too
  sepgp_itemcache = { [60001] = { "Gloves of the Made Up", 4, "x" } }
  BX.names = nil
  eq(BX:Complete("gloves of the ma"), "Gloves of the Made Up", "the item cache")
end)

test("prices kept: at most KEEP_PRICES, the oldest go first", function()
  fresh()
  local was = BX.KEEP_PRICES
  BX.KEEP_PRICES = 3
  for i = 1, 5 do BX:KeepPrice({ i = i, n = "Item " .. i, a = i, at = 1000 + i }) end
  eq(table.getn(BX:Prices()), 3)
  eq(BX:Price(1), nil) eq(BX:Price(2), nil) ok(BX:Price(5), "the newest kept")
  BX.KEEP_PRICES = was
end)

-- a census: race:class:level:count (1 Human, 2 Orc, 4 Night Elf, 8 Troll; 1 Warrior, 4 Rogue, 5 Priest, 8 Mage)
local CELLS = "1:1:60:10,1:5:60:6,4:4:55:4,2:1:60:8,2:8:23:5,8:5:60:3,8:4:7:2"

test("the census: a Horde Paladin or Alliance Shaman (a stray /who answer) is left out", function()
  fresh()
  -- 2 Orc Paladins, 3 Human Shamans, beside real ones
  BX:OnCensus({ t = time(), d = 1, q = 1, sc = 0, c = "1:2:60:10,2:2:60:2,2:7:60:6,1:7:60:3" })
  local c = BX:Census()
  eq(c.total, 16) eq(c.alliance, 10) eq(c.horde, 6)
  local by = BX:Count(2)
  eq(by[2].horde, 0, "Paladins: Alliance only") eq(by[7].alliance, 0, "Shamans: Horde only")
  -- a census kept by an older version is cleaned when read
  sepgp_market_db.census = { t = time(), cells = { { 1, 2, 60, 4 }, { 8, 2, 60, 1 } }, total = 5, alliance = 4, horde = 1 }
  c = BX:Census()
  eq(c.total, 4) eq(c.horde, 0)
end)

test("the census: asked when the page opens, read and shown; sides and level 60", function()
  fresh()
  UI:Open("census")
  local p = UI.pages.census
  ok(sent("^RCENSUS::"), "asks the bot for its last census by itself")
  ok(p.none:IsShown(), "nothing yet")
  send('CENSUS::{player="' .. me() .. '",sc=0,msg="",t=' .. (time() - 600) .. ',d=185,q=212,ap=0,c="' .. CELLS .. '"}')
  local c = BX:Census()
  eq(c.total, 38) eq(c.alliance, 20) eq(c.horde, 18)
  p:Refresh()
  ok(not p.none:IsShown(), "shown")
  eq(p.tiles[1].val:GetText(), 38, "players online")
  eq(p.tiles[2].val:GetText(), 20) eq(p.tiles[3].val:GetText(), 18)
  eq(p.tiles[4].val:GetText(), 27, "level 60s")
  ok(string.find(p.classes.rows[1].name:GetText(), "Warrior"), "most played first")
  eq(p.classes.rows[1].value:GetText(), 18)
  ok(string.find(p.races.rows[1].name:GetText(), "Human"))
  ok(string.find(string.lower(p.foot:GetText()), "10 min ago") and string.find(p.foot:GetText(), "212"), p.foot:GetText())
  eq(p.races.cols[7].num:GetText(), 27, "the level 60 column")
  eq(p.races.cols[1].num:GetText(), 2, "1-9")
  -- races wear their portrait from the game's character-create sheet
  ok(string.find(p.races.rows[1].icon.__tex, "UI%-CharacterCreate%-Races") and p.races.rows[1].icon.__tc[2] < 0.13, "a race portrait, its own cell")
  -- the bar under the tiles: one piece per race, Alliance's first
  local segs = {}
  for _, g in ipairs(p.split.segs) do if g:IsShown() then table.insert(segs, g) end end
  eq(table.getn(segs), 4, "Human, Night Elf, Orc, Troll")
  eq(segs[1].label, "Human") eq(segs[2].label, "Night Elf") eq(segs[3].label, "Orc")
  eq(segs[1].count, 16)
  -- a Horde-only class (Mage: Orcs here) starts its bar at the track's edge
  for _, r in ipairs(p.classes.rows) do
    if r:IsShown() and string.find(r.name:GetText(), "Mage") then
      local _, rel, _, x = r.h:GetPoint()
      ok(rel == r.track and x == 0 and r.a:GetAlpha() == 0, "no gap before a Horde-only bar")
    end
  end
  -- Horde only
  click(p.seg.btns.horde)
  eq(p.tiles[1].val:GetText(), 18)
  eq(p.tiles[2].val:GetText(), 0, "no Alliance on the Horde view")
  ok(string.find(p.races.rows[1].name:GetText(), "Orc"))
  local shown = 0
  for _, g in ipairs(p.split.segs) do if g:IsShown() then shown = shown + 1 ok(g.label == "Orc" or g.label == "Troll", g.label) end end
  eq(shown, 2, "Horde view: Horde's races only")
  for _, r in ipairs(p.classes.rows) do
    if r:IsShown() then ok(r.a:GetAlpha() > 0, "every bar shows on one side: " .. r.name:GetText()) end
  end
  -- level 60 only
  p.m60:SetChecked(not p.m60:GetChecked()) click(p.m60)
  eq(p.tiles[1].val:GetText(), 11, "Horde level 60s")
  click(p.seg.btns.all)
  eq(p.tiles[1].val:GetText(), 27)
  p.m60:SetChecked(not p.m60:GetChecked()) click(p.m60)
end)

test("the census: a new scan asked; an older census doesn't replace a newer one; only the bot", function()
  fresh()
  UI:Open("census")
  local p = UI.pages.census
  send('CENSUS::{player="' .. me() .. '",sc=0,msg="",t=' .. (time() - 60) .. ',d=100,q=50,ap=1,c="1:1:60:3"}')
  wow.reset()
  BX.censusAt = nil
  p.scan.click()
  ok(sent('^RCENSUS::.*"s"%]=1'), "a new scan")
  send('CENSUS::{player="' .. me() .. '",sc=1,msg="Census scan started, it takes a few minutes.",t=' .. (time() - 60) .. ',d=100,q=50,ap=1,c="1:1:60:3"}')
  p:Refresh()
  ok(BX.scanning, "the bot is scanning")
  ok(string.find(string.lower(p.foot:GetText()), "scan is running") and string.find(string.lower(p.foot:GetText()), "partly counted"), p.foot:GetText())
  ok(string.find(string.lower(p.foot:GetText()), "takes a few minutes"), "the bot's note")
  for part in string.gfind(p.foot:GetText(), "[^·]+") do
    local bare = string.gsub(string.gsub(part, "|c%x%x%x%x%x%x%x%x", ""), "^%s+", "")
    ok(not string.find(bare, "^%l"), "each part starts with a capital: " .. bare)
  end
  -- a second click too soon: no "One moment..." note
  BX.censusAt = GetTime()
  p.ask.click()
  ok(not string.find(p.foot:GetText(), "One moment"), "no note for a double click")
  -- an older one: not kept
  send('CENSUS::{player="Bob",sc=0,msg="",t=' .. (time() - 9000) .. ',d=1,q=1,ap=0,c="2:1:60:99"}')
  eq(BX:Census().total, 3, "the newer census stays")
  -- not the bot
  send('CENSUS::{player="Bob",sc=0,msg="",t=' .. time() .. ',d=1,q=1,ap=0,c="2:1:60:500"}', "Prankster")
  eq(BX:Census().total, 3, "only the bot's census counts")
  -- a big census, in pieces
  local cells = {}
  for r = 1, 10 do for cl = 1, 11 do if cl ~= 6 and cl ~= 10 then if not BX.impossible(r, cl) then for lv = 1, 60, 7 do table.insert(cells, r .. ":" .. cl .. ":" .. lv .. ":1") end end end end end
  send('CENSUS::{player="Bob",sc=0,msg="",t=' .. time() .. ',d=300,q=400,ap=0,c="' .. table.concat(cells, ",") .. '"}')
  eq(BX:Census().total, table.getn(cells), "read from many pieces")
  p:Refresh()
end)

test("no bot seen yet: says so, sends nothing", function()
  fresh()
  RC:DB().bot = nil
  wow.reset()
  local okAsk, why = BX:AskPrice("linen")
  ok(not okAsk and string.find(why, "WrynnPost"))
  okAsk, why = BX:AskCensus(false)
  ok(not okAsk and string.find(why, "WrynnPost"))
  ok(not sent("RPRICE") and not sent("RCENSUS"))
end)

runTests()
