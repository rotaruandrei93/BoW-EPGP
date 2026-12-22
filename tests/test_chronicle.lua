-- Chronicle rankings: raids from the guild's bot (chronicle.lua) and the
-- Rankings page (rankingsui.lua).
dofile((arg[1] or ".") .. "/tests/lib.lua")

local CH, RC, UI = sepgp_chronicle, sepgp_raidcal, sepgp_ui

local function fromBot(msg, sender)
  wow.fire("CHAT_MSG_ADDON", "RaidCal", msg, "GUILD", sender or "Calbot")
end
local function sent(prefix, pattern)
  for _, m in ipairs(wow.addon) do
    if m[1] == prefix and string.find(m[2], pattern) then return m[2] end
  end
end
local function click(b)
  this, arg1 = b, "LeftButton"
  b.__scripts.OnClick()
end
-- a raid as the bot sends it (in 240-letter pieces)
local function raidMsg(id, t, extra, v)
  return 'CHRONR::{id="' .. id .. '",v=' .. (v or 15) .. ',n="Blackwing Lair",t=' .. t .. ',k=2,site="https://capy.chronicleclassic.com",' ..
    'pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:MAGE"},' ..
    'b={{n="Razorgore the Untamed",s=120,d="1:900:96,3:850:80,4:700:40,2:100:",h="2:800:99,1:20:"},' ..
    '{n="Vaelastrasz the Corrupt",s=60,d="3:1200:99,1:1000:70,4:900:50",h="2:1500:90"}' .. (extra or "") .. '}}'
end
local function send(msg)
  local n = math.ceil(string.len(msg) / 240)
  fromBot("CT::" .. n)
  for i = 1, n do fromBot("C" .. i .. "::" .. string.sub(msg, (i - 1) * 240 + 1, i * 240)) end
end
local fired
local function fresh()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{100:20}" } })
  sepgp_calendar, sepgp_chronicle_db = nil, nil
  CH.askedAt = nil
  fired = {}
  sepgp_fx.Ranked = function(_, head, boss, detail, place) table.insert(fired, { head, boss, detail, place }) end
  fromBot('BSTATUS::{["player"]="Officer",["botName"]="Calbot",["srAdmins"]={}}')
end

test("a raid from the bot is kept; from anyone else it isn't", function()
  fresh()
  send(raidMsg("abcd1234", time() - 3600))
  local r = CH:Raid("abcd1234")
  ok(r, "kept")
  eq(table.getn(r.b), 2) eq(r.b[1].n, "Razorgore the Untamed")
  local _, class = CH.who(r, 3)
  eq(class, "Rogue", "class written as the game does")
  wow.fire("CHAT_MSG_ADDON", "RaidCal", 'CHRONR::{id="fake",n="X",t=1,pl={},b={}}', "GUILD", "Mallory")
  ok(not CH:Raid("fake"), "not from Mallory")
  send('CHRONR::{id="bad",n="X",t="soon",pl={},b={}}')
  ok(not CH:Raid("bad"), "a broken raid is dropped")
end)

test("the lists: a boss, the whole raid by fight length, healers apart", function()
  fresh()
  send(raidMsg("abcd1234", time() - 3600))
  local r = CH:Raid("abcd1234")
  local d = CH:Rows(r, 1, "dps")
  eq(d[1].name, "Officer") eq(d[1].value, 900) eq(d[1].score, 96)
  eq(table.getn(d), 3, "the healer is not in damage")
  local h = CH:Rows(r, 1, "hps")
  eq(table.getn(h), 1) eq(h[1].name, "Alice")
  -- whole raid: Officer (900*120 + 1000*60)/180 = 933; Bob (850*120+1200*60)/180 = 967
  local all = CH:Rows(r, nil, "dps")
  eq(all[1].name, "Bob") eq(all[1].value, 967) eq(all[1].score, 90, "average of the scores")
  eq(all[2].name, "Officer") eq(all[2].value, 933)
end)

test("the guild board and a player's own numbers", function()
  fresh()
  send(raidMsg("abcd1234", time() - 3600))
  send(raidMsg("efgh5678", time() - 8 * 86400))
  local b = CH:Board("dps")
  eq(b[1].name, "Bob", "best average DPS") eq(b[1].value, 1025) eq(b[1].n, 4) eq(b[1].score, 90)
  eq(b[2].name, "Officer") eq(b[2].value, 950)
  eq(table.getn(b), 3, "Alice: 2 kills, under the 3 needed")
  local me = CH:Player("Officer", "dps")
  eq(me.score, 83) eq(me.n, 4) eq(table.getn(me.raids), 2)
  eq(me.top.boss, "Razorgore the Untamed") eq(me.top.score, 96)
  eq(CH:RoleOf("Alice"), "hps")
  -- old raids are let go
  send(raidMsg("old00000", time() - 90 * 86400))
  ok(not CH:Raid("old00000"), "past 60 days")
end)

test("asking the bot names the raids we have", function()
  fresh()
  wow.reset()
  ok(CH:Ask(true), "asked")
  ok(sent("RaidCal", '^RCHRON::'), "RCHRON sent")
  send(raidMsg("abcd1234", time() - 3600, ',{n="Nefarian",s=60,d="1:900:90",h="2:500:80",tk="1:40:16:3:1:250"}'))
  -- read before Chronicle had its whole log: no tanks on any boss
  send(raidMsg("notk5678", time() - 7200))
  wow.reset()
  ok(not CH:Ask(), "not again so soon")
  ok(CH:Ask(true))
  ok(sent("RaidCal", 'have.-"abcd"'), "the first letters of what we have")
  ok(not sent("RaidCal", 'have.-notk'), "a raid with no tanks isn't had: the bot sends it again")
end)

test("a raid from the old bot (numbers out of step) is asked for again, then replaced", function()
  fresh()
  send('CHRONR::{id="oldv1234",n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Donzill:SHAMAN","Farmr:HUNTER"},' ..
    'b={{n="Hakkar",s=75,d="1:500:50",h="2:600:92"}}}')
  ok(CH:Raid("oldv1234"), "still shown meanwhile")
  eq(CH:Raid("oldv1234").v, 1)
  wow.reset()
  ok(CH:Ask(true))
  ok(not sent("RaidCal", 'have.-oldv'), "not counted as had")
  local banners = table.getn(fired)
  send('CHRONR::{id="oldv1234",v=15,n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Donzill:SHAMAN","Farmr:HUNTER"},' ..
    'b={{n="Hakkar",s=75,d="2:500:50",h="1:600:92",tk="2:40:16:3:1:250"}}}')
  eq(CH:Raid("oldv1234").v, 15)
  eq(CH:Rows(CH:Raid("oldv1234"), 1, "hps")[1].name, "Donzill", "the healer is the healer")
  eq(table.getn(fired), banners, "no new-raid banner for a replacement")
  wow.reset()
  ok(CH:Ask(true))
  ok(sent("RaidCal", 'have.-oldv'), "had now")
  -- a raid from before the tanks, wipes and deaths (v=2) is asked for again too
  send('CHRONR::{id="tnkv2345",v=2,n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Donzill:SHAMAN","Farmr:HUNTER"},' ..
    'b={{n="Hakkar",s=75,d="2:500:50",h="1:600:92"}}}')
  wow.reset()
  ok(CH:Ask(true))
  ok(not sent("RaidCal", 'have.-tnkv'), "v=2: asked again")
end)

test("placing on a boss in a new raid: a banner, once", function()
  fresh()
  send(raidMsg("abcd1234", time() - 3600))
  eq(table.getn(fired), 1, "a banner")
  eq(fired[1][1], "Top damage") eq(fired[1][2], "Razorgore the Untamed") eq(fired[1][4], 1)
  send(raidMsg("abcd1234", time() - 3600))
  eq(table.getn(fired), 1, "the same raid again: no banner")
  send(raidMsg("zzzz0000", time() - 5 * 86400))
  eq(table.getn(fired), 1, "an old raid: no banner")
  sepgp_anim_prefs = { chronBanner = false }
  send(raidMsg("yyyy0000", time() - 60))
  eq(table.getn(fired), 1, "turned off")
end)

test("the Rankings page: empty, a raid, a boss, the guild, you", function()
  fresh()
  UI:Open("rankings")
  local p = UI.pages.rankings
  ok(p and p.empty.__shown ~= false, "empty state")
  ok(string.find(p.empty.sub:GetText(), "WrynnPost"), "says where the data comes from")
  send(raidMsg("abcd1234", time() - 3600))
  p:Refresh()
  ok(p.right:IsShown(), "the raid view")
  ok(string.find(p.podium[1].name:GetText(), "Bob"), "Bob on top over the whole raid")
  ok(string.find(p.rows[1].value:GetText(), "967 DPS"))
  ok(string.find(p.otherName:GetText(), "Alice"), "the top healer under the podium")
  p.boss = 1 p:Refresh()
  ok(string.find(p.podium[1].name:GetText(), "Officer"), "Razorgore: Officer on top")
  ok(not p.podium[3].name:IsShown() or p.podium[3].name:GetText(), "a third place")
  click(p.metrics.hps)
  ok(string.find(p.podium[1].name:GetText(), "Alice"), "healing")
  ok(not p.podium[2].step:IsShown(), "no second healer")
  click(p.views.guild)
  ok(p.board.hps:IsShown() and not p.right:IsShown(), "the guild view, on healing as picked")
  click(p.metrics.dps)
  ok(p.board.dps:IsShown() and not p.board.hps:IsShown(), "Damage: the damage board")
  ok(p.board.dps.none:IsShown(), "too few kills to be on the board")
  send(raidMsg("efgh5678", time() - 8 * 86400))
  p:Refresh()
  ok(string.find(p.board.dps.rows[1].name:GetText(), "Bob"))
  click(p.views.you)
  click(p.metrics.dps)
  eq(p.big:GetText(), 83, "my average")
  ok(string.find(p.bestName:GetText(), "Razorgore"), "my best fight")
  ok(p.cols[1].bar:IsShown() and p.cols[2].bar:IsShown() and not p.cols[3].bar:IsShown(), "two raids in the trend")
end)

