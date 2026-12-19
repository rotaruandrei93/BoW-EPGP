-- rehearse.lua
-- Rehearsal: one officer plays master looter alone, out of a raid, through a
-- whole bid (bid window, countdown, award box) and then a roll (the roll
-- popup). Fake bidders are taken from the guild roster. Nothing is said in
-- chat, nothing is sent to other addons, no item is given and no GP is
-- charged: those calls are swapped out while it runs and put back at the end.
--   /bowepgp rehearse [item]   (or the minimap menu)
-- WoW 1.12 / Lua 5.0 compatible.

local R = {}
sepgp_rehearsal = R

R.BIDDERS = 5        -- fake bidders
R.ROLL_SECONDS = 12
R.MAX_SECONDS = 300  -- ends by itself after this

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end
local function note(msg) say("|cff8fb8ffRehearsal:|r " .. msg) end

-- a fallback item when none is given: something you wear (always cached)
local FALLBACK = "|cffa335ee|Hitem:19019:0:0:0|h[Thunderfury, Blessed Blade of the Windseeker]|h|r"
local function pickItem(arg)
  local _, _, link = string.find(arg or "", "(|c%x+|Hitem:[%-%d:]+|h%[.-%]|h|r)")
  if link then return link end
  for _, slot in ipairs({ 16, 5, 1, 7, 3, 10 }) do
    local l = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if l then return l end
  end
  return FALLBACK
end

-- level 60 guild members with points, not you, shuffled
local function fakeBidders(n)
  local pool = {}
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, level, class = GetGuildRosterInfo(i)
    local onote = sepgp:currentOfficerNote(i)
    local ep, gp = sepgp:parseEPGP(onote or "")
    if name and name ~= me() and (tonumber(level) or 0) >= 60 and ep and not sepgp:parseAlt(name, onote) then
      table.insert(pool, { name = name, class = class, ep = ep, gp = gp or sepgp.VARS.basegp })
    end
  end
  local out = {}
  while table.getn(pool) > 0 and table.getn(out) < n do
    table.insert(out, table.remove(pool, math.random(1, table.getn(pool))))
  end
  return out
end

---------------------------------------------------------------------------
-- Swapping out what would reach other people
---------------------------------------------------------------------------
local saved

local function patch()
  saved = {
    chat = SendChatMessage,
    addon = sepgp.addonMessage,
    widest = sepgp.widestAudience,
    award = sepgp.AwardPendingLoot,
    skip = sepgp.SkipPendingLoot,
    rebid = sepgp.RebidPendingLoot,
  }
  SendChatMessage = function(msg, chan, lang, target)
    -- your own bid whispers come straight to the rehearsal
    if chan == "WHISPER" and target == me() then R:Bid(me(), msg) return end
    if string.find(msg or "", "^%[EPGP%]") then note("|cffa8a8a8(not sent to " .. tostring(chan) .. ")|r " .. msg) return end
    return saved.chat(msg, chan, lang, target)
  end
  sepgp.addonMessage = function() end
  sepgp.widestAudience = function(_, msg) note("|cffa8a8a8(not sent)|r " .. tostring(msg)) end
  sepgp.AwardPendingLoot = function() R:Award() end
  sepgp.SkipPendingLoot = function(self)
    saved.skip(self)
    R:Finish("cancelled")
  end
  -- Reopen: the fake bidders bid again
  sepgp.RebidPendingLoot = function(self)
    saved.rebid(self)
    R:QueueBids()
  end
end

local function unpatch()
  if not saved then return end
  SendChatMessage = saved.chat
  sepgp.addonMessage = saved.addon
  sepgp.widestAudience = saved.widest
  sepgp.AwardPendingLoot = saved.award
  sepgp.SkipPendingLoot = saved.skip
  sepgp.RebidPendingLoot = saved.rebid
  saved = nil
end

---------------------------------------------------------------------------
-- The bid
---------------------------------------------------------------------------
function R:Active() return self.stage ~= nil end

