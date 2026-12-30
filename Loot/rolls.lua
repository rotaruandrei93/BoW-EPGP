-- rolls.lua
-- Rolling for loot in soft-reserve raids (in place of the RollFor addon).
--
-- The master looter (or raid leader) starts a roll on an item:
--   * soft-reserved, and no more soft-reservers in the raid than copies:
--     they get it straight away ("A soft-ressed [item].")
--   * soft-reserved by more: only they may /roll (100); each soft-reserve
--     is one roll, and an SR+ bonus is added to the roll
--     (a soft-reserve is good for one copy: whoever has had theirs is out
--     when the item drops again; softres.lua)
--   * hard-reserved: nothing is rolled
--   * otherwise everyone may /roll (MS), /roll 99 (OS) or /roll 98 (TMOG);
--     MS beats OS beats TMOG, then the highest roll (with main spec +1 on,
--     plusone.lua: the fewest +1s among MS, then the highest). When an item is won
--     with MS / OS / SR and someone else rolled TMOG, the best TMOG roller
--     gets it first (for the appearance) and trades it to the winner; with
--     several copies, the TMOG rollers are matched to the winners in order.
-- Rolls end after the timer (default 8 s, "Stopping rolls in 3, 2, 1") or
-- when everyone who can roll has. A tie for the last copy is rolled again by
-- the tied players only. No rolls: the item can be raid-rolled (a random
-- player in the raid). The winner is announced; Give to (a menu: the winners
-- and rollers first) gives the item from the loot window (master loot).
--
-- Also: on opening the loot window (master looter, soft-reserve mode) the
-- items are listed in raid chat with who soft-reserved them, and the roll
-- window lists them with Roll / Raid roll buttons.
-- Slash commands: /rf <item> [seconds], /rr <item> (raid roll), /fr (finish
-- now), /cr (cancel) - only when the RollFor addon isn't loaded.
-- Raiders see each roll in a popup (rollpopup.lua): the master looter sends
-- the start, every roll that counts and the result on the addon channel
-- (ROLL;S / ROLL;R / ROLL;W / ROLL;N / ROLL;C).
-- WoW 1.12 / Lua 5.0 compatible.

local R = {}
sepgp_rollsMod = R

local SR = sepgp_softresMod
local O = sepgp_plusOne
local MS, OS, TM = 100, 99, 98
local PRIORITY = { SR = 0, MS = 1, OS = 2, TM = 3 }
local TYPE_TEXT = { SR = "SR", MS = "MS", OS = "OS", TM = "TMOG" }

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end

R.history = {}   -- this session's results: { {t=, link=, winners={ {name, roll, type} }, how=} }

---------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------
-- big = raid warning when allowed (start of a roll)
function R:Announce(msg, big)
  local ch = "RAID"
  if GetNumRaidMembers() == 0 then
    if GetNumPartyMembers and GetNumPartyMembers() > 0 then ch = "PARTY" else say(msg) return end
  elseif big and (IsRaidLeader() or IsRaidOfficer()) then
    ch = "RAID_WARNING"
  end
  SendChatMessage(msg, ch)
end

local function joinNames(list)
  local n = table.getn(list)
  if n == 0 then return "" end
  if n == 1 then return list[1] end
  return table.concat(list, ", ", 1, n - 1) .. " and " .. list[n]
end
R.joinNames = joinNames

---------------------------------------------------------------------------
-- Telling the raid's addons (the raiders' roll popup)
---------------------------------------------------------------------------
function R:Send(msg)
  if GetNumRaidMembers() > 0 then sepgp:addonMessage("ROLL;" .. msg, "RAID") end
  if sepgp_rollPopup then sepgp_rollPopup:Handle("ROLL;" .. msg, me()) end
end

-- S;kind;seconds;count;tieType;link;who  (who: "Alice:10:1,Bob:0:2" = name,
-- SR+, rolls, for SR and tie rolls; "*" when too long to send - the popup then
-- lets anyone roll)
function R:SendStart(cur)
  local who = "-"
  if cur.kind ~= "NORMAL" and cur.kind ~= "RAID" then
    local names = {}
    for n, w in pairs(cur.allowed or {}) do
      local left = 0
      for _, k in pairs(w.left or {}) do left = left + k end
      table.insert(names, string.format("%s:%d:%d", n, w.plus or 0, left))
    end
    table.sort(names)
    who = table.concat(names, ",")
  end
  local msg = string.format("S;%s;%d;%d;%s;%s;", cur.kind, cur.seconds or 0, cur.count or 1, cur.tieType or "-", cur.link)
  if string.len(msg) + string.len(who) > 240 then who = "*" end
  self:Send(msg .. who)
end

function R:CanRun()
  if GetNumRaidMembers() == 0 then say("You are not in a raid.") return false end
  if not (sepgp:lootMaster() or IsRaidLeader()) then say("Only the master looter or raid leader runs rolls.") return false end
  return true
end

local function linkOf(item)
  if type(item) == "table" then return item.link end
  return item
end

local function classOf(name)
  for i = 1, GetNumRaidMembers() do
    local n, _, _, _, class = GetRaidRosterInfo(i)
    if n == name then return class end
  end
end

---------------------------------------------------------------------------
-- Starting
---------------------------------------------------------------------------
function R:Seconds() return tonumber(sepgp_roll_seconds) or 8 end

