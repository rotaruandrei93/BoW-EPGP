-- undogive.lua
-- Undo a give: after the master looter gives an item (EPGP
-- Award / Give to, or soft-reserve Award / Give), it can be put right:
--   Undo       the GP charge is undone (history.lua), the loot record goes,
--              and the raid is told the player should trade it back to you
--   Trade to   the GP charge and the loot record go to another player
--              (history.lua: historyMove), and the raid is told the player
--              should trade it to them
-- The game can't take an item back from a player: they trade it (a raid
-- message says so; no whispers). Each give keeps its
-- own Undo / Trade to on its row in the loot window (lootwindow.lua), with no
-- time limit; with the loot window closed, the last give gets a small bar at
-- the top of the screen for 2 minutes. /bowepgp undogive undoes the last.
-- Settings > Loot turns them off.
-- WoW 1.12 / Lua 5.0 compatible.

local U = {}
sepgp_undoGive = U
U.WINDOW = 120   -- seconds the bar at the top of the screen offers the last give
U.KEEP = 40      -- gives kept for the loot window's rows (no time limit there)

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return UnitName("player") end
local function pref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end
local function plain(s) return sepgp_insights and sepgp_insights:PlainItem(s) or (s or "") end

-- a give that went through (lootresolve.lua, lootwindow.lua, rolls.lua)
function sepgp:RecordGive(link, name)
  if not (link and name) then return end
  local g = { link = link, name = name, t = time(), at = GetTime() }
  U.gives = U.gives or {}
  -- the same give heard twice (the award and the loot window both say so)
  local n = table.getn(U.gives)
  local prev = U.gives[n]
  if prev and prev.name == name and plain(prev.link) == plain(link) and GetTime() - prev.at < 5 then
    table.remove(U.gives, n)
  end
  table.insert(U.gives, g)
  U.last = g
  U.dismissed = nil
  if pref("undoBar") then U:ShowBar() end
end

-- the gives kept, oldest first (the last U.KEEP)
function U:Gives()
  local list = self.gives or {}
  while table.getn(list) > self.KEEP do table.remove(list, 1) end
  self.gives = list
  return list
end

-- a give that can still be undone: g (from the loot window's row: no time
-- limit, the master looter decides), or with none the last, for 2 minutes
-- (the bar at the top of the screen, /bowepgp undogive)
function U:Current(g)
  local list = self:Gives()
  if g then
    for _, x in ipairs(list) do if x == g then return g end end
    return nil
  end
  local last = list[table.getn(list)]
  if last and GetTime() - last.at <= self.WINDOW then return last end
end

-- the newest give of an item (to name, if given) that wasn't undone or traded on
function U:For(link, name)
  local list = self:Gives()
  local want = plain(link)
  for i = table.getn(list), 1, -1 do
    local g = list[i]
    if plain(g.link) == want and (not name or g.name == name) then return g end
  end
end

-- the seconds left to undo a give
function U:Left(g)
  return math.max(0, self.WINDOW - (GetTime() - g.at))
end

-- the give is dealt with: it can't be undone again
function U:Done(g)
  local keep = {}
  for _, x in ipairs(self.gives or {}) do if x ~= g then table.insert(keep, x) end end
  self.gives = keep
  if self.last == g then self.last = keep[table.getn(keep)] end
  if self:Current() then self:PaintBar() else self:HideBar() end
  if sepgp_lootWin and sepgp_lootWin.Refresh then sepgp_lootWin:Refresh() end
end

-- the GP charge of the give in the EP/GP log, if there was one
function U:Charge(g)
  local H = sepgp_historyMod
  if not (H and H.store) then return end
  local l = H:store()
  local want = plain(g.link)
  local undone = {}
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if e.t < g.t - 15 then break end
    if e.undoOf then undone[e.undoOf] = true end
    if e.kind == "GP" and not e.undoOf and not e.undone and not undone[e.id] and plain(e.item) == want then
      for _, r in ipairs(e.rows or {}) do
        if r[1] == g.name or r[3] == g.name then return e end
      end
    end
  end
end

-- the loot record of the give (sepgp_looted), newest first
local function lootRecord(g)
  local li = sepgp.loot_index
  if type(sepgp_looted) ~= "table" or not li then return end
  local want = plain(g.link)
  for i = table.getn(sepgp_looted), 1, -1 do
    local d = sepgp_looted[i]
    if d[li.player] == g.name and plain(d[li.item]) == want then return i, d end
  end
end

-- the raid hears what to trade to whom (no whisper)
local function tell(g, text)
  if (GetNumRaidMembers() or 0) > 0 then SendChatMessage(text, "RAID") end
end

-- the give was a mistake: GP back, the loot record gone, the item asked back
function U:Undo(which)
  local g = self:Current(which)
  if not g then say("Nothing to undo: the last give can be undone here for 2 minutes (in the loot window, while its row is there).") return end
  local e = self:Charge(g)
  if e then
    -- not undone (not an officer: history.lua said why): stop here
    if not sepgp:historyUndo(e, "undo: given by mistake") then return end
  end
  local i = lootRecord(g)
  if i then
    table.remove(sepgp_looted, i)
    if sepgp_loot and sepgp_loot.Refresh then sepgp_loot:Refresh() end
  end
  tell(g, string.format("[Loot] %s went to %s by mistake%s: %s, please trade it back to %s.",
    g.link, g.name, e and " (GP refunded)" or "", g.name, me()))
  self:Done(g)
  return true
