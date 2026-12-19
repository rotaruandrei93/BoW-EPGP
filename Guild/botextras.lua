-- botextras.lua
-- Two more things the guild's bot (WrynnPost) does, asked from the addon
-- over the guild addon channel (prefix "RaidCal", raidcal.lua) instead of
-- a whisper or a "?command":
--
--   * the auction-house price: RPRICE::{q="<name>"} or {i=<item id>} ->
--     PRICE::{player, q, r={{i,n},...} (the items a name matches),
--             i, n, a=<30-day average, copper>, lo, hi (lowest and highest
--             day), d=<days with data> [, none=1] [, off=1]}
--   * the realm census: RCENSUS::{} or {s=1} (start a new scan) ->
--     CENSUS::{player, t=<scan time>, d=<seconds>, q=<queries>, ap=<1:
--              partly counted>, sc=<1: scanning>, msg, c="race:class:level:count,..."}
--
-- Answers go to the whole guild, so every copy of the addon keeps the
-- prices and the census it hears, whoever asked. Only the bot's messages
-- count (raidcal.lua checks). The pages are in marketui.lua.
-- WoW 1.12 / Lua 5.0 compatible.

local BX = {}
sepgp_botextras = BX

BX.KEEP_PRICES = 400     -- prices kept (the oldest go first)
BX.PRICE_GAP = 1.2       -- seconds between two asks (the bot takes one a second)
BX.CENSUS_GAP = 4

-- the server's race and class numbers (the bot's census sends these)
BX.RACES = { [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Night Elf", [5] = "Undead", [6] = "Tauren",
  [7] = "Gnome", [8] = "Troll", [9] = "Goblin", [10] = "High Elf" }
BX.ALLIANCE = { [1] = true, [3] = true, [4] = true, [7] = true, [10] = true }
BX.CLASSES = { [1] = "Warrior", [2] = "Paladin", [3] = "Hunter", [4] = "Rogue", [5] = "Priest", [7] = "Shaman",
  [8] = "Mage", [9] = "Warlock", [11] = "Druid" }

local function me() return UnitName("player") end
local function now() return GetTime and GetTime() or 0 end

function BX:DB()
  if type(sepgp_market_db) ~= "table" then sepgp_market_db = {} end
  local d = sepgp_market_db
  if type(d.prices) ~= "table" then d.prices = {} end
  return d
end

local function changed(page)
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown(page) then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- Prices
---------------------------------------------------------------------------
-- copper as "12g 30s 5c" (no part that is zero, but always one)
function BX.money(c)
  c = math.floor((tonumber(c) or 0) + 0.5)
  local g, s, k = math.floor(c / 10000), math.floor(math.mod(c, 10000) / 100), math.mod(c, 100)
  local out = {}
  if g > 0 then table.insert(out, "|cffffd100" .. g .. "g|r") end
  if s > 0 then table.insert(out, "|cffc7c7cf" .. s .. "s|r") end
  if k > 0 or table.getn(out) == 0 then table.insert(out, "|cffeda55f" .. k .. "c|r") end
  return table.concat(out, " ")
end

-- an item id from a link ("|Hitem:12345:...") or from the number alone
function BX.itemId(s)
  if type(s) == "number" then return s end
  s = s or ""
  local _, _, id = string.find(s, "item:(%d+)")
  if id then return tonumber(id) end
  local _, _, n = string.find(s, "^%s*(%d+)%s*$")
  return n and tonumber(n)
end

-- the name in a link, or the text with the spaces trimmed
function BX.itemName(s)
  local _, _, n = string.find(s or "", "|h%[(.-)%]|h")
  if n then return n end
  return (string.gsub(s or "", "^%s*(.-)%s*$", "%1"))
end

-- ask the bot: a name (or part of one), an item link or an item id
function BX:AskPrice(what)
  local RC = sepgp_raidcal
  if not RC then return nil, "The calendar part of the addon isn't loaded." end
  if not RC:DB().bot then return nil, "WrynnPost hasn't been seen yet: open the Calendar once, or wait for it to log in." end
  local id = self.itemId(what)
  local name = self.itemName(what)
  if not id and string.len(name) < 2 then return nil, "Type at least two letters of the item's name." end
  if self.priceAt and now() - self.priceAt < self.PRICE_GAP then return nil, "One moment..." end
  self.priceAt = now()
  -- (a name the bot is asked about: the answer is ours to show)
  self.waiting = { q = id and "" or name, i = id, at = now(), shown = what }
  local ok
  if id then ok = RC:Send("RPRICE", { i = id, q = name }) else ok = RC:Send("RPRICE", { q = name }) end
  if not ok then self.waiting = nil return nil, "Couldn't send: are you in a guild?" end
  changed("market")
  return true
end

-- is an answer still to come? (it takes the bot a second or two)
function BX:Waiting()
  if self.waiting and now() - self.waiting.at > 15 then
    self.waiting.lost = true
  end
  return self.waiting
end

-- a price we know: { i, n, a, lo, hi, d, at (when the bot sent it), none }
function BX:Price(id)
  return id and self:DB().prices[id]
end

-- prices we know, newest first
function BX:Prices()
  local out = {}
  for _, p in pairs(self:DB().prices) do table.insert(out, p) end
  -- (two in the same second: the one heard last first)
  table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return (a.seq or 0) > (b.seq or 0) end)
  return out
