-- history.lua
-- EP/GP history: every EP and GP change, who made it and why, so officers can
-- answer "did I get my points?" / "what was I charged for X?", and undo a
-- mistake (or move an item's GP to the player who really ended up with it).
--
-- * Each award is one entry: { id, t, by, kind = "EP"|"GP"|"NOTE", item, spec,
--   reason, rows = { {holder, delta, alt}, ... }, undoOf, undone }.
--   holder = whose officer note changed; alt = the character it was for when
--   that differs (alt pool, external banker alt).
-- * Stored account-wide per guild in sepgp_history (saved variable).
-- * Shared with the guild on the addon channel (prefix BoWEPGPLog), accepted
--   only from officers. On login a client asks for what it missed and an
--   online officer sends it, so every officer (and raider) sees the same log.
-- * Undo writes a new, opposite entry; nothing is deleted.
--
-- Loaded after backup.lua (see BoW-EPGP.toc). WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local function admin() return sepgp._isAdmin() end

local PREFIX      = "BoWEPGPLog"
local MAX_ENTRIES = 1500
local KEEP_DAYS   = 120
local SYNC_DAYS   = 14        -- what a login catch-up covers
local SYNC_MAX    = 60        -- most entries one catch-up reply sends
local SEND_GAP    = 0.25      -- seconds between addon messages we send
local ROW_CHUNK   = 200       -- characters of rows per message

local H = {}
sepgp_historyMod = H

local function say(msg) sepgp:defaultPrint(msg) end

local function guildKey()
  return (GetGuildInfo("player")) or "?"
end

function H:store()
  if type(sepgp_history) ~= "table" then sepgp_history = {} end
  local g = guildKey()
  if type(sepgp_history[g]) ~= "table" then sepgp_history[g] = {} end
  return sepgp_history[g]
end

local function find(list, id)
  for i = table.getn(list), 1, -1 do
    if list[i].id == id then return list[i], i end
  end
end
H.find = function(self, id) return find(self:store(), id) end

-- Adds an entry (ours or received). Returns true if it was new.
function H:insert(e)
  local list = self:store()
  if find(list, e.id) then return false end
  table.insert(list, e)
  -- keep the list in time order (received entries can arrive late)
  local i = table.getn(list)
  while i > 1 and list[i - 1].t > list[i].t do
    list[i - 1], list[i] = list[i], list[i - 1]
    i = i - 1
  end
  if e.undoOf then
    local o = find(list, e.undoOf)
    if o then o.undone = e.by end
  end
  for _, o in ipairs(list) do
    if o.undoOf == e.id then e.undone = o.by end
  end
  local oldest = time() - KEEP_DAYS * 86400
  while table.getn(list) > MAX_ENTRIES or (list[1] and list[1].t < oldest) do
    table.remove(list, 1)
  end
  if sepgp_logs and sepgp_logs.Refresh then sepgp_logs:Refresh() end
  return true
end

---------------------------------------------------------------------------
-- Recording (called from givename_ep / givename_gp / award_raid_ep ...)
---------------------------------------------------------------------------
local seq = 0
local batch = nil

local function commit(e)
  seq = seq + 1
  e.t = time()
  e.by = UnitName("player")
  e.id = string.format("%s:%d:%d", e.by, e.t, seq)
  H:insert(e)
  H:broadcast(e)
  if sepgp_guard then sepgp_guard:Logged(e, true) end
  return e
end

-- Group the next EP rows into one entry (raid EP, boss kill, on time).
function sepgp:historyBegin(kind, reason)
  batch = { kind = kind, reason = reason, rows = {} }
end

function sepgp:historyEnd()
  local b = batch
  batch = nil
  if b and table.getn(b.rows) > 0 then return commit(b) end
end

-- One EP/GP change to `holder`'s note. `alt` = character it was for, if not the holder.
function sepgp:historyRow(kind, holder, delta, alt, item, spec, reason)
  if not holder or not delta or delta == 0 then return end
  if batch and batch.kind == kind then
    table.insert(batch.rows, { holder, delta, alt })
    return
  end
  return commit({ kind = kind, item = item, spec = spec, reason = reason, rows = { { holder, delta, alt } } })
end

-- Guild-wide events without rows (decay, reset, restore, import).
function sepgp:historyNote(text)
  return commit({ kind = "NOTE", reason = text, rows = {} })
end

---------------------------------------------------------------------------
-- Text helpers
---------------------------------------------------------------------------
local function plainItem(s)
  if not s then return nil end
  local _, _, n = string.find(s, "%[(.-)%]")
  return n or s
end

-- "for" text: item (spec) reason
function H:forText(e, plain)
  local parts = {}
  if e.item and e.item ~= "" then table.insert(parts, plain and ("[" .. plainItem(e.item) .. "]") or e.item) end
  if e.spec and e.spec ~= "" then table.insert(parts, "(" .. e.spec .. ")") end
  if e.reason and e.reason ~= "" then table.insert(parts, e.reason) end
  return table.concat(parts, " ")
end

-- the rows that belong to `name` (as holder, as the alt, or via its main)
function H:rowsFor(e, name)
  if not name then return e.rows end
  local lname = string.lower(name)
  local main = sepgp:parseAlt(name)
  local lmain = main and string.lower(main)
  local out = {}
  for _, r in ipairs(e.rows) do
    local h, a = string.lower(r[1]), r[3] and string.lower(r[3])
    if h == lname or a == lname or (lmain and h == lmain) then table.insert(out, r) end
  end
  return out
end

function H:whoText(e, rows)
  rows = rows or e.rows
  if e.kind == "NOTE" then return "Everyone" end
  if table.getn(rows) == 1 then
    local r = rows[1]
    if r[3] and r[3] ~= r[1] then return string.format("%s (%s)", r[1], r[3]) end
    return r[1]
  end
  return string.format("%d players", table.getn(rows))
end

function H:changeText(e, rows)
  rows = rows or e.rows
  if e.kind == "NOTE" then return "" end
  local d = rows[1] and rows[1][2] or 0
  local same = true
  for _, r in ipairs(rows) do if r[2] ~= d then same = false end end
  local s = same and string.format("%+d %s", d, e.kind) or string.format("%s", e.kind)
  return s
end

---------------------------------------------------------------------------
-- Lookups for chat
---------------------------------------------------------------------------
-- /bowepgp history [name]: the last entries for a player
function sepgp:printHistory(name, max)
  name = (name and name ~= "") and name or nil
  if not name then name = (sepgp_main and sepgp_main ~= "" and sepgp_main) or UnitName("player") end
  max = max or 15
  local list = H:store()
  local shown = 0
  say(string.format("EP/GP history for %s (newest first):", name))
  for i = table.getn(list), 1, -1 do
    local e = list[i]
    if e.kind == "NOTE" then
      if shown < max then
        say(string.format("  %s  %s  (by %s)", date("%b/%d %H:%M", e.t), e.reason or "", e.by))
        shown = shown + 1
      end
    else
      local rows = H:rowsFor(e, name)
      if table.getn(rows) > 0 and shown < max then
        local r = rows[1]
        local who = (r[3] and r[3] ~= r[1]) and string.format(" [%s on %s]", r[3], r[1]) or ""
        say(string.format("  %s  %+d %s  %s%s  (by %s)%s", date("%b/%d %H:%M", e.t), r[2], e.kind,
          H:forText(e), who, e.by, e.undone and "  |cffff6060UNDONE|r" or ""))
        shown = shown + 1
      end
    end
    if shown >= max then break end
  end
  if shown == 0 then say("  nothing recorded yet.") end
end

---------------------------------------------------------------------------
-- Undo / move
---------------------------------------------------------------------------
function H:canUndo(e)
  if not e then return false, "Entry not found." end
  if e.kind ~= "EP" and e.kind ~= "GP" then return false, "Only EP and GP awards can be undone." end
  if e.undoOf then return false, "This is already an undo." end
  if e.undone then return false, string.format("Already undone by %s.", e.undone) end
  return true
end

local function decayedSince(e)
  return sepgp_last_decay and sepgp_last_decay.t and sepgp_last_decay.t > e.t
end

function H:describe(e)
  local s = string.format("%s to %s", self:changeText(e), self:whoText(e))
  local f = self:forText(e, true)
  if f ~= "" then s = s .. " for " .. f end
  return s
end

-- Takes the entry's EP/GP back off every note it touched. Returns the undo entry.
function sepgp:historyUndo(e, why)
  if not admin() then say("Only officers can undo EP/GP.") return end
  local okUndo, err = H:canUndo(e)
  if not okUndo then say(err) return end
  local rows, missing = {}, {}
  for _, r in ipairs(e.rows) do
    local holder, delta = r[1], r[2]
    if self:guildIndex(holder) then
      if e.kind == "EP" then
        self:update_ep_v3(holder, (self:get_ep_v3(holder) or 0) - delta)
      else
        self:update_gp_v3(holder, (self:get_gp_v3(holder) or sepgp.VARS.basegp) - delta)
      end
      table.insert(rows, { holder, -delta, r[3] })
    else
      table.insert(missing, holder)
    end
  end
  local u = commit({ kind = e.kind, undoOf = e.id, item = e.item, spec = e.spec,
    reason = why or "undo", rows = rows })
  local text = H:describe(e)
  self:simpleSay("Undone: " .. text)
  self:adminSay(string.format("[EPGP-AUDIT] %s undid %s (made by %s at %s)", UnitName("player"), text, e.by, date("%H:%M", e.t)))
  self:addToLog("Undone: " .. text)
  if table.getn(missing) > 0 then
    say("Not in the guild any more, left unchanged: " .. table.concat(missing, ", "))
  end
  self:refreshPRTablets()
  return u
end

local function properName(s)
  s = string.gsub(s or "", "%s", "")
  if s == "" then return nil end
  return string.upper(string.sub(s, 1, 1)) .. string.lower(string.sub(s, 2))
end

-- Loot history: the winner's record of this item now names the new player.
local function moveLootRecord(item, from, to)
  if type(sepgp_looted) ~= "table" or not sepgp.loot_index then return end
  local want = plainItem(item)
  local li = sepgp.loot_index
  for i = table.getn(sepgp_looted), 1, -1 do
    local d = sepgp_looted[i]
    if d[li.player] == from and plainItem(d[li.item]) == want then
      d[li.player] = to
      local class = sepgp:resolveLooterClass(to)
      d[li.player_c] = class and C:Colorize(BC:GetHexColor(class), to) or to
      if sepgp_loot and sepgp_loot.Refresh then sepgp_loot:Refresh() end
      return
    end
  end
end

-- Loot history: the record of this item for that player goes (its GP was undone).
local function removeLootRecord(item, from)
  if type(sepgp_looted) ~= "table" or not sepgp.loot_index or not item then return end
  local want = plainItem(item)
  local li = sepgp.loot_index
  for i = table.getn(sepgp_looted), 1, -1 do
    local d = sepgp_looted[i]
    if d[li.player] == from and plainItem(d[li.item]) == want then
      table.remove(sepgp_looted, i)
      if sepgp_loot and sepgp_loot.Refresh then sepgp_loot:Refresh() end
      return true
    end
  end
end

-- Undo from the History page: an item's GP charge takes its loot record with it
-- (the item was given by mistake).
function sepgp:historyUndoGive(e)
  local u = self:historyUndo(e)
  if u and e.kind == "GP" and e.item and table.getn(e.rows or {}) == 1 then
    local r = e.rows[1]
    removeLootRecord(e.item, r[3] or r[1])
  end
  return u
end

-- An item's GP goes to another player (the winner gave the item away).
function sepgp:historyMove(e, newName)
  if not admin() then say("Only officers can move GP.") return end
  local okUndo, err = H:canUndo(e)
  if not okUndo then say(err) return end
  if e.kind ~= "GP" or table.getn(e.rows) ~= 1 then say("Only a single player's GP charge can be moved.") return end
  local to = properName(newName)
  if not to then say("Type the name of the player who got the item.") return end
  if not (self:guildIndex(to) or self:resolveExternalMain(to)) then
    say(string.format("%s is not in the guild (or a registered external main).", to))
    return
  end
  local r = e.rows[1]
  local from = r[3] or r[1]
  if string.lower(to) == string.lower(from) then say("That is the same player.") return end
  local gp = r[2]
  self:historyUndo(e, "moved to " .. to)
  self:givename_gp(to, gp, e.item, e.spec, "moved from " .. from)
  moveLootRecord(e.item, from, to)
  self:simpleSay(string.format("%s GP for %s moved from %s to %s.", gp, plainItem(e.item) or "the item", from, to))
  self:refreshPRTablets()
  return true
end

-- newest entry this officer made that can still be undone
function H:lastMine()
  local list = self:store()
  local me = UnitName("player")
  for i = table.getn(list), 1, -1 do
    local e = list[i]
    if e.by == me and self:canUndo(e) then return e end
  end
end

---------------------------------------------------------------------------
-- Confirmations
---------------------------------------------------------------------------
StaticPopupDialogs["SEPGP_HISTORY_UNDO"] = {
  text = "|cffffd700BoW-|r|cff0070ddEPGP|r\n\nUndo this?\n\n%s\n%s",
  button1 = "Undo",
  button2 = CANCEL or "Cancel",
  OnAccept = function() sepgp:historyUndoGive(H.confirm) H.confirm = nil end,
  OnCancel = function() H.confirm = nil end,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

StaticPopupDialogs["SEPGP_HISTORY_MOVE"] = {
  text = "|cffffd700BoW-|r|cff0070ddEPGP|r\n\nMove the GP for this item to another player:\n\n%s\n\nWho has the item now?",
  button1 = "Move",
  button2 = CANCEL or "Cancel",
  hasEditBox = 1,
  maxLetters = 12,
  OnShow = function()
    local box = getglobal(this:GetName() .. "EditBox")
    box:SetText("")
    box:SetFocus()
  end,
  OnAccept = function()
    local box = getglobal(this:GetParent():GetName() .. "EditBox")
    sepgp:historyMove(H.confirm, box:GetText())
    H.confirm = nil
  end,
  EditBoxOnEnterPressed = function()
    sepgp:historyMove(H.confirm, this:GetText())
    H.confirm = nil
    this:GetParent():Hide()
  end,
  EditBoxOnEscapePressed = function() H.confirm = nil this:GetParent():Hide() end,
  OnCancel = function() H.confirm = nil end,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

function sepgp:confirmUndo(e)
  local okUndo, err = H:canUndo(e)
  if not okUndo then say(err) return end
  local note = string.format("(made by %s, %s)", e.by, date("%b/%d %H:%M", e.t))
  if decayedSince(e) then note = note .. "\n|cffff6060A decay ran since then: the full amount is taken back.|r" end
  H.confirm = e
  StaticPopup_Show("SEPGP_HISTORY_UNDO", H:describe(e), note)
end

function sepgp:confirmMove(e)
  local okUndo, err = H:canUndo(e)
  if not okUndo then say(err) return end
  if e.kind ~= "GP" or table.getn(e.rows) ~= 1 then say("Only a single player's GP charge can be moved.") return end
  H.confirm = e
  StaticPopup_Show("SEPGP_HISTORY_MOVE", H:describe(e))
end

-- /bowepgp undo: your newest award that is not undone yet
function sepgp:undoLast()
  if not admin() then say("Only officers can undo EP/GP.") return end
  local e = H:lastMine()
  if not e then say("Nothing of yours to undo.") return end
  self:confirmUndo(e)
end

---------------------------------------------------------------------------
-- Sharing with the guild
--   H;id;t;by;kind;undoOf;nrows;spec;item;reason
--   R;id;holder:delta:alt,holder:delta:alt,...
--   Q;since          (login: "send me what I missed")
--   C;day:n,day:n    (login, too: how many entries I have each day of the
--                     last SYNC_DAYS, so an officer with more sends that
--                     day's: entries I missed while I was offline and that
--                     are older than my newest)
---------------------------------------------------------------------------
local queue = {}          -- entries waiting to be sent: { e = , at = }
local seen = {}           -- [id] = GetTime() someone else sent it
local partial = {}        -- [id] = entry still receiving rows
local reply = nil         -- { since =, at = }

local function clean(s, n)
  s = string.gsub(s or "", ";", ",")
  if n and string.len(s) > n then s = string.sub(s, 1, n) end
  return s
end

local function messagesFor(e)
  local msgs = {}
  local head = string.format("H;%s;%d;%s;%s;%s;%d;%s;%s;", e.id, e.t, e.by, e.kind, e.undoOf or "",
    table.getn(e.rows), clean(e.spec, 20), clean(e.item, 100))
  table.insert(msgs, head .. clean(e.reason, math.max(0, 240 - string.len(head))))
  local chunk = ""
  for _, r in ipairs(e.rows) do
    local one = string.format("%s:%d:%s", r[1], r[2], r[3] or "")
    if chunk ~= "" and string.len(chunk) + string.len(one) + 1 > ROW_CHUNK then
      table.insert(msgs, "R;" .. e.id .. ";" .. chunk)
      chunk = ""
    end
    chunk = (chunk == "") and one or (chunk .. "," .. one)
  end
  if chunk ~= "" then table.insert(msgs, "R;" .. e.id .. ";" .. chunk) end
  return msgs
end
H.messagesFor = messagesFor

function H:broadcast(e)
  if not IsInGuild() then return end
  table.insert(queue, { e = e, at = GetTime(), mine = true })
end

local function finishPartial(id)
  local p = partial[id]
  if p and table.getn(p.rows) >= p.need then
    partial[id] = nil
    p.need = nil
    if H:insert(p) and sepgp_guard then sepgp_guard:Logged(p) end
  end
end

function H:receive(msg, sender)
  local _, _, cmd, rest = string.find(msg, "^(%a);(.*)$")
  if not cmd then return end
  if cmd == "Q" or cmd == "C" then
    -- an officer answers what the asker missed (at most once a minute)
    if admin() and not (H.lastReply and GetTime() - H.lastReply < 60) then
      reply = reply or { since = time(), at = GetTime() + 2 + math.random() * 6, days = {} }
      if cmd == "Q" then
        reply.since = math.min(reply.since, tonumber(rest) or 0)
      else
        local theirs = {}
        for day, n in string.gfind(rest, "(%d+):(%d+)") do theirs[tonumber(day)] = tonumber(n) end
        for day, n in pairs(H:dayCounts()) do
          if n > (theirs[day] or 0) then reply.days[day] = true end
        end
      end
    end
    return
  end
  if not sepgp:isOfficerSender(sender) then return end
  if cmd == "H" then
    local _, _, id, t, by, kind, undoOf, n, spec, item, reason =
      string.find(rest, "^([^;]+);(%d+);([^;]+);(%a+);([^;]*);(%d+);([^;]*);([^;]*);(.*)$")
    if not id then return end
    seen[id] = GetTime()
    if find(self:store(), id) or partial[id] then return end
    partial[id] = { id = id, t = tonumber(t), by = by, kind = kind,
      undoOf = (undoOf ~= "") and undoOf or nil, need = tonumber(n), rows = {},
      spec = (spec ~= "") and spec or nil, item = (item ~= "") and item or nil,
      reason = (reason ~= "") and reason or nil }
    finishPartial(id)
  elseif cmd == "R" then
    local _, _, id, list = string.find(rest, "^([^;]+);(.*)$")
    local p = id and partial[id]
    if not p then return end
    for holder, delta, alt in string.gfind(list, "([^:,]+):(%-?%d+):([^,]*)") do
      table.insert(p.rows, { holder, tonumber(delta), (alt ~= "") and alt or nil })
    end
    finishPartial(id)
  end
end

-- login: ask for anything newer than our newest entry
function H:requestSync()
  if not IsInGuild() then return end
  local list = self:store()
  local newest = list[table.getn(list)]
  local since = math.max(newest and newest.t or 0, time() - SYNC_DAYS * 86400)
  SendAddonMessage(PREFIX, "Q;" .. since, "GUILD")
  local parts = {}
  for day, n in pairs(self:dayCounts()) do table.insert(parts, day .. ":" .. n) end
  table.sort(parts)
  SendAddonMessage(PREFIX, "C;" .. table.concat(parts, ","), "GUILD")
end

-- entries per day (days since 1970) over the catch-up's span
function H:dayCounts()
  local out, from = {}, time() - SYNC_DAYS * 86400
  for _, e in ipairs(self:store()) do
    if e.t >= from then
      local day = math.floor(e.t / 86400)
      out[day] = (out[day] or 0) + 1
    end
  end
  return out
end

function H:sendReply()
  local r = reply
  reply = nil
  self.lastReply = GetTime()
  local list = self:store()
  local pick = {}
  local from = time() - SYNC_DAYS * 86400
  for i = table.getn(list), 1, -1 do
    local e = list[i]
    if e.t < from or table.getn(pick) >= SYNC_MAX then break end
    -- newer than the asker's newest, or on a day they have fewer of
    if e.t > r.since or r.days[math.floor(e.t / 86400)] then
      table.insert(pick, 1, e) -- oldest first
    end
  end
  for _, e in ipairs(pick) do table.insert(queue, { e = e, at = GetTime() }) end
end

local pending = {}  -- messages of the entry being sent
local f = CreateFrame("Frame")
f.t, f.login = 0, nil
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == PREFIX and arg4 ~= UnitName("player") then H:receive(arg2 or "", arg4) end
  elseif event == "PLAYER_ENTERING_WORLD" and not f.asked then
    f.login = GetTime() + 30   -- once per session, after the guild roster has loaded
  end
end)
f:SetScript("OnUpdate", function()
  local now = GetTime()
  if f.login and now >= f.login then
    f.login, f.asked = nil, true
    H:requestSync()
  end
  if reply and now >= reply.at then H:sendReply() end
  f.t = f.t - (arg1 or 0)
  if f.t > 0 then return end
  if table.getn(pending) == 0 then
    local q = table.remove(queue, 1)
    -- someone else sent this entry while it waited: skip (catch-up replies only)
    while q and not q.mine and seen[q.e.id] and seen[q.e.id] >= q.at do q = table.remove(queue, 1) end
    if q then pending = messagesFor(q.e) end
  end
  local m = table.remove(pending, 1)
  if m then
    SendAddonMessage(PREFIX, m, "GUILD")
    f.t = SEND_GAP
  end
end)
