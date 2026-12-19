-- raidprep.lua
-- Officers: "Check raid" before a pull, like RABuffs / ConsumeWatch. Per
-- raider: flask, elixirs, food, and resistances (Fire, Nature, Frost,
-- Shadow). World buffs are left out: they don't work in raids on Turtle WoW.
--   * every raider running BoW-EPGP answers for themselves: their buffs and
--     their resistances (only your own client knows your resistances)
--   * for raiders without the addon, the officer's client reads their buffs
--     (the resistances then show "?")
--   * the officer can give a little EP to those who came prepared: a flask
--     or an elixir, and food. Off until an amount is typed in.
-- WoW 1.12 / Lua 5.0 compatible.

local PREP = {}
sepgp_prep = PREP
PREP.PREFIX = "BoWPrep"
PREP.rows = {}

local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp._isAdmin and sepgp._isAdmin() end
local function me() return UnitName("player") end

-- buff names, as their tooltips show them
local FLASKS = { ["Flask of the Titans"] = 1, ["Distilled Wisdom"] = 1, ["Supreme Power"] = 1,
  ["Chromatic Resistance"] = 1, ["Petrification"] = 1 }
local ELIXIRS = { ["Elixir of the Mongoose"] = 1, ["Elixir of the Giants"] = 1, ["Greater Agility"] = 1,
  ["Greater Arcane Elixir"] = 1, ["Arcane Elixir"] = 1, ["Shadow Power"] = 1, ["Greater Firepower"] = 1,
  ["Fire Power"] = 1, ["Frost Power"] = 1, ["Greater Armor"] = 1, ["Health II"] = 1, ["Mana Regeneration"] = 1,
  ["Spirit of Zanza"] = 1, ["Swiftness of Zanza"] = 1, ["Sheen of Zanza"] = 1, ["Winterfall Firewater"] = 1,
  ["Juju Power"] = 1, ["Juju Might"] = 1, ["Rage of Ages"] = 1, ["Strike of the Scorpok"] = 1,
  ["Infallible Mind"] = 1, ["Spiritual Domination"] = 1, ["Elixir of Fortitude"] = 1, ["Regeneration"] = 1,
  ["Greater Intellect"] = 1, ["Elixir of Brute Force"] = 1, ["Dreamshard Elixir"] = 1, ["Dreamtonic"] = 1,
  ["Greater Nature Power"] = 1 }
local FOOD = { ["Well Fed"] = 1, ["Increased Stamina"] = 1, ["Increased Agility"] = 1, ["Increased Intellect"] = 1,
  ["Increased Spirit"] = 1, ["Blessed Sunfruit"] = 1, ["Gordok Green Grog"] = 1, ["Rumsey Rum Black Label"] = 1,
  ["Rumsey Rum Dark"] = 1, ["Medivh's Merlot"] = 1, ["Medivh's Merlot Blue"] = 1, ["Strength"] = 1 }

-- what a buff is: "flask", "elixir", "food" or nil
function PREP.kind(name)
  if not name then return end
  if FLASKS[name] then return "flask" end
  if FOOD[name] then return "food" end
  if ELIXIRS[name] or string.find(name, "^Concoction of") or string.find(name, "^Juju ") or string.find(name, "Zanza$") then
    return "elixir"
  end
end

-- the resistances shown, in the game's order (UnitResistance school)
PREP.RES = { { key = "fire", label = "Fire", school = 2 }, { key = "nature", label = "Nature", school = 3 },
  { key = "frost", label = "Frost", school = 4 }, { key = "shadow", label = "Shadow", school = 5 } }
-- which resistance a raid wants (its column is marked)
PREP.ZONE_RES = { ["Molten Core"] = "fire", ["Blackwing Lair"] = "fire", ["Onyxia's Lair"] = "fire",
  ["Naxxramas"] = "frost", ["Ahn'Qiraj"] = "nature", ["Temple of Ahn'Qiraj"] = "nature" }