end

function BX:KeepPrice(p)
  local d = self:DB()
  d.seq = (d.seq or 0) + 1
  p.seq = d.seq
  d.prices[p.i] = p
  -- the oldest go once there are too many
  local all = self:Prices()
  for k = self.KEEP_PRICES + 1, table.getn(all) do d.prices[all[k].i] = nil end
end

function BX:OnPrice(data)
  local mine = data.player == me()
  local id = tonumber(data.i)
  self:Learn(data.n)
  if type(data.r) == "table" then
    for _, r in ipairs(data.r) do if type(r) == "table" then self:Learn(r.n) end end
  end
  if id then
    self:KeepPrice({ i = id, n = data.n or ("Item " .. id), a = tonumber(data.a), lo = tonumber(data.lo),
      hi = tonumber(data.hi), d = tonumber(data.d), none = data.none and true or nil, at = time() })
  end
  if mine and self.waiting then
    local w = self.waiting
    -- our answer: the name we asked, or the item we asked
    if (w.i and w.i == id) or (not w.i and string.lower(data.q or "") == string.lower(w.q or "")) or data.off then
      self.waiting = nil
      self.last = { q = data.q, off = data.off and true or nil, i = id, matches = {} }
      if type(data.r) == "table" then
        for _, r in ipairs(data.r) do
          if type(r) == "table" and tonumber(r.i) then table.insert(self.last.matches, { i = tonumber(r.i), n = r.n or "" }) end
        end
      end
      -- (asked by id: the item is the one match)
      if w.i and id and table.getn(self.last.matches) == 0 then table.insert(self.last.matches, { i = id, n = data.n or "" }) end
    end
  end
  changed("market")
end