-- item: a link (or { link=, slot= }); count: copies (default 1)
function R:Start(item, count, seconds)
  if self.cur and self.cur.rolling then say("A roll is already running. /fr finishes it, /cr cancels it.") return end
  if not self:CanRun() then return end
  local link = linkOf(item)
  if not link or not string.find(link, "item:%d+") then say("Shift-click an item to roll for it.") return end
  count = math.max(1, tonumber(count) or 1)
  seconds = tonumber(seconds) or self:Seconds()
  local cur = { link = link, slot = type(item) == "table" and item.slot or nil, count = count, rolls = {}, seconds = seconds }
  self.cur = cur
  self.result = nil
  if O:Active() or (O:DB().used and SR:Counts()) then O:Touch() end
  SR:NextRoll(link)

  if SR:IsHardReserved(link) then
    self:Announce(string.format("%s is hard-reserved.", link), true)
    self.cur = nil
    self:Refresh()
    return
  end

  local sr, had = SR:PresentFor(link)
  if had and table.getn(had) > 0 then
    self:Announce(string.format("%s already got %s with %s soft-reserve.", joinNames(had), link, table.getn(had) > 1 and "their" or "a"))
  end
  local countStr = count > 1 and string.format("%dx", count) or ""
  local topStr = count > 1 and string.format(". %d top rolls win.", count) or ""
  if table.getn(sr) > 0 and table.getn(sr) <= count then
    -- every soft-reserver gets one
    local names, winners = {}, {}
    for _, r in ipairs(sr) do
      table.insert(names, r.name)
      table.insert(winners, { name = r.name, type = "SR" })
    end
    self:Announce(string.format("%s soft-ressed %s.", joinNames(names), link), true)
    self:Done(winners, "SR")
    return
  end

  cur.allowed = {}
  if table.getn(sr) > 0 then
    cur.kind = "SR"
    for _, r in ipairs(sr) do cur.allowed[r.name] = { left = { SR = r.rolls or 1 }, plus = r.plus } end
    self:Announce(string.format("Roll for %s%s: SR by %s%s", countStr, link, SR:Names(sr), topStr), true)
  else
    cur.kind = "NORMAL"
    for n in pairs(SR.raidNames()) do cur.allowed[n] = { left = { MS = 1, OS = 1, TM = 1 } } end
    self:Announce(string.format("Roll for %s%s: /roll (MS) or /roll 99 (OS) or /roll 98 (TMOG)%s%s", countStr, link, topStr,
      O:Active() and ". MS: fewest +1s first" or ""), true)
  end
  self:Run(cur)
  self:SendStart(cur)
end

-- start the timer
function R:Run(cur)
  cur.rolling = true
  cur.endsAt = GetTime() + cur.seconds
  cur.said = nil
  self.timer:Show()
  self:Refresh()
end

-- Raid roll: a random player in the raid gets it.
function R:RaidRoll(item, count)
  if self.cur and self.cur.rolling then say("A roll is already running. /fr finishes it, /cr cancels it.") return end
  if not self:CanRun() then return end
  local link = linkOf(item)
  if not link then say("Shift-click an item to raid-roll it.") return end
  count = math.max(1, tonumber(count) or 1)
  local names = {}
  for n in pairs(SR.raidNames()) do table.insert(names, n) end
  table.sort(names)
  local cur = { link = link, slot = type(item) == "table" and item.slot or nil, count = count, kind = "RAID",
    candidates = names, picked = {}, rolls = {} }
  self.cur = cur
  self.result = nil
  self:Announce(string.format("Raid rolling %s%s...", count > 1 and (count .. "x") or "", link), true)
  local line = ""
  for i, n in ipairs(names) do
    local part = string.format("[%d]:%s", i, n)
    if string.len(line) + string.len(part) + 2 > 250 then self:Announce(line) line = "" end
    line = (line == "") and part or (line .. ", " .. part)
  end
  if line ~= "" then self:Announce(line) end
  cur.rolling = true
  self:SendStart(cur)
  for _ = 1, count do RandomRoll(1, table.getn(names)) end
  self:Refresh()
end

---------------------------------------------------------------------------
-- Rolls
---------------------------------------------------------------------------
local ROLL_PATTERN
local function rollPattern()
  if ROLL_PATTERN then return ROLL_PATTERN end
  local fmt = RANDOM_ROLL_RESULT
  if type(fmt) ~= "string" or not string.find(fmt, "%%s") then fmt = "%s rolls %d (%d-%d)" end
  fmt = string.gsub(fmt, "([%(%)%.%-%+%[%]%?%*%^%$])", "%%%1")
  fmt = string.gsub(fmt, "%%s", "(.+)")
  fmt = string.gsub(fmt, "%%d", "(%%d+)")
  ROLL_PATTERN = "^" .. fmt .. "$"
  return ROLL_PATTERN
end

function R:OnSystem(msg)
  if not (self.cur and self.cur.rolling) then return end
  local _, _, name, roll, lo, hi = string.find(msg or "", rollPattern())
  if not name then return end
  self:OnRoll(name, tonumber(roll), tonumber(lo), tonumber(hi))
end

local function ignore(name, why)
  say(string.format("|cffa8a8a8Roll from %s not counted: %s|r", name, why))
end

