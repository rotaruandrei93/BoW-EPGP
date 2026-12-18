-- insights.lua
-- Read-only views worked out from the EP/GP log (history.lua):
--   * raid nights: days with at least one raid-wide EP award
--   * attendance: of the last N raid nights, how many a player got raid EP on
--   * wins: items a player was charged GP for (my loot, "won 2 tonight")
--   * the raid-night summary text (EP awards, loot, who missed on-time EP)
-- Nothing here changes points. Loaded after history.lua. WoW 1.12 / Lua 5.0.

local I = {}
sepgp_insights = I

I.RAID_ROWS = 5          -- an EP award to this many players counts as raid-wide
I.NIGHT_SHIFT = 6 * 3600 -- a raid that runs past midnight stays one night
I.RECENT = 12 * 3600     -- "won tonight" looks this far back
I.ATT_NIGHTS = 10        -- attendance is out of the last 10 raid nights

local function H() return sepgp_historyMod end
local function log() return H() and H():store() or {} end

function I:NightKey(t) return date("%Y-%m-%d", (t or time()) - self.NIGHT_SHIFT) end
function I:NightLabel(t) return date("%a %b %d", (t or time()) - self.NIGHT_SHIFT) end

-- EP given to the standby list on its own (standby.lua)
local function isStandby(e)
  return e.kind == "EP" and e.reason and string.find(e.reason, "^Standby") and not e.undoOf and not e.undone
end
I.isStandby = isStandby

local function isRaidEP(e)
  return e.kind == "EP" and not e.undoOf and not e.undone and table.getn(e.rows or {}) >= I.RAID_ROWS
    and not isStandby(e) and (e.rows[1][2] or 0) > 0
end
I.isRaidEP = isRaidEP

-- names a row stands for: the note holder and the character it was for
local function rowNames(r)
  if r[3] and r[3] ~= r[1] then return r[1], r[3] end
  return r[1]
end

-- Raid nights, newest first: { {key=, label=, t=}, ... }
function I:Nights(max)
  local out, seen = {}, {}
  local l = log()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if isRaidEP(e) then
      local k = self:NightKey(e.t)
      if not seen[k] then
        seen[k] = true
        table.insert(out, { key = k, label = self:NightLabel(e.t), t = e.t })
        if max and table.getn(out) >= max then break end
      end
    end
  end
  return out
end

-- name -> raid nights attended (of the last `n`), and how many nights that is.
-- Standby EP on a raid night counts as attending it. since: only nights from
-- then on (n is then ignored).
function I:Attendance(n, since)
  n = n or self.ATT_NIGHTS
  local nights = self:Nights(not since and n or nil)
  if since then
    local keep = {}
    for _, nt in ipairs(nights) do if nt.t >= since then table.insert(keep, nt) end end
    nights = keep
  end
  local want = {}
  for _, nt in ipairs(nights) do want[nt.key] = true end
  local att, done = {}, {}
  local l = log()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if isRaidEP(e) or isStandby(e) then
      local k = self:NightKey(e.t)
      if want[k] then
        for _, r in ipairs(e.rows) do
          local a, b = rowNames(r)
          for _, who in ipairs({ a, b }) do
            local key = k .. "|" .. who
            if not done[key] then
              done[key] = true
              att[who] = (att[who] or 0) + 1
            end
          end
        end
      end
    end
  end
  return att, table.getn(nights)
end

-- Items `name` was charged for since `since` (nil = all), newest first:
-- { {e=, item=, spec=, gp=, t=}, ... }. Undone charges are left out.
function I:Wins(name, since)
  local out = {}
  if not name then return out end
  local l = log()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if since and e.t < since then break end
    if e.kind == "GP" and e.item and e.item ~= "" and not e.undoOf and not e.undone then
      for _, r in ipairs(e.rows) do
        if (r[1] == name or r[3] == name) and (r[2] or 0) >= 0 then
          table.insert(out, { e = e, item = e.item, spec = e.spec, gp = r[2], t = e.t })
          break
        end
      end
    end
  end
  return out
end

function I:RecentWins(name)
  return table.getn(self:Wins(name, time() - self.RECENT))
end

local function itemId(s)
  local _, _, id = string.find(s or "", "item:(%d+)")
  return id
end

local function agoText(t)
  local d = math.floor((time() - t) / 86400)
  if d < 1 then return "today" end
  if d < 2 then return "yesterday" end
  if d < 14 then return d .. " days ago" end
  if d < 60 then return math.floor(d / 7) .. " weeks ago" end
  return math.floor(d / 30) .. " months ago"
end

