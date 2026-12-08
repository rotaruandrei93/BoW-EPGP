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

-- GLOBALS: sepgp, sepgp_wishlist, sepgp_wishMod, sepgp_prices, sepgp_ui
