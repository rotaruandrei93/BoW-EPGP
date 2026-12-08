-- iteminfo.lua
-- Officers' settings per item, shared with the guild:
--   * a priority note ("Prio: tanks", "Not for hunters"), shown in the bid
--     window (raiders and the master looter's award box)
--   * a GP price that replaces the price list's (prices.lua) for that item
-- Stored account-wide per guild in sepgp_item_info[guild][itemID] =
-- { gp=, note=, ts=, by= }. A cleared item keeps its entry (no gp, no note)
-- so the clearing reaches everyone too.
-- Sync on the addon channel (GUILD), only from officers, the newest wins:
--   IINFO;<id>;<ts>;<gp or ->;<by>;<note>   one item
--   IINFOQ;<newest ts I have>               at login: officers answer with
--                                           what is newer (at most 40)
-- WoW 1.12 / Lua 5.0 compatible.

local IT = {}
sepgp_itemInfo = IT

IT.NOTE_MAX = 80
IT.ANSWER_MAX = 40
IT.SEND_GAP = 0.3

local function say(msg) sepgp:defaultPrint(msg) end
local function guildKey() return (GetGuildInfo("player")) or "?" end

function IT:store()
  if type(sepgp_item_info) ~= "table" then sepgp_item_info = {} end
  local g = guildKey()
  if type(sepgp_item_info[g]) ~= "table" then sepgp_item_info[g] = {} end
  return sepgp_item_info[g]
end

function IT:IdFrom(v)
  if type(v) == "number" then return v end
  local _, _, id = string.find(tostring(v or ""), "item:(%d+)")
  if not id then _, _, id = string.find(tostring(v or ""), "^%s*(%d+)%s*$") end
  return tonumber(id)
end

function IT:Get(v)
  local id = self:IdFrom(v)
  return id and self:store()[id]
end

-- the officers' GP price for the item, or nil (use the price list)
function IT:Price(v)
  local e = self:Get(v)
  return e and e.gp
end

function IT:Note(v)
  local e = self:Get(v)
  return e and e.note ~= "" and e.note or nil
end

local function clean(note)
  note = string.gsub(note or "", "[;|\r\n]", " ")
  note = string.gsub(note, "^%s+", "")
  note = string.gsub(note, "%s+$", "")
  return string.sub(note, 1, IT.NOTE_MAX)
end

-- officers: gp = number or nil (the list price), note = text or ""
function IT:Set(v, gp, note)
  if not sepgp._isAdmin() then say("Item prices and notes are set by officers.") return end
  local id = self:IdFrom(v)
  if not id then say("That is not an item.") return end
  gp = tonumber(gp)
  if gp and (gp < 0 or gp ~= math.floor(gp) or gp >= sepgp.VARS.max) then
    say("The GP price must be a whole number from 0.")
    return
  end
  local e = { gp = gp, note = clean(note), ts = time(), by = sepgp._playerName or UnitName("player") }
  -- the same second twice: still newer
  local old = self:store()[id]
  if old and old.ts >= e.ts then e.ts = old.ts + 1 end
  self:store()[id] = e
  self:Send(id, e)
  return e
end

function IT:Send(id, e)
  sepgp:addonMessage(string.format("IINFO;%d;%d;%s;%s;%s", id, e.ts, e.gp and tostring(e.gp) or "-", e.by or "?", e.note or ""), "GUILD")
end

-- an officer's item info arrived
function IT:Receive(sender, msg)
  if not sepgp:isOfficerSender(sender) then return end
  local _, _, id, ts, gp, by, note = string.find(msg, "^IINFO;(%d+);(%d+);([^;]*);([^;]*);(.*)$")
  id, ts = tonumber(id), tonumber(ts)
  if not (id and ts) then return end
  local old = self:store()[id]
  if old and old.ts >= ts then return end
  self:store()[id] = { gp = tonumber(gp), note = clean(note), ts = ts, by = by }
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

function IT:Newest()
  local n = 0
  for _, e in pairs(self:store()) do if e.ts > n then n = e.ts end end
  return n
end

function IT:Request()
  if IsInGuild and not IsInGuild() then return end
  sepgp:addonMessage("IINFOQ;" .. self:Newest(), "GUILD")
end

-- an officer answers with what the asker is missing, spaced out
local queue, sender = {}, CreateFrame("Frame")
sender:Hide()
sender:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t > 0 then return end
  this.t = IT.SEND_GAP
  local q = table.remove(queue, 1)
  if not q then this:Hide() return end
  IT:Send(q.id, q.e)
end)

function IT:Answer(since)
  if not sepgp._isAdmin() then return end
  since = tonumber(since) or 0
  local list = {}
  for id, e in pairs(self:store()) do
    if e.ts > since then table.insert(list, { id = id, e = e }) end
  end
  table.sort(list, function(a, b) return a.e.ts < b.e.ts end)
  for i = 1, math.min(table.getn(list), self.ANSWER_MAX) do
    local dup
    for _, q in ipairs(queue) do if q.id == list[i].id then dup = true end end
    if not dup then table.insert(queue, list[i]) end
  end
  if table.getn(queue) > 0 then sender.t = math.random() * 2 sender:Show() end
end

-- ask once, a while after logging in
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_ENTERING_WORLD")
login:SetScript("OnEvent", function()
  if this.asked then return end
  this.asked = true
  this.t = 25
  this:SetScript("OnUpdate", function()
    this.t = this.t - (arg1 or 0)
    if this.t <= 0 then this:SetScript("OnUpdate", nil) IT:Request() end
  end)
end)

-- /bowepgp item <item> [gp|-] [note]  (no gp/note: show it)
function IT:Command(v)
  local _, _, link, rest = string.find(v or "", "^%s*(|c%x+|Hitem:[%-%d:]+|h%[.-%]|h|r)%s*(.*)$")
  if not link then _, _, link, rest = string.find(v or "", "^%s*(%d+)%s*(.*)$") end
  if not link then say("Usage: /bowepgp item <shift-click an item> [GP or -] [priority note]") return end
  if sepgp_ui and sepgp_ui.ItemDialog and (rest or "") == "" then sepgp_ui:ItemDialog(self:IdFrom(link)) return end
  local _, _, gp, note = string.find(rest, "^(%S+)%s*(.*)$")
  if gp == "-" then gp = nil elseif not tonumber(gp) then note = rest gp = self:Price(link) end
  local e = self:Set(link, gp, note)
  if e then say(string.format("%s: %s%s", link, e.gp and (e.gp .. " GP") or "list price",
    e.note ~= "" and (", " .. e.note) or "")) end
end

-- GLOBALS: sepgp, sepgp_itemInfo, sepgp_item_info, sepgp_ui