-- Who got this item before, from the EP/GP log (charges not undone):
-- { count=, last=name, t=, text="Last won by X, 2 weeks ago · 3 in the guild" }
-- nil when it was never charged (the log keeps about four months).
function I:ItemHistory(link)
  local id = itemId(link)
  local plain = self:PlainItem(link)
  local l = log()
  local count, last, lastT = 0, nil, nil
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if e.kind == "GP" and e.item and e.item ~= "" and not e.undoOf and not e.undone then
      local same = id and itemId(e.item) == id or (not id and self:PlainItem(e.item) == plain)
      if same then
        for _, r in ipairs(e.rows) do
          if (r[2] or 0) >= 0 then
            count = count + 1
            if not last then last, lastT = r[3] or r[1], e.t end
            break
          end
        end
      end
    end
  end
  if count == 0 then return nil end
  return { count = count, last = last, t = lastT,
    text = string.format("Last won by %s, %s · %d in the guild", last, agoText(lastT), count) }
end

-- inventory slots for an item's equip location ("INVTYPE_FINGER" -> 11, 12)
local EQUIP_SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
  INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
  INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
  INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
  INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}
I.EQUIP_SLOTS = EQUIP_SLOTS

-- what you wear in that item's slot(s): { link1, link2 } (may be empty)
function I:Equipped(link)
  local _, _, ref = string.find(link or "", "(item:[%-%d:]+)")
  if not ref then return {} end
  local _, _, _, _, _, _, _, equipLoc = GetItemInfo(ref)
  local out = {}
  for _, slot in ipairs(EQUIP_SLOTS[equipLoc or ""] or {}) do
    local l = GetInventoryItemLink("player", slot)
    if l then table.insert(out, l) end
  end
  return out, EQUIP_SLOTS[equipLoc or ""] ~= nil
end

-- For the master looter at loot time: how a bidder stands.
-- { att=, nights=, month=(items charged in the last 30 days),
--   last={item=, t=, gp=, spec=} or nil, lastAgo="2 weeks ago" }
function I:Fairness(name)
  local att, nights = self:Attendance()
  local wins = self:Wins(name, time() - 30 * 86400)
  local all = self:Wins(name)
  local last = all[1]
  return { att = att[name] or 0, nights = nights, month = table.getn(wins), last = last,
    lastAgo = last and agoText(last.t) or nil }
end

-- "[Ashkandi]" from a full item link (chat/Discord friendly)
function I:PlainItem(s)
  if not s then return "" end
  s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
  s = string.gsub(s, "|r", "")
  s = string.gsub(s, "|H.-|h", "")
  s = string.gsub(s, "|h", "")
  return s
end