function R:Start(arg)
  if self.stage then
    if string.lower(arg or "") == "stop" then self:Finish("stopped") return end
    say("A rehearsal is already running. /bowepgp rehearse stop ends it.")
    return
  end
  if string.lower(arg or "") == "stop" then say("No rehearsal is running.") return end
  if not sepgp._isAdmin() then say("Rehearsals are for officers.") return end
  if GetNumRaidMembers() > 0 then say("Leave the raid first: a rehearsal runs without one, so nothing can reach the raid.") return end
  if sepgp._runningBid then say("A bid is already running.") return end
  local link = pickItem(arg)
  local _, _, color, itemString, name = string.find(link, "^(|c%x+)|H(.-)|h%[(.-)%]")
  if not itemString then say("That is not an item link.") return end
  self.link, self.started = link, GetTime()
  self.bidders = fakeBidders(self.BIDDERS)
  self.stage = "bid"
  patch()
  local gp = sepgp_prices and sepgp_prices:GetPrice(itemString, sepgp_progress)
  if not gp or gp <= 0 then gp = 50 end
  note(string.format("you are the master looter for %s. %d guild members will bid; bid yourself in the window. Nothing is said in chat or charged.",
    link, table.getn(self.bidders)))
  if GetNumPartyMembers and GetNumPartyMembers() > 0 then note("you are in a party: your /roll later is seen by the party.") end
  sepgp:clearBidsQuiet()
  sepgp:startBidRound(itemString, link, string.format("%s%s|r", color, name), gp, 1, false)
  self:QueueBids()
  self.driver:Show()
end

-- when each fake bidder bids, spread over the countdown
local SPECS = { "MS", "MS", "FLEX", "OS", "TM", "MS" }
function R:QueueBids()
  local secs = tonumber(sepgp_bidtimer or sepgp.VARS.bidtimer) or 15
  self.queue = {}
  for i, b in ipairs(self.bidders) do
    table.insert(self.queue, { at = GetTime() + 1 + math.random() * math.max(1, secs - 3), name = b.name, spec = SPECS[i] or "OS" })
  end
end

-- a bid from `name` (a fake bidder or you), as the master looter's whisper
-- handler would count it, without the raid checks
function R:Bid(name, text)
  if self.stage ~= "bid" or not sepgp._runningBid or sepgp._bidsLocked then return end
  local kw = sepgp._parseBidKeyword(text)
  if not kw then return end
  if kw == "pass" then
    for _, l in ipairs({ sepgp.bids_main, sepgp.bids_flex, sepgp.bids_off, sepgp.bids_tm }) do
      for i = table.getn(l), 1, -1 do if l[i][1] == name then table.remove(l, i) end end
    end
    sepgp._bidsBlacklist[name] = nil
    sepgp:UpdateBidPopupList()
    return
  end
  if sepgp._bidsBlacklist[name] then return end
  local idx = sepgp:guildIndex(name)
  if not idx then return end
  local _, _, _, _, class = GetGuildRosterInfo(idx)
  if kw == "tm" then
    sepgp._bidsBlacklist[name] = true
    table.insert(sepgp.bids_tm, { name, class })
    sepgp:UpdateBidPopupList()
    return
  end
  local onote = sepgp:currentOfficerNote(idx)
  local ep = sepgp:get_ep_v3(name, onote) or 0
  local gp = sepgp:get_gp_v3(name, onote) or sepgp.VARS.basegp
  sepgp:recordBid(kw, name, class, ep, math.max(gp, 1))
end

-- the Award button: say what would happen, then go on to the roll
function R:Award()
  local info = sepgp._awardInfo
  local row = info and info.rows and info.rows[1]
  if row and row.winner then
    local w = row.winner
    note(string.format("%s would get %s for %d GP (%s). Nothing was given or charged.", w.name, self.link, w.gp or 0, w.spec))
  elseif row and row.mule then
    note(string.format("%s would get %s as transmog, 0 GP.", row.mule, self.link))
  else
    note(string.format("nobody bid: %s would go to the %s.", self.link, sepgp_nobid_target == "banker" and "bank" or "disenchanter"))
  end
  sepgp:clearBidsQuiet()
  self:StartRoll()
end

---------------------------------------------------------------------------
-- The roll (soft-reserve raids): the raiders' roll popup
---------------------------------------------------------------------------
local P = function() return sepgp_rollPopup end
local HI_TYPE = { [100] = "MS", [99] = "OS", [98] = "TM" }
local PRIORITY = { MS = 1, OS = 2, TM = 3 }

