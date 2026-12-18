-- srprompts.lua
-- Two small prompts for soft-reserves (srsheet.lua):
--  * raiders: "You haven't soft-reserved for Zul'Gurub yet  [Choose items]"
--    when they're in the raid and its sheet is open
--  * the sheet's opener: "Katy joined after soft-reserves locked  [Let them
--    pick]" (15 minutes, for them only)
-- WoW 1.12 / Lua 5.0 compatible.

sepgp_srPrompts = {}
local P = sepgp_srPrompts
local SS = sepgp_srsheet

local function pref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end
local function me() return UnitName("player") end

local function bar(name, y)
  local K = sepgp_ui.kit
  -- (the Blizzard look: taller, for the game's thick border, and the
  -- second bar lower to match)
  local blz = sepgp_ui.Blizz()
  if blz and y < -150 then y = y - 14 end
  local edge = blz and 14 or 5
  local f = CreateFrame("Frame", name, UIParent)
  f:SetWidth(640) f:SetHeight(blz and 44 or 30)
  f:SetFrameStrata("DIALOG")
  f:SetPoint("TOP", UIParent, "TOP", 0, y)
  K.flat(f, 0.06, 0.06, 0.07, 0.96, 0.42, 0.35, 0.12)
  -- the text, then "not now" (plain), then the main one, gold, last
  f.yes = K.primary(f, "OK", function() end)
  f.yes:SetHeight(20)
  f.yes:SetPoint("RIGHT", f, "RIGHT", -edge, 0)
  f.no = K.button(f, "Later", function() this:GetParent():Hide() end)
  f.no:SetHeight(20)
  f.no:SetPoint("RIGHT", f.yes, "LEFT", -6, 0)
  f.text = K.text(f, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  f.text:SetPoint("LEFT", f, "LEFT", edge + 5, 0)
  f.text:SetPoint("RIGHT", f.no, "LEFT", -8, 0)
  -- it drops in from above and fades in; its main button shines once
  f:SetScript("OnShow", function()
    local A = sepgp_anim
    if not (A and A:On("windows")) then return end
    A:Tween(f, "drop", 0, 1, A:Dur("windows", 0.35), function(o, v)
      o:SetAlpha(v)
      o:ClearAllPoints()
      o:SetPoint("TOP", UIParent, "TOP", 0, y + (1 - v) * 24)
    end, function() if f.yes.Flash then f.yes:Flash() end end, A.ease.back or A.ease.out)
  end)
  f.text:SetHeight(14)
  f.text.sepgpTruncates = true
  f:Hide()
  return f
end

---------------------------------------------------------------------------
-- "You haven't soft-reserved yet"
---------------------------------------------------------------------------
P.later = {}   -- sheet id -> true: "Later" pressed (this session)

-- the open sheet of the raid I'm in that I have nothing on (nearest first)
function P:Missing()
  if (GetNumRaidMembers() or 0) == 0 then return end
  local best
  for _, s in ipairs(SS:List()) do
    if SS:Current(s) and not SS:IsLockedFor(s) and table.getn(SS:PicksOf(s, me())) == 0 and not self.later[s.id] then
      if not best or math.abs((s.raidAt or 0) - time()) < math.abs((best.raidAt or 0) - time()) then best = s end
    end
  end
  return best
end

function P:Remind()
  if not self.remind then
    local f = bar("BoWEPGPSRRemind", -132)
    f.no:SetScript("OnClick", function() if f.sheet then P.later[f.sheet.id] = true end f:Hide() end)
    f.yes:SetLabel("Choose Items")
    f.yes:SetScript("OnClick", function()
      f:Hide()
      if f.sheet then
        sepgp_ui:Open("softres")
        sepgp_ui:GoSoftRes("s:" .. f.sheet.id)
      end
    end)
    self.remind = f
  end
  return self.remind
end

function P:Check()
  local f = self.remind
  local s = pref("srRemind") and self:Missing()
  if not s then if f then f:Hide() end return end
  f = self:Remind()
  f.sheet = s
  local lock = ""
  if s.lockAt and not s.locked then lock = ", locks " .. date("%H:%M", s.lockAt) end
  f.text:SetText(string.format("You haven't soft-reserved for |cffffd100%s|r yet |cffa8a8a8(%d each%s)|r",
    s.title or s.zone or "the raid", s.per or 1, lock))
  f:Show()
end

-- a few seconds after the raid, the zone or a sheet changes
local tick = CreateFrame("Frame")
tick:Hide()
tick:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t > 0 then return end
  this:Hide()
  P:Check()
end)
function P:Soon(secs)
  if tick:IsShown() and (tick.t or 0) < (secs or 3) then return end
  tick.t = secs or 3
  tick:Show()
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() P:Soon(event == "PLAYER_ENTERING_WORLD" and 25 or 3) end)

---------------------------------------------------------------------------
-- "Katy joined after soft-reserves locked: let them pick?"
---------------------------------------------------------------------------
P.lateQueue = {}

function P:Late()
  if not self.late then
    local f = bar("BoWEPGPSRLate", -168)
    f.no:SetLabel("No")
    f.no:SetScript("OnClick", function() P:NextLate() end)
    f.yes:SetLabel("Let Them Pick (15 min)")
    f.yes:SetScript("OnClick", function()
      local okL, why = SS:LetPick(f.sheet, f.name)
      if not okL and why and sepgp then sepgp:defaultPrint(why) end
      P:NextLate()
    end)
    self.late = f
  end
  return self.late
end

function P:AskLate(s, name)
  table.insert(self.lateQueue, { s = s, name = name })
  local f = self:Late()
  if not f:IsShown() then self:NextLate() end
end

function P:NextLate()
  local f = self:Late()
  local q = table.remove(self.lateQueue, 1)
  -- (they reserved meanwhile, or left: skip)
  while q and table.getn(SS:PicksOf(q.s, q.name)) > 0 do q = table.remove(self.lateQueue, 1) end
  if not q then f:Hide() return end
  f.sheet, f.name = q.s, q.name
  f.text:SetText(string.format("|cffffd100%s|r joined after soft-reserves locked, with nothing reserved.", q.name))
  f:Show()
end

-- GLOBALS: sepgp, sepgp_srPrompts, sepgp_srsheet, sepgp_ui, sepgp_anim