test("with animations on: everything rises, counts up and ends on the real numbers", function()
  fresh()
  send(raidMsg("abcd1234", time() - 3600))
  send(raidMsg("efgh5678", time() - 8 * 86400))
  local A = sepgp_anim
  rawset(RAID_CLASS_COLORS, "ROGUE", { r = 1, g = 0.96, b = 0.41 })
  rawset(RAID_CLASS_COLORS, "WARRIOR", { r = 0.78, g = 0.61, b = 0.43 })
  sepgp_anim_off = nil
  local errs = {}
  local failed = A.failed
  A.failed = function(e) table.insert(errs, tostring(e)) end
  UI:Open("rankings")
  local p = UI.pages.rankings
  local function run(view, metric)
    p.view, p.metric, p.grow, p.boss = view, metric, true, nil
    p:Refresh()
    for _ = 1, 200 do A:Step(0.02) end
  end
  run("raids", "dps")
  p.grow = true p:Refresh()
  A:Step(0.05)
  local w = p.rows[1].fill.__w
  ok(w and w < p.rows[1].fillW, "a bar is still growing")
  for _ = 1, 200 do A:Step(0.02) end
  eq(p.rows[1].fill.__w, p.rows[1].fillW, "and ends at its length")
  ok(string.find(p.rows[1].value:GetText(), "967 DPS"), "the number counted up to its value")
  ok(string.find(p.podium[1].value:GetText(), "967 DPS"))
  eq(p.podium[1].step.__h, 96, "the winner's step at full height")
  ok(p.rows[1].fill.__vcolor[1] ~= p.rows[2].fill.__vcolor[1] or p.rows[1].fill.__vcolor[3] ~= p.rows[2].fill.__vcolor[3],
    "bars in their classes' colours (a rogue and a warrior)")
  ok(A:Busy(p, "sparkle"), "the shine runs")
  -- the podium keeps moving: sparks drift up, the rays turn, a shine
  -- glides over a step, the winner's tip glows on the bars
  local sparks, gleamed, tc = 0, false, p.podium[1].rays.__tc
  for _ = 1, 400 do
    A:Step(0.02)
    for _, sp in ipairs(p.podium.sparks) do if sp.tex:IsShown() then sparks = sparks + 1 end end
    for k = 1, 3 do if p.podium[k].gleam:IsShown() then gleamed = true end end
  end
  ok(sparks > 0, "sparks")
  ok(gleamed, "a shine over a step")
  ok(p.podium[1].rays.__tc and p.podium[1].rays.__tc ~= tc, "the rays turn")
  ok(p.rows[1].ember:IsShown() and not p.rows[4].ember:IsShown(), "the top 3 bars glow at their tips")
  run("guild", "dps")
  ok(string.find(p.board.dps.rows[1].value:GetText(), "1025 DPS"), "the board counts up to the average DPS")
  run("you", "dps")
  eq(p.big:GetText(), 83, "the big number ends on my average")
  eq(p.cols[1].bar.__h, 110 * 0.83, "a trend column at its height")
  -- Records: the rows fade in one after another, their kill times rise
  p.view, p.metric, p.grow = "raids", "records", true
  p:Refresh()
  A:Step(0.05)
  local r1 = p.records.rows[1]
  ok((r1.__alpha or 1) < 1, "a record row is still fading in")
  local sp = r1.spark[1]
  ok(sp.h and sp.__h < sp.h, "its kill time is still rising")
  for _ = 1, 200 do A:Step(0.02) end
  eq(r1.__alpha, 1, "the row ends shown") eq(sp.__h, sp.h, "the column at its height")
  -- You · Tanks: the score counts up, the lines fade in
  send('CHRONR::{id="youtank1",v=15,n="Zul\'Gurub",t=' .. (time() - 1800) .. ',k=3,pl={"Officer:WARRIOR","Alice:PRIEST"},' ..
    'b={{n="Hakkar",s=100,d="1:300:50",h="2:700:80",x="",w=0,dl="",tk="1:40:12:2:1:300:500:D",pu=0,cl=0,tp=800},' ..
    '{n="Jin\'do the Hexxer",s=100,d="1:300:50",h="2:700:80",x="",w=0,dl="",tk="1:40:12:2:1:300:500:D",pu=0,cl=0,tp=800},' ..
    '{n="Bloodlord Mandokir",s=100,d="1:300:50",h="2:700:80",x="",w=0,dl="",tk="1:40:12:2:1:300:500:D",pu=0,cl=0,tp=800}}}')
  local me = UnitName
  UnitName = function() return "Officer" end
  p.view, p.metric, p.grow = "you", "tanks", true
  p:Refresh()
  A:Step(0.05)
  local Y = p.tLeft.you
  ok(Y:IsShown(), "my tank numbers")
  ok((Y.lines[1].k.__alpha or 1) < 1, "a line still fading in")
  for _ = 1, 200 do A:Step(0.02) end
  local row
  for _, r in ipairs(CH:TankBoard()) do if r.name == "Officer" then row = r end end
  ok(string.find(Y.big:GetText(), tostring(row.score) .. "|r$"), "the score counted up to mine: " .. Y.big:GetText())
  eq(Y.lines[1].k.__alpha, 1, "the lines end shown")
  UnitName = me
  p.view, p.metric = "raids", "dps"
  p:Hide()
  if p.__scripts.OnHide then this = p p.__scripts.OnHide() end
  ok(not A:Busy(p, "sparkle"), "the shine stops with the page")
  A.failed = failed
  sepgp_anim_off = true
  eq(table.getn(errs), 0, "no animation failed: " .. table.concat(errs, "; "))
end)

test("Rankings: opening the page asks the bot by itself; Refresh asks again", function()
  fresh()
  UI:Open("rankings")
  local p = UI.pages.rankings
  wow.reset()
  CH.askedAt = nil
  this = p p.__scripts.OnShow()
  ok(sent("RaidCal", '^RCHRON::'), "asked at once: nothing to show yet")
  ok(string.find(p.empty.sub:GetText(), "Getting the newest raids"), "says it's getting them")
  ok(p.refresh and p.refresh.icon, "a Refresh button: the arrow after the footer's text")
  wow.reset()
  this = p p.__scripts.OnShow()
  ok(not sent("RaidCal", '^RCHRON::'), "not again on every open")
  click(p.refresh)
  ok(sent("RaidCal", '^RCHRON::'), "Refresh asks again")
  -- with raids already here: at most every 5 minutes by itself
  send(raidMsg("abcd1234", time() - 3600))
  wow.reset()
  CH.askedAt = GetTime() - 60
  this = p p.__scripts.OnShow()
  ok(not sent("RaidCal", '^RCHRON::'), "had some a minute ago")
  CH.askedAt = GetTime() - CH.ASK_GAP - 1
  this = p p.__scripts.OnShow()
  ok(sent("RaidCal", '^RCHRON::'), "asked again after 5 minutes")
  -- the bot not known yet: it is looked for, and asked as soon as it answers
  RC:DB().bot = nil
  sepgp_chronicle_db = nil
  CH.askedAt, RC.askedBot = nil, nil
  wow.reset()
  this = p p.__scripts.OnShow()
  ok(sent("RaidCal", '^RBSTATUS'), "the bot looked for")
  fromBot('BSTATUS::{["player"]="Officer",["botName"]="Calbot",["srAdmins"]={}}')
  wow.now = wow.now + 4
  CH.frame.__scripts.OnUpdate()
  ok(sent("RaidCal", '^RCHRON::'), "asked once it answered")
end)

-- a raid with specs and deaths (the new bot), and its details
local function specRaid(id, t, vals)
  vals = vals or {}
  return 'CHRONR::{id="' .. id .. '",v=2,n="Zul\'Gurub",t=' .. t .. ',k=2,site="https://capy.chronicleclassic.com",' ..
    'pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},sp={"Fury","Holy","Combat","Protection"},' ..
    'b={{n="Hakkar",s=100,d="3:' .. (vals.bob or 900) .. ':90,1:' .. (vals.off or 800) .. ':70,4:300:10",h="2:700:80",x="1:2,3:1"},' ..
    '{n="Jin\'do the Hexxer",s=50,d="1:' .. (vals.off2 or 1000) .. ':80,3:950:85,4:280:9",h="2:650:75",x=""}}}'
end
local function details(id, b)
  return 'CHROND::{id="' .. id .. '",b=' .. b .. ',s=100,' ..
    'd="3~Sinister Strike~50000~40~10^Auto Attack~40000~80~20;1~Bloodthirst~45000~20~8^Whirlwind~35000~15~5",' ..
    'h="2~Greater Heal~70000~20~4"' ..
    (b == 0 and ',c="1~Elixir of the Mongoose~2~1^Juju Power~1~0;2~Mana Potion~3~0^Flask of Distilled Wisdom~1~1"' or '') .. '}'
end

test("specs and deaths: shown per player; tanks stay off the damage board", function()
  fresh()
  send(specRaid("spec0001", time() - 3600))
  local raid = CH:Raid("spec0001")
  eq(raid.sp[2], "Holy")
  local rows = CH:Rows(raid, 1, "dps")
  eq(rows[1].name, "Bob") eq(rows[1].spec, "Combat") eq(rows[1].deaths, 1)
  eq(rows[2].deaths, 2, "Officer died twice")
  eq(CH:Rows(raid, nil, "dps")[2].deaths, 2, "the whole raid adds them up")
  send(specRaid("spec0002", time() - 7200))
  for _, r in ipairs(CH:Board("dps")) do ok(r.name ~= "Carl", "Protection isn't on the damage board") end
  eq(CH:Board("dps")[1].bestRaid ~= nil, true, "the board knows the best fight")
end)

test("details: asked from the bot, kept, read ability by ability; consumables", function()
  fresh()
  send(specRaid("det00001", time() - 3600))
  local raid = CH:Raid("det00001")
  wow.reset()
  ok(CH:AskDetails(raid, 1), "asked")
  ok(sent("RaidCal", '^RCHROND::'), "RCHROND sent")
  ok(sent("RaidCal", 'det00001'), "for this raid")
  wow.reset()
  ok(not CH:AskDetails(raid, 1), "not again so soon")
  send(details("det00001", 1))
  ok(CH:Details(raid, 1), "kept")
  ok(not CH:AskDetails(raid, 1), "no need to ask now")
  local list, secs, total = CH:Abilities(raid, 1, "dps", 3)
  eq(list[1].name, "Sinister Strike") eq(list[1].hits, 40) eq(list[1].crits, 10)
  eq(secs, 100) eq(total, 90000)
  eq(math.floor(list[1].share * 100 + 0.5), 56)
  eq(table.getn(CH:Abilities(raid, 1, "dps", 2)), 0, "nothing for someone without damage")
  eq(CH:Consumes(raid), nil, "consumables come with the whole raid")
  send(details("det00001", 0))
  local c = CH:Consumes(raid)
  eq(c[1].name, "Alice", "most used first") eq(c[1].total, 4)
  eq(c[2].name, "Officer") eq(c[2].items[1].name, "Elixir of the Mongoose") eq(c[2].items[1].pre, 1)
  ok(not CH:StoreDetails({ id = "nope", b = 0 }), "not for a raid we don't have")
  ok(not CH:StoreDetails({ id = "det00001", b = 9 }), "nor a boss it hasn't")
end)

test("personal bests: kept per boss; beating one gives a banner when not in the top 3", function()
  fresh()
  send(specRaid("pb000001", time() - 8 * 86400, { off = 500, off2 = 500 }))
  eq(table.getn(fired), 0, "first time: nothing to beat")
  eq(CH:PB("Officer", "Hakkar", "dps").v, 500)
  -- Officer 4th on Hakkar? no: 2nd -> the top-3 banner wins
  send(specRaid("pb000002", time() - 3600, { off = 600, off2 = 400, bob = 1200 }))
  eq(table.getn(fired), 1)
  ok(string.find(fired[1][1], "2nd"), "the top-3 banner")
  eq(CH:PB("Officer", "Hakkar", "dps").v, 600, "the new best kept")
  -- beaten, but not top 3 anywhere (others are better)
  fired = {}
  local msg = 'CHRONR::{id="pb000003",v=3,n="Zul\'Gurub",t=' .. (time() - 1800) .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR","Dan:MAGE"},' ..
    'b={{n="Hakkar",s=100,d="3:1300:90,4:1200:80,5:1100:80,1:700:70",h="2:700:80",x=""}}}'
  send(msg)
  eq(table.getn(fired), 1, "a banner")
  eq(fired[1][1], "Personal best")
  ok(string.find(fired[1][3], "700 DPS") and string.find(fired[1][3], "was 600"), "with the old best")
end)