---------------------------------------------------------------------------
-- Name completion (the search box): names the addon already knows
---------------------------------------------------------------------------
-- often looked up on the auction house: raid consumables and materials
BX.COMMON = { "Flask of the Titans", "Flask of Supreme Power", "Flask of Distilled Wisdom", "Flask of Chromatic Resistance",
  "Elixir of the Mongoose", "Elixir of Giants", "Elixir of Greater Agility", "Elixir of Fortitude", "Elixir of Superior Defense",
  "Elixir of Shadow Power", "Elixir of Greater Firepower", "Elixir of Frost Power", "Elixir of the Sages", "Elixir of Brute Force",
  "Greater Arcane Elixir", "Mageblood Potion", "Major Mana Potion", "Major Healing Potion", "Superior Mana Potion",
  "Greater Fire Protection Potion", "Greater Nature Protection Potion", "Greater Shadow Protection Potion",
  "Greater Frost Protection Potion", "Greater Arcane Protection Potion", "Free Action Potion", "Limited Invulnerability Potion",
  "Mighty Rage Potion", "Great Rage Potion", "Restorative Potion", "Swiftness Potion", "Invisibility Potion",
  "Juju Power", "Juju Might", "Juju Flurry", "Juju Guile", "Juju Ember", "Juju Chill", "Winterfall Firewater",
  "Ground Scorpok Assay", "R.O.I.D.S.", "Lung Juice Cocktail", "Cerebral Cortex Compound", "Gizzard Gum",
  "Dark Rune", "Demonic Rune", "Thistle Tea", "Goblin Sapper Charge", "Dense Dynamite", "Thorium Grenade",
  "Smoked Desert Dumplings", "Grilled Squid", "Nightfin Soup", "Dirge's Kickin' Chimaerok Chops", "Runn Tum Tuber Surprise",
  "Monster Omelet", "Tender Wolf Steak", "Danonzo's Tel'Abim Surprise", "Le Fishe Au Chocolat",
  "Elemental Sharpening Stone", "Dense Sharpening Stone", "Dense Weightstone", "Brilliant Wizard Oil", "Brilliant Mana Oil",
  "Wizard Oil", "Lesser Mana Oil", "Shadow Oil", "Frost Oil", "Instant Poison VI", "Deadly Poison V", "Crippling Poison II",
  "Arcanite Bar", "Thorium Bar", "Enchanted Thorium Bar", "Truesilver Bar", "Mithril Bar", "Dark Iron Bar", "Thorium Ore",
  "Arcane Crystal", "Elemental Fire", "Essence of Fire", "Essence of Earth", "Essence of Water", "Essence of Air",
  "Essence of Undeath", "Living Essence", "Heart of Fire", "Core of Earth", "Globe of Water", "Breath of Wind",
  "Righteous Orb", "Large Brilliant Shard", "Small Brilliant Shard", "Illusion Dust", "Greater Eternal Essence",
  "Lesser Eternal Essence", "Dream Dust", "Nexus Crystal", "Black Lotus", "Dreamfoil", "Mountain Silversage",
  "Plaguebloom", "Icecap", "Golden Sansam", "Gromsblood", "Sungrass", "Ghost Mushroom", "Blindweed", "Arthas' Tears",
  "Felcloth", "Mooncloth", "Runecloth", "Bolt of Runecloth", "Silk Cloth", "Mageweave Cloth", "Linen Cloth", "Wool Cloth",
  "Rugged Leather", "Devilsaur Leather", "Enchanted Leather", "Cured Rugged Hide", "Core Leather", "Black Dragonscale",
  "Red Dragonscale", "Green Dragonscale", "Blue Dragonscale", "Heavy Scorpid Scale", "Scorpid Scale", "Ironweb Spider Silk",
  "Fiery Core", "Lava Core", "Blood of the Mountain", "Star Ruby", "Huge Emerald", "Azerothian Diamond", "Blue Sapphire",
  "Large Opal", "Black Diamond", "Pristine Black Diamond", "Hourglass Sand", "Larval Acid", "Stonescale Eel", "Stonescale Oil" }

-- every name we know, once: lowered -> name (built when first asked, then
-- grows with each name heard)
function BX:Names()
  if self.names then return self.names end
  local out = {}
  local function add(n)
    if type(n) == "string" and n ~= "" then
      local l = string.lower(n)
      if not out[l] then out[l] = n end
    end
  end
  for _, n in ipairs(self.COMMON) do add(n) end
  for _, p in pairs(self:DB().prices) do add(p.n) end
  for _, n in pairs(self:DB().names or {}) do add(n) end
  if type(sepgp_itemcache) == "table" then
    for _, c in pairs(sepgp_itemcache) do if type(c) == "table" then add(c[1]) end end
  end
  if sepgp_prices and sepgp_prices.Names then
    for _, n in ipairs(sepgp_prices:Names()) do add(n) end
  end
  self.names = out
  return out
end

-- a name heard from the bot: completion knows it from now on (kept)
function BX:Learn(n)
  if type(n) ~= "string" or n == "" or string.find(n, "^Item %d+$") then return end
  local d = self:DB()
  if type(d.names) ~= "table" then d.names = {} end
  local l = string.lower(n)
  if not d.names[l] then
    d.names[l] = n
    d.nNames = (d.nNames or 0) + 1
    -- (a cap: a few thousand names is plenty)
    if d.nNames > 3000 then d.names, d.nNames = { [l] = n }, 1 end
  end
  if self.names and not self.names[l] then self.names[l] = n end
end

-- the full name that starts with `typed` (3 letters or more, any case): the
-- shortest such name, then the first in order; nil when there's none
function BX:Complete(typed)
  typed = typed or ""
  if string.len(typed) < 3 or string.find(typed, "|") then return nil end
  local t = string.lower(typed)
  local n = string.len(t)
  local best
  for l, name in pairs(self:Names()) do
    if string.len(l) > n and string.sub(l, 1, n) == t then
      if not best or string.len(name) < string.len(best) or (string.len(name) == string.len(best) and name < best) then
        best = name
      end
    end
  end
  return best
