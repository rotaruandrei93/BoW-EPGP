-- plusone.lua
-- Main spec +1 for soft-reserve raids (as in the RollFor addon): whoever is
-- given an item they won with an MS roll gets +1, and among MS rolls the
-- fewest +1s wins, then the highest roll. SR, OS, TMOG and raid-roll wins
-- don't count and aren't changed by it.
--
-- Off by default (Soft-Res > Loot Master Tools). It works on the master
-- looter's side only, as the rolls do: they keep the counts, and send each
-- roller's with their roll (rolls.lua) so the raid's popups rank the same.
-- The master looter also sends the counts to the raid on every change (see
-- "Keeping the raid's copies the same"), so another master looter goes on
-- from the same counts. They are kept through a reload or a disconnect. They start again in
-- another raid zone, or after RESET_AFTER without a roll.
-- WoW 1.12 / Lua 5.0 compatible.

local O = {}
sepgp_plusOne = O

O.RESET_AFTER = 6 * 3600

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end

-- turned on here, or by this raid's master looter before you
function O:Enabled()
  local d = self:DB()
  return sepgp_plusone_on == true or (d.on and not self:Old()) or false
end
-- something to keep the raid's copies the same for: the +1s, or the
-- soft-reserves already spent (softres.lua)
function O:Keeps()
  return self:Enabled() or (self:DB().used ~= nil and not self:Old())
end
-- counting now: turned on, a soft-reserve raid, and you are the master looter
function O:Active()
  return self:Enabled() and GetNumRaidMembers() > 0 and sepgp:IsSoftResMode() and sepgp:lootMaster() and true or false
end

function O:DB()
  if type(sepgp_plusones) ~= "table" then sepgp_plusones = {} end
  local d = sepgp_plusones
  if type(d.n) ~= "table" then d.n = {} end
  return d
end

-- nothing rolled for a long time: the counts are another raid's
function O:Old()
  local d = self:DB()
  return not d.at or time() - d.at > self.RESET_AFTER
end

-- the raid zone you're in, or nil (outside: a ghost, or handing out in town)
local function raidZone()
  local inside, kind = IsInInstance()
  if not (inside and kind == "raid") then return nil end
  local z = GetRealZoneText and GetRealZoneText()
  return z ~= "" and z or nil
end

