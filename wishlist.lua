-- wishlist.lua
-- Each raider keeps a list of items they want (Wishlist tab, or
-- /bowepgp want <shift-click an item>). When the master looter opens bids on
-- one of them, the raider's bid window says so, and their client tells the
-- raid (BID;WANT;<itemID>), so the master looter's bid list marks who wanted it.
-- Stored per character in sepgp_wishlist = { [itemID] = true }.
-- WoW 1.12 / Lua 5.0.

local W = {}
sepgp_wishMod = W

local function say(msg) sepgp:defaultPrint(msg) end

local function store()
  if type(sepgp_wishlist) ~= "table" then sepgp_wishlist = {} end
  return sepgp_wishlist
end

-- item ID from a number, "item:123:..", a full link, or "123"
function W:IdFrom(v)
  if type(v) == "number" then return v end
  if type(v) ~= "string" then return nil end
  local _, _, id = string.find(v, "item:(%d+)")
  if not id then _, _, id = string.find(v, "^%s*(%d+)%s*$") end
  return tonumber(id)
end

function W:Name(id)
  local n = sepgp_prices and sepgp_prices.Name and sepgp_prices:Name(id)
  if n then return n end
  n = GetItemInfo("item:" .. id .. ":0:0:0")
  return n or ("Item " .. id)
end

function W:Has(v)
  local id = self:IdFrom(v)
  return id and store()[id] and true or false
end

function W:Add(v)
  local id = self:IdFrom(v)
  if not id then return end
  store()[id] = true
  return id
end

function W:Remove(v)
  local id = self:IdFrom(v)
  if id then store()[id] = nil end
end

-- { {id=, name=, gp=}, ... } sorted by name
function W:Items()
  local out = {}
  for id in pairs(store()) do
    table.insert(out, { id = id, name = self:Name(id),
      gp = sepgp_prices and sepgp_prices:GetPrice(id, sepgp_progress) })
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- /bowepgp want [item]: add (or remove, if it is already there); no item lists it
function W:Command(v)
  local id = self:IdFrom(v)
  if not id then
    local items = self:Items()
    if table.getn(items) == 0 then
      say("Your wishlist is empty. /bowepgp want <shift-click an item> adds one, or use the Wishlist tab.")
      return
    end
    local names = {}
    for _, it in ipairs(items) do table.insert(names, it.name) end
    say("Your wishlist: " .. table.concat(names, ", "))
    return
  end
  if self:Has(id) then
    self:Remove(id)
    say(self:Name(id) .. " removed from your wishlist.")
  else
    self:Add(id)
    say(self:Name(id) .. " added to your wishlist.")
  end
  if sepgp_ui and sepgp_ui.Refresh then sepgp_ui:Refresh("wishlist") end
end

---------------------------------------------------------------------------
-- During a bid
---------------------------------------------------------------------------
-- who said they want the item on the bid window now: { [name] = true }
sepgp.bid_wants = {}
local currentId, toldId = nil, nil

-- Called by ShowBidPopup for every bid (re-sends of the same item included).
function W:OnBidItem(link)
  local id = self:IdFrom(link)
  if id ~= currentId then
    currentId = id
    toldId = nil
    sepgp.bid_wants = {}
    sepgp.bid_worn = {}
  end
  local me = sepgp._playerName or UnitName("player")
  if id and self:Has(id) then
    sepgp.bid_wants[me] = true
    if toldId ~= id then
      toldId = id
      if GetNumRaidMembers() > 0 then sepgp:addonMessage("BID;WANT;" .. id, "RAID") end
    end
    return true
  end
  return false
end

-- BID;WANT;<id> from a raider
function W:Receive(sender, id)
  id = tonumber(id)
  if not (sender and id and id == currentId) then return end
  sepgp.bid_wants[sender] = true
  if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
end

---------------------------------------------------------------------------
-- Tonight: on entering a raid with a price list, each raider's client tells
-- the raid which of their wishlist items drop there (WISH;<part>;id,id,...;
-- part 1 starts the list), and tells the raider. Officers see it all in
-- "Wanted tonight" (Raid night tab). WISHQ asks everyone to send it again.
---------------------------------------------------------------------------
W.raid = {}        -- [name] = { [id] = true }, from the raid
W.CHUNK = 200