test("trend, records and clicking through to a fight", function()
  fresh()
  send(specRaid("now00001", time() - 3600, { bob = 1000 }))
  send(specRaid("now00002", time() - 2 * 86400, { bob = 1000 }))
  send(specRaid("old00001", time() - 40 * 86400, { bob = 800 }))
  send(specRaid("old00002", time() - 41 * 86400, { bob = 800 }))
  eq(CH:Before("dps").Bob, math.floor((800 + 950) / 2 + 0.5), "the 30 days before")
  local recs = CH:Records()
  eq(recs[1].boss, "Hakkar")
  eq(recs[1].dps.name, "Bob") eq(recs[1].dps.value, 1000)
  eq(recs[1].fastest.s, 100) eq(table.getn(recs[1].kills), 4)
  UI:Open("rankings")
  local p = UI.pages.rankings
  click(p.views.guild)
  local row = p.board.dps.rows[1]
  ok(row.trendTex and row.trendTex:IsShown(), "a trend arrow")
  this = row row.__scripts.OnClick()
  eq(p.view, "raids", "the click opens the raid view")
  ok(p.raidId == "now00001" or p.raidId == "now00002", "the raid of their best fight")
  ok(p.boss, "on the boss")
  click(p.views.raids) click(p.metrics.records)
  ok(p.records:IsShown(), "the records view")
  ok(string.find(p.records.rows[1].boss:GetText(), "Hakkar"))
  ok(string.find(p.records.rows[1].dps.t:GetText(), "1000 DPS"))
  ok(string.find(p.records.title:GetText(), "Guild"), "Last raids: the guild's records")
  -- You: your own best on each boss, with your place in that fight
  local mine = CH:Records("Officer")
  eq(mine[1].dps.name, "Officer") eq(mine[1].dps.value, 800) eq(mine[1].dps.place, 2)
  eq(table.getn(CH:Records("Nobody")), 0, "no raids with them: nothing")
  click(p.views.you) click(p.metrics.records)
  ok(string.find(p.records.title:GetText(), "Your Best"), "You: your records")
  eq(p.records.heads[4]:GetText(), "Your Best Damage")
  click(p.views.raids) click(p.metrics.records)
  local fast = p.records.rows[1].fast
  this = fast fast.__scripts.OnClick()
  eq(p.view, "raids") eq(p.boss, 1)
  click(p.views.you)
  this = p.bossRows[1] p.bossRows[1].__scripts.OnClick()
  eq(p.view, "raids", "your best per boss opens the fight")
end)