-- a unit's buff names, read from a hidden tooltip
local tip
function PREP.buffNames(unit)
  local out = {}
  if not tip then tip = CreateFrame("GameTooltip", "BoWEPGPPrepTip", nil, "GameTooltipTemplate") end
  if not (tip.SetOwner and tip.SetUnitBuff) then return out end
  for i = 1, 32 do
    if not UnitBuff(unit, i) then break end
    tip:SetOwner(WorldFrame, "ANCHOR_NONE")
    tip:ClearLines()
    tip:SetUnitBuff(unit, i)
    local fs = getglobal("BoWEPGPPrepTipTextLeft1")
    local t = fs and fs.GetText and fs:GetText()
    if t then table.insert(out, t) end
  end
  return out
end

-- sort buff names into flask / elixirs / food
function PREP.classify(names)
  local r = { elixirs = {} }
  for _, n in ipairs(names or {}) do
    local k = PREP.kind(n)
    if k == "flask" then r.flask = n
    elseif k == "food" then r.food = n
    elseif k == "elixir" then table.insert(r.elixirs, n) end
  end
  return r
end

function PREP.prepared(r)
  return r and (r.flask or table.getn(r.elixirs or {}) > 0) and r.food and true or false
end

local function clean(s) return (string.gsub(s or "", "[;/,]", "")) end

-- my answer: "A;<id>;flask;elixir/elixir;food;fire,nature,frost,shadow"
function PREP:Answer(id)
  local r = PREP.classify(PREP.buffNames("player"))
  local el = {}
  for _, n in ipairs(r.elixirs) do table.insert(el, clean(n)) end
  local res = {}
  for _, x in ipairs(PREP.RES) do
    local _, total = UnitResistance("player", x.school)
    table.insert(res, tostring(math.floor(tonumber(total) or 0)))
  end
  return string.format("A;%s;%s;%s;%s;%s", id, clean(r.flask), table.concat(el, "/"), clean(r.food), table.concat(res, ","))
end

function PREP.parse(msg)
  local _, _, id, flask, el, food, res = string.find(msg or "", "^A;([^;]*);([^;]*);([^;]*);([^;]*);([^;]*)$")
  if not id then return end
  local r = { id = id, elixirs = {}, res = {}, src = "addon" }
  if flask ~= "" then r.flask = flask end
  if food ~= "" then r.food = food end
  for n in string.gfind(el, "[^/]+") do table.insert(r.elixirs, n) end
  local i = 0
  for v in string.gfind(res, "[^,]+") do
    i = i + 1
    if PREP.RES[i] then r.res[PREP.RES[i].key] = tonumber(v) end
  end
  return r
end

-- the officer's "Check raid"
function PREP:Check()
  if not admin() then return nil, "Only officers can check the raid." end
  local n = GetNumRaidMembers() or 0
  if n == 0 then return nil, "You're not in a raid." end
  self.id = tostring(math.floor(GetTime() * 10))
  self.rows, self.order = {}, {}
  for i = 1, n do
    local name, _, _, _, class, _, _, online = GetRaidRosterInfo(i)
    if name then
      -- read from here first; an addon answer replaces it
      local r = PREP.classify(PREP.buffNames("raid" .. i))
      r.class, r.online, r.src, r.res = class, online, "scan", {}
      if name == me() then
        r = PREP.parse(self:Answer(self.id))
        r.class, r.online = class, online
      end
      self.rows[name] = r
      table.insert(self.order, name)
    end
  end
  SendAddonMessage(self.PREFIX, "Q;" .. self.id, "RAID")
  self.at = time()
  if self.onChange then self.onChange() end
  return true
end

function PREP:OnAddon(prefix, msg, sender)
  if prefix ~= self.PREFIX or not msg then return end
  local _, _, qid = string.find(msg, "^Q;(.+)$")
  if qid then
    if sender ~= me() then SendAddonMessage(self.PREFIX, self:Answer(qid), "RAID") end
    return
  end
  local r = PREP.parse(msg)
  if r and self.id and r.id == self.id and self.rows[sender] then
    local old = self.rows[sender]
    r.class, r.online = old.class, old.online
    self.rows[sender] = r
    if self.onChange then self.onChange() end
  end
end

-- who's missing what, for raid chat
function PREP:Missing()
  local noFlask, noFood = {}, {}
  for _, name in ipairs(self.order or {}) do
    local r = self.rows[name]
    if r and r.online then
      if not (r.flask or table.getn(r.elixirs or {}) > 0) then table.insert(noFlask, name) end
      if not r.food then table.insert(noFood, name) end
    end
  end
  return noFlask, noFood