-- before a roll or a win: another raid, or a long time since -> from zero
function O:Touch()
  local d, zone, now = self:DB(), raidZone(), time()
  local old = d.at and self:Old()
  local new = old or (zone and d.zone and zone ~= d.zone) or not d.id
  if new and d.id then
    if next(d.n) then say("New raid: the main spec +1s start again.") end
    d.n, d.last, d.on, d.used, d.usedFor = {}, nil, nil, nil, nil
    if old then d.zone = nil end
  end
  d.zone = zone or d.zone
  d.at = now
  if new then
    -- (which raid's counts these are, and how many changes they have had)
    d.id, d.rev = now .. "-" .. (me() or "?"), 0
    self:Changed()
  end
end

function O:Get(name) return self:DB().n[name] or 0 end

function O:Set(name, n)
  self:Touch()
  local d = self:DB()
  n = math.max(0, n or 0)
  d.n[name] = n > 0 and n or nil
  if d.last and d.last.name == name then d.last = nil end
  say(string.format("%s: main spec +%d.", name, n))
  self:Changed()
end

function O:Reset()
  self:Touch()
  local d = self:DB()
  d.n, d.last = {}, nil
  say("Everyone's main spec +1s are cleared.")
  self:Changed()
end

-- a change made here
function O:Changed()
  local d = self:DB()
  d.rev, d.own = (d.rev or 0) + 1, true
  self:Send()
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

-- the tick on Loot Master Tools
function O:SetOn(on)
  sepgp_plusone_on = on and true or nil
  if not on then self:DB().on = nil end
  if GetNumRaidMembers() > 0 and sepgp:lootMaster() then self:Touch() self:Changed() end
end

-- everyone with a +1: { {name, n}, ... }, the most first
function O:List()
  local out = {}
  for name, n in pairs(self:DB().n) do table.insert(out, { name, n }) end
  table.sort(out, function(a, b)
    if a[2] ~= b[2] then return a[2] > b[2] end
    return a[1] < b[1]
  end)
  return out
end

---------------------------------------------------------------------------
-- Keeping the raid's copies the same
--   PONE;S;id;rev;on;part;parts;zone;Alice:1,Bob:2    all the counts
--   PONE;Q;id;rev                                     "mine; is there newer?"
--   PONE;U;id;rev;part;parts;sheet;Alice:19876:1,...  the soft-reserves already
--                                                     spent, just before their S
-- The master looter sends S on every change. Everyone with the addon keeps
-- it. Whoever joins the raid or becomes master looter asks (Q): the master
-- looter answers, or, when that is who asks, someone else with newer counts.
---------------------------------------------------------------------------
local ANSWER_FROM_RAID = 10   -- seconds after asking that others may answer
local function now() return GetTime() end

local function send(msg) sepgp:addonMessage("PONE;" .. msg, "RAID") end

function O:Send(answer)
  if GetNumRaidMembers() == 0 or not (sepgp:lootMaster() or answer) then return end
  local d = self:DB()
  if not d.id then return end
  local parts, cur = {}, ""
  for _, x in ipairs(self:List()) do
    local one = x[1] .. ":" .. x[2]
    if string.len(cur) + string.len(one) > 130 then table.insert(parts, cur) cur = "" end
    cur = (cur == "") and one or (cur .. "," .. one)
  end
  table.insert(parts, cur)
  -- (first the spent soft-reserves: S, the last message, puts both in place)
  if d.used then
    local up, one = {}, ""
    for k, u in pairs(d.used) do
      local x = k .. ":" .. u
      if string.len(one) + string.len(x) > 130 then table.insert(up, one) one = "" end
      one = (one == "") and x or (one .. "," .. x)
    end
    table.insert(up, one)
    for i, p in ipairs(up) do
      send(string.format("U;%s;%d;%d;%d;%s;%s", d.id, d.rev or 0, i, table.getn(up), d.usedFor or "", p))
    end
  end
  local n = table.getn(parts)
  for i, p in ipairs(parts) do
    send(string.format("S;%s;%d;%d;%d;%d;%s;%s", d.id, d.rev or 0, self:Enabled() and 1 or 0, i, n, d.zone or "", p))
  end
  self.sendAt = nil
end

function O:Ask()
  if GetNumRaidMembers() == 0 then return end
  local d = self:DB()
  self.asked = now()
  if d.id and not self:Old() then send("Q;" .. d.id .. ";" .. (d.rev or 0)) else send("Q;-;0") end
end

-- the master looter's name; nil when the game doesn't say (another group)
local function mlName()
  local method, party, raid = GetLootMethod()
  if method ~= "master" then return nil end
  if party == 0 then return me() end
  if raid and raid > 0 then return UnitName("raid" .. raid) end
  if party and party > 0 then return UnitName("party" .. party) end
end

O.Looter = mlName

local function split(s)
  local out = {}
  for part in string.gfind(s .. ";", "(.-);") do table.insert(out, part) end
  return out
end

function O:Receive(msg, sender)
  if sender == me() or not sepgp:inRaid(sender) then return end
  local f = split(string.sub(msg, 6))
  local d = self:DB()
  local mine = d.id and not self:Old()
  if f[1] == "Q" then
    local rev = tonumber(f[3]) or 0
    if f[2] == d.id and rev >= (d.rev or 0) then return end
    if sepgp:lootMaster() then
      -- (one answer for everyone who asks at once)
      if self:Keeps() and d.id then self.sendAt = self.sendAt or now() + 1 end
    elseif mine and (f[2] == d.id or f[2] == "-") then
      self.answerAt = now() + 1.5 + math.random() * 2
    end
    return
  end
  if f[1] == "U" then
    local key, part = sender .. (f[2] or "") .. ";" .. (f[3] or ""), tonumber(f[4])
    if part == 1 then self.gotUsed = { key = key, used = {}, next = 1, sheet = f[6] or "", parts = tonumber(f[5]) } end
    local g = self.gotUsed
    if not (g and g.key == key and g.next == part and f[7]) then return end
    for k, n in string.gfind(f[7], "([^,:]+:%d+):(%d+)") do g.used[k] = tonumber(n) end
    g.next = part + 1
    return
  end
  if f[1] ~= "S" then return end
  local id, rev, part, parts = f[2], tonumber(f[3]), tonumber(f[5]), tonumber(f[6])
  if not (id and id ~= "" and rev and part and parts and f[8]) then return end
  -- (someone else answered first)
  if id == d.id and rev >= (d.rev or 0) then self.answerAt = nil end
  local ml = mlName()
  local fromML = ml == sender or (ml == nil and GetLootMethod() == "master")
  local newer = not mine or (id == d.id and rev > (d.rev or 0))
  if not fromML then
    if not (newer and self.asked and now() - self.asked < ANSWER_FROM_RAID and sepgp:isBidSyncSender(sender)) then return end
  end
  -- all its parts, in order
  local got = self.got
  if part == 1 then
    got = { key = sender .. id .. rev, n = {}, next = 1 }
    self.got = got
  end
  if not (got and got.key == sender .. id .. rev and got.next == part) then return end
  for name, n in string.gfind(f[8], "([^:,]+):(%d+)") do got.n[name] = tonumber(n) end
  got.next = part + 1
  if part < parts then return end
  self.got = nil
  local g = self.gotUsed
  if g and g.key == sender .. id .. ";" .. rev and g.next == (g.parts or 0) + 1 then d.used, d.usedFor = g.used, g.sheet
  elseif id ~= d.id then d.used, d.usedFor = nil, nil end
  self.gotUsed = nil
  d.id, d.rev, d.n, d.last, d.own = id, rev, got.n, nil, nil
  d.on = f[4] == "1" or nil
  d.zone = f[7] ~= "" and f[7] or nil
  d.at = time()
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

-- who loots, or the raid itself, changed
function O:Roster()
  local inRaid = GetNumRaidMembers() > 0
  local ml = inRaid and sepgp:lootMaster()
  if inRaid and (not self.inRaid or (ml and not self.wasML)) then
    self.askAt = now() + 2
    if ml then self.takeOverAt = now() + 7 end
  elseif not inRaid and self.inRaid then
    -- left: another master looter's counts are no use in the next raid
    -- (rejoining asks for them again); your own stay, in case it was a slip
    local d = self:DB()
    if not d.own then sepgp_plusones = nil end
  end
  self.inRaid, self.wasML = inRaid, ml
end

-- you are the master looter now, and whoever has newer counts has said so
function O:TakeOver()
  local d = self:DB()
  if not (sepgp:IsSoftResMode() and sepgp:lootMaster() and self:Keeps()) or not d.id or self:Old() then return end
  if not d.own then
    d.own = true
    if self:Enabled() then say(string.format("You are the master looter now: main spec +1s go on from here (%d with one).", table.getn(self:List()))) end
  end
  self:Send()
end

function O:Tick()
  local t = now()
  if self.askAt and t >= self.askAt then self.askAt = nil self:Ask() end
  if self.sendAt and t >= self.sendAt then self.sendAt = nil self:Send() end
  if self.answerAt and t >= self.answerAt then self.answerAt = nil self:Send(true) end
  if self.takeOverAt and t >= self.takeOverAt then self.takeOverAt = nil self:TakeOver() end
end

---------------------------------------------------------------------------
-- Counting a win
---------------------------------------------------------------------------
local function itemId(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  return id
end

-- (only the master looter counts; the others just note the item is given)
function O:Add(name, link)
  if not self:Active() then return end
  self:Touch()
  local d = self:DB()
  d.n[name] = (d.n[name] or 0) + 1
  d.last = { name = name, link = link }
  say(string.format("%s won %s with a main spec roll: now +%d.", name, link or "an item", d.n[name]))
  self:Changed()
end

function O:UndoLast()
  local last = self:DB().last
  if last then self:Set(last.name, self:Get(last.name) - 1) end
end

-- a roll finished (R:Done). An item that isn't in an open loot window (it is
-- in the master looter's bags, to be traded) counts now: nothing tells when
-- it is handed over.
function O:Finished(res, inLoot)
  self.res = nil
  if not (self:Active() and res) then return end
  self.res = res
  if inLoot then return end
  for _, w in ipairs(res.winners or {}) do
    if w.type == "MS" then self:Add(w.name, res.link) end
    w.counted = true
  end
end

-- another master looter's roll finished: should you take over before the item
-- is given, giving it counts all the same
function O:Heard(link, winners, rolls)
  self.res = { link = link, winners = winners, rolls = rolls }
end

-- `name` was given the item. byMe: given by you just now (else seen in chat).
function O:Given(name, link, byMe)
  local res = self.res
  if not (res and name and itemId(link) and itemId(link) == itemId(res.link)) then return end
  -- a winner, or the TMOG roller who has it first for them
  for _, w in ipairs(res.winners or {}) do
    if w.name == name or w.tm == name then
      if not w.counted then
        w.counted = true
        if w.type == "MS" then self:Add(w.name, res.link) end
      end
      return
    end
  end
  res.others = res.others or {}
  if res.others[name] then return end
  res.others[name] = true
  local open
  for _, w in ipairs(res.winners or {}) do
    if not w.counted then open = w break end
  end
  if not open then return end
  -- someone else who rolled gets it (the winner passed): their own roll counts
  for _, r in ipairs(res.rolls or {}) do
    if r.name == name then
      open.counted = true
      if r.type == "MS" then self:Add(name, res.link) end
      return
    end
  end
  -- to yourself, without having rolled: to trade it to the winner
  if byMe and name == me() then
    open.counted = true
    if open.type == "MS" then self:Add(open.name, res.link) end
  end
end

---------------------------------------------------------------------------
-- The menu: who has how many, by hand (the master looter only)
---------------------------------------------------------------------------
function O:EditMenu(owner, name)
  local n = self:Get(name)
  local items = { { text = string.format("%s: +%d", name, n), title = true },
    { text = "Add One", func = function() O:Set(name, O:Get(name) + 1) end } }
  if n > 0 then
    table.insert(items, { text = "Take One Off", func = function() O:Set(name, O:Get(name) - 1) end })
  end
  sepgp_ui:OpenMenu(owner, items, 150)
end

function O:Menu(owner)
  if not sepgp:lootMaster() then say("Only the master looter changes the main spec +1s.") return end
  local items, seen = {}, {}
  local last = self:DB().last
  if last then
    table.insert(items, { text = "Undo the last: " .. last.name, func = function() O:UndoLast() end })
  end
  local list = self:List()
  if table.getn(list) > 0 then
    table.insert(items, { text = "Reset everyone", confirm = "Sure? Click Again", color = { 1, 0.45, 0.45 },
      func = function() O:Reset() end })
    table.insert(items, { text = "Have a +1", title = true })
    for _, x in ipairs(list) do
      local name = x[1]
      seen[name] = true
      table.insert(items, { text = string.format("%s  |cffffd100+%d|r", name, x[2]), func = function() O:EditMenu(owner, name) end })
    end
  end
  local names = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n and not seen[n] then table.insert(names, n) end
  end
  table.sort(names)
  for i, n in ipairs(names) do
    local name = n
    if math.mod(i - 1, 12) == 0 then
      table.insert(items, { text = i == 1 and "Raid" or " ", title = true, newColumn = table.getn(items) > 0 })
    end
    table.insert(items, { text = name, func = function() O:EditMenu(owner, name) end })
  end
  if table.getn(items) == 0 then table.insert(items, { text = "Nobody has a +1", title = true }) end
  sepgp_ui:OpenMenu(owner, items, 150)
end

-- "Name receives loot: [item]." - given some other way (the game's own menu)
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnUpdate", function() O:Tick() end)
ev:SetScript("OnEvent", function()
  if event ~= "CHAT_MSG_LOOT" then O:Roster() return end
  local SR = sepgp_softresMod
  local sr = SR and SR:HasData() and GetNumRaidMembers() > 0 and sepgp:IsSoftResMode()
  if not (O.res or sr) then return end
  local DF = AceLibrary and AceLibrary("Deformat-2.0")
  if not DF then return end
  local who, link = DF:Deformat(arg1, LOOT_ITEM)
  if not who then link = DF:Deformat(arg1, LOOT_ITEM_SELF) who = link and me() end
  if not (who and link) then return end
  if sr then SR:Got(who, link) end
  O:Given(who, link)
end)

-- GLOBALS: sepgp, sepgp_plusOne, sepgp_plusone_on, sepgp_plusones, sepgp_ui