-- my wishlist items that drop in `zone`: sorted ids
function W:InZone(zone)
  local set = sepgp_prices.ZoneItems and sepgp_prices:ZoneItems(zone)
  local out = {}
  if not set then return out end
  for id in pairs(store()) do if set[id] then table.insert(out, id) end end
  table.sort(out)
  return out
end

function W:Share(zone)
  if GetNumRaidMembers() == 0 then return end
  local ids = self:InZone(zone)
  local me = sepgp._playerName or UnitName("player")
  self.raid[me] = {}
  for _, id in ipairs(ids) do self.raid[me][id] = true end
  -- in parts that fit an addon message
  local part, buf = 1, ""
  local function flush()
    sepgp:addonMessage(string.format("WISH;%d;%s", part, buf), "RAID")
    part, buf = part + 1, ""
  end
  for _, id in ipairs(ids) do
    local add = (buf == "" and "" or ",") .. id
    if string.len(buf) + string.len(add) > self.CHUNK then flush() add = tostring(id) end
    buf = buf .. add
  end
  flush()
  return ids
end

function W:ReceiveShare(sender, msg)
  local _, _, part, list = string.find(msg, "^WISH;(%d+);(.*)$")
  if not part then return end
  if tonumber(part) == 1 or not self.raid[sender] then self.raid[sender] = {} end
  for id in string.gfind(list or "", "(%d+)") do self.raid[sender][tonumber(id)] = true end
  if sepgp_ui and sepgp_ui.reports and sepgp_ui.reports.wanted and sepgp_ui.reports.wanted:IsShown() then
    sepgp_ui.reports.wanted:Refresh()
  end
end

-- officers: ask the raid to send their lists again
function W:Ask()
  if GetNumRaidMembers() == 0 then return end
  self.raid = {}
  sepgp:addonMessage("WISHQ;0", "RAID")
  self:Share(GetRealZoneText())
end

-- { {id=, name=, gp=, prio=, who={names}} } for the zone, most wanted first
function W:Wanted(zone)
  local set = sepgp_prices.ZoneItems and sepgp_prices:ZoneItems(zone) or {}
  local inRaid = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then inRaid[n] = true end
  end
  local by = {}
  for name, ids in pairs(self.raid) do
    if inRaid[name] then
      for id in pairs(ids) do
        if set[id] then
          by[id] = by[id] or {}
          table.insert(by[id], name)
        end
      end
    end
  end
  local out = {}
  for id, who in pairs(by) do
    table.sort(who)
    table.insert(out, { id = id, name = self:Name(id), gp = sepgp_prices:GetPrice(id, sepgp_progress),
      prio = sepgp_itemInfo and sepgp_itemInfo:Note(id), who = who })
  end
  table.sort(out, function(a, b)
    if table.getn(a.who) ~= table.getn(b.who) then return table.getn(a.who) > table.getn(b.who) end
    return a.name < b.name
  end)
  return out
end

-- entering a raid zone: share, and tell the raider what they can hope for
local zf = CreateFrame("Frame")
zf:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zf:RegisterEvent("RAID_ROSTER_UPDATE")
zf:SetScript("OnEvent", function()
  local zone = GetRealZoneText and GetRealZoneText() or ""
  if GetNumRaidMembers() == 0 then W.sharedZone = nil return end
  if not (sepgp_prices.ZoneItems and sepgp_prices:ZoneItems(zone)) then return end
  if W.sharedZone == zone then return end
  W.sharedZone = zone
  local ids = W:Share(zone)
  if ids and table.getn(ids) > 0 then
    local names = {}
    for _, id in ipairs(ids) do table.insert(names, W:Name(id)) end
    say(string.format("From your wishlist, %d can drop in %s: %s", table.getn(ids), zone, table.concat(names, ", ")))
  end
end)

-- GLOBALS: sepgp, sepgp_wishlist, sepgp_wishMod, sepgp_prices, sepgp_ui