-- The summary of one raid night as plain text lines (paste into Discord).
function I:Summary(key)
  local lines = {}
  local l = log()
  local entries = {}
  for i = 1, table.getn(l) do
    local e = l[i]
    if e.kind ~= "NOTE" and not e.undoOf and self:NightKey(e.t) == key then table.insert(entries, e) end
  end
  -- loot rolled for (soft-reserve raids, rolls.lua; kept until logout)
  local rolled = {}
  for _, h in ipairs(sepgp_rollsMod and sepgp_rollsMod.history or {}) do
    if h.link and self:NightKey(h.t) == key then table.insert(rolled, h) end
  end
  -- bosses, wipes and who left early (bosslog.lua)
  local bosses = sepgp_bossLog and sepgp_bossLog:Lines(key)
  if table.getn(entries) == 0 and table.getn(rolled) == 0 and not bosses then return { "Nothing in the EP/GP log for that night." } end
  local function add(s) table.insert(lines, s) end
  local first = entries[1] or rolled[1]
  add("BoW-EPGP raid night: " .. (first and self:NightLabel(first.t) or key))
  if bosses then
    add("")
    for _, b in ipairs(bosses) do add(b) end
  end
  if table.getn(entries) == 0 and table.getn(rolled) == 0 then return lines end
  if table.getn(rolled) > 0 then
    add("")
    add(string.format("Rolled loot (%d):", table.getn(rolled)))
    for _, h in ipairs(rolled) do
      local who = {}
      for _, w in ipairs(h.winners or {}) do
        local how = (w.type == "SR" and "SR") or (w.type == "RAID" and "raid-roll") or (w.type == "OS" and "OS")
          or (w.type == "TM" and "TMOG") or "MS"
        table.insert(who, string.format("%s (%s%s)", w.name, how, (w.roll and w.type ~= "RAID") and (" " .. w.roll) or ""))
      end
      add(string.format("  %s  %s  %s", date("%H:%M", h.t), self:PlainItem(h.link), table.concat(who, ", ")))
    end
    if table.getn(entries) == 0 then return lines end
  end

  -- EP
  local raidEP, perRaider, singles, onTime = {}, 0, {}, nil
  local gotRaidEP = {}
  for _, e in ipairs(entries) do
    if e.kind == "EP" then
      if table.getn(e.rows) >= self.RAID_ROWS then
        table.insert(raidEP, e)
        if not e.undone then
          perRaider = perRaider + (e.rows[1][2] or 0)
          for _, r in ipairs(e.rows) do gotRaidEP[r[3] or r[1]] = true end
          if e.reason and string.find(e.reason, "^On time") then
            onTime = onTime or {}
            for _, r in ipairs(e.rows) do onTime[r[3] or r[1]] = true end
          end
        end
      else
        table.insert(singles, e)
      end
    end
  end
  add("")
  add(string.format("EP awards (%d), up to %d EP per raider:", table.getn(raidEP), perRaider))
  for _, e in ipairs(raidEP) do
    add(string.format("  %s  %+d EP  %s (%d raiders)%s", date("%H:%M", e.t), e.rows[1][2] or 0,
      e.reason or "Raid EP", table.getn(e.rows), e.undone and "  [undone]" or ""))
  end
  if table.getn(raidEP) == 0 then add("  none") end
  for _, e in ipairs(singles) do
    for _, r in ipairs(e.rows) do
      add(string.format("  %s  %+d EP  %s: %s%s", date("%H:%M", e.t), r[2] or 0, r[3] or r[1],
        e.reason or "Manual", e.undone and "  [undone]" or ""))
    end
  end

  -- Loot and other GP
  local loot = {}
  for _, e in ipairs(entries) do
    if e.kind == "GP" then table.insert(loot, e) end
  end
  add("")
  add(string.format("Loot and GP (%d):", table.getn(loot)))
  for _, e in ipairs(loot) do
    for _, r in ipairs(e.rows) do
      local what = (e.item and e.item ~= "") and self:PlainItem(e.item) or (e.reason or "Manual")
      local extra = ""
      if e.reason and e.item and e.item ~= "" then extra = " (" .. e.reason .. ")" end
      add(string.format("  %s  %s  %s%s  %d GP%s%s", date("%H:%M", e.t), r[3] or r[1], what,
        e.spec and ("  " .. e.spec) or "", r[2] or 0, extra, e.undone and "  [undone]" or ""))
    end
  end
  if table.getn(loot) == 0 then add("  none") end

  -- Missed on-time EP: got raid EP that night but not the on-time award
  if onTime then
    local missed = {}
    for who in pairs(gotRaidEP) do
      if not onTime[who] then table.insert(missed, who) end
    end
    table.sort(missed)
    add("")
    if table.getn(missed) > 0 then
      add(string.format("Missed on-time EP (%d): %s", table.getn(missed), table.concat(missed, ", ")))
    else
      add("Missed on-time EP: nobody")
    end
  end
  return lines
end

---------------------------------------------------------------------------
-- A night's changes per player: what they got, their PR and place before
-- and after (end-of-raid wrap-up, "Your night")
---------------------------------------------------------------------------
local function pr(ep, gp) return (gp and gp > 0) and (ep / gp) or 0 end

-- { [holder] = { ep=, gp=, items = { {item=, gp=, spec=} }, bosses = n } }
function I:Tonight(key)
  key = key or self:NightKey()
  local out = {}
  for _, e in ipairs(log()) do
    if (e.kind == "EP" or e.kind == "GP") and self:NightKey(e.t) == key then
      for _, r in ipairs(e.rows or {}) do
        local h = r[1]
        local p = out[h] or { ep = 0, gp = 0, items = {}, awards = 0 }
        out[h] = p
        if e.kind == "EP" then
          p.ep = p.ep + (r[2] or 0)
          if not e.undoOf and not e.undone then p.awards = p.awards + 1 end
        else
          p.gp = p.gp + (r[2] or 0)
          if e.item and e.item ~= "" and not e.undoOf and not e.undone then
            table.insert(p.items, { item = e.item, gp = r[2], spec = e.spec, alt = r[3] })
          end
        end
      end
    end
  end
  return out
end

