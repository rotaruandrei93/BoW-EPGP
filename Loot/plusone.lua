-- plusone.lua
-- Main spec +1 for soft-reserve raids (as in the RollFor addon): whoever is
-- given an item they won with an MS roll gets +1, and among MS rolls the
-- fewest +1s wins, then the highest roll. SR, OS, TMOG and raid-roll wins
-- don't count and aren't changed by it.
--
-- Off by default (Soft-Res > Loot Master Tools). It works on the master
-- looter's side only, as the rolls do: they keep the counts, and send each
-- roller's with their roll (rolls.lua) so the raid's popups rank the same.
-- The counts are kept through a reload or a disconnect. They start again in
-- another raid zone, or after RESET_AFTER without a roll.
-- WoW 1.12 / Lua 5.0 compatible.

local O = {}
sepgp_plusOne = O

O.RESET_AFTER = 6 * 3600

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end

function O:Enabled() return sepgp_plusone_on == true end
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
  local old = d.at and (now - d.at > self.RESET_AFTER)
  if old or (zone and d.zone and zone ~= d.zone) then
    if next(d.n) then say("New raid: the main spec +1s start again.") end
    d.n, d.last = {}, nil
    if old then d.zone = nil end
  end
  d.zone = zone or d.zone
  d.at = now
end

function O:Get(name) return self:DB().n[name] or 0 end

function O:Set(name, n)
  local d = self:DB()
  n = math.max(0, n or 0)
  d.n[name] = n > 0 and n or nil
  if d.last and d.last.name == name then d.last = nil end
  d.at = time()
  say(string.format("%s: main spec +%d.", name, n))
  self:Changed()
end

function O:Reset()
  local d = self:DB()
  d.n, d.last = {}, nil
  say("Everyone's main spec +1s are cleared.")
  self:Changed()
end

function O:Changed()
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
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
-- Counting a win
---------------------------------------------------------------------------
local function itemId(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  return id
end

function O:Add(name, link)
  local d = self:DB()
  self:Touch()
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

-- `name` was given the item. byMe: given by you just now (else seen in chat).
function O:Given(name, link, byMe)
  local res = self.res
  if not (res and name and self:Active() and itemId(link) and itemId(link) == itemId(res.link)) then return end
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
ev:SetScript("OnEvent", function()
  if not O.res then return end
  local DF = AceLibrary and AceLibrary("Deformat-2.0")
  if not DF then return end
  local who, link = DF:Deformat(arg1, LOOT_ITEM)
  if not who then link = DF:Deformat(arg1, LOOT_ITEM_SELF) who = link and me() end
  if who and link then O:Given(who, link) end
end)

-- GLOBALS: sepgp, sepgp_plusOne, sepgp_plusone_on, sepgp_plusones, sepgp_ui