function R:OnRoll(name, roll, lo, hi)
  local cur = self.cur
  if not (cur and cur.rolling) or lo ~= 1 then return end

  if cur.kind == "RAID" then
    if name ~= me() or hi ~= table.getn(cur.candidates) then return end
    table.insert(cur.picked, { name = cur.candidates[roll], roll = roll, type = "RAID" })
    if table.getn(cur.picked) >= cur.count then
      cur.rolling = false
      for _, w in ipairs(cur.picked) do
        self:Announce(string.format("%s wins %s (raid-roll).", w.name, cur.link))
      end
      self:Done(cur.picked, "RAID", true)
    end
    return
  end

  local who = cur.allowed[name]
  local rtype = (hi == MS and "MS") or (hi == OS and "OS") or (hi == TM and "TM") or nil
  if not rtype then return end
  if cur.kind == "SR" or cur.kind == "TIE-SR" then
    if not who then ignore(name, "did not soft-reserve it") return end
    if rtype ~= "MS" then ignore(name, "soft-reserve rolls are /roll (100)") return end
    rtype = "SR"
  elseif cur.kind == "TIE" then
    if not who then ignore(name, "not in the tie") return end
    if rtype ~= cur.tieType then ignore(name, "the tie is /roll " .. (cur.tieType == "OS" and "99" or cur.tieType == "TM" and "98" or "100")) return end
  elseif not who then
    ignore(name, "not in the raid")
    return
  end
  if (who.left[rtype] or 0) <= 0 then ignore(name, "rolled too many times") return end
  who.left[rtype] = who.left[rtype] - 1
  local total = roll + ((rtype == "SR" and who.plus) or 0)
  -- main spec +1: how many they have (not in a soft-reserve's tie)
  local ones = rtype == "MS" and not cur.sr and O:Active() and O:Get(name) or nil
  table.insert(cur.rolls, { name = name, roll = total, raw = roll, plus = (rtype == "SR") and who.plus or nil, type = rtype, ones = ones })
  self:Send(string.format("R;%s;%d;%s;%d", name, total, rtype, roll) .. ((ones or 0) > 0 and (";" .. ones) or ""))
  self:Refresh()
  if self:AllRolled() then self:Finish() end
end

-- everyone who can roll has used their rolls
function R:AllRolled()
  local cur = self.cur
  if cur.kind == "NORMAL" then
    -- everyone has rolled something
    local rolled = {}
    for _, r in ipairs(cur.rolls) do rolled[r.name] = true end
    for n in pairs(cur.allowed) do if not rolled[n] then return false end end
    return true
  end
  for _, w in pairs(cur.allowed) do
    for _, left in pairs(w.left) do if left > 0 then return false end end
  end
  return true
end

---------------------------------------------------------------------------
-- Finishing
---------------------------------------------------------------------------
-- best roll per player, sorted: SR/MS before OS before TMOG, then the fewest
-- main spec +1s, then highest
local function ranked(rolls)
  local best = {}
  for _, r in ipairs(rolls) do
    local b = best[r.name]
    if not b or PRIORITY[r.type] < PRIORITY[b.type] or (r.type == b.type and r.roll > b.roll) then best[r.name] = r end
  end
  local list = {}
  for _, r in pairs(best) do table.insert(list, r) end
  table.sort(list, function(a, b)
    if a.type ~= b.type then return PRIORITY[a.type] < PRIORITY[b.type] end
    if (a.ones or 0) ~= (b.ones or 0) then return (a.ones or 0) < (b.ones or 0) end
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.name < b.name
  end)
  return list
end
R.ranked = ranked

local function rollText(r)
  if r.plus and r.plus > 0 then return string.format("%d+%d=%d", r.raw, r.plus, r.roll) end
  if (r.ones or 0) > 0 then return string.format("%d (+%d)", r.roll, r.ones) end
  return tostring(r.roll)
end

-- a win over a higher main spec roll, said why: ", ahead of Bob's 90 (+1)"
local function aheadOf(w, list)
  if w.type ~= "MS" then return "" end
  local top
  for _, r in ipairs(list) do
    if r.type == "MS" and (r.ones or 0) > (w.ones or 0) and r.roll > w.roll and (not top or r.roll > top.roll) then top = r end
  end
  return top and string.format(", ahead of %s's %s", top.name, rollText(top)) or ""
end

-- Transmog first: each winner who didn't win with a TMOG roll gets the best
-- remaining TMOG roller (who isn't a winner) as w.tm / w.tmRoll. That player
-- is given the item first, and trades it to the winner after the appearance.
function R.assignTmog(winners, rolls)
  local isWinner = {}
  for _, w in ipairs(winners) do isWinner[w.name] = true end
  local tmog = {}
  for _, r in ipairs(ranked(rolls or {})) do
    if r.type == "TM" and not isWinner[r.name] then table.insert(tmog, r) end
  end
  local n = 0
  for _, w in ipairs(winners) do
    if w.type ~= "TM" and w.type ~= "RAID" and tmog[n + 1] then
      n = n + 1
      w.tm, w.tmRoll = tmog[n].name, tmog[n].roll
    end
  end
end

function R:Finish()
  local cur = self.cur
  if not (cur and cur.rolling) then return end
  cur.rolling = false
  local list = ranked(cur.rolls)
  local winners = cur.won or {}
  local left = cur.count - table.getn(winners)
  if table.getn(list) == 0 then
    if table.getn(winners) > 0 then self:Done(winners, cur.kind) return end
    self:Announce(string.format("No one rolled for %s.", cur.link))
    self:Send("N")
    self.result = { link = cur.link, slot = cur.slot, count = cur.count, winners = {}, none = true, kind = cur.kind }
    self.cur = nil
    self:Refresh()
    return
  end
  -- winners above the cut are certain; a tie at the cut is rolled again
  local cut = list[left]
  local function same(r) return r.type == cut.type and r.roll == cut.roll and (r.ones or 0) == (cut.ones or 0) end
  if cut and list[left + 1] and same(list[left + 1]) then
    local tied, sure = {}, {}
    for _, r in ipairs(list) do
      if same(r) then table.insert(tied, r)
      elseif table.getn(tied) == 0 and table.getn(sure) < left then table.insert(sure, r) end
    end
    for _, r in ipairs(sure) do table.insert(winners, r) end
    local names = {}
    local allowed = {}
    local tieType = (cut.type == "SR") and "MS" or cut.type
    for _, r in ipairs(tied) do
      table.insert(names, r.name)
      allowed[r.name] = { left = { [tieType] = 1 } }
    end
    local remaining = cur.count - table.getn(winners)
    self:Announce(string.format("%s tied with a %s. %s /roll %sfor %s%s now.", joinNames(names), rollText(cut),
      joinNames(names), (tieType == "OS" and "99 ") or (tieType == "TM" and "98 ") or "", remaining > 1 and (remaining .. "x ") or "", cur.link))
    self.cur = { link = cur.link, slot = cur.slot, count = cur.count, kind = "TIE", tieType = tieType, allowed = allowed,
      rolls = {}, won = winners, seconds = cur.seconds, sr = (cut.type == "SR"), tmogRolls = cur.tmogRolls or list }
    self:Run(self.cur)
    self:SendStart(self.cur)
    return
  end
  for i = 1, left do if list[i] then table.insert(winners, list[i]) end end
  cur.ranked = cur.tmogRolls or list
  if self.cur.sr then for _, w in ipairs(winners) do if w.type == "MS" then w.type = "SR" end end end
  R.assignTmog(winners, cur.tmogRolls or list)
  for _, w in ipairs(winners) do
    if w.roll then
      local t = (w.type == "MS") and "" or string.format(" (%s)", TYPE_TEXT[w.type] or w.type)
      self:Announce(string.format("%s wins %s with a %s%s%s.", w.name, cur.link, rollText(w), t,
        aheadOf(w, cur.tmogRolls or list)))
    end
    if w.tm then
      self:Announce(string.format("%s (TMOG %d) gets it first for the appearance, then trades it to %s.", w.tm, w.tmRoll or 0, w.name))
    end
  end
  self:Done(winners, cur.kind, true)
end

-- record the winners; announced = the per-winner lines were already sent
function R:Done(winners, how)
  local cur = self.cur or {}
  self.result = { link = cur.link, slot = cur.slot, count = cur.count, winners = winners, how = how,
    rolls = cur.ranked or cur.tmogRolls or ranked(cur.rolls or {}) }
  table.insert(self.history, { t = time(), link = cur.link, winners = winners, how = how })
  local w = {}
  for _, x in ipairs(winners) do
    -- name:roll:type[:tmog holder] (older popups read the first three)
    table.insert(w, string.format("%s:%s:%s", x.name, x.roll or 0, x.type or "SR") .. (x.tm and (":" .. x.tm) or ""))
  end
  self:Send("W;" .. (how or "") .. ";" .. (cur.link or "") .. ";" .. table.concat(w, ","))
  -- an in-game sheet's SR+ for the item starts again for the winner
  if sepgp_srsheet then
    for _, x in ipairs(winners) do if x.type == "SR" then sepgp_srsheet:Won(x.name, cur.link) end end
  end
  SR:RollWon(cur.link, winners, R.InLoot(cur.link))
  O:Finished(self.result, R.InLoot(cur.link))
  self.cur = nil
  self.timer:Hide()
  self:Refresh()
end

function R:FinishNow()
  if not (self.cur and self.cur.rolling) then say("Nothing is being rolled for.") return end
  self:Finish()
end

function R:Cancel()
  if not (self.cur and self.cur.rolling) then say("Nothing is being rolled for.") return end
  self:Announce(string.format("Rolling for %s was canceled.", self.cur.link))
  self:Send("C")
  self.cur = nil
  self.timer:Hide()
  self:Refresh()
end

-- countdown: "Stopping rolls in 3", "2", "1", then finish
R.timer = CreateFrame("Frame")
R.timer:Hide()
R.timer:SetScript("OnUpdate", function()
  local cur = R.cur
  if not (cur and cur.rolling and cur.endsAt) then this:Hide() return end
  local left = cur.endsAt - GetTime()
  local sec = math.ceil(left)
  if sec <= 3 and sec >= 1 and cur.said ~= sec then
    cur.said = sec
    R:Announce(sec == 3 and "Stopping rolls in 3" or tostring(sec))
  end
  if left <= 0 then R:Finish() end
  R:RefreshTimer()
end)

---------------------------------------------------------------------------
-- Giving the item (master loot)
---------------------------------------------------------------------------
local function sameItem(a, b)
  local _, _, x = string.find(a or "", "item:(%d+)")
  local _, _, y = string.find(b or "", "item:(%d+)")
  return x and y and x == y
end
local function lootSlotFor(link)
  local _, _, want = string.find(link or "", "(item:%d+)")
  for slot = 1, GetNumLootItems() do
    local l = GetLootSlotLink(slot)
    if l and want and string.find(l, want .. ":", 1, true) then return slot end
  end
end

function R.InLoot(link) return lootSlotFor(link) and true or false end

function R:Award(name, link)
  link = link or (self.result and self.result.link)
  if not (name and link) then return end
  if not sepgp:lootMaster() then say("Give it from the loot window, or trade it: you are not the master looter.") return end
  local slot = lootSlotFor(link)
  if not slot then say("Open the loot window with " .. link .. " in it to give it.") return end
  for i = 1, 40 do
    if GetMasterLootCandidate(i) == name then
      GiveMasterLoot(slot, i)
      say(string.format("Gave %s to %s.", link, name))
      self:Given(name, link)
      return true
    end
  end
  say(name .. " can't receive loot (not in range, or not eligible). Trade it after.")
end

-- a copy of the result's item was given (Give to): to its next winner's
-- TMOG roller, a reminder to trade it on; the next copy's winner is next.
-- Nothing is given on its own: the master looter picks who gets it.
function R:Given(name, link)
  SR:Got(name, link, true)
  O:Given(name, link, true)
  local res = self.result
  if not (res and name and link and sameItem(res.link, link)) then return end
  local w = res.winners[self.awardIndex or 1]
  if w and w.tm and name == w.tm then
    self:Announce(string.format("%s: transmog %s, then trade it to %s.", w.tm, res.link or "it", w.name))
  end
  self.awardIndex = (self.awardIndex or 1) + 1
  if self.awardIndex > math.max(table.getn(res.winners), 1) or res.none then self.result = nil self.awardIndex = nil end
  self:Refresh()
end

-- Give to: the loot window's menu of who gets the result's item, its
-- winners and rollers first
function R:GiveMenu(owner)
  local res = self.result
  if not res then return end
  local slot = lootSlotFor(res.link)
  if not slot then say("Open the loot window with " .. (res.link or "the item") .. " in it to give it.") return end
  local LW = sepgp_lootWin
  if LW then LW:GiveMenu(owner, { link = res.link, slot = slot }) end
end

-- the menu's top part: { {name, right text} } of the result's winners (each
-- TMOG roller before their winner), then the others who rolled
function R:GiveChoices(link)
  local res = self.result
  if not (res and link and sameItem(res.link, link)) then return nil end
  local winners, rolled, seen = {}, {}, {}
  for i = (self.awardIndex or 1), table.getn(res.winners or {}) do
    local w = res.winners[i]
    local how = w.roll and string.format("%s %s", TYPE_TEXT[w.type] or w.type or "", rollText(w)) or (w.type == "SR" and "SR" or "won")
    if w.tm and not seen[w.tm] then
      seen[w.tm] = true
      table.insert(winners, { w.tm, string.format("TMOG first, trades to %s", w.name) })
    end
    if not seen[w.name] then
      seen[w.name] = true
      table.insert(winners, { w.name, how .. (i == (self.awardIndex or 1) and " · won" or " · won a copy") })
    end
  end
  for _, r in ipairs(res.rolls or {}) do
    if not seen[r.name] then
      seen[r.name] = true
      table.insert(rolled, { r.name, string.format("%s %s", TYPE_TEXT[r.type] or r.type or "", rollText(r)) })
    end
  end
  return winners, rolled
end
-- Award (Settings > Loot > "Award to the winner"): the next copy to its
-- winner, or to their TMOG roller first
function R:AwardNext()
  local w = self.result and self.result.winners[self.awardIndex or 1]
  if w then return self:Award(w.tm or w.name) end
end

-- who gets the next copy: "Name" or "Tm (TMOG)"
function R:NextWinnerText()
  local w = self.result and self.result.winners[self.awardIndex or 1]
  if not w then return nil end
  return w.tm and (w.tm .. " (TMOG)") or w.name
end

---------------------------------------------------------------------------
-- Loot window opened (master looter, soft-reserve mode)
---------------------------------------------------------------------------
-- the items in the loot window worth handing out: { {link=, slot=, quality=, texture=} }
function R:LootItems(skip)
  local out = {}
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  for slot = 1, GetNumLootItems() do
    if LootSlotIsItem(slot) and not (skip and skip[slot]) then
      local texture, _, _, quality = GetLootSlotInfo(slot)
      local link = GetLootSlotLink(slot)
      -- (not what everyone gets one of: the Qiraji Lord's Insignia)
      if link and not (sepgp_lootWin and sepgp_lootWin.oneEach(link)) and ((quality or 0) >= threshold or table.getn(SR:For(link)) > 0) then
        table.insert(out, { link = link, slot = slot, quality = quality, texture = texture })
      end
    end
  end
  return out
end

R.announced = {}
function R:OnLootOpened()
  local A = sepgp_autolootMod
  if A then A:OnLootOpened() end
  if not (sepgp:IsSoftResMode() and sepgp:lootMaster() and GetNumRaidMembers() > 0) then return end
  local given = A and A:Run() or {}
  local items = self:LootItems(given)
  if table.getn(items) == 0 then return end
  -- announce once per loot (same items within 10 minutes = same corpse)
  local key = {}
  for _, it in ipairs(items) do table.insert(key, it.link) end
  table.sort(key)
  key = table.concat(key, ";")
  if not (self.announced[key] and GetTime() - self.announced[key] < 600) and sepgp_roll_announce ~= false then
    self.announced[key] = GetTime()
    self:Announce("Loot:")
    for i, it in ipairs(items) do
      local sr = SR:Left(it.link)
      local extra = ""
      if SR:IsHardReserved(it.link) then extra = " (HR)"
      elseif table.getn(sr) > 0 then extra = " (SR by " .. SR:Names(sr) .. ")" end
      self:Announce(string.format("%d. %s%s", i, it.link, extra))
    end
  end
  if sepgp_lootWin and sepgp_lootWin:Wanted() then return end
  self:ShowWindow(items)
end

function R:OnLootClosed()
  if self.frame and self.frame:IsShown() and not (self.cur and self.cur.rolling) and not self.result then
    self.frame:Hide()
  end
end

---------------------------------------------------------------------------
-- The roll window (master looter)
---------------------------------------------------------------------------
local MAXITEMS, MAXROLLS = 8, 10
local W = 320

function R:Window()
  if self.frame then return self.frame end
  local U = sepgp_ui
  local text, flat, button = U.text, U.flat, U.button
  local f = CreateFrame("Frame", "BoWEPGPRollFrame", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  f:SetWidth(W) f:SetHeight(200)
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 380, -200)
  f:SetFrameStrata("DIALOG")
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:EnableMouse(true) f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  -- under the loot window it is part of it: dragging moves the loot window
  f:SetScript("OnDragStart", function()
    local lw = this.attached
    if lw then lw:StartMoving() this.movingLW = lw else this:StartMoving() end
  end)
  f:SetScript("OnDragStop", function()
    local lw = this.movingLW
    this.movingLW = nil
    if lw then
      local stop, me = lw:GetScript("OnDragStop"), this
      this = lw
      if stop then stop() else lw:StopMovingOrSizing() end
      this = me
    else
      this:StopMovingOrSizing()
    end
  end)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:Hide()
  local t = text(f, "GameFontNormal")
  f.title = t
  t:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
  t:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  -- the X, the countdown, and the item between them (cut short, never
  -- under the X)
  local close = U.closeButton(f, function() f:Hide() end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  f.close = close
  f.timerText = text(f, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  f.timerText:SetPoint("RIGHT", close, "LEFT", -8, 0)
  f.timerText:SetWidth(34)
  local sub = text(f, "GameFontHighlightSmall", 0.8, 0.8, 0.8, "LEFT")
  sub:SetPoint("LEFT", t, "RIGHT", 6, 0)
  sub:SetPoint("RIGHT", f.timerText, "LEFT", -6, 0)
  sub:SetHeight(12)
  sub.sepgpTruncates = true
  sub:SetText("Soft-reserve loot")
  f.sub = sub
  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.2, 0.2, 0.23, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -29)
  line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -29)
  -- the countdown bar, under the header
  local bar = U.glowBar(f, 6)
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -30)
  bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -30)
  bar:FitTo(f, 2)
  bar:Hide()
  f.bar = bar

  f.items = {}
  for i = 1, MAXITEMS do
    local row = CreateFrame("Frame", nil, f)
    row:SetWidth(W - 20) row:SetHeight(36)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(28) icon:SetHeight(28)
    icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.icon = icon
    local tip = CreateFrame("Button", nil, row)
    tip:SetAllPoints(icon)
    tip:SetScript("OnEnter", function()
      local _, _, s = string.find(row.link or "", "(item:[%-%d:]+)")
      if s then GameTooltip:SetOwner(this, "ANCHOR_RIGHT") GameTooltip:SetHyperlink(s) GameTooltip:Show() end
    end)
    tip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.name = text(row, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 34, -3)
    row.name:SetWidth(150) row:SetHeight(36)
    row.who = text(row, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    row.who:SetPoint("TOPLEFT", row, "TOPLEFT", 34, -18)
    row.who:SetWidth(150)
    row.rr = button(row, "Raid roll", function() R:RaidRoll({ link = row.link, slot = row.slot }) end)
    row.rr:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.roll = button(row, "Roll", function() R:Start({ link = row.link, slot = row.slot }) end)
    row.roll:SetPoint("RIGHT", row.rr, "LEFT", -4, 0)
    row:Hide()
    f.items[i] = row
  end

  f.status = text(f, "GameFontNormalSmall", 1, 0.82, 0, "LEFT")
  f.status:SetWidth(W - 20)
  f.lines = {}
  for i = 1, MAXROLLS do
    local l = text(f, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
    l:SetWidth(W - 20) l.sepgpWidth = W - 20
    l:Hide()
    f.lines[i] = l
  end
  local K = sepgp_ui.kit
  f.finish = K.primary(f, "Finish Now", function() R:FinishNow() end)
  f.finish:SetHeight(22)
  f.cancel = button(f, "Cancel", function() R:Cancel() end, true)
  -- who gets it: picked from a menu; with Settings > Loot > "Award to the
  -- winner", one click to the next winner (right-click: the menu)
  f.award = K.primary(f, "Give to", function(b)
    local res = R.result
    if sepgp:OneClickAward() and arg1 ~= "RightButton" and res and not res.none and res.winners[R.awardIndex or 1] then
      R:AwardNext()
    else R:GiveMenu(b) end
  end)
  f.award:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  f.award:SetHeight(22)
  f.raidroll = button(f, "Raid roll", function()
    local r = R.result
    if r then R:RaidRoll({ link = r.link, slot = r.slot }, r.count) end
  end)
  f.done = button(f, "Done", function() R.result = nil R.awardIndex = nil R:Refresh() end)
  -- nobody rolled: to the banker or a disenchanter
  f.bank = button(f, "Bank", function() R:SendTo("bank") end)
  f.de = button(f, "D/E", function() R:SendTo("de") end)
  -- the master looter's own roll: here, not in a popup of its own
  f.mineHead = K.lbl(f, "Your roll")
  f.mine = {}
  for i = 1, 3 do
    local b = button(f, "MS", function()
      local P = sepgp_rollPopup
      if P and this.key then P:Roll(this.key) end
      R:Refresh()
    end)
    b:SetWidth(70)
    f.mine[i] = b
  end
  self.frame = f
  return f
end

function R:ShowWindow(items)
  local f = self:Window()
  self.items = items or self.items or {}
  f:Show()
  self:Refresh()
end

function R:RefreshTimer()
  local f = self.frame
  if not f then return end
  local cur = self.cur
  if cur and cur.rolling and cur.endsAt then
    local left = math.max(0, cur.endsAt - GetTime())
    f.timerText:SetText(math.ceil(left) .. " s")
    f.bar:SetProgress((cur.seconds or 8) > 0 and left / (cur.seconds or 8) or 0)
    f.bar:SetUrgent(left <= 3)
    f.bar:Show()
  else
    f.timerText:SetText("")
    f.bar:Hide()
  end
end

-- the banker / first disenchanter, if set
function R:BankName()
  return sepgp.GetBanker and sepgp:GetBanker() or nil
end
function R:DEName() return sepgp.GetDisenchanter and sepgp:GetDisenchanter() or nil end
-- the result's item (nobody rolled) to the banker or a disenchanter
function R:SendTo(kind)
  local res = self.result
  local who = (kind == "bank") and self:BankName() or self:DEName()
  if not (res and who) then return end
  if self:Award(who, res.link) then
    self:Announce(string.format("%s goes to %s (%s).", res.link or "it", who, kind == "bank" and "bank" or "disenchant"))
    self.result = nil self.awardIndex = nil
    self:Refresh()
    return true
  end
end

local KIND_TEXT = { SR = "Soft-reserve roll", ["TIE-SR"] = "Tie roll", TIE = "Tie roll", RAID = "Raid roll", NORMAL = "Free roll" }
local TYPE_COLOR = { SR = "7bd88f", MS = "ff5a5a", OS = "44cc66", TM = "33dddd", RAID = "ffd100" }
local BC = AceLibrary("Babble-Class-2.2")
local function cname(name)
  local c = classOf(name)
  local ok, hex = pcall(function() return c and BC:GetHexColor(c) end)
  if ok and type(hex) == "string" and string.len(hex) == 6 then return "|cff" .. hex .. name .. "|r" end
  return name
end
-- a line of the board: place, name, roll kind, roll (and the SR+ split)
local function boardLine(i, r)
  local place = (i == 1) and "|cffffd1001|r" or ("|cff7d7d84" .. i .. "|r")
  local kind = TYPE_TEXT[r.type] or r.type or ""
  local roll = r.roll and ("|cffffffff" .. r.roll .. "|r") or ""
  if (r.ones or 0) > 0 then kind = kind .. " +" .. r.ones end
  local split = (r.plus and r.plus > 0) and string.format("  |cffa8a8a8%d+%d=%d|r", r.raw, r.plus, r.roll) or ""
  return string.format("%s   %s   |cff%s%s|r   %s%s", place, cname(r.name), TYPE_COLOR[r.type] or "a8a8a8", kind, roll, split)
end

-- With BoW-EPGP's loot window open, the roll window sits under it, as wide,
-- with no title or X of its own: one window. Otherwise where it was.
function R:Attach()
  local f = self.frame
  local lw = sepgp_lootWin and sepgp_lootWin:Active() and sepgp_lootWin.frame
  if lw and sepgp_anim and not sepgp_anim:Pref("rollAttach") then lw = nil end
  if lw then
    if f.attached ~= lw then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", lw, "BOTTOMLEFT", 0, 1)
      f.attached = lw
    end
    f.title:Hide() f.close:Hide()
    f.sub:ClearAllPoints()
    f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
    f.sub:SetPoint("RIGHT", f.timerText, "LEFT", -6, 0)
    f:SetWidth(lw:GetWidth() or W)
  else
    if f.attached then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 380, -200)
      f.attached = nil
    end
    f.title:Show() f.close:Show()
    f.sub:ClearAllPoints()
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 6, 0)
    f.sub:SetPoint("RIGHT", f.timerText, "LEFT", -6, 0)
    f:SetWidth(W)
  end
  return f:GetWidth() or W
end

-- the roll buttons the master looter gets for this roll (the raiders'
-- popup's own): { {key, label}, ... }
function R:MyButtons()
  local P, cur = sepgp_rollPopup, self.cur
  if sepgp_anim and not sepgp_anim:Pref("mlRollHere") then return {} end
  if not (P and cur and cur.rolling and P.cur and P.cur.link == cur.link and not P.cur.done) then return {} end
  return P:Buttons(), P.cur.clicked or {}
end

function R:Refresh()
  local f = self.frame
  if not (f and f:IsShown()) then return end
  local FW = self:Attach()
  if f.attached then
    -- a finished roll whose item is gone (given from its row) is done
    local res = self.result
    if res and res.link and not (self.cur and self.cur.rolling) and not lootSlotFor(res.link) then
      self.result, self.awardIndex = nil, nil
    end
    -- nothing rolling and no result: the loot window says the rest
    if not self.cur and not self.result then f:Hide() return end
  end
  local y = 38
  local items = self.items or {}
  local busy = self.cur and self.cur.rolling
  -- BoW-EPGP's loot window lists the items: here only the roll
  local listed = not (sepgp_lootWin and sepgp_lootWin:Active())
  for i = 1, MAXITEMS do
    local row, it = f.items[i], items[i]
    if listed and it and lootSlotFor(it.link) then
      row.link, row.slot = it.link, it.slot
      row.icon:SetTexture(it.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.name:SetText(it.link)
      local sr = SR:Left(it.link)
      if SR:IsHardReserved(it.link) then row.who:SetText("|cffff8a6aHard-reserved|r")
      elseif table.getn(sr) > 0 then row.who:SetText("|cff7bd88fSR:|r " .. SR:Names(sr))
      else row.who:SetText("Free roll") end
      row.roll:SetEnabledState(not busy)
      row.rr:SetEnabledState(not busy)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -y)
      row:Show()
      y = y + 38
    else
      row:Hide()
    end
  end

  -- the current roll, or the result
  local lines = {}
  local cur, res = self.cur, self.result
  -- which buttons: shown or hidden at the end, only on a change (this runs
  -- several times a second under the loot window: hiding a button mid-click
  -- loses the click)
  local want = {}
  local function show(b) want[b] = true end
  local link = (cur and cur.link) or (res and res.link)
  f.sub:SetText(link and ("Roll · " .. link) or "Soft-reserve loot")
  if cur then
    local what = KIND_TEXT[cur.kind] or "Roll"
    if cur.kind == "SR" then
      local names = {}
      for n in pairs(cur.allowed or {}) do table.insert(names, n) end
      table.sort(names)
      what = what .. " · " .. table.concat(names, ", ")
    end
    f.status:SetText(string.upper(what))
    local rolled = {}
    for i, r in ipairs(ranked(cur.rolls)) do
      rolled[r.name] = true
      table.insert(lines, boardLine(i, r))
    end
    -- who may still roll (not for a free roll: that's the whole raid)
    if cur.kind ~= "NORMAL" and cur.kind ~= "RAID" then
      local waiting = {}
      for n in pairs(cur.allowed or {}) do if not rolled[n] then table.insert(waiting, n) end end
      table.sort(waiting)
      for _, n in ipairs(waiting) do table.insert(lines, "|cff7d7d84-   " .. n .. "   waiting|r") end
    end
    if table.getn(lines) == 0 then lines[1] = "|cffa8a8a8Waiting for rolls|r" end
    if cur.kind ~= "RAID" then show(f.finish) show(f.cancel) end
  elseif res then
    f.status:SetText(string.upper((KIND_TEXT[res.kind or res.how] or "Roll") .. " · finished"))
    if res.none then
      lines[1] = "|cffa8a8a8No one rolled. Send it to:|r"
      show(f.raidroll)
      local bank, de = self:BankName(), self:DEName()
      if bank then f.bank:SetLabel("Bank · " .. bank) show(f.bank) end
      if de then f.de:SetLabel("D/E · " .. de) show(f.de) end
      f.award:SetLabel("Give to")
      show(f.award)
    else
      for i, w in ipairs(res.winners) do
        local how = w.roll and string.format(" |cffffd100%s|r %s", rollText(w), TYPE_TEXT[w.type] or w.type) or (w.type == "SR" and " soft-ressed" or "")
        local mark = (i < (self.awardIndex or 1)) and " |cff7bd88f(given)|r" or ""
        local tm = w.tm and string.format("  |cffa8a8a8%s TMOG first|r", w.tm) or ""
        table.insert(lines, string.format("%d. %s%s%s%s", i, cname(w.name), how, tm, mark))
      end
      if res.winners[self.awardIndex or 1] then
        f.award:SetLabel(sepgp:OneClickAward() and ("Award to " .. self:NextWinnerText()) or "Give to")
        show(f.award)
      end
    end
    show(f.done)
  else
    f.status:SetText(string.upper(table.getn(items) > 0 and "Click Roll or Raid roll on an item" or "Open the loot window to roll"))
  end
  if listed and table.getn(items) > 0 then y = y + 4 end
  f.status:ClearAllPoints()
  f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -y)
  f.status:SetWidth(FW - 20)
  y = y + 18
  for i = 1, MAXROLLS do
    local l = f.lines[i]
    l:SetWidth(FW - 20) l.sepgpWidth = FW - 20
    if lines[i] then
      l:SetText(lines[i])
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -y)
      l:Show()
      y = y + math.max(15, sepgp_textHeight(l, 12) + 3)
    else
      l:Hide()
    end
  end
  y = y + 6
  -- the actions, from the right edge inward: the main one (gold) last
  local order = { f.raidroll, f.bank, f.de, f.done, f.cancel, f.finish, f.award }
  local acts, actW = {}, 0
  for _, b in ipairs(order) do
    sepgp_ui.ShowIf(b, want[b])
    if want[b] then table.insert(acts, b) actW = actW + (b:GetWidth() or 60) + 6 end
  end
  -- your own roll, while it runs: one joined switch on the left
  local mine, clicked = self:MyButtons()
  local mineW = 0
  if table.getn(mine) > 0 then
    f.mineHead:ClearAllPoints()
    f.mineHead:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -(y + 7))
    f.mineHead:Show()
    local bx = 10 + (f.mineHead:GetStringWidth() or 60) + 8
    for i = 1, 3 do
      local b, def = f.mine[i], mine[i]
      if def then
        b.key = def.key
        b:SetLabel(def.label)
        local bw = math.max(40, (b.label:GetStringWidth() or 20) + 22)
        b:SetWidth(bw)
        b.label:SetWidth(bw - 6)
        b:SetEnabledState(not clicked[def.key])
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", bx, -y)
        b:Show()
        -- (joined: each one touches the next)
        bx = bx + bw - 1
      else
        b:Hide()
      end
    end
    mineW = bx
    -- no room beside it for the actions: they go under it
    if mineW + 10 + actW > FW - 4 then y = y + 30 mineW = 0 end
  else
    f.mineHead:Hide()
    for i = 1, 3 do f.mine[i]:Hide() end
  end
  -- the actions, right-aligned, in rows that never run past the edge
  local rowH = 0
  local x = FW - 10
  for i = table.getn(acts), 1, -1 do
    local b = acts[i]
    local bw = b:GetWidth() or 60
    if x < FW - 10 and x - bw < 10 + (y == 0 and 0 or 0) + mineW then x = FW - 10 y = y + 26 mineW = 0 end
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", f, "TOPLEFT", x, -y)
    x = x - bw - 6
    rowH = 28
  end
  if table.getn(mine) > 0 and rowH == 0 then rowH = 30 end
  y = y + rowH
  f:SetHeight(y + 6)
  self:RefreshTimer()
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- Events and slash commands
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("LOOT_SLOT_CLEARED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if event == "CHAT_MSG_SYSTEM" then R:OnSystem(arg1)
  elseif event == "LOOT_OPENED" then R:OnLootOpened()
  elseif event == "LOOT_CLOSED" then R:OnLootClosed()
  elseif event == "LOOT_SLOT_CLEARED" then R:Refresh()
  elseif event == "PLAYER_LOGIN" then R:RegisterSlash()
  end
end)

