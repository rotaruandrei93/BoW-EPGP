sepgp = AceLibrary("AceAddon-2.0"):new("AceConsole-2.0", "AceHook-2.1", "AceDB-2.0", "AceDebug-2.0", "AceEvent-2.0", "AceModuleCore-2.0", "FuBarPlugin-2.0")

---------------------------------------------------------------------------
-- How tall a wrapped FontString really is. Several estimates, the largest
-- wins: on some clients (seen at UI scale 0.64) GetHeight() and the string
-- widths come back ~20% small, so one of the estimates asks the client for
-- no size at all -- it counts characters against the width the text was given
-- (set with SetWidth by our own code). Too tall only leaves a small gap; too
-- short makes lines run into what's below.
-- fs: the FontString; lineH: height of one line (default: font size + 2)
---------------------------------------------------------------------------
function sepgp_textHeight(fs, lineH)
  local txt = fs and fs.GetText and fs:GetText() or ""
  local size = 12
  if fs and fs.GetFont then
    local _, sz = fs:GetFont()
    size = tonumber(sz) or size
  end
  lineH = lineH or (size + 2)
  if txt == "" then return lineH end
  -- what's drawn: no colour codes, links show only their [name]
  local plain = string.gsub(txt, "|c%x%x%x%x%x%x%x%x", "")
  plain = string.gsub(plain, "|r", "")
  plain = string.gsub(plain, "|H.-|h(.-)|h", "%1")
  local width = fs.sepgpWidth or (fs.GetWidth and fs:GetWidth()) or 0
  local lines = 0
  local _, nl = string.gsub(plain, "\n", "\n")
  if width and width > 20 then
    -- about half the font size per character (this font), plus a margin
    local perLine = math.max(1, math.floor(width / (size * 0.56)))
    for seg in string.gfind(plain .. "\n", "(.-)\n") do
      lines = lines + math.max(1, math.ceil(string.len(seg) / perLine))
    end
    -- the client's own measure, where it gives one
    local sw = fs.GetStringWidth and fs:GetStringWidth() or 0
    if nl == 0 and sw and sw > 0 then lines = math.max(lines, math.ceil((sw - 1) / width)) end
  else
    lines = nl + 1
  end
  lines = math.max(lines, nl + 1)
  local h = fs.GetHeight and fs:GetHeight() or 0
  if h and h > 0 then lines = math.max(lines, math.floor(h / lineH + 0.5)) end
  return math.max(1, lines) * lineH
end

sepgp:SetModuleMixins("AceDebug-2.0")
local D = AceLibrary("Dewdrop-2.0")
local BZ = AceLibrary("Babble-Zone-2.2")
local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local DF = AceLibrary("Deformat-2.0")
local G = AceLibrary("Gratuity-2.0")
local T = AceLibrary("Tablet-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
sepgp.VARS = {
  basegp = 10,
  minep = 0,
  baseaward_ep = 10,
  decay = 0.9,
  max = 1000,
  timeout = 60,
  minlevel = 55,
  bidtimer = 6,
  maxloglines = 500,
  prefix = "SEPGP_PREFIX",
  bop = C:Red("BoP"),
  boe = C:Yellow("BoE"),
  nobind = C:White("NoBind"),
  msgp = "Mainspec GP",
  osgp = "Offspec GP",
  bankde = "Bank-D/E",
  tmgp = "Transmog (0 GP)",
  flexgp = "Flex GP",
  reminder = C:Red("Unassigned"),
}
sepgp._playerName = (UnitName("player"))
local out = "|cff9664c8BoW-EPGP:|r %s"
-- what the core's other files use from this one
local shared = {}
sepgp._shared = shared
-- (bid round state lives in sepgp._runningBid / sepgp._bidsBlacklist: shared with bidpopup.lua, testmode.lua)
local partyUnit,raidUnit = {},{}
local hexColorQuality = {}
sepgp._bidsBlacklist = {}
local bidlink = {
  ["ms"]="|cffFF3333|Hshootybid:1:$ML|h[MS]|h|r",
  ["flex"]="|cffFFAA00|Hshootybid:3:$ML|h[FLEX]|h|r",
  ["os"]="|cff009900|Hshootybid:2:$ML|h[OS]|h|r",
  ["tm"]="|cff00FFFF|Hshootybid:4:$ML|h[TM]|h|r",
  ["pass"]="|cff999999|Hshootybid:5:$ML|h[PASS]|h|r"
}
do
  for i=1,40 do
    raidUnit[i] = "raid"..i
  end
  for i=1,4 do
    partyUnit[i] = "party"..i
  end
  for i=-1,6 do
    hexColorQuality[ITEM_QUALITY_COLORS[i].hex] = i
  end
end

-- for the files after this one
shared.bidlink = bidlink
shared.hexColorQuality = hexColorQuality
shared.out = out
shared.raidUnit = raidUnit