test("the details card on hover; consumables view; the link; the EP check", function()
  fresh()
  send(specRaid("card0001", time() - 3600))
  UI:Open("rankings")
  local p = UI.pages.rankings
  click(p.views.raids)
  p.raidId, p.boss = "card0001", 1
  wow.reset()
  p:Refresh()
  ok(sent("RaidCal", '^RCHROND::'), "the details asked ahead")
  local row = p.rows[1]
  this = row row.__scripts.OnEnter()
  local tip = sepgp_rank2.tip
  ok(tip and tip:IsShown(), "the card shows")
  ok(string.find(tip.name:GetText(), "Bob"))
  ok(string.find(tip.spec:GetText(), "COMBAT ROGUE"), "spec and class")
  ok(string.find(tip.note:GetText(), "Getting the abilities"), "waiting for the bot")
  ok(string.find(tip.note:GetText(), "Died 1 time"), "deaths")
  send(details("card0001", 1))
  p:Refresh()
  ok(tip.rows[1]:IsShown(), "the abilities came in")
  eq(tip.rows[1].cells[1]:GetText(), "Sinister Strike")
  eq(tip.rows[1].cells[2]:GetText(), "500.0", "per second")
  eq(tip.rows[1].cells[5]:GetText(), "25%", "crits")
  eq(tip.foots[2]:GetText(), "900.0", "the total")
  -- the log reads twice the meter (Razorgore's healing): the abilities are
  -- shown as their shares of the meter's 900
  send('CHROND::{id="card0001",b=1,s=100,d="3~Sinister Strike~100000~40~10^Auto Attack~80000~80~20",h=""}')
  p:Refresh()
  this = row row.__scripts.OnEnter()
  eq(tip.rows[1].cells[2]:GetText(), "500.0", "a share of the meter")
  eq(tip.foots[2]:GetText(), "900.0", "adds up to the meter")
  eq(tip.rows[1].cells[3]:GetText(), "55.6%")
  this = row row.__scripts.OnLeave()
  ok(not tip:IsShown(), "gone on leave")
  -- the link
  ok(p.moreBtn:IsShown(), "the actions: in the bar's ... menu")
  local function act(name) for _, a in ipairs(p.actions or {}) do if a[1] == name then a[2]() return true end end end
  ok(act("Chronicle Link"), "Chronicle Link in it")
  ok(p.popup:IsShown())
  eq(p.popup.edit:GetText(), "https://capy.chronicleclassic.com/instances/card0001")
  p.popup:Hide()
  -- the EP check: Alice got raid EP that night, the others didn't
  sepgp_historyMod:insert({ id = "h1", t = time() - 3000, by = "Officer", kind = "EP", reason = "Raid EP",
    rows = { { "Alice", 10 }, { "Zed", 10 } } })
  wow.member("Zed", 3, "{0:0}")
  wow.member("Officer", 1, "{0:10}")
  ok(p.canCheck, "officers see Check EP")
  local missing, extra = sepgp_rank2:ShowCheck(p)
  local m = table.concat(missing, ",")
  ok(string.find(m, "Bob") and string.find(m, "Officer") and not string.find(m, "Alice"), "in the log without EP: " .. m)
  eq(table.concat(extra, ","), "Zed", "EP without being in the log")
  ok(string.find(p.popup.body:GetText(), "Zed"))
  p.popup:Hide()
  -- consumables
  click(p.views.raids) click(p.metrics.consumes)
  ok(p.cLeft:IsShown() and p.cRight:IsShown(), "the consumables view")
  ok(string.find(p.cRight.none:GetText(), "Getting the consumables"), "asked")
  send(details("card0001", 0))
  p:Refresh()
  ok(string.find(p.cLeft.rows[1].name:GetText(), "Alice"), "most used first")
  ok(string.find(p.cRight.rows[1].name:GetText(), "Mana Potion"), "the first player's")
  this = p.cLeft.rows[2] p.cLeft.rows[2].__scripts.OnClick()
  ok(string.find(p.cRight.rows[1].name:GetText(), "Mongoose"), "Officer's")
  eq(p.cRight.rows[1].score:GetText(), "|cff9999991 Pre|r", "before the pull")
  -- gold, from the bot's prices
  ok(not string.find(p.cRight.title:GetText(), "~"), "no prices, no gold")
  send('CHROND::{id="card0001",b=0,s=100,d="",h="",c="1~Elixir of the Mongoose~2~1^Juju Power~1~0;2~Mana Potion~3~0^Flask of Distilled Wisdom~1~1",' ..
    'g="Elixir of the Mongoose~25000^Mana Potion~4550"}')
  p:Refresh()
  ok(string.find(p.cRight.title:GetText(), "~5g"), "Officer: 2 mongoose at 2g 50s: " .. p.cRight.title:GetText())
  ok(string.find(table.concat(p.cRight.rows[1].item.tip, "|"), "About 2g 50s each, 5g in all"))
  eq(CH.gold(13650), "1g 36s") eq(CH.gold(4550), "45s")
  click(p.cRight.all)
  ok(string.find(p.cRight.title:GetText(), "Raid Wide"))
  ok(string.find(p.cRight.title:GetText(), "~6g 36s"), "the raid's: 5g + 3 mana potions: " .. p.cRight.title:GetText())
  eq(table.getn(p.cRight.rows) >= 4 and p.cRight.rows[4]:IsShown(), true, "every item used in the raid")
end)

-- a raid with wipes, deaths in order and tanks (Carl tanks; Officer off-tanks Hakkar)
local function tankRaid(id, t, avoid)
  return 'CHRONR::{id="' .. id .. '",v=2,n="Zul\'Gurub",t=' .. t .. ',k=2,site="https://capy.chronicleclassic.com",' ..
    'pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},sp={"Fury","Holy","Combat","Protection"},wu="Jin\'do the Hexxer:2",' ..
    'b={{n="Hakkar",s=100,d="3:900:90,1:800:70,4:300:85",h="2:700:80",x="1:1,3:1",w=1,dl="3:12:Corrupted Blood,1:40:Melee",' ..
    'tk="4:40:' .. (avoid or 16) .. ':3:1:250,1:12:2:0:2:400"},' ..
    '{n="Bloodlord Mandokir",s=60,d="1:1000:80,3:950:85,4:280:88",h="2:650:75",x="",w=0,dl="",tk="4:30:9:2:0:300"}}}'
end

test("wipes, deaths in order, tanks: read; records count pulls; the tank board", function()
  fresh()
  send(tankRaid("tank0003", time() - 3 * 86400, 10))
  send(tankRaid("tank0002", time() - 2 * 86400, 12))
  send(tankRaid("tank0001", time() - 3600, 20))
  local raid = CH:Raid("tank0001")
  eq(raid.b[1].w, 1) eq(raid.wu, "Jin'do the Hexxer:2")
  local dl = CH:DeathList(raid, raid.b[1])
  eq(dl[1].name, "Bob") eq(dl[1].sec, 12) eq(dl[1].by, "Corrupted Blood")
  eq(dl[2].name, "Officer") eq(dl[2].by, "Melee")
  local tk = CH:Tanks(raid, raid.b[1])
  eq(tk[1].name, "Carl") eq(tk[1].swings, 40) eq(tk[1].avoided, 20) eq(tk[1].avoid, 0.5) eq(tk[1].dtps, 250)
  eq(tk[2].name, "Officer") eq(tk[2].crits, 2) eq(tk[2].deaths, 1)
  -- the board: Carl tanked 6 kills, Officer 3
  local board = CH:TankBoard()
  eq(board[1].name, "Carl") eq(board[1].n, 6)
  eq(board[1].avoided, 10 + 9 + 12 + 9 + 20 + 9, "avoided swings add up")
  eq(board[1].avoid, 69 / 210, "the share of all their swings")
  ok(board[1].score >= 0 and board[1].score <= 100 and board[1].value == board[1].score, "ranked by the tank score")
  eq(board[2].name, "Officer") eq(board[2].n, 3)
  local top = -1
  for _, id in ipairs({ "tank0001", "tank0002", "tank0003" }) do
    for bi = 1, 2 do top = math.max(top, CH:TankScore(CH:Raid(id), bi, "Carl") or -1) end
  end
  eq(board[1].bestScore, top, "their best fight")
  eq(CH:TankScore(CH:Raid(board[1].bestRaid), board[1].bestBoss, "Carl"), top)
  -- records: wipes, the first kill's pull, who died first most, the boss not killed yet
  local recs = CH:Records()
  local hak, jin
  for _, r in ipairs(recs) do if r.boss == "Hakkar" then hak = r elseif r.boss == "Jin'do the Hexxer" then jin = r end end
  eq(hak.wipes, 3) eq(hak.pull, 2, "killed on the second pull the first time")
  eq(hak.first.name, "Bob") eq(hak.first.n, 3)
  eq(table.getn(jin.kills), 0) eq(jin.wipes, 6, "not killed: its wipes")
  eq(recs[table.getn(recs)].boss, "Jin'do the Hexxer", "bosses not killed come last")
  -- the best of a class on a boss
  local best = CH:ClassBest("Hakkar", "dps", "Warrior")
  eq(best.name, "Officer") eq(best.value, 800)
end)

test("the tank score: threat, damage taken, cleaves, deaths against the others on the same boss; the build", function()
  fresh()
  -- the same boss twice: Carl (deep prot) with more threat, less damage taken and no cleaves, then Officer (fury-prot)
  local function raid(id, t, tk, pu, cl)
    return 'CHRONR::{id="' .. id .. '",v=15,n="Zul\'Gurub",t=' .. t .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
      'b={{n="Hakkar",s=100,d="3:900:90,1:800:70,4:300:10",h="2:700:80",x="",w=0,dl="",tk="' .. tk .. '",pu=' .. pu .. ',cl=' .. cl .. ',tp=800}}}'
  end
  send(raid("score001", time() - 3600, "4:40:16:3:1:250:700:D", 2, 0))
  send(raid("score002", time() - 2 * 3600, "1:40:12:1:3:420:480:F", 30, 9))
  local carl = CH:TankScore(CH:Raid("score001"), 1, "Carl")
  local officer, e = CH:TankScore(CH:Raid("score002"), 1, "Officer")
  ok(carl and officer and carl > officer, "the better tanking scores higher: " .. tostring(carl) .. " / " .. tostring(officer))
  eq(e.t.style, "Fury-Prot", "the build") eq(e.t.tps, 480)
  eq(e.parts.cleaves, 0, "the most cleaves into the raid: the bottom of that part")
  eq(CH:Tanks(CH:Raid("score001"), CH:Raid("score001").b[1])[1].style, "Deep Prot")
end)

test("the tank score: damage per landed hit, not a second; few fights lean toward 50", function()
  fresh()
  -- 100 s, 40 swings: Carl avoided 16 (24 landed) at 240 a second = 1000 a hit
  eq(CH.PerHit({ swings = 40, avoided = 16, dtps = 240 }, { s = 100 }), 1000)
  eq(CH.PerHit({ swings = 10, avoided = 10, dtps = 50 }, { s = 100 }), nil, "nothing landed: middling")
  eq(CH.PerHit({ swings = 10, avoided = 0, dtps = 50 }, { s = 0 }), nil, "no fight length: middling")
  -- two tanks on one boss: Carl held the hard hitter (more a second, less a hit)
  send('CHRONR::{id="hit00001",v=15,n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
    'b={{n="Hakkar",s=100,d="3:900:90",h="2:700:80",x="",w=0,dl="",tk="4:60:20:3:1:400:600:D,1:20:4:1:1:200:300:D",pu=0,cl=0,tp=800}}}')
  local _, carl = CH:TankScore(CH:Raid("hit00001"), 1, "Carl")
  local _, off = CH:TankScore(CH:Raid("hit00001"), 1, "Officer")
  eq(carl.v.hit, 1000) eq(off.v.hit, 1250)
  -- by the size of the gap: a fifth less a hit is a little above level, not the top
  eq(carl.parts.hit, 0.6, "less a hit: above level, though more a second")
  ok(math.abs(off.parts.hit - 0.4) < 1e-9, "more a hit: as far below level")
  eq(CH.TANK_WEIGHTS.rank + CH.TANK_WEIGHTS.lead + CH.TANK_WEIGHTS.pulls, 45, "threat weighs 45")
  local sum = 0
  for _, w in pairs(CH.TANK_WEIGHTS) do sum = sum + w end
  eq(sum, 100)
  -- one fight: the podium score leans toward 50, the plain average is kept
  local row
  for _, r in ipairs(CH:TankBoard(nil, CH:Raid("hit00001"))) do if r.name == "Carl" then row = r end end
  eq(row.avg, carl.score)
  eq(row.score, math.floor((carl.score + 100) / 3 + 0.5), "one fight counts as a third")
  eq(row.hit, 1000)
end)

test("the tank score: Chronicle's rank for the threat; alone on a boss, compared with every tanking", function()
  fresh()
  -- Hakkar: Carl alone (rank 96); Mandokir: Carl and Officer
  local function raid(id, t, d, tk, b, x)
    send('CHRONR::{id="' .. id .. '",v=15,n="Zul\'Gurub",t=' .. t .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
      'b={{n="' .. b .. '",s=120,d="' .. d .. '",h="2:700:80",x="' .. (x or "") .. '",w=0,dl="",tk="' .. tk .. '",pu=0,cl=0,tp=800}}}')
  end
  raid("solo0001", time() - 3600, "3:900:90,4:300:96", "4:60:30:6:1:250:700:D", "Hakkar")
  raid("solo0002", time() - 7200, "3:900:90,4:300:50,1:320:60", "4:40:12:2:3:300:500:D,1:40:20:4:1:250:560:F", "Bloodlord Mandokir", "1:1")
  local score, e = CH:TankScore(CH:Raid("solo0001"), 1, "Carl")
  eq(e.v.rank, 96, "Chronicle's rank, from the damage rows")
  eq(e.parts.rank, 0.96, "taken as it is")
  ok(e.parts.mitig > 0.5, "alone on the boss: avoided or blocked compared with every tanking, not middling")
  eq(e.parts.hit, 0.5, "damage per hit: only against the same boss (alone: level)")
  eq(e.parts.deaths, 1, "no deaths: the whole part")
  ok(score > 60, "a strong solo tanking scores well: " .. score)
  local _, o = CH:TankScore(CH:Raid("solo0002"), 1, "Officer")
  ok(math.abs(o.parts.deaths - 0.7) < 1e-9, "a death, time unknown: counted as halfway (x0.7)")
end)

test("the tank score: deaths shrink the whole score, by how long they lived", function()
  eq(CH.Survived(0), 1, "no deaths")
  eq(CH.Survived(1, 0, 100), 0.5, "dead at the pull: half")
  ok(math.abs(CH.Survived(1, 100, 100) - 0.9) < 1e-9, "dead at the kill: 0.9")
  ok(math.abs(CH.Survived(1, 50, 100) - 0.7) < 1e-9, "halfway")
  ok(math.abs(CH.Survived(2, 50, 100) - 0.63) < 1e-9, "a tenth less for a second death")
  ok(math.abs(CH.Survived(1, nil, 100) - 0.7) < 1e-9, "unknown: halfway")
  fresh()
  -- the same two tanks twice; Officer dies 20 s into a 100 s fight the second time
  local function raid(id, t, x, dl)
    send('CHRONR::{id="' .. id .. '",v=15,n="Zul\'Gurub",t=' .. t .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
      'b={{n="Hakkar",s=100,d="3:900:90,4:300:50,1:300:50",h="2:700:80",x="' .. x .. '",w=0,dl="' .. dl .. '",' ..
      'tk="4:40:12:2:1:300:500:D,1:40:12:2:1:300:500:D",pu=0,cl=0,tp=800}}}')
  end
  raid("dth00001", time() - 3600, "", "")
  raid("dth00002", time() - 7200, "1:1", "1:20:Melee")
  local alive, e1 = CH:TankScore(CH:Raid("dth00001"), 1, "Officer")
  local dead, e2 = CH:TankScore(CH:Raid("dth00002"), 1, "Officer")
  eq(e2.died, 20, "the first death's second, from dl")
  ok(math.abs(e2.parts.deaths - 0.58) < 1e-9, "a fifth in: x0.58")
  ok(dead < alive * 0.65, "the whole score shrinks: " .. dead .. " / " .. alive)
  -- an older raid's death seconds were wrong: not used
  send('CHRONR::{id="dth00003",v=8,n="Zul\'Gurub",t=' .. (time() - 9000) .. ',k=1,pl={"Officer:WARRIOR","Carl:WARRIOR"},' ..
    'b={{n="Hakkar",s=100,d="1:300:50",h="",x="1:1",w=0,dl="1:20:Melee",tk="1:40:12:2:1:300:500:D",pu=0,cl=0,tp=800}}}')
  local _, e3 = CH:TankScore(CH:Raid("dth00003"), 1, "Officer")
  eq(e3.died, nil, "v8: the second isn't trusted") ok(math.abs(e3.parts.deaths - 0.7) < 1e-9)
end)

test("the tank score: the boss's debuffs; main tanks and off-tanks compared apart", function()
  eq(CH.Debuffs("80:40:60"), 65, "armour half, attack power and speed a quarter each")
  eq(CH.Debuffs(nil), nil) eq(CH.Debuffs("junk"), nil)
  fresh()
  -- Hakkar four times: Officer always main tank (60 swings), Carl off-tank (20);
  -- the debuffs better each time; the off-tank's damage a hit always worse
  local db = { "20:0:0", "40:20:20", "60:40:40", "100:80:80" }
  for k = 1, 4 do
    send('CHRONR::{id="rol0000' .. k .. '",v=15,n="Zul\'Gurub",t=' .. (time() - k * 3600) .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
      'b={{n="Hakkar",s=100,d="3:900:90,4:300:50,1:300:50",h="2:700:80",x="",w=0,dl="",' ..
      'tk="1:60:20:4:1:' .. (400 + k) .. ':500:D,4:20:5:1:1:' .. (300 + 10 * k) .. ':300:D",pu=0,cl=0,tp=800,db="' .. db[k] .. '"}}}')
  end
  local _, best = CH:TankScore(CH:Raid("rol00004"), 1, "Officer")
  local _, worst = CH:TankScore(CH:Raid("rol00001"), 1, "Officer")
  eq(best.v.debuffs, 90) eq(worst.v.debuffs, 10)
  ok(best.parts.debuffs > 0.5 and worst.parts.debuffs < 0.5, "the debuffs, against the same boss's other kills")
  eq(best.role, "main")
  local _, off = CH:TankScore(CH:Raid("rol00001"), 1, "Carl")
  eq(off.role, "off", "a third of the main tank's swings: an off-tank")
  -- Carl takes more a hit than any main tank (he holds the boss less, behind
  -- no blocks): against off-tanks only he is at the top on his best night
  ok(off.parts.hit > 0.5, "compared with the other off-tankings: " .. off.parts.hit)
  ok(off.v.hit > best.v.hit, "though more a hit than the main tank")
  eq(CH.TANK_WEIGHTS.debuffs, 10)
end)

test("live threat from the server: read, kept, shared, and used by the tank score", function()
  fresh()
  local L = sepgp_livelog
  local t0 = time() - 3600
  send('CHRONR::{id="live0001",v=15,n="Zul\'Gurub",t=' .. t0 .. ',k=1,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
    'b={{n="Hakkar",s=100,d="3:900:90,1:800:70,4:300:10",h="2:700:80",x="",w=0,dl="",tk="4:40:16:3:1:250:700:D",pu=5,cl=0,tp=800}}}')
  -- the server's answers while Carl tanks Hakkar; Bob pulls it once
  local target = L.Target
  L.Target = function() return "Hakkar" end
  L:Start("Hakkar")
  L.fight.t = t0 + 600
  L:Packet("TWTv4=Carl:1:1000:100:1;Bob:0:500:50:1")
  L:Packet("TWTv4=Carl:1:2000:100:1;Bob:0:1500:75:1#TMTv1=x")
  L:Packet("TWTv4=Carl:0:2100:80:1;Bob:1:2600:100:1")
  L:Packet("TWTv4=Carl:0:600:20:1;Bob:1:2700:100:1")     -- a threat drop: Carl keeps what he built
  L.Target = target
  local f = L.fight
  eq(f.p.Carl.th, 2100, "threat built only rises") eq(f.p.Bob.took, 1, "Bob took the boss once") eq(f.p.Carl.took, 0)
  ok(L.answered, "the server answered")
  L:Store({ key = f.key, t = f.t, s = 100, n = f.n, p = f.p })
  L.fight = nil
  local score, e = CH:TankScore(CH:Raid("live0001"), 1, "Carl")
  ok(score and e.live, "the tank score uses it")
  eq(e.live.tps, 21, "Carl's real threat a second") eq(e.live.pulls, 1, "aggro lost: Bob, once")
  eq(e.v.pulls, 0.6, "in place of the log's 5 (a minute: 1 in 100 s)")
  -- the same kill from a guildie: one record, each player's highest
  wow.fire("CHAT_MSG_ADDON", "BoWLive", "H;Dan123;Hakkar;100;" .. (t0 + 610) .. ";Hakkar", "GUILD", "Dan")
  wow.fire("CHAT_MSG_ADDON", "BoWLive", "P;Dan123;Carl:2500:0,Bob:2000:2", "GUILD", "Dan")
  wow.fire("CHAT_MSG_ADDON", "BoWLive", "E;Dan123", "GUILD", "Dan")
  eq(table.getn(CH:DB().live), 1, "merged") eq(CH:DB().live[1].p.Carl.th, 2500) eq(CH:DB().live[1].p.Bob.took, 2)
  -- a server that never answers: asked a few times, then left alone
  L.answered, L.supported, L.asks = nil, nil, 0
  L.Target = function() return "Hakkar" end
  L:Start("Hakkar")
  wow.addon = {}
  for k = 1, 6 do L.askedAt = -100 L:Ask() end
  L.Target = target L.fight = nil
  local n = 0
  for _, m in ipairs(wow.addon) do if m[1] == "TWT_UDTSv4" then n = n + 1 end end
  eq(n, L.PROBES, "asked " .. L.PROBES .. " times") eq(L.supported, false)
  L.supported = nil
end)

test("the footer says when WrynnPost didn't answer, or is older than the addon", function()
  fresh()
  CH.oldBot, CH.botFormat, CH.okAt = nil, nil, nil
  CH.askT = time() - 30
  ok(string.find(CH:BotNote() or "", "didn't answer"), "asked 30 s ago, nothing heard")
  fromBot("CHRONOK::{n=12,s=0,f=15}")
  eq(CH:BotNote(), nil, "it answered: nothing to say") eq(CH.botFormat, 15)
  fromBot("CHRONOK::{n=12,s=0,f=7}")
  ok(string.find(CH:BotNote() or "", "older version"), "a WrynnPost sending format 7: older than the addon")
  fromBot("CHRONOK::{n=0,s=0,f=15}")
  ok(string.find(CH:BotNote() or "", "no raids yet"), "it answered with no raids: still reading Chronicle")
  fromBot("CHRONOK::{n=12,s=0,f=15}")
  send(raidMsg("old00009", time() - 3600, nil, 3))
  ok(string.find(CH:BotNote() or "", "older version"), "a raid in the old format: an old bot")
  send(raidMsg("new00009", time() - 3600))
  eq(CH:BotNote(), nil, "the new format again")
  CH.askT = nil
end)

test("the Tanks view, the class filter, death and damage-taken notes, you against your class", function()
  fresh()
  for k = 1, 3 do send(tankRaid("tank000" .. k, time() - k * 86400)) end
  UI:Open("rankings")
  local p = UI.pages.rankings
  click(p.views.raids) click(p.metrics.tanks)
  ok(p.tLeft:IsShown() and p.tRight:IsShown(), "the tanks view")
  ok(p.raidDrop:IsShown() and p.metrics.dps:IsShown() and p.metrics.tanks:IsShown(), "the raid picker and the damage/healing/tanks switch")
  ok(string.find(p.tkPodium[1].name:GetText(), "Carl"), "best tank first, on the podium")
  local top = CH:Rows(CH:Raid(p.raidId), nil, "dps")[1]
  ok(p.tLeft.strip[1]:IsShown() and string.find(p.tLeft.strip[1].name:GetText(), top.name), "the Tanks view: the top damage under the podium")
  ok(string.find(p.tLeft.strip[1].head:GetText(), "TOP DAMAGE"))
  ok(p.tLeft.strip[2]:IsShown() and string.find(p.tLeft.strip[2].name:GetText(), "Alice"), "and the top healer")
  click(p.metrics.dps)
  ok(string.find(p.topTank.name:GetText(), "Carl") and string.find(p.topTank.head:GetText(), "TOP TANK"), "Damage: the top tank under the podium")
  ok(string.find(p.otherHead:GetText(), "TOP HEALER"), "beside the top healer")
  ok(not string.find(p.otherHead:GetText(), "HPS") and string.find(p.other.value:GetText(), "HPS")
    and string.find(p.topTank.value:GetText(), "^Score"), "the numbers sit on the name line, the heads stay short")
  p.boss = 2 p:Refresh()
  ok(string.find(p.topTank.name:GetText(), "Carl"), "on a boss: that boss's best tank")
  p.boss = nil
  click(p.views.guild)
  ok(p.metrics.dps.on and (p.metrics.dps.line:IsShown() or (p.uline:IsShown() and p.ux ~= nil)), "Guild: Damage underlined")
  ok(not p.metrics.hps.on and not p.metrics.hps.line:IsShown(), "and only Damage")
  ok(p.board.dps:IsShown() and not p.board.hps:IsShown(), "Guild: one board at a time")
  ok(p.gx:IsShown() and string.find(p.gx.title:GetText(), "Damage"), "beside it, more damage")
  ok(string.find(p.gx.bosses[1].boss:GetText(), "Hakkar") or string.find(p.gx.bosses[1].boss:GetText(), "Mandokir"), "each boss's best fight")
  ok(string.find(p.gx.tiles[3].val:GetText(), "6"), "boss kills over 30 days: " .. p.gx.tiles[3].val:GetText())
  this = p.gx.bosses[1] p.gx.bosses[1].__scripts.OnClick()
  eq(p.view, "raids", "a boss's best fight opens it")
  click(p.views.guild) click(p.metrics.hps)
  ok(p.board.hps:IsShown() and not p.board.dps:IsShown(), "Healing: the healing board")
  ok(string.find(p.gx.title:GetText(), "Healing") and string.find(p.gx.bosses[1].name:GetText(), "Alice"), "and the healing beside it")
  ok(string.find(p.gx.classes[1].name:GetText(), "Alice"), "the best priest")
  click(p.views.raids) click(p.metrics.tanks)
  ok(string.find(p.tLeft.title:GetText(), "Hakkar"), "the boss opened stays picked on Tanks (5.8.31)")
  p.bossDrop.pick(0)
  ok(string.find(p.tLeft.title:GetText(), "^Tanks") and not string.find(p.tLeft.title:GetText(), "Days"),
    "Last raids: the podium is that raid's tanks")
  eq(CH:TankBoard(nil, CH:Raid("tank0001"))[1].n, table.getn(CH:Raid("tank0001").b) > 0 and CH:TankBoard(nil, CH:Raid("tank0001"))[1].n or 0)
  ok(table.getn(CH:TankBoard(nil, CH:Raid("tank0001"))) >= 1, "a boss is enough to be on a raid's podium")
  eq(p.tkPodium[1].value:GetText(), "36%", "their share avoided")
  eq(p.tRight.rows[1].cells[1]:GetText(), "Hakkar")
  ok(string.find(p.tRight.rows[1].cells[2]:GetText(), "Carl"))
  eq(p.tRight.rows[1].cells[4]:GetText(), "40%", "avoided")
  ok(tonumber(p.tRight.rows[1].cells[3]:GetText()), "the tank score")
  eq(p.tRight.rows[2].cells[1]:GetText(), "", "the off-tank under the same boss")
  p.tkOffset = 50 p:Refresh()
  ok(p.tRight.rows[1]:IsShown(), "scrolled past the end: back within the list")
  this = p.tRight.rows[1] p.tRight.rows[1].__scripts.OnClick()
  eq(p.view, "raids", "a click opens the fight") eq(p.boss, 1)
  -- the class filter on the 30-day boards
  click(p.views.guild) click(p.metrics.tanks)
  ok(not p.raidDrop:IsShown(), "Guild: no raid picker")
  -- Guild's Tanks: laid out like its Damage and Healing
  ok(p.board.tanks:IsShown() and not p.tLeft:IsShown() and not p.tRight:IsShown(), "Guild: the tank board, like Damage's")
  ok(string.find(p.board.tanks.rows[1].name:GetText(), "Carl"), "the best tank first")
  ok(string.find(p.gx.title:GetText(), "Tanks"), "the card beside: the tanks' numbers")
  ok(string.find(p.gx.tiles[1].val:GetText(), "^Score"), "the guild's average score")
  ok(p.gx.bosses[1]:IsShown() and string.find(p.gx.bosses[1].value:GetText(), "^Score"), "each boss's best tanking")
  this = p.gx.bosses[1] p.gx.bosses[1].__scripts.OnClick()
  eq(p.view, "raids", "a click opens that fight") eq(p.metric, "tanks")
  click(p.views.guild)
  click(p.metrics.dps)
  ok(p.classDrop:IsShown(), "a class filter on the boards")
  p.classFilter = "Warrior" p:Refresh()
  for _, r in ipairs(p.board.dps.rows) do
    if r:IsShown() then ok(r.item.row.class == "Warrior", "warriors only: " .. r.item.name) end
  end
  click(p.metrics.hps)
  ok(not p.board.hps.rows[1]:IsShown(), "no warrior healers")
  p.classFilter = nil p:Refresh()
  ok(p.board.hps.rows[1]:IsShown(), "everyone again")
  click(p.metrics.dps)
  -- the card: when they died, what hit them, the best of their class
  click(p.views.raids)
  p.raidId, p.boss = "tank0001", 1
  p:Refresh()
  send('CHROND::{id="tank0001",b=1,s=100,d="1~Bloodthirst~45000~20~8",h="",t="1~Melee~20000~30~2^Corrupted Blood~9000~10~0"}')
  p:Refresh()
  local row
  for _, r in ipairs(p.rows) do if r.item and r.item.name == "Carl" then row = r end end
  this = row row.__scripts.OnEnter()
  local note = sepgp_rank2.tip.note:GetText()
  ok(string.find(note, "Top Warrior here: Officer 800"), "the best of their class: " .. note)
  this = row row.__scripts.OnLeave()
  for _, r in ipairs(p.rows) do if r.item and r.item.name == "Officer" then row = r end end
  this = row row.__scripts.OnEnter()
  note = sepgp_rank2.tip.note:GetText()
  ok(string.find(note, "Died at 0:40 to Melee"), "when and to what: " .. note)
  ok(string.find(note, "Took most from: Melee 20.0K, Corrupted Blood 9000"), "damage taken")
  this = row row.__scripts.OnLeave()
  -- you: the best of your class on each boss
  local items = { { tip = {}, row = { boss = "Hakkar", value = 700, id = "tank0001", b = 1 } } }
  sepgp_rank2:YouItems(p, items, "dps")
  ok(string.find(table.concat(items[1].tip, "|"), "The best Warrior here"), "I'm (Officer) the best warrior on Hakkar")
  items = { { tip = {}, row = { boss = "Bloodlord Mandokir", value = 700, id = "tank0001", b = 2 } } }
  local mine = CH.ClassBest
  CH.ClassBest = function() return { name = "Zed", value = 1000 } end
  sepgp_rank2:YouItems(p, items, "dps")
  CH.ClassBest = mine
  ok(string.find(table.concat(items[1].tip, "|"), "Best Warrior %(30 days%): Zed 1000 DPS %(you %-300%)"), table.concat(items[1].tip, "|"))
  -- records: wipes by the boss, pulls in the tip, a boss not killed yet
  click(p.views.raids) click(p.metrics.records)
  local c = p.records
  local hak, jin
  for _, r in ipairs(c.rows) do
    if r:IsShown() and string.find(r.boss:GetText(), "^Hakkar") then hak = r end
    if r:IsShown() and string.find(r.boss:GetText(), "Jin'do") then jin = r end
  end
  ok(string.find(hak.boss:GetText(), "3 Wipes"), hak.boss:GetText())
  ok(string.find(table.concat(hak.fast.tip, "|"), "First kill on pull 2"))
  ok(string.find(table.concat(hak.fast.tip, "|"), "First to die most"))
  ok(string.find(jin.fast.t:GetText(), "Not Yet"), "Not Killed Yet")
end)

test("the consumes check: who went without, EP for the rest (officers, two clicks)", function()
  fresh()
  send(tankRaid("cons0001", time() - 3600))
  send('CHROND::{id="cons0001",b=0,s=160,d="",h="",c="1~Elixir of the Mongoose~1~1^Food (Well Fed)~1~1;' ..
    '2~Mana Potion~3~0;3~Juju Power~1~0^Food (Well Fed)~1~1;4~Food (Well Fed)~1~1"}')
  wow.member("Officer", 1, "{0:10}")
  UI:Open("rankings")
  local p = UI.pages.rankings
  p.raidId = "cons0001"
  click(p.views.raids) click(p.metrics.consumes)
  ok(p.canCCheck, "officers see Consumes Check")
  local seen
  for _, a in ipairs(p.actions or {}) do if a[1] == "Consumes Check" then seen = true end end
  ok(seen, "in the ... menu")
  local rows, passed, short = sepgp_rank3:ShowConsumeCheck(p)
  ok(p.cpop:IsShown())
  eq(table.concat(passed, ","), "Bob,Officer", "elixir and food (guild members)")
  eq(table.getn(short), 2, "Alice and Carl went without")
  ok(string.find(p.cpop.body:GetText(), "no elixir, food"), "what Alice lacked")
  -- ask for a flask too: nobody had one
  p.cpop.checks.flask:SetChecked(true) click(p.cpop.checks.flask)
  ok(not p.cpop.give:IsShown(), "nobody to give to")
  p.cpop.checks.flask:SetChecked(nil) click(p.cpop.checks.flask)
  ok(p.cpop.give:IsShown())
  p.cpop.ep:SetText("5")
  local before = sepgp:get_ep_v3("Bob") or 0
  click(p.cpop.give)
  eq(sepgp:get_ep_v3("Bob") or 0, before, "the first click only arms it")
  ok(string.find(p.cpop.give.label:GetText(), "Confirm: 5 EP to 2"))
  click(p.cpop.give)
  eq(sepgp:get_ep_v3("Bob"), before + 5, "given")
  click(p.views.raids) click(p.metrics.dps)
  ok(not p.cpop:IsShown() and not p.canCCheck, "only in the consumes view")
end)

test("Tanks, Consumes and Records are buttons; Guild and You have theirs", function()
  fresh()
  send(tankRaid("tank0002", time() - 2 * 86400, 12))
  send(tankRaid("tank0001", time() - 3600, 20))
  UI:Open("rankings")
  local p = UI.pages.rankings
  ok(p.views.records == nil and p.views.consumes == nil and p.views.tanks == nil, "three tabs only")
  ok(p.metrics.records and p.metrics.consumes and p.metrics.tanks, "five buttons")
  -- You + Tanks: the bosses I tanked, raid by raid
  click(p.views.you) click(p.metrics.tanks)
  ok(p.tRight:IsShown(), "your tanking")
  eq(p.tRight.heads[2]:GetText(), "Raid")
  eq(p.tRight.rows[1].cells[1]:GetText(), "Hakkar")
  ok(string.find(p.tRight.rows[1].cells[2]:GetText(), "ZG"), p.tRight.rows[1].cells[2]:GetText())
  ok(p.tRight.rows[2]:IsShown() and not p.tRight.rows[3]:IsShown(), "Hakkar in both raids, nothing else")
  -- the consumables of both raids
  send('CHROND::{id="tank0001",b=0,s=100,d="",h="",c="1~Elixir of the Mongoose~2~1;2~Mana Potion~3~0"}')
  send('CHROND::{id="tank0002",b=0,s=100,d="",h="",c="1~Elixir of the Mongoose~1~0^Juju Power~1~1;2~Mana Potion~1~0"}')
  click(p.metrics.consumes)
  ok(p.cLeft:IsShown() and not p.raidDrop:IsShown(), "your consumables, no raid picker")
  ok(not p.bar:IsShown(), "nothing to pick: no empty bar")
  local _, _, _, _, cy = p.cLeft:GetPoint(1)
  eq(cy, -30, "the cards move up in its place")
  ok(string.find(p.cLeft.title:GetText(), "2 Raids"), p.cLeft.title:GetText())
  eq(p.cLeft.rows[1].value:GetText(), "2 Used", "the newest raid: 2 mongoose")
  eq(p.cRight.rows[1].name:GetText(), "Elixir of the Mongoose")
  eq(p.cRight.rows[1].item.label, "3×", "both raids together")
  this = p.cLeft.rows[2] p.cLeft.rows[2].__scripts.OnClick()
  eq(p.cRight.rows[1].item.label, "1×", "one raid's")
  -- Guild + Consumes: everyone over both raids
  p.cAll = false
  click(p.views.guild)
  ok(string.find(p.cLeft.title:GetText(), "2 Raids"))
  ok(string.find(p.cLeft.rows[1].name:GetText(), "Alice") or string.find(p.cLeft.rows[1].name:GetText(), "Officer"))
  click(p.cRight.all)
  ok(string.find(p.cRight.title:GetText(), "Guild"), p.cRight.title:GetText())
  eq(p.cRight.rows[1].item.label, "4×", "4 mana potions")
  -- Records from any tab
  click(p.metrics.records)
  ok(p.records:IsShown(), "records")
  -- a fight opens on its damage
  click(p.views.raids) click(p.metrics.dps)
  ok(p.left:IsShown(), "back to the raid")
end)

test("Rankings lists have a scroll bar: shown only when rows run over, clicks page through", function()
  local got
  local card = CreateFrame("Frame", nil, UIParent)
  card:SetHeight(300)
  local bar = UI.ScrollBar(card, function(v) got = v end)
  bar:Update(0, 10, 14)
  ok(not bar:IsShown(), "everything fits: no bar")
  bar:Update(0, 40, 14)
  ok(bar:IsShown(), "more rows than room: a bar")
  this = bar bar.__scripts.OnClick()
  ok(got and got > 0, "a click below the thumb pages down")
  UI:Open("rankings")
  local p = UI.pages.rankings
  ok(p.rows.bar and p.cLeft.rows.bar and p.cRight.rows.bar and p.records.bar and p.tRight.bar, "on every long list")
end)


test("v8: the spec per boss; a tank's damage stays off the guild board; every healer on healing", function()
  fresh()
  -- Carl: Protection for the raid, Fury on Jeklik (a dps night) and Fury on
  -- Hakkar too, but he tanked Hakkar (fury-prot): only Jeklik counts on the board
  send('CHRONR::{id="spec0001",v=15,n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=3,pl={"Officer:WARRIOR","Alice:PRIEST","Bob:ROGUE","Carl:WARRIOR"},' ..
    'sp={"Arms","Holy","Combat","Protection"},' ..
    'b={{n="High Priestess Jeklik",s=60,d="4:700:90,3:600:80,1:500:70",h="2:500:80,1:3:",x="",w=0,dl="",tk="1:30:10:2:1:200:400:A",pu=0,cl=0,tp=0,ps="4:Fury"},' ..
    '{n="Hakkar",s=100,d="3:650:85,4:640:60,1:550:75",h="2:3:",x="",w=0,dl="",tk="4:40:12:3:1:300:500:F",pu=0,cl=0,tp=0,ps="4:Fury"},' ..
    '{n="Bloodlord Mandokir",s=80,d="3:640:85,4:300:40,1:520:70",h="2:600:70",x="",w=0,dl="",tk="4:40:12:3:1:300:500:D",pu=0,cl=0,tp=0}}}')
  local raid = CH:Raid("spec0001")
  local function rowOf(rows, name) for _, r in ipairs(rows) do if r.name == name then return r end end end
  eq(rowOf(CH:Rows(raid, 1, "dps"), "Carl").spec, "Fury", "the spec on that boss")
  eq(rowOf(CH:Rows(raid, 3, "dps"), "Carl").spec, "Protection", "else the raid's")
  eq(CH:Tanks(raid, raid.b[2])[1].spec, "Fury", "the tank list too")
  local min = CH.BOARD_MIN
  CH.BOARD_MIN = 1
  local board = CH:Board("dps")
  CH.BOARD_MIN = min
  local carl, off = rowOf(board, "Carl"), rowOf(board, "Officer")
  eq(carl.n, 1, "Jeklik only: Hakkar he tanked, Mandokir he was Protection") eq(carl.value, 700)
  eq(off.n, 2, "Officer tanked Jeklik: Hakkar and Mandokir count") eq(off.value, 535)
  -- Alice healed 3 a second on Hakkar and did no damage: on healing, not on damage
  ok(rowOf(CH:Rows(raid, 2, "hps"), "Alice"), "a healer with little healing is still a healer")
  ok(not rowOf(CH:Rows(raid, 2, "dps"), "Alice"))
  ok(not rowOf(CH:Rows(raid, 1, "hps"), "Officer"), "3 healing against 500 damage: a damage dealer")
end)

test("the same raid uploaded twice is kept once", function()
  fresh()
  local t = time() - 3600
  send(raidMsg("copyaaaa", t))
  send(raidMsg("copybbbb", t + 40))
  ok(CH:Raid("copybbbb"), "the copy the bot sends now")
  eq(CH:Raid("copyaaaa"), nil, "replaces the other upload")
  send(raidMsg("nextweek", t - 7 * 86400))
  ok(CH:Raid("nextweek") and CH:Raid("copybbbb"), "another night of the same instance stays")
end)

test("whole raid, as on Chronicle: all the bosses' time, a missed boss counts as nothing; healers by the whole raid", function()
  local raid = { id = "wr", n = "Temple of Ahn'Qiraj", t = time(), pl = { "Axe:WARRIOR", "Mage:MAGE", "Cat:DRUID", "Priest:PRIEST" },
    b = {
      { n = "One", s = 100, d = "1:600:,2:400:,3:300:", h = "3:10:,4:500:" },
      -- Axe missed this one; the feral healed a little more than it hit
      { n = "Two", s = 300, d = "2:400:,3:20:", h = "3:25:,4:500:" },
    } }
  local by = {}
  for _, r in ipairs(CH:Rows(raid, nil, "dps")) do by[r.name] = r.value end
  eq(by.Axe, 150, "600 for 100 s over 400 s")
  eq(by.Mage, 400)
  eq(by.Cat, 90, "the feral stays a damage dealer: (300*100 + 20*300) / 400")
  ok(not by.Priest, "the healer isn't on damage")
  -- one boss: as before
  local two = {}
  for _, r in ipairs(CH:Rows(raid, 2, "dps")) do two[r.name] = r.value end
  eq(two.Cat, 20, "on the boss its healing beat its damage, still listed")
  local heal = {}
  for _, r in ipairs(CH:Rows(raid, nil, "hps")) do heal[r.name] = r.value end
  eq(heal.Priest, 500) ok(not heal.Cat, "the feral isn't on healing")
end)

test("details from an older bot are asked for once more (protection potions came in by spell)", function()
  local raid = { id = "dv1", n = "Temple of Ahn'Qiraj", t = time(), pl = { "Axe:WARRIOR" }, b = { { n = "One", s = 100, d = "1:600:" } } }
  CH:DB().raids[raid.id] = raid
  local bot = CH.Bot
  CH.Bot = function() return "Calbot" end
  CH:StoreDetails({ id = "dv1", b = 0, s = 100, d = "", h = "", c = "Axe:Gift of Arthas=1/1" })
  eq(CH:Details(raid, 0).v, 1, "an older bot's: version 1")
  wow.addon = {}
  ok(CH:AskDetails(raid, 0), "asked again")
  ok(CH:Details(raid, 0), "still shown meanwhile")
  wow.advance(60)
  ok(not CH:AskDetails(raid, 0), "once only")
  CH:StoreDetails({ id = "dv1", v = 3, b = 0, s = 100, d = "", h = "" })
  eq(CH:Details(raid, 0).v, 3)
  CH.detRedo = {}
  wow.advance(60)
  ok(not CH:AskDetails(raid, 0), "up to date: not asked")
  CH.Bot = bot
  CH:DB().raids[raid.id] = nil
end)

test("consumable icons: by item id when the game knows it, by name when it doesn't", function()
  local R2 = sepgp_rank2
  local nature = R2.itemIcon("Greater Nature Protection Potion")
  ok(string.find(nature, "INV_Potion_22"), "greater nature, not the red fallback: " .. nature)
  ok(string.find(R2.itemIcon("Greater Shadow Protection Potion"), "INV_Potion_23"))
  ok(string.find(R2.itemIcon("Greater Arcane Protection Potion"), "INV_Potion_83"))
  ok(string.find(R2.itemIcon("Healing Potion"), "INV_Potion_54"))
  ok(string.find(R2.itemIcon("Limited Invulnerability Potion"), "INV_Potion_62"))
  ok(string.find(R2.itemIcon("Concoction of the Dreamwater"), "INV_Green_Pink_Elixir_1"), "Turtle's own")
  ok(string.find(R2.itemIcon("Blackroot Brew"), "INV_Drink_04"))
  wow.items[13458] = { "Greater Nature Protection Potion", "|cffffffff|Hitem:13458:0:0:0|h[x]|h|r", 1, 48, "Consumable", "Consumable", 5, "", "Interface\\Icons\\FromGame" }
  eq(R2.itemIcon("Greater Nature Protection Potion"), "Interface\\Icons\\FromGame", "the game's own icon first")
  wow.items[13458] = nil
end)

test("bosses, bosses + trash, trash: the raid's trash from WrynnPost 5.8.26", function()
  fresh()
  -- trash: 600 s; Bob 500 DPS over 600 s (300000), Officer 400 over 300 s (120000), Alice heals 300 over 600 s
  send(raidMsg("trsh0001", time() - 3600, nil, nil):gsub("}}$", "},tr={s=600,d=\"3:500:300000,1:400:120000\",h=\"2:300:180000\"}}"))
  local r = CH:Raid("trsh0001")
  ok(r.tr, "kept") eq(r.tr.s, 600)
  local t = CH:Rows(r, nil, "dps", "trash")
  eq(t[1].name, "Bob") eq(t[1].value, 500) eq(t[1].score, nil, "no score on trash")
  eq(t[2].name, "Officer") eq(t[2].value, 400)
  eq(table.getn(t), 2, "the healer is not in damage")
  eq(CH:Rows(r, nil, "hps", "trash")[1].name, "Alice")
  -- bosses + trash: Bob (850*120 + 1200*60 + 300000) / (180 + 600) = 608
  local all = CH:Rows(r, nil, "dps", "all")
  eq(all[1].name, "Bob") eq(all[1].value, 608)
  -- Officer (900*120 + 1000*60 + 120000) / 780 = 369
  eq(all[2].name, "Officer") eq(all[2].value, 369)
  eq(CH:Secs(r, nil, "all"), 780) eq(CH:Secs(r, nil, "trash"), 600) eq(CH:Secs(r, nil), 180)
  -- bosses alone: as before
  eq(CH:Rows(r, nil, "dps")[1].value, 967)
  -- a raid with no trash sent: nothing for the trash
  send(raidMsg("notr0001", time() - 7200))
  eq(table.getn(CH:Rows(CH:Raid("notr0001"), nil, "dps", "trash")), 0)
  -- on the page: the menu offers them, the list follows
  UI:Open("rankings")
  local p = UI.pages.rankings
  p:Go("trsh0001", nil, "dps")
  eq(p.bossDrop.label:GetText(), "Bosses + Trash", "opens on the bosses and trash")
  ok(string.find(p.rows[1].value:GetText(), "608 DPS"))
  local seen = {}
  for _, o in ipairs(p.bossDrop.choices()) do if o.text then seen[o.text] = o.value end end
  eq(seen["Bosses"], 0) eq(seen["Bosses + Trash"], -1) eq(seen["Trash"], -2)
  p.bossDrop.pick(-2)
  ok(string.find(p.rows[1].value:GetText(), "500 DPS"), "trash: Bob's 500")
  ok(string.find(p.right.title:GetText(), "Trash"))
  ok(string.find(p.length:GetText(), "10:00"), "the trash's time")
  ok(not p.topTank:IsShown(), "no tanks on trash")
  p.bossDrop.pick(-1)
  ok(string.find(p.rows[1].value:GetText(), "608 DPS"), "bosses + trash")
  p.bossDrop.pick(0)
  ok(string.find(p.rows[1].value:GetText(), "967 DPS"), "all bosses")
  p:Go("notr0001", nil, "dps")
  seen = {}
  for _, o in ipairs(p.bossDrop.choices()) do if o.text then seen[o.text] = true end end
  ok(not seen["Trash"], "no trash choices for a raid without it")
end)

test("the trash's tanks (WrynnPost 5.8.27): scored against trash only, boss scores as they were", function()
  fresh()
  local tk = ',tk="1:40:16:3:1:250:300:D"'
  local base = raidMsg("tnkt0001", time() - 3600, ',{n="Nefarian",s=60,d="1:900:90",h="2:500:80",tk="1:40:16:3:1:250:300:D"}')
  send(base)
  local bossScore = CH:TankScore(CH:Raid("tnkt0001"), 3, "Officer")
  ok(bossScore, "a boss score")
  send(base:gsub("}}$", "},tr={s=600,d=\"3:500:300000\",h=\"2:300:180000\",ts=900,tk=\"1:300:100:20:3:120:150:D,4:40:10:0:1:90:60:\",pu=30,cl=2,tp=200}}"))
  CH:Touch()
  local r = CH:Raid("tnkt0001")
  local tb = CH:TrashBoss(r)
  ok(tb and tb.trash, "the trash as a fight") eq(tb.s, 900)
  local tt = CH:Tanks(r, tb)
  eq(table.getn(tt), 1, "Carl held trash but tanked no boss: not a trash tank")
  eq(tt[1].name, "Officer")
  eq(CH:TankScore(r, 3, "Officer"), bossScore, "the boss's score unchanged")
  ok(CH:TankScore(r, 0, "Officer"), "a trash score")
  -- the boards: bosses alone by default; the trash on its own; both
  for _, row in ipairs(CH:TankBoard()) do eq(row.n >= 1, true) end
  local bosses = CH:TankBoard(nil, r)
  local trash = CH:TankBoard(nil, r, "trash")
  local all = CH:TankBoard(nil, r, "all")
  local function find(rows, n) for _, x in ipairs(rows) do if x.name == n then return x end end end
  ok(not find(bosses, "Carl"), "Carl tanked trash only: not on the bosses' board")
  ok(not find(trash, "Carl"), "nor on the trash's") eq(find(trash, "Officer").n, 1)
  eq(find(all, "Officer").n, find(bosses, "Officer").n + 1, "bosses and the trash as one more")
  -- the page: the Tanks view offers the choices; Trash lists the trash's tanks
  UI:Open("rankings")
  local p = UI.pages.rankings
  p:Go("tnkt0001", nil, "dps")
  click(p.metrics.tanks)
  ok(p.bossDrop:IsShown(), "the choice shows on Tanks")
  local seen = {}
  for _, o in ipairs(p.bossDrop.choices()) do if o.text then seen[o.text] = true end end
  ok(seen["Trash"] and seen["Bosses + Trash"] and seen["Bosses"], "the three")
  ok(seen["Nefarian"], "the bosses too, as on Damage (5.8.31)")
  p.bossDrop.pick(-2)
  ok(string.find(p.tLeft.title:GetText(), "Trash"), "the title says trash")
  ok(string.find(p.tRight.rows[1].cells[1]:GetText(), "Trash"), "the right lists the trash")
  -- the details' numbers for the hover card
  eq(CH.ScopeB("trash"), 900) eq(CH.ScopeB("all"), 901) eq(CH.ScopeB(nil, 2), 2) eq(CH.ScopeB(nil), 0)
  ok(CH:StoreDetails({ id = "tnkt0001", v = 3, b = 900, s = 900, d = "3~Eviscerate~300000~100~20", h = "" }), "trash details kept")
  local list, secs, total = CH:Abilities(r, 900, "dps", 3)
  eq(list[1].name, "Eviscerate") eq(total, 300000)
  -- the card on the trash: the meter's number a second, the trash named
  local row = CH:Rows(r, nil, "dps", "trash")[1]
  sepgp_rank2:Tip(UIParent, r, 900, "dps", row)
  local f = sepgp_rank2.tip
  ok(f:IsShown(), "the card shows")
  ok(string.find(f.sub:GetText(), "^Trash"), "named Trash: " .. f.sub:GetText())
  eq(f.foots[2]:GetText(), "500.0", "a second as on the meter")
  sepgp_rank2:HideTip()
end)

test("with the wipes or not (WrynnPost 5.8.29); the Wipes tick; a boss never killed; one wipe (5.8.30)", function()
  fresh()
  -- Razorgore: 2 wipes (40 s, 60 s); Bob did 60000 on them, Officer 30000; Alice healed 50000.
  -- Nefarian: wiped once, never killed (50 s): Bob 20000, Officer 5000; Alice healed 9000
  send(raidMsg("wipe0001", time() - 3600):gsub("}}$", "},wp={{n=\"Razorgore the Untamed\",s=100,c=2,a=\"40,60\",d=\"3:60000,1:30000\",h=\"2:50000\"},{n=\"Nefarian\",s=50,c=1,a=\"50\",d=\"3:20000,1:5000\",h=\"2:9000\"}}}"))
  local r = CH:Raid("wipe0001")
  ok(r.wp, "kept") eq(CH:Wipes(r), 3) eq(CH:Wipes(r, 1), 2) eq(CH:Wipes(r, 2), 0)
  eq(r.wp[1].a[2], 60, "each wipe's time")
  -- one boss with its wipes: Bob (850*120 + 60000) / 220 = 736
  local one = CH:Rows(r, 1, "dps", nil, true)
  local function find(rows, n) for _, x in ipairs(rows) do if x.name == n then return x end end end
  eq(find(one, "Bob").value, 736) eq(find(one, "Officer").value, math.floor((900 * 120 + 30000) / 220 + 0.5))
  eq(find(one, "Bob").score, 80, "scores from the kill")
  eq(CH:Secs(r, 1, nil, true), 220)
  -- all bosses with every wipe: Bob (850*120 + 1200*60 + 60000 + 20000) / (180 + 150) = 770
  eq(find(CH:Rows(r, nil, "dps", nil, true), "Bob").value, 770)
  eq(CH:Secs(r, nil, nil, true), 330)
  -- without: as before
  eq(find(CH:Rows(r, nil, "dps"), "Bob").value, 967)
  -- healing with the wipes: Alice (800*120 + 1500*60 + 50000 + 9000) / 330 = 742
  eq(CH:Rows(r, nil, "hps", nil, true)[1].value, 742)
  -- the details' number: + 1000 with the wipes, not on the trash
  eq(CH.ScopeB(nil, 2, true), 1002) eq(CH.ScopeB(nil, nil, true), 1000) eq(CH.ScopeB("trash", nil, true), 900)
  ok(CH:StoreDetails({ id = "wipe0001", v = 3, b = 1001, s = 220, d = "", h = "" }), "kept with the wipes")
  -- Nefarian, never killed: his wipes alone, Bob 20000 / 50 = 400
  local only = CH:WipedOnly(r)
  eq(table.getn(only), 1) eq(only[1].n, "Nefarian") eq(only[1].k, 2)
  eq(CH:WipeRows(r, 2, "dps")[1].value, 400) eq(CH:WipeRows(r, 2, "hps")[1].name, "Alice")
  eq(CH:Picked(r, 1502).label, "Nefarian  ·  Wipes")
  eq(CH:Picked(r, CH.AttemptB(1, 2)).label, "Razorgore the Untamed  ·  Wipe 2")
  eq(CH.AttemptB(1, 2), 3002) eq(CH.AttemptB(2, 1), 3051)
  -- the page: Bosses + Trash first where there's trash, a divider, the bosses,
  -- the one never killed; the Wipes tick outside the menu
  UI:Open("rankings")
  local p = UI.pages.rankings
  p:Go("wipe0001", nil, "dps")
  local ch = p.bossDrop.choices()
  eq(ch[1].text, "Bosses", "no trash in this raid")
  ok(ch[2].divider, "a divider before the bosses")
  local neff
  for _, o in ipairs(ch) do
    ok(o.value ~= -3, "no wipes in the menu")
    if o.text and string.find(o.text, "^Nefarian") then neff = o end
  end
  ok(neff and string.find(neff.text, "not killed"), "Nefarian, never killed, is listed")
  ok(p.wipeCheck:IsShown(), "the tick")
  eq(p.wipeCheck.labelText:GetText(), "Wipes (3)", "the raid's wipes on the bosses")
  ok(not p.wipeCheck:GetChecked())
  ok(not p.tryDrop:IsShown(), "no pull picker on the bosses")
  click(p.wipeCheck)
  ok(p.wipes, "on")
  ok(string.find(p.right.title:GetText(), "Wipes"), "the title says so")
  ok(string.find(p.rows[1].value:GetText(), "770 DPS"), "the list with the wipes")
  ok(string.find(p.length:GetText(), "5:30"), "their time too")
  -- on a boss: its own wipes; and its pulls
  p.bossDrop.pick(1)
  eq(p.wipeCheck.labelText:GetText(), "Wipes (2)", "the boss's own")
  ok(p.tryDrop:IsShown(), "the pull picker")
  local tries = p.tryDrop.choices()
  eq(tries[1].text, "All Pulls") ok(string.find(tries[2].text, "^Kill")) ok(string.find(tries[4].text, "Wipe 2  ·  1:00"))
  eq(p.bossDrop.label:GetText(), "Razorgore the Untamed")
  ok(string.find(p.rows[1].value:GetText(), "DPS"))
  -- the 2nd wipe alone: asked of WrynnPost, shown when it comes
  p.tryDrop.pick(2)
  eq(p.attempt, 2)
  ok(string.find(p.right.title:GetText(), "Wipe 2"))
  ok(not p.rows[1]:IsShown(), "nothing until it comes")
  ok(CH:StoreDetails({ id = "wipe0001", v = 3, b = 3002, s = 60,
    d = "3~Sinister Strike~24000~10~2^Melee~6000~20~4;1~Melee~12000~30~3", h = "2~Heal~30000~10~1" }), "one wipe's details kept")
  p:Refresh()
  ok(string.find(p.rows[1].value:GetText(), "500 DPS"), "Bob's 30000 over its 60 s")
  ok(string.find(p.length:GetText(), "1:00"))
  -- Nefarian: his wipes, the tick on for good
  p.bossDrop.pick(CH.WIPED_B + 2)
  ok(not p.attempt, "the pull picker starts over")
  ok(p.wipeCheck:GetChecked(), "wipes, always")
  eq(p.wipeCheck.labelText:GetText(), "Wipes (1)")
  eq(p.bossDrop.label:GetText(), "Nefarian")
  ok(string.find(p.rows[1].value:GetText(), "400 DPS"))
  eq(p.tryDrop.choices()[1].text, "All Wipes")
  -- off again: as before
  p.bossDrop.pick(0)
  click(p.wipeCheck)
  ok(not p.wipes, "off again")
  ok(string.find(p.rows[1].value:GetText(), "967 DPS"))
  -- a raid with no wipes sent: no tick
  send(raidMsg("nowp0001", time() - 7200))
  p:Go("nowp0001", nil, "dps")
  ok(not p.wipeCheck:IsShown(), "no tick")
end)

test("the Tanks view has the fight menu, the Wipes tick and the pull picker; each wipe's tanks (WrynnPost 5.8.31)", function()
  fresh()
  -- Razorgore killed (Officer tanks), wiped twice: Officer tanked the 1st, Carl the 2nd; Nefarian wiped once, Officer
  local tk = "1:60:20:5:2:300:500:D"
  local msg = raidMsg("wtnk0001", time() - 3600):gsub("{n=\"Razorgore the Untamed\",s=120,", "{n=\"Razorgore the Untamed\",s=120,tk=\"" .. tk .. "\",pu=2,cl=0,tp=300,")
  msg = msg:gsub("}}$", "},wp={{n=\"Razorgore the Untamed\",s=100,c=2,a=\"40,60\",d=\"3:6000\",h=\"\",t=\"1:0:200|1:30:9:2:1:250:450:D;0:0:200|4:40:12:0:2:280:400:F\"},"
    .. "{n=\"Nefarian\",s=50,c=1,a=\"50\",d=\"3:2000\",h=\"\",t=\"0:0:150|1:25:8:1:0:200:420:D\"}}}")
  send(msg)
  local r = CH:Raid("wtnk0001")
  eq(table.getn(r.wp[1].t), 2, "each wipe's tanks kept")
  local wf = CH:WipeFights(r)
  eq(table.getn(wf), 3) eq(wf[2].wipe, 2) eq(wf[2].bi, CH.AttemptB(1, 2)) eq(wf[2].s, 60)
  -- the kills alone: as before; with the wipes, Carl (who only tanked a wipe) too
  local function find(rows, n) for _, x in ipairs(rows) do if x.name == n then return x end end end
  ok(not find(CH:TankBoard(nil, r), "Carl"), "kills only: not Carl")
  ok(find(CH:TankBoard(nil, r, nil, true), "Carl"), "with the wipes: Carl")
  eq(find(CH:TankBoard(nil, r, nil, true), "Officer").n, 3, "Officer: the kill and two wipes")
  eq(find(CH:TankBoard(nil, r, nil, nil, "Razorgore the Untamed#2"), "Carl").n, 1, "one wipe on its own")
  ok(not find(CH:TankBoard(nil, r, nil, nil, "Razorgore the Untamed#0"), "Carl"), "the kill alone")
  ok(not find(CH:TankBoard(), "Carl"), "wipes stay off the guild board")
  ok(CH:TankScore(r, CH.AttemptB(1, 2), "Carl"), "a wipe's tanking has a score")
  -- the page
  UI:Open("rankings")
  local p = UI.pages.rankings
  p:Go("wtnk0001", nil, "dps")
  click(p.metrics.tanks)
  local seen = {}
  for _, o in ipairs(p.bossDrop.choices()) do if o.text then seen[o.text] = o end end
  ok(seen["Razorgore the Untamed"] and seen["Nefarian |cff999999(not killed)|r"], "the bosses, and the one never killed")
  ok(p.wipeCheck:IsShown(), "the Wipes tick on Tanks") eq(p.wipeCheck.labelText:GetText(), "Wipes (3)")
  click(p.wipeCheck)
  local labels = {}
  for _, row in ipairs(p.tRight.rows) do if row:IsShown() then table.insert(labels, row.cells[1]:GetText()) end end
  local all = table.concat(labels, "|")
  ok(string.find(all, "Wipe 1  ·  0:40") and string.find(all, "Wipe 2  ·  1:00"), "each wipe after its boss: " .. all)
  ok(string.find(all, "Nefarian  ·  Wipe 1"), "the one never killed, named")
  -- one boss, one pull
  p.bossDrop.pick(1)
  ok(p.tryDrop:IsShown(), "the pull picker on Tanks")
  p.tryDrop.pick(2)
  ok(string.find(p.tLeft.title:GetText(), "Wipe 2"), "the title: " .. p.tLeft.title:GetText())
  ok(string.find(p.tkPodium[1].name:GetText(), "Carl"), "Carl tanked that one")
  ok(string.find(p.tRight.rows[1].cells[1]:GetText(), "Wipe 2"))
  -- clicking that row opens Damage on that wipe
  p.tRight.rows[1].go()
  eq(p.metric, "dps") eq(p.boss, 1) eq(p.attempt, 2)
  p.wipes = nil UI:State().rankWipes = nil
end)

test("a raid from before the trash's time was right is asked for again, and replaced", function()
  local CH = sepgp_chronicle
  sepgp_chronicle_db = nil
  local function lua(v, secs, dps)
    return 'CHRONR::{id="fmt15abc",v=' .. v .. ',n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Officer:WARRIOR","Alice:MAGE"},' ..
      'b={{n="Hakkar",s=100,d="2:300:50",h="",tk="1:100:1"}},tr={s=' .. secs .. ',d="2:' .. dps .. ':30000",h=""}}'
  end
  send(lua(14, 50, 600))
  eq(CH.oldBot, true, "from an older WrynnPost")
  eq(CH:Rows(CH:Raid("fmt15abc"), nil, "dps", "all")[1].value, 400)
  send(lua(15, 200, 150))
  eq(CH.oldBot, nil)
  eq(CH:Secs(CH:Raid("fmt15abc"), nil, "all"), 300)
  eq(CH:Rows(CH:Raid("fmt15abc"), nil, "dps", "all")[1].value, 200, "over the whole time")
  eq(table.getn(CH:Raids()), 1, "the same raid, not a second one")
end)

runTests()