end

---------------------------------------------------------------------------
-- Census
---------------------------------------------------------------------------
function BX:AskCensus(scan)
  local RC = sepgp_raidcal
  if not RC then return nil, "The calendar part of the addon isn't loaded." end
  if not RC:DB().bot then return nil, "WrynnPost hasn't been seen yet: open the Calendar once, or wait for it to log in." end
  if self.censusAt and now() - self.censusAt < self.CENSUS_GAP then return nil, "One moment..." end
  self.censusAt = now()
  self.censusAsked = { at = now(), scan = scan and true or nil }
  local ok = RC:Send("RCENSUS", scan and { s = 1 } or {})
  if not ok then self.censusAsked = nil return nil, "Couldn't send: are you in a guild?" end
  changed("census")
  return true
end

-- the census we have: { t, d, q, ap, cells = { {race, class, level, n} }, total, alliance, horde }
-- a pair the realm can't have: Paladins are Alliance only, Shamans Horde only
-- (a /who answer now and then gives one; it is left out of every count)
function BX.impossible(race, class)
  if class == 2 then return not BX.ALLIANCE[race] end
  if class == 7 then return BX.ALLIANCE[race] and true or false end
  return false
end

function BX:Census()
  local c = self:DB().census
  -- (a census kept before 5.8.10 is cleaned once)
  if c and c.cells and not c.clean then
    local cells, total, al, ho = {}, 0, 0, 0
    for _, cell in ipairs(c.cells) do
      if not BX.impossible(cell[1], cell[2]) then
        table.insert(cells, cell)
        total = total + cell[4]
        if BX.ALLIANCE[cell[1]] then al = al + cell[4] else ho = ho + cell[4] end
      end
    end
    c.cells, c.total, c.alliance, c.horde, c.clean = cells, total, al, ho, true
  end
  return c
end

-- read "race:class:level:count,..." into cells and totals
function BX.readCells(s)
  local cells, total, al, ho = {}, 0, 0, 0
  for r, c, l, n in string.gfind(s or "", "(%d+):(%d+):(%d+):(%d+)") do
    r, c, l, n = tonumber(r), tonumber(c), tonumber(l), tonumber(n)
    if not BX.impossible(r, c) then
      table.insert(cells, { r, c, l, n })
      total = total + n
      if BX.ALLIANCE[r] then al = al + n else ho = ho + n end
    end
  end
  return cells, total, al, ho
end

function BX:OnCensus(data)
  local d = self:DB()
  if tonumber(data.t) and data.c then
    local cells, total, al, ho = self.readCells(data.c)
    -- (an older scan than the one we have isn't kept)
    if not d.census or tonumber(data.t) >= (d.census.t or 0) then
      d.census = { t = tonumber(data.t), d = tonumber(data.d), q = tonumber(data.q), ap = tonumber(data.ap) == 1 or nil,
        cells = cells, total = total, alliance = al, horde = ho, heard = time(), clean = true }
    end
  end
  self.scanning = tonumber(data.sc) == 1 or nil
  self.scanningSeen = now()
  if data.player == me() then
    self.censusAsked = nil
    self.note = (data.msg and data.msg ~= "") and data.msg or nil
  end
  changed("census")
end

-- counts by one part of the cells: by = 1 race, 2 class, 3 level; filter(cell) picks cells
-- -> { [key] = { all, alliance, horde } }
function BX:Count(by, filter)
  local c = self:Census()
  local out = {}
  for _, cell in ipairs(c and c.cells or {}) do
    if not filter or filter(cell) then
      local k = cell[by]
      local o = out[k]
      if not o then o = { all = 0, alliance = 0, horde = 0 } out[k] = o end
      o.all = o.all + cell[4]
      if BX.ALLIANCE[cell[1]] then o.alliance = o.alliance + cell[4] else o.horde = o.horde + cell[4] end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- From the bot (raidcal.lua checked it is the bot)
---------------------------------------------------------------------------
function BX:OnBot(cmd, data)
  if type(data) ~= "table" then return end
  if cmd == "PRICE" then self:OnPrice(data)
  elseif cmd == "CENSUS" then self:OnCensus(data) end
end

-- GLOBALS: sepgp_botextras, sepgp_market_db, sepgp_raidcal, sepgp_ui, sepgp_itemcache, sepgp_prices
