-- mynight.lua
-- "Your night": when you leave the raid, a small window with what the night
-- did for you: EP earned, items won, your PR and your place among the
-- night's raiders before and after, your attendance. /bowepgp mynight (or
-- the minimap menu) shows it again; Settings > Alerts turns it off.
-- Loaded after fx.lua. WoW 1.12 / Lua 5.0 compatible.

local M = {}
sepgp_mynight = M
local A, UI, I = sepgp_anim, sepgp_ui, sepgp_insights

local function me() return sepgp._playerName or UnitName("player") end

-- whose points are mine tonight (my main's, when I raid on an alt)
function M:Holder(key)
  local name = me()
  for _, e in ipairs(sepgp_historyMod:store()) do
    if I:NightKey(e.t) == key then
      for _, r in ipairs(e.rows or {}) do
        if r[1] == name or r[3] == name then return r[1] end
      end
    end
  end
end

-- the lines, or nil when the night has nothing for me
function M:Lines(key)
  key = key or I:NightKey()
  local holder = self:Holder(key)
  if not holder then return nil end
  local mine
  for _, r in ipairs(I:NightStandings(key)) do if r.name == holder then mine = r end end
  if not mine then return nil end
  local all = table.getn(I:NightStandings(key))
  local lines = {}
  local function add(s) table.insert(lines, s) end
  add(string.format("|cffffd100%s|r", I:NightLabel(time())))
  local g = mine.got
  add(string.format("|cff7bd88f%+d EP|r from %d award%s%s", g.ep, g.awards, g.awards == 1 and "" or "s",
    holder ~= me() and (" (on " .. holder .. "'s points)") or ""))
  if table.getn(g.items) > 0 then
    for _, it in ipairs(g.items) do
      add(string.format("Won %s%s, %d GP", it.item, it.spec and (" (" .. it.spec .. ")") or "", it.gp or 0))
    end
  else
    add("No items tonight.")
  end
  local move = mine.place0 - mine.place
  add(string.format("PR %.2f |cffa8a8a8(was %.2f)|r", mine.pr, mine.pr0))
  add(string.format("Place %d of %d tonight |cffa8a8a8(%s)|r", mine.place, all,
    (move > 0 and ("up " .. move)) or (move < 0 and ("down " .. -move)) or "same as before"))
  local att, of = I:Attendance(I.ATT_NIGHTS)
  if att[holder] then add(string.format("Raid nights: %d of the last %d", att[holder], of)) end
  return lines
end

local function frame()
  if M.frame then return M.frame end
  local f = CreateFrame("Frame", "BoWEPGPMyNight", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  f:SetWidth(330) f:SetHeight(150)
  f:SetPoint("TOP", UIParent, "TOP", 0, -150)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  UI.flat(f, 0.05, 0.05, 0.06, 0.97, 0.42, 0.35, 0.12)
  table.insert(UISpecialFrames, "BoWEPGPMyNight")
  local t = UI.text(f, "GameFontNormal")
  t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  t:SetText("Your night")
  local close = UI.closeButton(f)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
  f.lines = {}
  M.frame = f
  return f
end

function M:Show(key, quiet)
  local lines = self:Lines(key)
  if not lines then
    if not quiet then sepgp:defaultPrint("Nothing for you in the EP/GP log tonight.") end
    return
  end
  local f = frame()
  local y = -32
  for i, s in ipairs(lines) do
    local fs = f.lines[i]
    if not fs then
      fs = UI.text(f, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
      fs:SetWidth(306)
      f.lines[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", 12, y)
    fs:SetText(s)
    fs:Show()
    y = y - 16
  end
  for i = table.getn(lines) + 1, table.getn(f.lines) do f.lines[i]:Hide() end
  f:SetHeight(-y + 10)
  A:Open(f)
  return f
end

-- leaving the raid shows it once a night
local ev = CreateFrame("Frame")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:SetScript("OnEvent", function()
  local n = GetNumRaidMembers()
  if n > 0 then M.wasInRaid = true return end
  if not M.wasInRaid then return end
  M.wasInRaid = nil
  if A:Pref("nightSummary") == false then return end
  local key = I:NightKey()
  local st = UI:State()
  if st.nightShown == key then return end
  if M:Show(key, true) then st.nightShown = key end
end)

-- GLOBALS: sepgp, sepgp_mynight, sepgp_anim, sepgp_ui, sepgp_insights, sepgp_historyMod, sepgp_scale
