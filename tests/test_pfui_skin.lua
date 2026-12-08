-- pfUI skin for the minimap right-click menu (dewdrop_pfui_skin.lua).
dofile((arg[1] or ".") .. "/tests/lib.lua")

-- pfUI present, with the helpers the skin uses
local skinnedCount = 0
pfUI = { api = {
  SkinButton = function() end,
  CreateBackdrop = function() skinnedCount = skinnedCount + 1 end,
} }
pfUI_config = { appearance = { border = { background = "0,0,0,1" } } }
pfUI.api.GetStringColor = function() return 0, 0, 0, 1 end
local isLoaded = IsAddOnLoaded
IsAddOnLoaded = function(name) if name == "pfUI" then return 1 end return isLoaded(name) end

local D = AceLibrary("Dewdrop-2.0")
local menuOpen = false
D.GetOpenedParent = function() if menuOpen then return sepgp.frame end end

-- Fails the test instead of hanging the run if a loop never ends.
local function bounded(fn)
  local count = 0
  debug.sethook(function()
    count = count + 1
    if count > 20000 then debug.sethook(); error("did not finish (endless loop)") end
  end, "", 1000)
  local okr, err = pcall(fn)
  debug.sethook()
  if not okr then error(err, 2) end
end

-- a frame list whose last frame points back to the first one
local function cyclicFrames(n)
  local list = {}
  for i = 1, n do list[i] = CreateFrame("Frame") end
  local nextOf = {}
  for i = 1, n - 1 do nextOf[list[i]] = list[i + 1] end
  nextOf[list[n]] = list[1]
  EnumerateFrames = function(after)
    if after == nil then return list[1] end
    return nextOf[after]
  end
end

test("menu skin: a frame list that loops back on itself can't freeze the game", function()
  cyclicFrames(50)
  bounded(function() wow.advance(3) end)     -- idle: catching up after login
  menuOpen = true
  bounded(function() wow.advance(3) end)     -- the menu is open: full walks run
  menuOpen = false
  bounded(function() wow.advance(1) end)
end)

-- a Dewdrop level (child of UIParent) with its backdrop child
local function dewdropLevel()
  local level = CreateFrame("Frame")
  level.num, level.lastDirection = 1, "RIGHT"
  level.GetParent = function() return UIParent end
  level.GetFrameStrata = function() return "FULLSCREEN_DIALOG" end
  local bg = CreateFrame("Frame")
  bg.GetParent = function() return level end
  bg.GetObjectType = function() return "Frame" end
  level.GetChildren = function() return bg end
  return level, bg
end

test("menu skin: finds the menu under UIParent and never walks every frame", function()
  local walked = 0
  EnumerateFrames = function() walked = walked + 1 end
  local level, bg = dewdropLevel()
  local others = {}
  for i = 1, 2000 do others[i] = CreateFrame("Frame") end  -- e.g. Bagshui's windows
  table.insert(others, level)
  UIParent.GetChildren = function() return unpack(others) end
  local skinnedNow = {}
  pfUI.api.CreateBackdrop = function(f) skinnedNow[f] = true end
  menuOpen = true
  bounded(function() wow.advance(2) end)
  menuOpen = false
  bounded(function() wow.advance(0.5) end)
  ok(skinnedNow[bg], "the menu's backdrop was skinned")
  eq(walked, 0, "EnumerateFrames calls")
end)

test("menu skin: a menu level shown while the skin is working doesn't start it again", function()
  local level, bg = dewdropLevel()
  UIParent.GetChildren = function() return level end
  local calls = 0
  -- skinning the backdrop shows the level again, which runs its OnShow
  pfUI.api.CreateBackdrop = function(f)
    calls = calls + 1
    if level.__scripts.OnShow and calls < 100 then this = level level.__scripts.OnShow() end
  end
  menuOpen = true
  bounded(function() wow.advance(2.5) end)
  menuOpen = false
  ok(calls >= 1, "the menu was skinned")
  ok(calls < 5, "skinning didn't run again inside itself (" .. calls .. " calls)")
end)

runTests()