end

function PREP:Announce()
  local noFlask, noFood = self:Missing()
  if table.getn(noFlask) == 0 and table.getn(noFood) == 0 then
    SendChatMessage("Consumables check: everyone is ready.", "RAID")
    return
  end
  local function line(label, list)
    if table.getn(list) == 0 then return end
    local s = label .. table.concat(list, ", ")
    if string.len(s) > 250 then s = string.sub(s, 1, 247) .. "..." end
    SendChatMessage(s, "RAID")
  end
  line("No flask or elixir: ", noFlask)
  line("No food buff: ", noFood)
end

-- EP for those who came prepared
function PREP:Reward(ep)
  ep = tonumber(ep)
  if not admin() then return nil, "Only officers can give EP." end
  if not ep or ep <= 0 then return nil, "Type how much EP first." end
  local got = {}
  for _, name in ipairs(self.order or {}) do
    if PREP.prepared(self.rows[name]) then table.insert(got, name) end
  end
  if table.getn(got) == 0 then return nil, "Nobody is fully prepared yet." end
  if sepgp.historyBegin then sepgp:historyBegin("EP", "Came prepared") end
  for _, name in ipairs(got) do sepgp:givename_ep(name, ep, "Came prepared") end
  if sepgp.historyEnd then sepgp:historyEnd() end
  local s = string.format("%d EP for coming prepared: %s", ep, table.concat(got, ", "))
  if string.len(s) > 250 then s = string.sub(s, 1, 247) .. "..." end
  SendChatMessage(s, "RAID")
  return got
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function() PREP:OnAddon(arg1, arg2, arg4) end)

---------------------------------------------------------------------------
-- The page (Officer > Raid prep)
---------------------------------------------------------------------------
local UI = sepgp_ui
if not (UI and UI.kit and UI.builders) then return end
local K = UI.kit
local text, button, list, editbox = K.text, K.button, K.list, K.editbox
local W = K.W

local GREEN, ORANGE, GREY = "|cff7bd88f", "|cffff9a4a", "|cff808080"