end

-- the item should have gone to newName: the GP and the record go to them,
-- and the one who got it trades it over (Trade to)
function U:Move(newName, which)
  local g = self:Current(which)
  if not (g and newName and newName ~= g.name) then return end
  local e = self:Charge(g)
  if e then
    if table.getn(e.rows or {}) ~= 1 then say("That charge covered several players: undo it instead.") return end
    if not sepgp:historyMove(e, newName) then return end
  else
    local _, d = lootRecord(g)
    if d then
      local li = sepgp.loot_index
      d[li.player] = newName
      d[li.player_c] = newName
      if sepgp_loot and sepgp_loot.Refresh then sepgp_loot:Refresh() end
    end
  end
  tell(g, string.format("[Loot] %s is %s's, not %s's%s: %s, please trade it to %s.",
    g.link, newName, g.name, e and " (the GP moved with it)" or "", g.name, newName))
  self:Done(g)
  return true
end

-- the raid, for Trade to (out of the raid: just the names you know)
function U:MoveMenu(owner, which)
  local g = self:Current(which)
  if not g then return end
  local names = {}
  for i = 1, (GetNumRaidMembers() or 0) do
    local n = GetRaidRosterInfo(i)
    if n and n ~= g.name then table.insert(names, n) end
  end
  table.sort(names)
  local items = {}
  local per = 12
  for i, n in ipairs(names) do
    if math.mod(i - 1, per) == 0 then
      table.insert(items, { text = i == 1 and "Trade to" or " ", title = true, newColumn = i > 1 })
    end
    local who = n
    table.insert(items, { text = who, func = function() U:Move(who, g) end })
  end
  if table.getn(items) == 0 then table.insert(items, { text = "Nobody in the raid", title = true }) end
  sepgp_ui:OpenMenu(owner, items, 160)
end

---------------------------------------------------------------------------
-- The bar: "Gave [item] to Name · 1:45   [Undo] [Trade to] [x]"
-- (with the loot window open, its own bottom strip shows it instead)
---------------------------------------------------------------------------
function U:Bar()
  if self.bar then return self.bar end
  local K = sepgp_ui.kit
  local f = CreateFrame("Frame", "BoWEPGPUndoGiveBar", UIParent)
  f:SetWidth(460) f:SetHeight(30)
  f:SetFrameStrata("DIALOG")
  f:SetPoint("TOP", UIParent, "TOP", 0, -96)
  K.flat(f, 0.06, 0.06, 0.07, 0.96, 0.42, 0.35, 0.12)
  f.close = K.button(f, "x", function() U.dismissed = U:Current() U:HideBar() end, true)
  f.close:SetWidth(22) f.close:SetHeight(20)
  f.close:SetPoint("RIGHT", f, "RIGHT", -5, 0)
  f.move = K.button(f, "Trade to", function() U:MoveMenu(this) end)
  f.move:SetHeight(20)
  f.move:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
  f.undo = K.button(f, "Undo", function() U:Undo() end)
  f.undo:SetHeight(20)
  f.undo:SetPoint("RIGHT", f.move, "LEFT", -4, 0)
  f.text = K.text(f, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  f.text:SetPoint("LEFT", f, "LEFT", 10, 0)
  f.text:SetPoint("RIGHT", f.undo, "LEFT", -8, 0)
  f.text:SetHeight(14)
  f.text.sepgpTruncates = true
  f:SetScript("OnUpdate", function()
    this.tick = (this.tick or 0) - (arg1 or 0)
    if this.tick > 0 then return end
    this.tick = 0.5
    U:PaintBar()
  end)
  f:Hide()
  self.bar = f
  return f
end

-- "1:45"
function U.Clock(s)
  s = math.floor(s)
  return string.format("%d:%02d", math.floor(s / 60), math.mod(s, 60))
end

-- the loot window is open (as master looter): it shows the give itself
local function inLootWindow()
  local LW = sepgp_lootWin
  return LW and LW.Active and LW:Active() and LW.ShowsGives and LW:ShowsGives()
end

function U:PaintBar()
  local f, g = self.bar, self:Current()
  if not (f and g) or self.dismissed == g or inLootWindow() then if f then f:Hide() end return end
  f.text:SetText(string.format("Gave %s to %s  |cffa8a8a8%s|r", g.link, g.name, U.Clock(self:Left(g))))
end

function U:ShowBar()
  local f = self:Bar()
  if inLootWindow() then
    f:Hide()
    if sepgp_lootWin.Refresh then sepgp_lootWin:Refresh() end
    return
  end
  if not self:Current() or self.dismissed == self:Current() then f:Hide() return end
  self:PaintBar()
  f:Show()
end

function U:HideBar()
  if self.bar then self.bar:Hide() end
end
