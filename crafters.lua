-- crafters.lua
-- Who in the guild can make what. Opening a profession window reads its
-- recipes; each character's list goes round the guild, and everyone keeps
-- the lot, so a crafter shows while offline. Item tooltips say who can make
-- the item (a recipe's tooltip: who knows it already). "?prof <item>" in
-- guild chat gets one answer from someone with BoW-EPGP.
--
-- Recipes are "i:<item id>" (what it makes) or "s:<spell id>" (enchants and
-- such, with no item), with the profession they belong to.
--
-- Messages (prefix "BoWCR", GUILD), each under 250 characters:
--   D;<char>;<t>;<i>;<n>;<part>   a character's recipes, as of t (in parts)
--   L;<char>:<t>,...              at login: whose lists I have (in parts)
--   R;<char>                      forget a character (officers, or itself)
-- A list: "Prof=key,key;Prof=key^s:123=Enchant name^..." (names only for
-- spells: an item's name comes from the game).
-- WoW 1.12 / Lua 5.0 compatible.

local CR = {}
sepgp_crafters = CR
CR.PREFIX = "BoWCR"
local PART = 200
local MAX_ANSWER = 20

local function me() return UnitName("player") end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false end

function CR:DB()
  if type(sepgp_craft_db) ~= "table" then sepgp_craft_db = {} end
  local d = sepgp_craft_db
  d.chars = d.chars or {}     -- [char] = { t = scan time, recipes = { [key] = profession } }
  d.names = d.names or {}     -- [key] = name (spells; items as seen)
  d.mine = d.mine or {}       -- [char] = true: characters of this account
  d.read = d.read or {}       -- [my char] = { [profession] = its rank when last read }
  d.forgot = d.forgot or {}   -- [char] = when an officer removed it (an older copy doesn't bring it back)
  return d
end

---------------------------------------------------------------------------
-- Keys and names
---------------------------------------------------------------------------
function CR.keyOf(link)
  local _, _, kind, id = string.find(link or "", "|H(%a+):(%d+)")
  if not kind then _, _, kind, id = string.find(link or "", "^(%a+):(%d+)") end
  if not kind then return nil end
  kind = string.lower(kind)
  if kind == "item" or kind == "i" then return "i:" .. id end
  if kind == "spell" or kind == "enchant" or kind == "s" or kind == "e" then return "s:" .. id end
end

-- a recipe the window gives no link for (Turtle WoW's own recipes can come
-- without one): a key made from its name, in the spells' range far above
-- any real spell, so older versions take it and its name like an enchant's
function CR.nameKey(name)
  if not name or name == "" then return nil end
  local h = 0
  for i = 1, string.len(name) do h = math.mod(h * 31 + string.byte(name, i), 1000000) end
  return "s:" .. (9000000 + h)
end

function CR:Name(key)
  local d = self:DB()
  local _, _, kind, id = string.find(key or "", "^(%a):(%d+)$")
  if kind == "i" then
    local name = sepgp_gbank and sepgp_gbank.Info(id)
    if name then d.names[key] = name return name end
  end
  return d.names[key] or key
end

-- the link for chat and tooltips (items only)
function CR:Link(key)
  local _, _, kind, id = string.find(key or "", "^(%a):(%d+)$")
  if kind ~= "i" then return nil end
  local name, link, q = GetItemInfo and GetItemInfo(tonumber(id))
  if link and string.find(link, "|H") then sepgp_gbank.Info(id) return link end
  local cached
  if not name then name, q, _, cached = sepgp_gbank.Info(id) end
  if not name or cached then sepgp_gbank.Want(id) end
  local _, _, _, hex = GetItemQualityColor and GetItemQualityColor(q or 1)
  return (hex or "|cffffffff") .. "|Hitem:" .. id .. ":0:0:0|h[" .. (name or self:Name(key)) .. "]|h|r"
end

---------------------------------------------------------------------------
-- Reading the profession windows
---------------------------------------------------------------------------
function CR:Scan(isCraft)
  local n, info, itemLink, recipeLink, prof
  if isCraft then
    if not GetNumCrafts then return end
    n, info, itemLink, recipeLink = GetNumCrafts(), GetCraftInfo, GetCraftItemLink, GetCraftRecipeLink
    prof = GetCraftDisplayName and GetCraftDisplayName()
  else
    if not GetNumTradeSkills then return end
    n, info, itemLink, recipeLink = GetNumTradeSkills(), GetTradeSkillInfo, GetTradeSkillItemLink, GetTradeSkillRecipeLink
    prof = GetTradeSkillLine and GetTradeSkillLine()
  end
  if not prof or prof == "" or prof == "UNKNOWN" or (n or 0) == 0 then return end
  local found = {}
  local d = self:DB()
  local rank = self:ReadRank(prof)
  if rank then d.read[me()] = d.read[me()] or {} d.read[me()][prof] = rank end
  -- a category folded, or a filter on (a slot, a kind, "have materials"):
  -- the window lists only some, so nothing is taken away this time
  local partial = false
  for i = 1, n do
    local name, kind, _, expanded = info(i)
    if kind == "header" and not expanded then partial = true end
    if name and kind ~= "header" then
      -- what it makes; an enchant has no item, its recipe link is a spell
      local key = CR.keyOf(itemLink and itemLink(i)) or CR.keyOf(recipeLink and recipeLink(i)) or CR.nameKey(name)
      if key then
        found[key] = true
        if string.sub(key, 1, 1) == "s" or not d.names[key] then d.names[key] = name end
      end
    end
  end
  if next(found) == nil then return end
  local who = me()
  d.mine[who] = true
  local c = d.chars[who] or { recipes = {} }
  local changed = false
  if not isCraft then
    local okF, sub = pcall(function() return GetTradeSkillSubClassFilter and GetTradeSkillSubClassFilter(0) end)
    local okS, slot = pcall(function() return GetTradeSkillInvSlotFilter and GetTradeSkillInvSlotFilter(0) end)
    if (okF and GetTradeSkillSubClassFilter and not sub) or (okS and GetTradeSkillInvSlotFilter and not slot) then partial = true end
  end
  if TradeSkillFrameAvailableFilterCheckButton and TradeSkillFrameAvailableFilterCheckButton.GetChecked
    and TradeSkillFrameAvailableFilterCheckButton:GetChecked() then partial = true end
  -- a whole list replaces what the profession had (a recipe can be unlearned)
  if not partial then
    for key, p in pairs(c.recipes) do
      if p == prof and not found[key] then c.recipes[key] = nil changed = true end
    end
  end
  for key in pairs(found) do
    if c.recipes[key] ~= prof then c.recipes[key] = prof changed = true end
  end
  if changed or not d.chars[who] then
    c.t = time()
    d.chars[who] = c
    self.shareAt = GetTime() + 5
    self.frame:Show()
    self:Changed()
  end
  return changed
end

---------------------------------------------------------------------------
-- Reading them without the player opening them
---------------------------------------------------------------------------
-- The game tells a profession's recipes only while its window is open. So
-- at login each profession whose rank changed since it was last read (or
-- that was never read, or just learned a recipe) is opened out of sight,
-- read and closed, one at a time; never in combat, while casting, dead,
-- shapeshifted, on a flight or with another window of the game open.
-- the skill's name -> the spell that opens its window
CR.OPENS = { Alchemy = "Alchemy", Blacksmithing = "Blacksmithing", Engineering = "Engineering",
  Leatherworking = "Leatherworking", Tailoring = "Tailoring", Enchanting = "Enchanting",
  Cooking = "Cooking", ["First Aid"] = "First Aid", Mining = "Smelting",
  Jewelcrafting = "Jewelcrafting", Survival = "Survival" }

CR.GATHER = { Herbalism = true, Skinning = true, Fishing = true, Lockpicking = true }

-- my professions that have a window: { name, spell, rank, craft }
function CR:MySkills()
  local list = {}
  if not (GetNumSkillLines and GetSkillLineInfo) then return list end
  local section
  for i = 1, GetNumSkillLines() or 0 do
    local name, header, _, rank = GetSkillLineInfo(i)
    if header then section = name
    elseif name and (CR.OPENS[name] or ((section == "Professions" or section == "Secondary Skills")
        and not CR.GATHER[name])) then
      -- (one Turtle WoW added: its window opens with a spell of its name)
      table.insert(list, { name = name, spell = CR.OPENS[name] or name, rank = rank or 0 })
    end
  end
  return list
end

-- where a spell is in the spellbook (nil: not known)
function CR.spellIndex(spell)
  if not GetSpellName then return end
  local i = 1
  while true do
    local name = GetSpellName(i, "spell")
    if not name then return end
    if name == spell then return i end
    i = i + 1
  end
end

function CR:ReadRank(prof)
  for _, s in ipairs(self:MySkills()) do if s.name == prof then return s.rank end end
end

function CR:PlanRead()
  local d = self:DB()
  local seen = d.read[me()] or {}
  local todo = {}
  for _, s in ipairs(self:MySkills()) do
    if seen[s.name] ~= s.rank and CR.spellIndex(s.spell) then table.insert(todo, s) end
  end
  self.readTodo = table.getn(todo) > 0 and todo or nil
  if self.readTodo then self.readAt = GetTime() + 1 self.frame:Show() end
  return todo
end

function CR.busy()
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
  if UnitOnTaxi and UnitOnTaxi("player") then return true end
  if CastingBarFrame and CastingBarFrame:IsVisible() then return true end
  if TradeSkillFrame and TradeSkillFrame:IsVisible() then return true end
  if CraftFrame and CraftFrame:IsVisible() then return true end
  if GetLeftFrame and (GetLeftFrame() or (GetCenterFrame and GetCenterFrame())) then return true end
  if GetNumShapeshiftForms then
    for i = 1, GetNumShapeshiftForms() do
      local _, _, active = GetShapeshiftFormInfo(i)
      if active then return true end
    end
  end
end

-- open the next one (its window is read and closed when it shows)
function CR:ReadNext()
  local s = self.readTodo and self.readTodo[1]
  if not s then self.readTodo, self.reading = nil, nil return end
  if CR.busy() then self.readAt = GetTime() + 15 return end
  table.remove(self.readTodo, 1)
  local i = CR.spellIndex(s.spell)
  if not i then self.readAt = GetTime() + 0.2 return end
  self.reading = { name = s.name, untilT = GetTime() + 3 }
  CastSpell(i, "spell")
  -- the next one, whether this one opened or not
  self.readAt = GetTime() + 4
end

-- the window opened for reading: out of sight, read, closed
function CR:ReadShown(isCraft)
  local win = isCraft and CraftFrame or TradeSkillFrame
  if win then win:SetAlpha(0) end
  -- every category open and no filter, so the whole list is read
  if isCraft then
    if ExpandCraftSkillLine then pcall(ExpandCraftSkillLine, 0) end
  else
    if ExpandTradeSkillSubClass then pcall(ExpandTradeSkillSubClass, 0) end
    if SetTradeSkillSubClassFilter then pcall(SetTradeSkillSubClassFilter, 0, 1, 1) end
    if SetTradeSkillInvSlotFilter then pcall(SetTradeSkillInvSlotFilter, 0, 1, 1) end
  end
  self.closeAt, self.closeCraft = GetTime() + 0.5, isCraft
  self.frame:Show()
end

function CR:ReadClose()
  local isCraft = self.closeCraft
  self.closeAt, self.closeCraft = nil, nil
  self:Scan(isCraft)
  local win = isCraft and CraftFrame or TradeSkillFrame
  if isCraft then if CloseCraft then CloseCraft() end
  elseif CloseTradeSkill then CloseTradeSkill() end
  if win then
    if HideUIPanel then HideUIPanel(win) else win:Hide() end
    win:SetAlpha(1)
  end
  self.reading = nil
  if self.readTodo then self.readAt = GetTime() + 0.5 end
end

---------------------------------------------------------------------------
-- Looking up
---------------------------------------------------------------------------
-- this guild's crafters (others left the guild: kept, but not shown)
function CR:InGuild(name)
  if not (sepgp and sepgp.guildIndex) then return true end
  if self:DB().mine[name] then return true end
  return sepgp:guildIndex(name) ~= nil
end

-- who can make it: { names }, profession
function CR:Who(key)
  local out, prof = {}, nil
  for name, c in pairs(self:DB().chars) do
    if c.recipes and c.recipes[key] and self:InGuild(name) then
      table.insert(out, name)
      prof = c.recipes[key]
    end
  end
  table.sort(out)
  return out, prof
end

-- a recipe item ("Pattern: Robe of the Void") -> the recipe it teaches
local PREFIXES = { "Pattern: ", "Plans: ", "Recipe: ", "Schematic: ", "Formula: ", "Manual: ", "Design: " }
function CR:Teaches(itemName)
  if not itemName then return nil end
  for _, pre in ipairs(PREFIXES) do
    if string.sub(itemName, 1, string.len(pre)) == pre then return string.sub(itemName, string.len(pre) + 1) end
  end
end

-- keys whose name is `name`
function CR:ByName(name)
  local out = {}
  if not name then return out end
  local lname = string.lower(name)
  for _, c in pairs(self:DB().chars) do
    for key in pairs(c.recipes or {}) do
      if not out[key] and string.lower(self:Name(key)) == lname then out[key] = true end
    end
  end
  return out
end

-- every recipe: { {key, name, prof, who = {names}} }, found by text and profession
-- a profession for a recipe saved without one (an old Profesjonell list),
-- from its name; nil when the name doesn't tell
local GUESS = {
  { "^Enchant ", "Enchanting" }, { "^Lesser Wizard Oil", "Enchanting" }, { "Wizard Oil$", "Enchanting" },
  { "Mana Oil$", "Enchanting" }, { "^Transmute", "Alchemy" }, { "^Elixir ", "Alchemy" }, { "^Flask ", "Alchemy" },
  { "Potion$", "Alchemy" }, { "Elixir$", "Alchemy" }, { "^Smelt ", "Mining" }, { "Bandage$", "First Aid" },
  { "Scope$", "Engineering" }, { "Dummy$", "Engineering" }, { "Bomb$", "Engineering" }, { "Explosive", "Engineering" },
  { "Sharpening Stone$", "Blacksmithing" }, { "Weightstone$", "Blacksmithing" }, { "Armor Kit$", "Leatherworking" },
  { "Bolt of ", "Tailoring" }, { "Cloth Bag$", "Tailoring" },
}
function CR.guess(name)
  for _, g in ipairs(GUESS) do if string.find(name or "", g[1]) then return g[2] end end
end

-- every recipe the guild knows: { {key, name, prof, who = {names}} }. The
-- same recipe saved as the item and as the spell (an old Profesjonell list
-- has both) is one row: the item's.
function CR:All(filter, prof)
  local byKey = {}
  filter = filter and string.lower(filter) or ""
  for name, c in pairs(self:DB().chars) do
    if self:InGuild(name) then
      for key, p in pairs(c.recipes or {}) do
        local e = byKey[key]
        if not e then e = { key = key, prof = p, who = {}, has = {} } byKey[key] = e end
        if e.prof == "Other" and p ~= "Other" then e.prof = p end
        if not e.has[name] then e.has[name] = true table.insert(e.who, name) end
      end
    end
  end
  -- one row per name, the item's key first
  local byName = {}
  for _, e in pairs(byKey) do
    e.name = self:Name(e.key)
    local n = string.lower(e.name)
    local same = byName[n]
    if not same then byName[n] = e
    else
      local keep, drop = same, e
      if string.sub(e.key, 1, 1) == "i" and string.sub(same.key, 1, 1) ~= "i" then keep, drop = e, same end
      for _, w in ipairs(drop.who) do
        if not keep.has[w] then keep.has[w] = true table.insert(keep.who, w) end
      end
      if keep.prof == "Other" and drop.prof ~= "Other" then keep.prof = drop.prof end
      byName[n] = keep
    end
  end
  local out = {}
  for _, e in pairs(byName) do
    if e.prof == "Other" then e.prof = CR.guess(e.name) or "Other" end
    e.has = nil
    local hit = filter == "" or string.find(string.lower(e.name), filter, 1, true)
    if not hit then
      for _, w in ipairs(e.who) do if string.find(string.lower(w), filter, 1, true) then hit = true end end
    end
    if hit and (not prof or prof == e.prof) then table.sort(e.who) table.insert(out, e) end
  end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
  return out
end

-- every crafting profession, Turtle WoW's own too, listed even before
-- anyone has sent theirs
CR.ALL_PROFS = { "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "First Aid",
  "Jewelcrafting", "Leatherworking", "Mining", "Survival", "Tailoring" }
function CR:Professions()
  local set, out = {}, {}
  for _, pr in ipairs(CR.ALL_PROFS) do set[pr] = true table.insert(out, pr) end
  for _, e in ipairs(self:All()) do if not set[e.prof] then set[e.prof] = true table.insert(out, e.prof) end end
  table.sort(out, function(a, b)
    if (a == "Other") ~= (b == "Other") then return b == "Other" end
    return a < b
  end)
  return out
end

-- a crafter's professions and recipe counts: { {prof, n} }
function CR:Of(name)
  local c = self:DB().chars[name]
  local counts = {}
  for _, p in pairs((c and c.recipes) or {}) do counts[p] = (counts[p] or 0) + 1 end
  local out = {}
  for p, n in pairs(counts) do table.insert(out, { prof = p, n = n }) end
  table.sort(out, function(a, b) return a.prof < b.prof end)
  return out
end

-- the tooltip line for an item link: "Crafted by: ..." / "Known by: ..."
function CR:TooltipLine(link)
  local key = CR.keyOf(link)
  if not key or string.sub(key, 1, 1) ~= "i" then return end
  local who, prof = self:Who(key)
  local label = "Crafted by"
  if table.getn(who) == 0 then
    local name = GetItemInfo and GetItemInfo(tonumber(string.sub(key, 3)))
    local _, _, plain = string.find(link, "|h%[(.-)%]|h")
    local teaches = self:Teaches(name or plain)
    if not teaches then return end
    for k in pairs(self:ByName(teaches)) do
      local w, p = self:Who(k)
      if table.getn(w) > 0 then who, prof = w, p end
    end
    label = "Already known by"
  end
  if table.getn(who) == 0 then return end
  local list = who
  if table.getn(who) > 6 then
    list = {}
    for i = 1, 5 do list[i] = who[i] end
    table.insert(list, "and " .. (table.getn(who) - 5) .. " more")
  end
  return label .. ": " .. table.concat(list, ", ")
end

---------------------------------------------------------------------------
-- Officers: forget a character
---------------------------------------------------------------------------
function CR:Forget(name)
  if name ~= me() and not admin() then return nil, "Only officers can remove another player's recipes." end
  local d = self:DB()
  d.chars[name] = nil
  d.mine[name] = nil
  if name ~= me() then d.forgot[name] = time() end
  self:Send("R;" .. name)
  self:Changed()
  return true
end

-- characters no longer in the guild
function CR:Purge()
  if not admin() then return nil, "Only officers can purge." end
  local n = 0
  for name in pairs(self:DB().chars) do
    if not self:InGuild(name) then self:DB().chars[name] = nil n = n + 1 end
  end
  self:Changed()
  return n
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local queue = {}

function CR:Send(msg)
  if not (IsInGuild and IsInGuild()) then return end
  table.insert(queue, msg)
  self.frame:Show()
end

function CR:Flush()
  while table.getn(queue) > 0 do SendAddonMessage(self.PREFIX, table.remove(queue, 1), "GUILD") end
end

function CR.pack(c, names)
  local byProf = {}
  for key, p in pairs(c.recipes or {}) do
    byProf[p] = byProf[p] or {}
    table.insert(byProf[p], key)
  end
  local profs, extra = {}, {}
  for p, keys in pairs(byProf) do
    table.sort(keys)
    table.insert(profs, p .. "=" .. table.concat(keys, ","))
    for _, k in ipairs(keys) do
      if string.sub(k, 1, 1) == "s" and names[k] then
        table.insert(extra, k .. "=" .. string.gsub(names[k], "[%^=;,|]", ""))
      end
    end
  end
  table.sort(profs)
  local s = table.concat(profs, ";")
  if table.getn(extra) > 0 then s = s .. "^" .. table.concat(extra, "^") end
  return s
end

function CR.unpack(s)
  local recipes, names = {}, {}
  local _, _, main, rest = string.find(s or "", "^([^%^]*)%^?(.*)$")
  for p, keys in string.gfind(main or "", "([^=;]+)=([^;]*)") do
    for k in string.gfind(keys, "([is]:%d+)") do recipes[k] = p end
  end
  for k, name in string.gfind(rest or "", "([is]:%d+)=([^%^]+)") do names[k] = name end
  return recipes, names
end

function CR:Share(name)
  local d = self:DB()
  local c = d.chars[name]
  if not c then return end
  local payload = CR.pack(c, d.names)
  local n = math.max(1, math.ceil(string.len(payload) / PART))
  for i = 1, n do
    self:Send(string.format("D;%s;%d;%d;%d;%s", name, c.t or 0, i, n, string.sub(payload, (i - 1) * PART + 1, i * PART)))
  end
  self.sentAt = self.sentAt or {}
  self.sentAt[name] = GetTime()
end

-- at login: whose lists I have, so others send what's newer or missing
function CR:Ask()
  local list = {}
  for name, c in pairs(self:DB().chars) do table.insert(list, name .. ":" .. (c.t or 0)) end
  table.sort(list)
  local msg = "L;"
  local sent = false
  for _, x in ipairs(list) do
    if string.len(msg) + string.len(x) + 1 > 240 then self:Send(msg) sent = true msg = "L;" end
    msg = msg .. x .. ","
  end
  if msg ~= "L;" or not sent then self:Send(msg) end
  -- my characters go out anyway: they're mine to tell
  for name in pairs(self:DB().mine) do if self:DB().chars[name] then self:Share(name) end end
end

function CR:Changed()
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("gbank") then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local parts = {}
local asks = {}   -- [char] = { at = GetTime() to send, t = their copy's time }

function CR:OnMessage(msg, sender)
  local _, _, cmd, rest = string.find(msg, "^(%u);(.*)$")
  if not cmd then return end
  local d = self:DB()
  if cmd == "D" then
    local _, _, name, t, i, n, part = string.find(rest, "^([^;]+);(%d+);(%d+);(%d+);(.*)$")
    if not name then return end
    t, i, n = tonumber(t), tonumber(i), tonumber(n)
    if n < 1 or n > 100 or t > time() + 3600 then return end
    -- someone is sending this one: no need for me to
    if asks[name] and (asks[name].t or 0) <= t then asks[name] = nil end
    local key = sender .. "|" .. name .. "|" .. t
    if i == 1 or not parts[key] then parts[key] = { n = n, got = {} } end
    local p = parts[key]
    p.got[i] = part
    for j = 1, n do if not p.got[j] then return end end
    parts[key] = nil
    local c = d.chars[name]
    if d.mine[name] then return end  -- my own characters: mine is the truth
    if c and (c.t or 0) >= t then return end
    -- removed by an officer: a guildmate's older copy doesn't bring it back;
    -- a list read after the removal does
    local gone = d.forgot[name]
    if gone then
      if t <= gone then return end
      d.forgot[name] = nil
    end
    local recipes, names = CR.unpack(table.concat(p.got, "", 1, n))
    d.chars[name] = { t = t, recipes = recipes }
    for k, v in pairs(names) do if not d.names[k] then d.names[k] = v end end
    self:Changed()
  elseif cmd == "L" then
    -- what the asker has; answer with newer or missing lists (mine first)
    local theirs = {}
    for name, t in string.gfind(rest, "([^:,]+):(%d+)") do theirs[name] = tonumber(t) end
    self.lists = self.lists or {}
    local acc = self.lists[sender]
    if not acc or GetTime() - acc.at > 10 then acc = { at = GetTime(), had = {} } self.lists[sender] = acc end
    for name, t in pairs(theirs) do acc.had[name] = t end
    acc.at = GetTime()
    self.answerFor = sender
    self.answerAt = GetTime() + 2   -- after the last part of the list
    self.frame:Show()
  elseif cmd == "R" then
    if rest == sender or (sepgp and sepgp.isOfficerSender and sepgp:isOfficerSender(sender)) then
      if not d.mine[rest] then
        d.chars[rest] = nil
        if rest ~= sender then d.forgot[rest] = time() end
        self:Changed()
      end
    end
  end
end

-- the asker's whole list has arrived: plan what to send
function CR:PlanAnswer()
  local who = self.answerFor
  self.answerFor = nil
  local acc = who and self.lists and self.lists[who]
  if not acc then return end
  self.lists[who] = nil
  local d = self:DB()
  local n = 0
  for name, c in pairs(d.chars) do
    local theirs = acc.had[name]
    if (not theirs or theirs < (c.t or 0)) and n < MAX_ANSWER and self:InGuild(name) then
      local wait
      if d.mine[name] then wait = 0.5
      else
        -- someone else may send it: wait a while, unless they do
        if self.sentAt and self.sentAt[name] and GetTime() - self.sentAt[name] < 30 then wait = nil
        else wait = 3 + math.random(0, 80) / 10 end
      end
      if wait then
        n = n + 1
        if not asks[name] or asks[name].at > GetTime() + wait then asks[name] = { at = GetTime() + wait, t = c.t or 0 } end
      end
    end
  end
end

function CR:Answers()
  local now = GetTime()
  for name, a in pairs(asks) do
    if now >= a.at then
      asks[name] = nil
      self:Share(name)
    end
  end
end

---------------------------------------------------------------------------
-- "?prof <item>" in guild chat
---------------------------------------------------------------------------
local replyFor  -- { q = text, at = when to answer, text = the answer }

function CR:Answer(q)
  q = string.gsub(q or "", "^%s*(.-)%s*$", "%1")
  if q == "" then return nil end
  local keys = {}
  local key = CR.keyOf(q)
  if key then keys[key] = true
  else
    local _, _, plain = string.find(q, "%[(.-)%]")
    keys = self:ByName(plain or q)
    if next(keys) == nil then
      -- part of a name: the first few that match
      local all = self:All(plain or q)
      for i = 1, math.min(3, table.getn(all)) do keys[all[i].key] = true end
    end
  end
  local lines = {}
  for k in pairs(keys) do
    local who, prof = self:Who(k)
    if table.getn(who) > 0 then
      table.insert(lines, (self:Link(k) or self:Name(k)) .. ": " .. table.concat(who, ", ") .. (prof and (" (" .. prof .. ")") or ""))
    end
  end
  table.sort(lines)
  if table.getn(lines) == 0 then return "[BoW] Nobody in the guild knows " .. q .. " (that BoW-EPGP has seen)." end
  local out = "[BoW] " .. table.concat(lines, "; ")
  if string.len(out) > 250 then out = string.sub(out, 1, 246) .. "..." end
  return out
end

function CR:OnGuildChat(msg, sender)
  local _, _, q = string.find(msg or "", "^%?prof%s+(.+)$")
  if q then
    if replyFor and replyFor.q == q then return end
    -- one answer from the guild: whoever's timer runs out first
    replyFor = { q = q, at = GetTime() + 0.5 + math.random(0, 25) / 10 }
    self.frame:Show()
    return
  end
  -- someone else answered: not me too
  if replyFor and sender ~= me() and string.sub(msg or "", 1, 6) == "[BoW] " then replyFor = nil end
end

---------------------------------------------------------------------------
-- Tooltips: "Crafted by" under items
---------------------------------------------------------------------------
local function addLine(tip, link)
  if not link or tip.sepgpCraftDone == link then return end
  local line = CR:TooltipLine(link)
  if line then
    tip:AddLine(line, 0.55, 0.8, 1, 1)
    tip.sepgpCraftDone = link
    tip:Show()
  end
end
CR.addLine = addLine

-- each way an item gets into a tooltip, and how to find its link
local HOOKS = {
  SetHyperlink = function(_, link) return link end,
  SetBagItem = function(bag, slot) return GetContainerItemLink and GetContainerItemLink(bag, slot) end,
  SetInventoryItem = function(unit, slot) return GetInventoryItemLink and GetInventoryItemLink(unit, slot) end,
  SetLootItem = function(slot) return GetLootSlotLink and GetLootSlotLink(slot) end,
  SetMerchantItem = function(i) return GetMerchantItemLink and GetMerchantItemLink(i) end,
  SetQuestItem = function(kind, i) return GetQuestItemLink and GetQuestItemLink(kind, i) end,
  SetQuestLogItem = function(kind, i) return GetQuestLogItemLink and GetQuestLogItemLink(kind, i) end,
  SetAuctionItem = function(kind, i) return GetAuctionItemLink and GetAuctionItemLink(kind, i) end,
  SetLootRollItem = function(id) return GetLootRollItemLink and GetLootRollItemLink(id) end,
  SetTradeSkillItem = function(i, r) if not r then return GetTradeSkillItemLink and GetTradeSkillItemLink(i) end end,
}
function CR:HookTooltip(tip)
  if not tip or tip.sepgpCraftHooked then return end
  tip.sepgpCraftHooked = true
  for method, getLink in pairs(HOOKS) do
    local orig = tip[method]
    if orig then
      local get = getLink
      tip[method] = function(self, a1, a2, a3)
        self.sepgpCraftDone = nil
        local r1, r2, r3 = orig(self, a1, a2, a3)
        if sepgp_craft_tooltips ~= false then
          local okL, link
          if method == "SetHyperlink" then link = a1 else okL, link = pcall(get, a1, a2, a3) end
          pcall(addLine, self, link)
        end
        return r1, r2, r3
      end
    end
  end
end

---------------------------------------------------------------------------
-- Once: what Profesjonell had saved
---------------------------------------------------------------------------
function CR:ImportOld()
  local d = self:DB()
  if d.importedProf or type(ProfesjonellDB) ~= "table" then return 0 end
  d.importedProf = time()
  local profs = type(ProfesjonellConfig) == "table" and type(ProfesjonellConfig.recipeProfessions) == "table"
    and ProfesjonellConfig.recipeProfessions or {}
  local names = type(ProfesjonellConfig) == "table" and type(ProfesjonellConfig.nameCache) == "table"
    and ProfesjonellConfig.nameCache or {}
  local n = 0
  for key, holders in pairs(ProfesjonellDB) do
    local _, _, kind, id = string.find(tostring(key), "^(%a):(%d+)$")
    if kind and (kind == "i" or kind == "s") and type(holders) == "table" then
      local k = kind .. ":" .. id
      for name, has in pairs(holders) do
        if type(name) == "string" and has then
          local c = d.chars[name]
          if not c then c = { t = 1, recipes = {} } d.chars[name] = c end
          -- an older import never wins over a real list
          if (c.t or 0) <= 1 and not c.recipes[k] then
            c.recipes[k] = profs[key] or "Other"
            n = n + 1
          end
        end
      end
      if type(names[key]) == "string" and not d.names[k] then d.names[k] = names[key] end
    end
  end
  return n
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:Hide()
f.t = 0
CR.frame = f
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("CHAT_MSG_GUILD")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("TRADE_SKILL_SHOW")
f:RegisterEvent("TRADE_SKILL_UPDATE")
f:RegisterEvent("CRAFT_SHOW")
f:RegisterEvent("CRAFT_UPDATE")
f:RegisterEvent("CHAT_MSG_SYSTEM")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == CR.PREFIX and arg3 == "GUILD" and arg4 ~= me() then CR:OnMessage(arg2 or "", arg4) end
  elseif event == "CHAT_MSG_GUILD" then
    CR:OnGuildChat(arg1, arg2)
  elseif (event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW") and CR.reading and GetTime() < CR.reading.untilT then
    CR:ReadShown(event == "CRAFT_SHOW")
  elseif CR.closeAt and (event == "TRADE_SKILL_UPDATE" or event == "CRAFT_UPDATE") then
    -- (being read out of sight)
  elseif event == "CHAT_MSG_SYSTEM" then
    -- a recipe learned from a book: read again
    if arg1 and string.find(arg1, "^You have learned how to create") then
      CR:DB().read[me()] = nil
      if not CR.readTodo then CR.planAt = GetTime() + 3 f:Show() end
    end
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" then
    CR.scanAt, CR.scanCraft = GetTime() + 0.5, false
    f:Show()
  elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
    CR.scanAt, CR.scanCraft = GetTime() + 0.5, true
    f:Show()
  elseif event == "PLAYER_ENTERING_WORLD" and not CR.started then
    CR.started = true
    CR:ImportOld()
    CR:HookTooltip(GameTooltip)
    CR:HookTooltip(ItemRefTooltip)
    CR.askAt = GetTime() + 35
    CR.planAt = GetTime() + 20
    f:Show()
  end
end)
f:SetScript("OnUpdate", function()
  local now = GetTime()
  if CR.scanAt and now >= CR.scanAt then CR.scanAt = nil CR:Scan(CR.scanCraft) end
  if CR.shareAt and now >= CR.shareAt then CR.shareAt = nil CR:Share(me()) end
  if CR.askAt and now >= CR.askAt then CR.askAt = nil CR:Ask() end
  if CR.answerAt and now >= CR.answerAt then CR.answerAt = nil CR:PlanAnswer() end
  if CR.planAt and now >= CR.planAt then CR.planAt = nil CR:PlanRead() end
  if CR.closeAt and now >= CR.closeAt then CR:ReadClose()
  elseif CR.readAt and now >= CR.readAt and not CR.closeAt then CR.readAt = nil CR:ReadNext() end
  CR:Answers()
  if replyFor and now >= replyFor.at then
    local text = CR:Answer(replyFor.q)
    replyFor = nil
    if text and IsInGuild() then SendChatMessage(text, "GUILD") end
  end
  f.t = f.t - (arg1 or 0)
  if f.t <= 0 then
    local m = table.remove(queue, 1)
    if m then SendAddonMessage(CR.PREFIX, m, "GUILD") f.t = 0.25 end
  end
  if table.getn(queue) == 0 and not CR.scanAt and not CR.shareAt and not CR.askAt and not CR.answerAt
    and not CR.planAt and not CR.readAt and not CR.closeAt and not replyFor and next(asks) == nil then
    f:Hide()
  end
end)

-- GLOBALS: sepgp, sepgp_crafters, sepgp_craft_db, sepgp_craft_tooltips, sepgp_ui, ProfesjonellDB, ProfesjonellConfig
-- GLOBALS: GameTooltip, ItemRefTooltip