-- the night's players with EP/GP now and before, and their place among
-- them by PR: { {name=, ep=, gp=, ep0=, gp0=, pr=, pr0=, place=, place0=, got=} }
function I:NightStandings(key)
  local base = sepgp.VARS.basegp
  local rows = {}
  for name, got in pairs(self:Tonight(key)) do
    local ep, gp = sepgp:get_ep_v3(name), sepgp:get_gp_v3(name)
    if ep and gp then
      local ep0, gp0 = math.max(0, ep - got.ep), math.max(base, gp - got.gp)
      table.insert(rows, { name = name, ep = ep, gp = gp, ep0 = ep0, gp0 = gp0, pr = pr(ep, gp), pr0 = pr(ep0, gp0), got = got })
    end
  end
  local function place(field, pf)
    table.sort(rows, function(a, b) if a[field] ~= b[field] then return a[field] > b[field] end return a.name < b.name end)
    for i, r in ipairs(rows) do r[pf] = i end
  end
  place("pr0", "place0")
  place("pr", "place")
  return rows
end

-- One night as data, for the Raid Night cards (Summary is the same as text):
-- { label=, bosses = B:Night(key) or nil, rolled = { history entries },
--   ep = { {t=, ep=, reason=, raiders=, undone=, who=} }  (who: one player's award),
--   perRaider=, awards=, loot = { {t=, who=, item=, what=, spec=, gp=, undone=} },
--   missed = { names } or nil (no on-time award that night), players = n,
--   standings = NightStandings rows (the latest night only) }
function I:Night(key)
  local out = { ep = {}, loot = {}, rolled = {}, perRaider = 0, awards = 0, players = 0 }
  local entries = {}
  for _, e in ipairs(log()) do
    if e.kind ~= "NOTE" and not e.undoOf and self:NightKey(e.t) == key then table.insert(entries, e) end
  end
  for _, h in ipairs(sepgp_rollsMod and sepgp_rollsMod.history or {}) do
    if h.link and self:NightKey(h.t) == key then table.insert(out.rolled, h) end
  end
  out.bosses = sepgp_bossLog and sepgp_bossLog.Night and sepgp_bossLog:Night(key)
  local first = entries[1] or out.rolled[1]
  out.label = first and self:NightLabel(first.t) or key
  out.empty = table.getn(entries) == 0 and table.getn(out.rolled) == 0 and not out.bosses
  local onTime, gotRaidEP, seen = nil, {}, {}
  for _, e in ipairs(entries) do
    for _, r in ipairs(e.rows or {}) do
      if (e.kind == "EP" or e.kind == "GP") and not seen[r[1]] then seen[r[1]] = true out.players = out.players + 1 end
    end
    if e.kind == "EP" then
      if table.getn(e.rows) >= self.RAID_ROWS then
        table.insert(out.ep, { t = e.t, ep = e.rows[1][2] or 0, reason = e.reason or "Raid EP", raiders = table.getn(e.rows), undone = e.undone })
        if not e.undone then
          out.awards = out.awards + 1
          out.perRaider = out.perRaider + (e.rows[1][2] or 0)
          for _, r in ipairs(e.rows) do gotRaidEP[r[3] or r[1]] = true end
          if e.reason and string.find(e.reason, "^On time") then
            onTime = onTime or {}
            for _, r in ipairs(e.rows) do onTime[r[3] or r[1]] = true end
          end
        end
      else
        for _, r in ipairs(e.rows) do
          table.insert(out.ep, { t = e.t, ep = r[2] or 0, reason = e.reason or "Manual", who = r[3] or r[1], raiders = 1, undone = e.undone })
        end
      end
    elseif e.kind == "GP" then
      for _, r in ipairs(e.rows) do
        local hasItem = e.item and e.item ~= ""
        table.insert(out.loot, { t = e.t, who = r[3] or r[1], item = hasItem and e.item or nil,
          what = hasItem and self:PlainItem(e.item) or (e.reason or "Manual"), reason = hasItem and e.reason or nil,
          spec = e.spec, gp = r[2] or 0, undone = e.undone })
      end
    end
  end
  if onTime then
    out.missed = {}
    for who in pairs(gotRaidEP) do if not onTime[who] then table.insert(out.missed, who) end end
    table.sort(out.missed)
  end
  local latest = self:Nights(1)[1]
  if latest and latest.key == key then
    out.standings = self:NightStandings(key)
    table.sort(out.standings, function(a, b) return a.place < b.place end)
  end
  return out
end

-- End-of-raid wrap-up: the night's summary and how the standings moved
function I:WrapUp(key)
  key = key or self:NightKey()
  local lines = self:Summary(key)
  local rows = self:NightStandings(key)
  if table.getn(rows) > 0 then
    table.insert(lines, "")
    table.insert(lines, string.format("Standings after tonight (%d players):", table.getn(rows)))
    for _, r in ipairs(rows) do
      local move = r.place0 - r.place
      local arrow = (move > 0 and ("up " .. move)) or (move < 0 and ("down " .. -move)) or "same"
      table.insert(lines, string.format("  %2d. %s  PR %.2f (was %.2f, %s)  %+d EP  %+d GP", r.place, r.name, r.pr, r.pr0,
        arrow, r.got.ep, r.got.gp))
    end
  end
  return lines
end

-- PR at the end of each of the last `weeks` weeks, worked back from the
-- points now through the log (a decay is undone by its %; a reset, restore
-- or import is as far back as it goes). Oldest first: { {t=, pr=} } (pr nil
-- where the log doesn't reach).
function I:PRTrend(name, weeks)
  weeks = weeks or 8
  local holder = sepgp:epgpHolder(name) or name
  local ep, gp = sepgp:get_ep_v3(holder), sepgp:get_gp_v3(holder)
  if not (ep and gp) then return nil end
  local base = sepgp.VARS.basegp
  local now = time()
  local out = {}
  local l = log()
  local i = table.getn(l)
  local known = true
  for k = 0, weeks do
    local at = now - k * 7 * 86400
    -- undo every change after `at`
    while known and i >= 1 and l[i].t > at do
      local e = l[i]
      if e.kind == "EP" or e.kind == "GP" then
        for _, r in ipairs(e.rows or {}) do
          if r[1] == holder then
            if e.kind == "EP" then ep = math.max(0, ep - r[2]) else gp = math.max(base, gp - r[2]) end
          end
        end
      elseif e.kind == "NOTE" then
        local _, _, pct = string.find(e.reason or "", "^Decay ([%d%.]+)%%")
        local f = pct and (1 - tonumber(pct) / 100)
        if f and f > 0 then ep, gp = ep / f, math.max(base, gp / f)
        elseif sepgp_guard and sepgp_guard.everyone(e) then known = false end
      end
      i = i - 1
    end
    table.insert(out, 1, { t = at, pr = known and (ep / math.max(gp, base, 1)) or nil })
  end
  return out
end

-- Everyone's PR change over the last week, in one pass over the log.
-- now: { [holder] = { ep, gp } } as they are now. Returns { [holder] = delta },
-- "new" for a player who had no EP a week ago, nothing when it can't be known
-- (a restore or a whole-guild edit in the week).
function I:WeekChange(now, days)
  local since = time() - (days or 7) * 86400
  local base = sepgp.VARS.basegp
  local then_ = {}
  for name, v in pairs(now) do then_[name] = { v[1] or 0, v[2] or base } end
  local l = log()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if (e.t or 0) <= since then break end
    if e.kind == "EP" or e.kind == "GP" then
      for _, r in ipairs(e.rows or {}) do
        local t = then_[r[1]]
        if t then
          if e.kind == "EP" then t[1] = math.max(0, t[1] - (r[2] or 0))
          else t[2] = math.max(base, t[2] - (r[2] or 0)) end
        end
      end
    elseif e.kind == "NOTE" then
      local _, _, pct = string.find(e.reason or "", "^Decay ([%d%.]+)%%")
      local f = pct and (1 - tonumber(pct) / 100)
      if f and f > 0 then
        for _, t in pairs(then_) do t[1], t[2] = t[1] / f, math.max(base, t[2] / f) end
      elseif sepgp_guard and sepgp_guard.everyone(e) then
        return {}
      end
    end
  end
  local out = {}
  for name, v in pairs(now) do
    local t = then_[name]
    if t[1] <= 0 then
      if (v[1] or 0) > 0 then out[name] = "new" end
    else
      out[name] = (v[1] or 0) / math.max(v[2] or base, base, 1) - t[1] / math.max(t[2], base, 1)
    end
  end
  return out
end

-- one line for raid chat
function I:WrapUpLine(key)
  key = key or self:NightKey()
  local per, items, players = 0, 0, 0
  for _, e in ipairs(log()) do
    if self:NightKey(e.t) == key and not e.undoOf and not e.undone then
      if e.kind == "EP" and table.getn(e.rows or {}) >= self.RAID_ROWS then per = per + (e.rows[1][2] or 0) end
      if e.kind == "GP" and e.item and e.item ~= "" then items = items + table.getn(e.rows or {}) end
    end
  end
  for _ in pairs(self:Tonight(key)) do players = players + 1 end
  local bosses = sepgp_bossLog and sepgp_bossLog.Kills and sepgp_bossLog:Kills(key)
  return string.format("BoW-EPGP tonight: %s%d EP for each raider, %d items given to %d players. Thanks all!",
    bosses and (bosses .. " bosses, ") or "", per, items, players)
end

-- GLOBALS: sepgp, sepgp_historyMod, sepgp_insights