-- "[item] 2 10" -> link, copies, seconds
local function parseArgs(msg)
  msg = msg or ""
  local _, e, link = string.find(msg, "(|c%x+|Hitem:[^|]*|h%[[^%]]*%]|h|r)")
  if not link then return nil end
  local rest = string.sub(msg, e + 1)
  local nums = {}
  for n in string.gfind(rest, "(%d+)") do table.insert(nums, tonumber(n)) end
  local count, seconds = 1, nil
  if nums[1] and nums[2] then count, seconds = nums[1], nums[2]
  elseif nums[1] then
    -- "2x" = copies, a lone number = seconds
    if string.find(rest, "%d+x") then count = nums[1] else seconds = nums[1] end
  end
  return link, count, seconds
end
R.parseArgs = parseArgs

function R:RegisterSlash()
  if self.slashDone then return end
  self.slashDone = true
  -- RollFor's commands, unless RollFor itself is loaded
  local function add(key, cmd, fn)
    if SlashCmdList[key] then return end
    _G["SLASH_" .. key .. "1"] = cmd
    SlashCmdList[key] = fn
  end
  add("RF", "/rf", function(msg)
    local link, count, seconds = parseArgs(msg)
    if not link then say("Usage: /rf <shift-click an item> [copies x] [seconds]") return end
    R:Start(link, count, seconds)
  end)
  add("RR", "/rr", function(msg)
    local link, count = parseArgs(msg)
    if not link then say("Usage: /rr <shift-click an item>") return end
    R:RaidRoll(link, count)
  end)
  add("FR", "/fr", function() R:FinishNow() end)
  add("CR", "/cr", function() R:Cancel() end)
end
if IsLoggedIn and IsLoggedIn() then R:RegisterSlash() end

-- GLOBALS: sepgp_autolootMod, sepgp_rollPopup
-- GLOBALS: sepgp, sepgp_rollsMod, sepgp_softresMod, sepgp_roll_seconds, sepgp_roll_announce, sepgp_ui
