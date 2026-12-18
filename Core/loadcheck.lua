-- loadcheck.lua (loaded last)
-- At login: did every part of BoW-EPGP load? A file that stops on an error
-- leaves the rest of it undefined, and then (for ui.lua) the minimap icon only
-- shows the library's stock menu and an empty tooltip. Say which part, and
-- what usually fixes it, instead of failing quietly.
-- WoW 1.12 / Lua 5.0 compatible.

local PARTS = {
  { "Core\\BoW-EPGP.lua", "the core", function() return type(sepgp) == "table" and sepgp.defaultPrint end },
  { "UI\\ui.lua", "the window, minimap menu and tooltip", function()
      return type(sepgp_ui) == "table" and rawget(sepgp, "OpenMenu") and rawget(sepgp, "OnTooltipUpdate")
        and rawget(sepgp, "OnClick") and sepgp_ui.MinimapMenu end },
  { "UI\\kit.lua", "the pages' shared parts", function() return sepgp_ui and sepgp_ui.kit and sepgp_ui.kit.primary end },
  { "UI\\calendarui.lua", "the Calendar and Resets pages", function() return sepgp_ui and sepgp_ui.builders and sepgp_ui.builders.calendar end },
  { "UI\\guildbankui.lua", "the Guild pages", function() return sepgp_ui and sepgp_ui.builders and sepgp_ui.builders.gbank end },
  { "Guild\\guildbank.lua", "the guild bank", function() return type(sepgp_gbank) == "table" and sepgp_gbank.HookVault end },
  { "Raid\\raidcal.lua", "the raid calendar", function() return type(sepgp_raidcal) == "table" end },
  { "UI\\anim.lua", "animations", function() return type(sepgp_anim) == "table" end },
  { "UI\\fx.lua", "alerts", function() return type(sepgp_fx) == "table" end },
  { "Core\\diag.lua", "the error log", function() return type(sepgp_diag) == "table" end },
}

local function missing()
  local out = {}
  for _, p in ipairs(PARTS) do
    local ok, v = pcall(p[3])
    if not (ok and v) then table.insert(out, p) end
  end
  return out
end
sepgp_loadcheck = missing

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
  local m = missing()
  if table.getn(m) == 0 then return end
  local names = {}
  for _, p in ipairs(m) do table.insert(names, p[1] .. " (" .. p[2] .. ")") end
  local say = function(s) DEFAULT_CHAT_FRAME:AddMessage("|cffff8a6aBoW-EPGP:|r " .. s) end
  say("part of the addon didn't load: " .. table.concat(names, ", ") .. ".")
  say("Usually fixed by deleting the Interface\\AddOns\\BoW-EPGP folder and unzipping the latest BoW-EPGP-v*.zip from the Releases page again (not the \"Source code\" zip, and not over an old copy).")
  say("If it still shows after that, /reload and send the error the game shows (or the text above) to your officers.")
end)
