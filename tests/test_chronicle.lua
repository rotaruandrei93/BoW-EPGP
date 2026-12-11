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
  return 'CHRONR::{id="' .. id .. '",v=' .. (v or 2) .. ',n="Blackwing Lair",t=' .. t .. ',k=2,site="https://capy.chronicleclassic.com",' ..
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
  send(raidMsg("abcd1234", time() - 3600))
  wow.reset()
  ok(not CH:Ask(), "not again so soon")
  ok(CH:Ask(true))
  ok(sent("RaidCal", 'have.-"abcd"'), "the first letters of what we have")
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
  send('CHRONR::{id="oldv1234",v=2,n="Zul\'Gurub",t=' .. (time() - 3600) .. ',k=1,pl={"Donzill:SHAMAN","Farmr:HUNTER"},' ..
    'b={{n="Hakkar",s=75,d="2:500:50",h="1:600:92"}}}')
  eq(CH:Raid("oldv1234").v, 2)
  eq(CH:Rows(CH:Raid("oldv1234"), 1, "hps")[1].name, "Donzill", "the healer is the healer")
  eq(table.getn(fired), banners, "no new-raid banner for a replacement")
  wow.reset()
  ok(CH:Ask(true))
  ok(sent("RaidCal", 'have.-oldv'), "had now")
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
  ok(p.board.dps:IsShown() and not p.right:IsShown(), "the guild view")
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
  ok(p.refresh and p.refresh.label:GetText() == "Refresh", "a Refresh button")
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

runTests()