function R:StartRoll()
  if not (P() and P():Enabled()) then
    note("the roll popup is off (Soft-res tab), so the roll part is skipped.")
    self:Finish("done")
    return
  end
  self.stage = "roll"
  self.rolls = {}
  self.rollEnds = GetTime() + self.ROLL_SECONDS
  note("now a free roll for the same item. Click MS, OS or TMOG in the roll window.")
  P():Handle(string.format("ROLL;S;NORMAL;%d;1;-;%s;-", self.ROLL_SECONDS, self.link), me())
  self.queue = {}
  local types = { 100, 100, 99, 98, 100, 99 }
  for i, b in ipairs(self.bidders) do
    table.insert(self.queue, { at = GetTime() + 1 + math.random() * (self.ROLL_SECONDS - 3), name = b.name, hi = types[i] or 100 })
  end
end

function R:AddRoll(name, roll, hi)
  local t = HI_TYPE[hi]
  if self.stage ~= "roll" or not t then return end
  for _, r in ipairs(self.rolls) do if r.name == name and r.type == t then return end end
  table.insert(self.rolls, { name = name, roll = roll, type = t })
  P():Handle(string.format("ROLL;R;%s;%d;%s;%d", name, roll, t, roll), me())
end

function R:EndRoll()
  table.sort(self.rolls, function(a, b)
    if PRIORITY[a.type] ~= PRIORITY[b.type] then return PRIORITY[a.type] < PRIORITY[b.type] end
    return a.roll > b.roll
  end)
  local w = self.rolls[1]
  if w then
    P():Handle(string.format("ROLL;W;roll;%s;%s:%d:%s", self.link, w.name, w.roll, w.type), me())
    note(string.format("%s would win %s with %d (%s).", w.name, self.link, w.roll, w.type))
  else
    P():Handle("ROLL;N", me())
    note("nobody rolled.")
  end
  self:Finish("done")
end

function R:Finish(how)
  if not self.stage then return end
  local wasBid = self.stage == "bid"
  self.stage, self.queue = nil, nil
  self.driver:Hide()
  if wasBid and sepgp._runningBid then sepgp:clearBidsQuiet() end
  -- the bid round's second chat line, if it hasn't gone out yet
  if sepgp:IsEventScheduled("shootyepgpBidMsg2") then sepgp:CancelScheduledEvent("shootyepgpBidMsg2") end
  unpatch()
  if how == "done" then note("over. Nothing was said in chat, given or charged.")
  else note(how .. ". Nothing was said in chat, given or charged.") end
end

-- fake bids and rolls on time; your own /roll; the safety stop
local driver = CreateFrame("Frame")
driver:Hide()
driver:RegisterEvent("CHAT_MSG_SYSTEM")
driver:SetScript("OnEvent", function()
  if R.stage ~= "roll" then return end
  local _, _, who, roll, lo, hi = string.find(arg1 or "", "^(%S+) rolls (%d+) %((%d+)%-(%d+)%)")
  if who == me() and tonumber(lo) == 1 then R:AddRoll(who, tonumber(roll), tonumber(hi)) end
end)
driver:SetScript("OnUpdate", function()
  if not R.stage then this:Hide() return end
  local now = GetTime()
  if now - (R.started or now) > R.MAX_SECONDS then R:Finish("stopped after 5 minutes") return end
  -- the bid window was closed or the bid ended some other way
  if R.stage == "bid" and not sepgp._runningBid then R:Finish("ended") return end
  for i = table.getn(R.queue or {}), 1, -1 do
    local q = R.queue[i]
    if now >= q.at then
      table.remove(R.queue, i)
      if R.stage == "bid" then R:Bid(q.name, q.spec)
      elseif R.stage == "roll" then R:AddRoll(q.name, math.random(1, q.hi), q.hi) end
    end
  end
  if R.stage == "roll" and now >= R.rollEnds then R:EndRoll() end
end)
R.driver = driver

-- GLOBALS: sepgp, sepgp_rehearsal, sepgp_rollPopup, sepgp_prices, sepgp_progress, sepgp_bidtimer, sepgp_nobid_target
