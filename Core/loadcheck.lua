-- loadcheck.lua (loaded last)
-- At login: did every part of BoW-EPGP load? A file that stops on an error
-- leaves the rest of it undefined, and then (for minimap.lua) the minimap icon only
-- shows the library's stock menu and an empty tooltip. Say which part, and
-- what usually fixes it, instead of failing quietly.
-- WoW 1.12 / Lua 5.0 compatible.

local PARTS = {
  { "Core\\BoW-EPGP.lua", "the core", function() return type(sepgp) == "table" and sepgp._shared end },
  { "Core\\commands.lua", "the /bowepgp commands", function() return sepgp.cmdtable end },
  { "Core\\startup.lua", "the start at login", function() return rawget(sepgp, "OnEnable") end },
  { "Core\\tooltips.lua", "GP in tooltips", function() return sepgp.AddDataToTooltip end },
  { "Core\\comms.lua", "addon messages", function() return sepgp.addonComms end },
  { "Core\\epgp.lua", "EP and GP", function() return sepgp.get_ep_v3 end },
  { "Core\\externals.lua", "alts and external mains", function() return sepgp.parseAlt end },
  { "Loot\\bidround.lua", "bid rounds", function() return sepgp.startBidRound end },
  { "Loot\\drops.lua", "loot drops", function() return sepgp.onLootOpened end },
  { "Core\\lootstaff.lua", "banker and disenchanters", function() return sepgp.canManageLoot end },
  { "Loot\\lootlog.lua", "the loot list", function() return sepgp.processLoot end },
  { "Core\\group.lua", "raid and guild checks", function() return sepgp._isAdmin end },
  { "Loot\\lootdialogs.lua", "the loot popups", function() return sepgp.HookLootDropdown end },
  { "UI\\ui.lua", "the window", function() return type(sepgp_ui) == "table" and sepgp_ui.shared and sepgp_ui.shared.text end },
  { "UI\\forever.lua", "the ForeverUI look", function() return sepgp_ui.Forever end },
  { "UI\\blizz.lua", "the window's frames", function() return sepgp_ui.BlizzBox end },
  { "UI\\controls.lua", "the window's buttons", function() return sepgp_ui.shared.checkbox end },
  { "UI\\menus.lua", "menus", function() return sepgp_ui.shared.dropdown end },
  { "UI\\lists.lua", "lists", function() return sepgp_ui.shared.list end },
  { "UI\\window.lua", "the main window", function() return sepgp_ui.kit and sepgp_ui.kit.linkBox end },
  { "UI\\standingsui.lua", "the Standings page", function() return sepgp_ui.builders.standings end },
  { "UI\\pointsui.lua", "the Points page", function() return sepgp_ui.builders.points and sepgp_ui.builders.log end },
  { "UI\\lootui.lua", "the Loot page", function() return sepgp_ui.builders.loot and sepgp_ui.builders.wishlist end },
  { "UI\\reportsui.lua", "the reports", function() return sepgp_ui.Checklist end },
  { "UI\\softresui.lua", "the Soft-Res page", function() return sepgp_ui.builders.softres end },
  { "UI\\settingsui.lua", "the Settings page", function() return sepgp_ui.builders.prefs end },
  { "UI\\guildconfigui.lua", "the Guild Config page", function() return sepgp_ui.builders.settings and sepgp_ui.builders.backups end },
  { "UI\\minimap.lua", "the minimap menu and tooltip", function()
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
  for i = 1, math.min(3, table.getn(m)) do table.insert(names, m[i][1] .. " (" .. m[i][2] .. ")") end
  if table.getn(m) > 3 then table.insert(names, "and " .. (table.getn(m) - 3) .. " more") end
  local say = function(s) DEFAULT_CHAT_FRAME:AddMessage("|cffff8a6aBoW-EPGP:|r " .. s) end
  say("part of the addon didn't load: " .. table.concat(names, ", ") .. ".")
  say("If you just updated BoW-EPGP: exit the game completely and start it again. /reload doesn't load new files.")
  say("Otherwise it is usually fixed by deleting the Interface\\AddOns\\BoW-EPGP folder and unzipping the latest BoW-EPGP-v*.zip from the Releases page again (not the \"Source code\" zip, and not over an old copy).")
  say("If it still shows after that, /reload and send the error the game shows (or the text above) to your officers.")
end)