function UI.builders.raidprep(p)
  -- the head: Raid Night, Before (this) / After; how ready the raid is.
  -- The bar: Check Raid, Tell the Raid, the resistance needed; groups in "..."
  local head = K.pairHead(p, "Spell_Nature_TimeStop", "Raid Night", { { "raidprep", "Before" }, { "raidnight", "After" } }, "raidprep")
  local status = { SetText = function(_, t) head:Set(nil, t) end }
  local bar = K.bar(p)
  local check = K.primary(bar, "Check Raid", function(this)
    local okC, err = PREP:Check()
    if not okC then say(err) else this:Flash() end
    p:Refresh()
  end)
  check:SetHeight(22)
  local announce = button(bar, "Tell the Raid", function() PREP:Announce() end)
  announce.gap = 6
  -- the mark resistance: type what the boss needs, lower shows orange
  local needL = text(bar, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  needL.kitLabel, needL.gap = true, 18
  local need = editbox(bar, 46, function() p:Refresh() end)
  need:SetNumeric(true)
  need.gap = 6
  bar:Set({ check, announce, needL, need })
  local function groups(how, undo)
    local okS, err
    if undo then okS, err = sepgp_invite:UndoCthun() else okS, err = sepgp_invite:SortGroups(how) end
    if not okS and err then say(err) end
  end
  bar:Actions(function()
    return { { text = "Sort Groups", func = function() groups() end },
      -- C'Thun: every group alike, one group per spot around the room
      { text = "C'Thun Groups", func = function() groups("cthun") end },
      -- after C'Thun: the groups back as they were, the marks off
      { text = "Undo C'Thun", func = function() groups(nil, true) end } }
  end)
  local sortB = { click = function() groups() end }
  p.cthunB = { click = function() groups("cthun") end }
  p.undoCthunB = { click = function() groups(nil, true) end }
  p.bar = bar

  -- (the page is W - 28 wide: 8 between columns)
  local cols = { { title = "Name", width = 100 }, { title = "Flask", width = 120 }, { title = "Elixirs", width = 150 },
    { title = "Food", width = 92 } }
  for _, x in ipairs(PREP.RES) do table.insert(cols, { title = x.label, width = 38, justify = "RIGHT" }) end
  table.insert(cols, { title = "Ready", width = 36, justify = "RIGHT" })
  local L = list(p, cols, 18)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -78)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 34)
  L.onEnter = function(row, item)
    local r = item.r
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:AddLine(item.name, 1, 0.82, 0)
    for _, n in ipairs(r.elixirs or {}) do GameTooltip:AddLine(n, 0.9, 0.9, 0.9) end
    if r.src ~= "addon" then GameTooltip:AddLine("No BoW-EPGP: buffs read from here, resistances unknown.", 0.6, 0.6, 0.6, 1) end
    GameTooltip:Show()
  end

  -- EP for coming prepared (off until an amount is typed): the strip
  local strip = K.strip(p)
  local epL = text(strip, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  epL:SetText("EP Each")
  local ep = editbox(strip, 46, function() p:Refresh() end)
  ep:SetNumeric(true)
  local give = K.primary(strip, "Give EP to the Prepared", function(this)
    local got, err = PREP:Reward(ep:GetText())
    if not got then say(err) else this:Flash() end
  end)
  strip:Set({ epL, ep }, { give })
  strip:Say("Prepared = a flask or an elixir, and food (world buffs don't count in raids).")
  p.check, p.announce, p.sortB, p.need, p.list, p.ep, p.give = check, announce, sortB, need, L, ep, give
  PREP.onChange = function() if p:IsShown() then p:Refresh() end end

  function p:Refresh()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local mark = PREP.ZONE_RES[zone] or "fire"
    local markLabel
    for i, x in ipairs(PREP.RES) do
      local h = L.headers and L.headers[4 + i]
      if x.key == mark then markLabel = x.label end
      if h and h.text then
        if x.key == mark then local ac = sepgp_ui:Accent() h.text:SetTextColor(ac[1], ac[2], ac[3]) else h.text:SetTextColor(1, 0.72, 0.3) end
      end
    end
    needL:SetText(markLabel .. " needed")
    local needN = tonumber(need:GetText() or "")
    local data, ready, answered = {}, 0, 0
    for _, name in ipairs(PREP.order or {}) do
      local r = PREP.rows[name]
      local isReady = PREP.prepared(r)
      if isReady then ready = ready + 1 end
      if r.src == "addon" then answered = answered + 1 end
      local cells = { K.classText(name, r.class),
        r.flask and (GREEN .. r.flask .. "|r") or (ORANGE .. "none|r"),
        table.getn(r.elixirs) > 0 and (GREEN .. table.concat(r.elixirs, ", ") .. "|r") or (r.flask and (GREY .. "-|r") or (ORANGE .. "none|r")),
        r.food and (GREEN .. r.food .. "|r") or (ORANGE .. "none|r") }
      for _, x in ipairs(PREP.RES) do
        local v = r.res and r.res[x.key]
        local c = ""
        if not v then c = GREY .. "?|r"
        elseif x.key == mark and needN and v < needN then c = ORANGE .. v .. "|r"
        elseif x.key == mark and needN then c = GREEN .. v .. "|r"
        else c = tostring(v) end
        table.insert(cells, c)
      end
      table.insert(cells, isReady and (GREEN .. "yes|r") or (ORANGE .. "no|r"))
      table.insert(data, { name = name, r = r, cells = cells, alpha = r.online and 1 or 0.45 })
    end
    L:SetData(data)
    local n = table.getn(PREP.order or {})
    if n == 0 then
      status:SetText("Click Check Raid before a pull.")
    else
      status:SetText(string.format("%d of %d ready · %d with BoW-EPGP · checked %s", ready, n, answered,
        K.ago(PREP.at or time())))
    end
    local epN = tonumber(ep:GetText() or "")
    give:SetEnabledState(epN and epN > 0 and n > 0)
    give:SetLabel(ready > 0 and string.format("Give EP to the %d Prepared", ready) or "Give EP to the Prepared")
    bar:Place() strip:Place()
  end
end
