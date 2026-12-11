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
local raidStatus,lastRaidStatus
local admin,sanitizeNote
local shooty_debugchat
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
local admincmd, membercmd = {type = "group", handler = sepgp, args = {
    bids = {
      type = "execute",
      name = L["Bids"],
      desc = "Print current bid status.",
      func = function()
        sepgp:printBidStatus()
      end,
      order = 1,
    },
    show = {
      type = "execute",
      name = L["Standings"],
      desc = L["Show Standings Table."],
      func = function()
        sepgp_ui:Open("standings")
      end,
      order = 2,
    },    
    clearloot = {
      type = "execute",
      name = L["ClearLoot"],
      desc = L["Clear Loot Table."],
      func = function()
        sepgp_looted = {}
        sepgp_loot:Refresh()
        sepgp:defaultPrint(L["Loot info cleared"])
      end,
      order = 3,
    },
    clearlogs = {
      type = "execute",
      name = L["ClearLogs"],
      desc = L["Clear Logs Table."],
      func = function()
        sepgp_log = {}
        sepgp_logs:Refresh()
        sepgp:defaultPrint(L["Logs cleared"])
      end,
      order = 4,
    },
    progress = {
      type = "execute",
      name = L["Progress"],
      desc = L["Print Progress Multiplier."],
      func = function()
        sepgp:defaultPrint(sepgp_progress)
      end,
      order = 5,
    },
    setprogress = {
      type = "text",
      name = "Set Progress",
      desc = "Set raid progress tier. Valid: T1, T2, T2.5, T3",
      get = function() return sepgp_progress end,
      set = function(v)
        local valid = { ["T1"]=true, ["T2"]=true, ["T2.5"]=true, ["T3"]=true }
        local val = string.upper(v)
        if valid[val] then
          sepgp_progress = val
          sepgp:defaultPrint("Progress set to: " .. val)
          sepgp:refreshPRTablets()
          sepgp:settingsChanged()
        else
          sepgp:defaultPrint("Invalid tier. Use: T1, T2, T2.5, or T3")
        end
      end,
      usage = "<T1|T2|T2.5|T3>",
      order = 6,
    },
    offspec = {
      type = "execute",
      name = L["Offspec"],
      desc = L["Print Offspec Price."],
      func = function()
        sepgp:defaultPrint(string.format("%s%%",sepgp_discount*100))
      end,
      order = 6,
    },    
    restart = {
      type = "execute",
      name = L["Restart"],
      desc = L["Restart BoW-EPGP if having startup problems."],
      func = function()
        sepgp:OnEnable()
        sepgp:defaultPrint(L["Restarted"])
      end,
      order = 7,
    },
    test = {
      type = "text",
      name = "Test Bid",
      desc = "Start a test bid cycle. Usage: /bowepgp test [gp_cost]",
      get = function() return "" end,
      set = function(v) sepgp:startTestBid(v) end,
      usage = "<gp_cost>",
      order = 8,
    },
    testend = {
      type = "execute",
      name = "End Test Bid",
      desc = "End a running test bid and announce results.",
      func = function() sepgp:endTestBid() end,
      order = 9,
    },
    -- Production parity with /bowepgp testend.
    -- Officers can manually end real bids and force the resolution
    -- popup, instead of waiting for the loot capture chain to fire it.
    ["end"] = {
      type = "execute",
      name = "End Bid",
      desc = "End the current bid cycle and force the resolution popup. Production version of /bowepgp testend.",
      func = function() sepgp:endBidNow() end,
      order = 9,
    },
    testbid = {
      type = "text",
      name = "Inject Test Bid",
      desc = "Inject a fake bid during test mode. Usage: /bowepgp testbid ms FakeName or /bowepgp testbid tm FakeName",
      get = function() return "" end,
      set = function(v) sepgp:injectTestBid(v) end,
      usage = "<keyword> <name>",
      order = 10,
    },
    delist = {
      type = "execute",
      name = "DE Roster List",
      desc = "Show all players on the disenchanter roster.",
      func = function() sepgp:deRosterList() end,
      order = 11,
    },
    extlist = {
      type = "execute",
      name = "External Mains List",
      desc = "List all external mains (players in other guilds) currently linked to a banker alt in this guild.",
      func = function() sepgp:externalMainsList() end,
      order = 12,
    },
    debuglog = {
      type = "execute",
      name = "Clear Debug Log",
      desc = "Clear the persistent debug log.",
      func = function()
        SEPGP_DEBUG_LOG = {}
        sepgp:defaultPrint("Debug log cleared.")
      end,
      order = 14,
    },
    testitem = {
      type = "text",
      name = "Test with Item ID",
      desc = "Start a test bid with a real item from prices.lua. Usage: /bowepgp testitem 21682",
      get = function() return "" end,
      set = function(v) sepgp:startTestWithItem(v) end,
      usage = "<itemId>",
      order = 15,
    },
    tradedone = {
      type = "text",
      name = "Trade Done",
      desc = "Manually clear a pending trade alert. Usage: /sepgp tradedone PlayerName",
      get = function() return "" end,
      set = function(v)
        local n = sepgp:clearPendingTradesFor(v)
        sepgp:adminSay(string.format("[TRADE] Manually cleared %d pending trade(s) for %s", n, tostring(v)))
      end,
      usage = "<name>",
      order = 12,
    },
    trades = {
      type = "execute",
      name = "Pending Trades",
      desc = "List trades still waiting to be completed.",
      func = function() sepgp:listPendingTrades() end,
      order = 13,
    },
    bid = {
      type = "execute",
      name = "Show Bid Window",
      desc = "Reopen the bid popup window if you closed it.",
      func = function() sepgp:RequestBidPopup() end,
      order = 11,
    },
    backup = {
      type = "execute",
      name = "Backup EPGP",
      desc = "Save a copy of everyone's EP/GP now (one is also made before every decay, reset and restore).",
      func = function()
        local _, n = sepgp:backupNotes("manual")
        sepgp:defaultPrint(string.format("Backed up EPGP of %d members. /bowepgp backups to list.", n))
      end,
      order = 16,
    },
    backups = {
      type = "execute",
      name = "List EPGP Backups",
      desc = "List saved EPGP backups (newest first).",
      func = function() sepgp:printBackups() end,
      order = 17,
    },
    restore = {
      type = "text",
      name = "Restore EPGP Backup",
      desc = "Put everyone's EP/GP back to a saved backup. Usage: /bowepgp restore 1  (numbers from /bowepgp backups)",
      get = function() return "" end,
      set = function(v) sepgp:requestRestore(v) end,
      usage = "<number>",
      order = 18,
    },
    history = {
      type = "text",
      name = "EP/GP History",
      desc = "Print a player's EP/GP history: what they got, for what, and from whom. Usage: /bowepgp history [name]  (no name = you)",
      get = function() return "" end,
      set = function(v) sepgp:printHistory(v) end,
      usage = "[name]",
      order = 19,
    },
    log = {
      type = "execute",
      name = "EP/GP Log Window",
      desc = "Open the EP/GP log: every award, with undo and move-GP on click.",
      func = function() sepgp_ui:Open("log") end,
      order = 20,
    },
    window = {
      type = "execute",
      name = "Open Window",
      desc = "Open the BoW-EPGP window (same as clicking the minimap icon).",
      func = function() sepgp_ui:Open() end,
      order = 22,
    },
    minimap = {
      type = "execute",
      name = "Minimap Icon",
      desc = "Show or hide the minimap icon.",
      func = function() sepgp_ui:ToggleMinimap() end,
      order = 23,
    },
    mode = {
      type = "text",
      name = "Loot mode",
      desc = "EPGP bids or soft-reserve rolls. auto = soft-reserve in Zul'Gurub, Ruins of Ahn'Qiraj and Lower Karazhan (in Tower of Karazhan: by the boss targeted, or a raid of 10 or fewer). Usage: /bowepgp mode auto | sr | epgp",
      get = function() return "" end,
      set = function(v) sepgp_softresMod:Command(v) end,
      usage = "auto | sr | epgp",
      order = 32,
    },
    softres = {
      type = "execute",
      name = "Soft-reserves",
      desc = "Open the Soft-res tab: import soft-reserves, see who reserved what, loot mode.",
      func = function() sepgp_ui:Open("softres") end,
      order = 33,
    },
    srmatch = {
      type = "text",
      name = "Match a soft-reserve name",
      desc = "A soft-reserve made under a misspelled name counts for the raider it was meant for. Usage: /bowepgp srmatch <reserved name> <raider>; /bowepgp srmatch <reserved name> undoes it.",
      get = function() return "" end,
      set = function(v) sepgp_softresMod:MatchCommand(v) end,
      usage = "<reserved name> [raider]",
      order = 34,
    },
    animations = {
      type = "text",
      name = "Animations",
      desc = "Turn the window's animations on or off (this character). They also pause by themselves while your frame rate is very low.",
      get = function() return sepgp_anim_off and "off" or "on" end,
      set = function(v) sepgp_anim:Command(v) end,
      usage = "on | off",
      order = 88,
    },
    winsound = {
      type = "text",
      name = "Sound when you win",
      desc = "The sound with the \"You won\" banner: on, off, or one of legendary, lootdrop, coins, jackpot, purse, counted, money, own (your own Sounds\\win.wav).",
      get = function() return sepgp_anim:Pref("sound") and "on" or "off" end,
      set = function(v) sepgp_fx:SoundCommand(v) end,
      usage = "on | off | <sound>",
      order = 89,
    },
    selfcheck = {
      type = "execute",
      name = "Self-check",
      desc = "Opens every tab and dialog of the window and lists errors and layout problems (cut-off text, buttons past the edge or on top of each other).",
      func = function() sepgp_diag:SelfCheckCommand() end,
      order = 90,
    },
    errors = {
      type = "execute",
      name = "Errors",
      desc = "BoW-EPGP's last errors and the last self-check, as text to copy.",
      func = function() sepgp_ui:Errors() end,
      order = 91,
    },
    report = {
      type = "text",
      name = "Report a problem",
      desc = "Everything needed to fix a problem (version, game client, UI scale, your other addons, settings, errors, a self-check) as one text to copy. Usage: /bowepgp report <what happened>",
      get = function() return "" end,
      set = function(v) sepgp_diag:ReportCommand(v) end,
      usage = "<what happened>",
      order = 92,
    },
    rehearse = {
      type = "text",
      name = "Rehearse a bid",
      desc = "Play master looter alone, out of a raid: a bid with fake bidders from the guild, the award box, then a roll. Nothing is said in chat or charged. Usage: /bowepgp rehearse [item]; /bowepgp rehearse stop",
      get = function() return "" end,
      set = function(v) sepgp_rehearsal:Start(v) end,
      usage = "[item] | stop",
      order = 35,
    },
    mynight = {
      type = "execute",
      name = "Your night",
      desc = "What tonight did for you: EP, items, your PR and place among tonight's raiders.",
      func = function() sepgp_mynight:Show() end,
      order = 38,
    },
    checklist = {
      type = "execute",
      name = "Start of raid checklist",
      desc = "Loot method, loot mode, soft-reserves, offline raiders, standby, on-time and boss EP, the addon check: what to look at before the first pull.",
      func = function() sepgp_ui:Checklist() end,
      order = 37,
    },
    undogive = {
      type = "execute",
      name = "Undo the last give",
      desc = "The last item you gave (2 minutes): its GP back, its loot record gone, the player asked to trade it back.",
      func = function() if sepgp_undoGive then sepgp_undoGive:Undo() end end,
      order = 35,
    },
    raidcheck = {
      type = "execute",
      name = "Raid addon check",
      desc = "Who in the raid has BoW-EPGP, and which version.",
      func = function() sepgp_ui:RaidCheck() end,
      order = 36,
    },
    item = {
      type = "text",
      name = "Item price and priority",
      desc = "An item's GP price and priority note, shared with the guild. Usage: /bowepgp item <item> opens it; /bowepgp item <item> <GP or -> [note] sets it.",
      get = function() return "" end,
      set = function(v) sepgp_itemInfo:Command(v) end,
      usage = "<item> [GP or -] [note]",
      order = 37,
    },
    changemain = {
      type = "text",
      name = "Change main",
      desc = "A player's new main takes over their EP and GP; the old main becomes their alt. Usage: /bowepgp changemain <old main> <new main>",
      get = function() return "" end,
      set = function(v)
        local _, _, a, b = string.find(v or "", "^%s*(%S+)%s+(%S+)")
        if a then sepgp:changeMain(a, b) else sepgp:defaultPrint("Usage: /bowepgp changemain <old main> <new main>") end
      end,
      usage = "<old main> <new main>",
      order = 38,
    },
    want = {
      type = "text",
      name = "Wishlist",
      desc = "Add an item to your wishlist (or remove it if it is there). Usage: /bowepgp want <shift-click an item>  (nothing = list it)",
      get = function() return "" end,
      set = function(v) sepgp_wishMod:Command(v) end,
      usage = "[item]",
      order = 30,
    },
    standby = {
      type = "text",
      name = "Standby",
      desc = "Put a player on standby (or take them off). They get raid EP while not in the raid. Usage: /bowepgp standby <name>  (nothing = list)",
      get = function() return "" end,
      set = function(v) sepgp:standbyCommand(v) end,
      usage = "[name]",
      order = 31,
    },
    undo = {
      type = "execute",
      name = "Undo Last Award",
      desc = "Undo the newest EP or GP award you made (asks first).",
      func = function() sepgp:undoLast() end,
      order = 21,
    },
  }},
{type = "group", handler = sepgp, args = {
    show = {
      type = "execute",
      name = L["Standings"],
      desc = L["Show Standings Table."],
      func = function()
        sepgp_ui:Open("standings")
      end,
      order = 1,
    },
    progress = {
      type = "execute",
      name = L["Progress"],
      desc = L["Print Progress Multiplier."],
      func = function()
        sepgp:defaultPrint(sepgp_progress)
      end,
      order = 2,
    },
    offspec = {
      type = "execute",
      name = L["Offspec"],
      desc = L["Print Offspec Price."],
      func = function()
        sepgp:defaultPrint(string.format("%s%%",sepgp_discount*100))
      end,
      order = 3,
    },
    restart = {
      type = "execute",
      name = L["Restart"],
      desc = L["Restart BoW-EPGP if having startup problems."],
      func = function() 
        sepgp:OnEnable()
        sepgp:defaultPrint(L["Restarted"])
      end,
      order = 4,
    },
    bid = {
      type = "execute",
      name = "Show Bid Window",
      desc = "Bring back the bid window for the current item.",
      func = function() sepgp:RequestBidPopup() end,
      order = 5,
    },
    window = {
      type = "execute",
      name = "Open Window",
      desc = "Open the BoW-EPGP window (same as clicking the minimap icon).",
      func = function() sepgp_ui:Open() end,
      order = 7,
    },
    mode = {
      type = "text",
      name = "Loot mode",
      desc = "EPGP bids or soft-reserve rolls. auto = soft-reserve in Zul'Gurub, Ruins of Ahn'Qiraj and Lower Karazhan (in Tower of Karazhan: by the boss targeted, or a raid of 10 or fewer). Usage: /bowepgp mode auto | sr | epgp",
      get = function() return "" end,
      set = function(v) sepgp_softresMod:Command(v) end,
      usage = "auto | sr | epgp",
      order = 32,
    },
    softres = {
      type = "execute",
      name = "Soft-reserves",
      desc = "Open the Soft-res tab: import soft-reserves, see who reserved what, loot mode.",
      func = function() sepgp_ui:Open("softres") end,
      order = 33,
    },
    srmatch = {
      type = "text",
      name = "Match a soft-reserve name",
      desc = "A soft-reserve made under a misspelled name counts for the raider it was meant for. Usage: /bowepgp srmatch <reserved name> <raider>; /bowepgp srmatch <reserved name> undoes it.",
      get = function() return "" end,
      set = function(v) sepgp_softresMod:MatchCommand(v) end,
      usage = "<reserved name> [raider]",
      order = 34,
    },
    animations = {
      type = "text",
      name = "Animations",
      desc = "Turn the window's animations on or off (this character). They also pause by themselves while your frame rate is very low.",
      get = function() return sepgp_anim_off and "off" or "on" end,
      set = function(v) sepgp_anim:Command(v) end,
      usage = "on | off",
      order = 88,
    },
    winsound = {
      type = "text",
      name = "Sound when you win",
      desc = "The sound with the \"You won\" banner: on, off, or one of legendary, lootdrop, coins, jackpot, purse, counted, money, own (your own Sounds\\win.wav).",
      get = function() return sepgp_anim:Pref("sound") and "on" or "off" end,
      set = function(v) sepgp_fx:SoundCommand(v) end,
      usage = "on | off | <sound>",
      order = 89,
    },
    selfcheck = {
      type = "execute",
      name = "Self-check",
      desc = "Opens every tab and dialog of the window and lists errors and layout problems (cut-off text, buttons past the edge or on top of each other).",
      func = function() sepgp_diag:SelfCheckCommand() end,
      order = 90,
    },
    errors = {
      type = "execute",
      name = "Errors",
      desc = "BoW-EPGP's last errors and the last self-check, as text to copy.",
      func = function() sepgp_ui:Errors() end,
      order = 91,
    },
    report = {
      type = "text",
      name = "Report a problem",
      desc = "Everything needed to fix a problem (version, game client, UI scale, your other addons, settings, errors, a self-check) as one text to copy. Usage: /bowepgp report <what happened>",
      get = function() return "" end,
      set = function(v) sepgp_diag:ReportCommand(v) end,
      usage = "<what happened>",
      order = 92,
    },
    want = {
      type = "text",
      name = "Wishlist",
      desc = "Add an item to your wishlist (or remove it if it is there). Usage: /bowepgp want <shift-click an item>  (nothing = list it)",
      get = function() return "" end,
      set = function(v) sepgp_wishMod:Command(v) end,
      usage = "[item]",
      order = 30,
    },
    minimap = {
      type = "execute",
      name = "Minimap Icon",
      desc = "Show or hide the minimap icon.",
      func = function() sepgp_ui:ToggleMinimap() end,
      order = 8,
    },
    history = {
      type = "text",
      name = "EP/GP History",
      desc = "Print a player's EP/GP history: what they got, for what, and from whom. Usage: /bowepgp history [name]  (no name = you)",
      get = function() return "" end,
      set = function(v) sepgp:printHistory(v) end,
      usage = "[name]",
      order = 6,
    },
  }}
  --[[{
    type = "execute",
    name = "Standings",
    desc = "Show Standings Table.",
    func = function()
      sepgp_standings:Toggle()
    end,
  }]]  
sepgp.cmdtable = function() 
  if (admin()) then
    return admincmd
  else
    return membercmd
  end
end
sepgp.bids_main,sepgp.bids_flex,sepgp.bids_off,sepgp.bids_tm,sepgp.bid_item = {},{},{},{},{}
sepgp.alts = {}

function sepgp:OnInitialize() -- ADDON_LOADED (1) unless LoD
  if sepgp_saychannel == nil then sepgp_saychannel = "GUILD" end
  if sepgp_decay == nil then sepgp_decay = sepgp.VARS.decay end
  if sepgp_minep == nil then sepgp_minep = sepgp.VARS.minep end
  if sepgp_bidtimer == nil then sepgp_bidtimer = sepgp.VARS.bidtimer end
  if sepgp_progress == nil then sepgp_progress = "T3" end
  if sepgp_discount == nil then sepgp_discount = 0.25 end
  if sepgp_altspool == nil then sepgp_altspool = false end
  if sepgp_altpercent == nil then sepgp_altpercent = 1.0 end
  if sepgp_log == nil then sepgp_log = {} end
  if sepgp_looted == nil then sepgp_looted = {} end
  if sepgp_debug == nil then sepgp_debug = {} end
  self:RegisterDB("sepgp_fubar")
  self:RegisterDefaults("char",{})
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnInitialize"})
end

function sepgp:OnEnable() -- PLAYER_LOGIN (2)
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnEnable"})
  sepgp._playerLevel = UnitLevel("player")
  sepgp.extratip = (sepgp.extratip) or CreateFrame("GameTooltip","shootyepgp_tooltip",UIParent,"GameTooltipTemplate")
  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(sepgp.extratip, function() sepgp_pfui.SkinTooltip(sepgp.extratip) end)
  end
  -- sepgp.name is the real addon folder name (AceAddon-2.0 sets it from
  -- the folder that was loaded), so this still resolves if the folder
  -- ever ends up with a different name than "BoW-EPGP".
  sepgp._versionString = GetAddOnMetadata(sepgp.name or "BoW-EPGP","Version") or GetAddOnMetadata("BoW-EPGP","Version") or "?"
  sepgp._websiteString = GetAddOnMetadata(sepgp.name or "BoW-EPGP","X-Website") or GetAddOnMetadata("BoW-EPGP","X-Website")

  -- Register standalone slash commands for DE roster (bypass AceConsole formatting)
  SLASH_SEPGP_DEADD1 = "/deadd"
  SlashCmdList["SEPGP_DEADD"] = function(msg)
    sepgp:deRosterAdd(msg)
  end
  SLASH_SEPGP_DEREMOVE1 = "/deremove"
  SlashCmdList["SEPGP_DEREMOVE"] = function(msg)
    sepgp:deRosterRemove(msg)
  end
  SLASH_SEPGP_BANKER1 = "/banker"
  SlashCmdList["SEPGP_BANKER"] = function(msg)
    sepgp:SetBanker(msg)
  end
  SLASH_SEPGP_NOBID1 = "/nobid"
  SlashCmdList["SEPGP_NOBID"] = function(msg)
    sepgp:SetNoBidTarget(msg)
  end
  SLASH_SEPGP_DELIST1 = "/delist"
  SlashCmdList["SEPGP_DELIST"] = function(msg)
    sepgp:deRosterList()
  end
  
  if (IsInGuild()) then
    if (GetNumGuildMembers()==0) then
      GuildRoster()
    end
  end

  self:RegisterEvent("GUILD_ROSTER_UPDATE",function() 
      -- PERF: the roster/notes changed on the client; cached lookups must be
      -- re-validated. This is O(1) - the real work happens lazily.
      sepgp:rosterChanged()
      if (arg1) then -- member join /leave / note edit
        sepgp:SetRefresh(true, true)
      end
    end)
  self:RegisterEvent("RAID_ROSTER_UPDATE",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("PARTY_MEMBERS_CHANGED",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("PLAYER_ENTERING_WORLD",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("CHAT_MSG_RAID","captureLootCall")
  self:RegisterEvent("CHAT_MSG_RAID_LEADER","captureLootCall")
  self:RegisterEvent("CHAT_MSG_RAID_WARNING","captureLootCall")
  self:RegisterEvent("CHAT_MSG_WHISPER","captureBid")
  self:RegisterEvent("CHAT_MSG_LOOT","captureLoot")
  self:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED","tradeLoot")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE","tradeLoot")
  -- Trade completion tracking
  self:RegisterEvent("TRADE_SHOW", function()
    if UnitExists("target") then
      local tradeName = UnitName("target") or UnitName("NPC") or "?"
      sepgp:writeDebugLog("TRADE_OPEN | target=" .. tradeName)
    end
  end)
  self:RegisterEvent("TRADE_CLOSED", function()
    sepgp:writeDebugLog("TRADE_CLOSED")
  end)
  -- Feature 3: Show epic+ loot when corpse is opened
  self:RegisterEvent("LOOT_OPENED","onLootOpened")

  if AceLibrary("AceEvent-2.0"):IsFullyInitialized() then
    self:AceEvent_FullyInitialized()
  else
    self:RegisterEvent("AceEvent_FullyInitialized")
  end
end

function sepgp:OnDisable()
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnDisable"})
  self:UnregisterAllEvents()
end

function sepgp:AceEvent_FullyInitialized() -- SYNTHETIC EVENT, later than PLAYER_LOGIN, PLAYER_ENTERING_WORLD (3)
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="AceEvent_FullyInitialized"})
  if self._hasInitFull then return end
  
  for i=1,NUM_CHAT_WINDOWS do
    local tab = getglobal("ChatFrame"..i.."Tab")
    local cf = getglobal("ChatFrame"..i)
    local tabName = tab:GetText()
    if tab ~= nil and (string.lower(tabName) == "debug") then
      shooty_debugchat = cf
      ChatFrame_RemoveAllMessageGroups(shooty_debugchat)
      shooty_debugchat:SetMaxLines(1024)
      break
    end
  end

  local delay = 2
  if self:IsEventRegistered("AceEvent_FullyInitialized") then
    self:UnregisterEvent("AceEvent_FullyInitialized")
    delay = 3
  end  
  if not self:IsEventScheduled("shootyepgpChannelInit") then
    self:ScheduleEvent("shootyepgpChannelInit",self.delayedInit,delay,self)
  end

  -- if pfUI loaded, skin the extra tooltip
  if not IsAddOnLoaded("pfUI-addonskins") then
    if (pfUI) and pfUI.api and pfUI.api.CreateBackdrop and pfUI_config and pfUI_config.tooltip and pfUI_config.tooltip.alpha then
      pfUI.api.CreateBackdrop(sepgp.extratip,nil,nil,tonumber(pfUI_config.tooltip.alpha))
    end
  end
  -- hook GiveMasterLoot to catch loot assign to members too far for chat parsing
  self:SecureHook("GiveMasterLoot")
  -- hook SetItemRef to parse our client bid links
  self:Hook("SetItemRef")
  -- hook tooltip to add our GP values
  self:TipHook()
  -- hook LootFrameItem_OnClick to add our own click handlers for bid calls
  self:SecureHook("LootFrameItem_OnClick")
  -- hook ContainerFrameItemButton_OnClick to add our own click handlers for bid calls
  self:Hook("ContainerFrameItemButton_OnClick")
  -- hook pfUI loot module :(
  if pfUI ~= nil and pfUI.loot ~= nil and type(pfUI.loot.UpdateLootFrame) == "function" then
    self:SecureHook(pfUI.loot, "UpdateLootFrame", "pfUI_UpdateLootFrame")
  end
  -- add Banker / Disenchanter shortcuts to the master loot menu
  self:HookLootDropdown()
  self._hasInitFull = true
end


function sepgp:TipHook()
  self:SecureHook(GameTooltip, "SetHyperlink", function(this, itemstring)
    sepgp:AddDataToTooltip(GameTooltip, nil, itemstring)
  end)
  self:SecureHook(GameTooltip, "SetBagItem", function(this, bag, slot)
    local itemLink = GetContainerItemLink(bag, slot)
    local ml_tip
    if (itemLink) then
      local is_master = (sepgp:lootMaster()) and true or nil
      local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
      if (link_found) then
        local bind = is_master and (self:itemBinding(itemString) or "") or ""
        ml_tip = is_master and bind == sepgp.VARS.boe
        if (ml_tip) then
          local frame = GetMouseFocus()
          -- only a button that is this very bag slot (the game's bags, and
          -- bag addons built on its item button, like pfUI's): Alt+middle
          -- click needs the middle button registered. Other bag addons'
          -- buttons (Bagshui, ...) set up their clicks themselves.
          local par = frame and frame.GetParent and frame:GetParent()
          local isSlot = frame and frame.GetID and par and par.GetID
            and frame:GetID() == slot and par:GetID() == bag
          if (frame) and isSlot and (frame.IsFrameType ~= nil) and (frame:IsFrameType("Button")) then
            if not (frame._hasExtraClicks) then
              frame:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
              frame._hasExtraClicks = true              
            end
          end
        end
      end
    end
    sepgp:AddDataToTooltip(GameTooltip, itemLink, nil, ml_tip)
  end
  )
  self:SecureHook(GameTooltip, "SetLootItem", function(this, slot)
    local is_master = (sepgp:lootMaster()) and true or nil
    if (is_master) then
      local frame = GetMouseFocus()
      if (frame) and (frame.IsFrameType ~= nil) and (frame:IsFrameType("Button"))  then
        if not (frame._hasExtraClicks) then
          frame:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
          frame._hasExtraClicks = true              
        end
      end
    end
    sepgp:AddDataToTooltip(GameTooltip, GetLootSlotLink(slot), nil, is_master)
  end
  )
  self:SecureHook(GameTooltip, "SetLootRollItem", function(this, id)
    sepgp:AddDataToTooltip(GameTooltip, GetLootRollItemLink(id))
  end
  ) 
  self:HookScript(GameTooltip, "OnHide", function()
    if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
    self.hooks[GameTooltip]["OnHide"]()
  end
  )
  self:HookScript(ItemRefTooltip, "OnHide", function()
    if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
    self.hooks[ItemRefTooltip]["OnHide"]()
  end
  )
  if (AtlasLootTooltip) then
    self:SecureHook(AtlasLootTooltip, "SetHyperlink", function(this, itemstring)
      sepgp:AddDataToTooltip(AtlasLootTooltip,nil,itemstring)
    end)
    self:HookScript(AtlasLootTooltip, "OnHide", function()
      if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
      self.hooks[AtlasLootTooltip]["OnHide"]()
    end)
  end
end

function sepgp:delayedInit()
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="delayedInit"})
  -- migrate EPGP storage if needed
  self:parseVersion(sepgp._versionString)
  local major_ver = self._version.major or 0
  -- Added nil check for migration function to prevent Lua error
  -- when a migration path doesn't exist (e.g. v3tov5 skipping v4). Previously
  -- crashed with "attempt to call field '?' (a nil value)" on guild leaders.
  if IsGuildLeader() and ( (sepgp_dbver == nil) or (major_ver > sepgp_dbver) ) then
    local migrationName = string.format("v%dtov%d",(sepgp_dbver or 2),major_ver)
    if sepgp[migrationName] then
      sepgp[migrationName](sepgp)
    else
      self:defaultPrint(string.format("BoW-EPGP: No migration needed (%s), updating dbver.", migrationName))
      sepgp_dbver = major_ver
    end
  end
  -- init comms
  self:RegisterChatCommand({"/bowepgp"},self.cmdtable())
  self:RegisterEvent("CHAT_MSG_ADDON","addonComms")  
  -- broadcast our version
  local addonMsg = string.format("VERSION;%s;%d",sepgp._versionString,major_ver)
  self:addonMessage(addonMsg,"GUILD")
  if (IsGuildLeader()) then
    self:shareSettings()
  end
  -- safe officer note setting when we are admin
  if (admin()) then
    if not self:IsHooked("GuildRosterSetOfficerNote") then
      self:Hook("GuildRosterSetOfficerNote")
    end
  end
  self:defaultPrint(string.format(L["v%s Loaded."],sepgp._versionString))
end

function sepgp:AddDataToTooltip(tooltip,itemlink,itemstring,is_master)
  local price
  if (itemstring) then
    price = sepgp_prices:GetPrice(itemstring,sepgp_progress)
  elseif (itemlink) then
    price = sepgp_prices:GetPrice(itemlink,sepgp_progress)
  end
  if not price then return end
  local line_limit, left1,right1
  if (is_master) then 
    line_limit = 27 
    left1,right1 = C:Yellow(L["Alt Click/RClick/MClick"]), C:Orange(L["Call for: MS/OS/Both"])
  else 
    line_limit = 28 
  end
  local nowt = GetTime()
  if not self._tipEPGP or (nowt - self._tipEPGP.t) > 10 then
    self._tipEPGP = { t = nowt, ep = (self:get_ep_v3(self._playerName) or 0), gp = (self:get_gp_v3(self._playerName) or sepgp.VARS.basegp) }
  end
  local ep,gp = self._tipEPGP.ep, self._tipEPGP.gp
  local off_price = math.floor(price*sepgp_discount)
  local pr,new_pr,new_pr_off = ep/gp, ep/(gp+price), ep/(gp+off_price)
  local pr_delta = new_pr - pr
  local pr_delta_off = new_pr_off - pr
  local textRight = string.format(L["GP:|cff32cd32%d|r GP_OS:|cff20b2aa%d|r"],price,off_price)
  local textRight2 = string.format(L["pr:|cffff0000%.02f|r(%.02f) pr_os:|cffff0000%.02f|r(%.02f)"],pr_delta,new_pr,pr_delta_off,new_pr_off)
  if (tooltip:NumLines() < line_limit) then
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("|cff9664c8BoW-EPGP|r",textRight)
    tooltip:AddDoubleLine(" ",textRight2)
    if (is_master) then
      tooltip:AddDoubleLine(left1,right1)
    end
    tooltip:Show()
  else
    sepgp.extratip:ClearLines()
    sepgp.extratip:SetOwner(tooltip,"ANCHOR_NONE")
    sepgp.extratip:ClearAllPoints()
    if (EnhTooltip) and EnhancedTooltip:IsVisible() then
      sepgp.extratip:SetPoint("BOTTOMLEFT", tooltip, "TOPLEFT", 0, 5)
      sepgp.extratip:SetPoint("BOTTOMRIGHT", tooltip, "TOPRIGHT", 0, 5)          
    else
      sepgp.extratip:SetPoint("TOPLEFT", tooltip, "BOTTOMLEFT", 0, -5)
      sepgp.extratip:SetPoint("TOPRIGHT", tooltip, "BOTTOMRIGHT", 0, -5)
    end
    sepgp.extratip:SetText("|cff9664c8BoW-EPGP|r")
    sepgp.extratip:AddDoubleLine(" ",textRight)
    sepgp.extratip:AddDoubleLine(" ",textRight2)
    if (is_master) then
      sepgp.extratip:AddDoubleLine(left1,right1)
    end
    sepgp.extratip:Show()
  end
end

function sepgp:GuildRosterSetOfficerNote(index,note,fromAddon)
  self:rosterChanged() -- cached note-derived data (external mains) is stale now
  if (fromAddon) then
    self.hooks["GuildRosterSetOfficerNote"](index,note)
  else
    local name, _, _, _, _, _, _, prevnote, _, _ = GetGuildRosterInfo(index)
    local _,_,_,oldepgp,_ = string.find(prevnote or "","(.*)({%d+:%d+})(.*)")
    local _,_,_,epgp,_ = string.find(note or "","(.*)({%d+:%d+})(.*)")
    if (sepgp_altspool) then
      local oldmain = self:parseAlt(name,prevnote)
      local main = self:parseAlt(name,note)
      if oldmain ~= nil then
        if main == nil or main ~= oldmain then 
          self:adminSay(string.format(L["Manually modified %s\'s note. Previous main was %s"],name,oldmain))
          self:defaultPrint(string.format(L["|cffff0000Manually modified %s\'s note. Previous main was %s|r"],name,oldmain))
        end
      end
    end    
    if oldepgp ~= nil then
      if epgp == nil or epgp ~= oldepgp then
        self:adminSay(string.format(L["Manually modified %s\'s note. EPGP was %s"],name,oldepgp))
        self:defaultPrint(string.format(L["|cffff0000Manually modified %s\'s note. EPGP was %s|r"],name,oldepgp))
      end
    end
    local safenote = string.gsub(note,"(.*)({%d+:%d+})(.*)",sanitizeNote)
    return self.hooks["GuildRosterSetOfficerNote"](index,safenote)    
  end
end

function sepgp:SetItemRef(link, name, button)
  if string.sub(link,1,9) == "shootybid" then
    local _,_,bid,masterlooter = string.find(link,"shootybid:(%d+):(%w+)")
    if bid == "1" then
      bid = "MS"
    elseif bid == "2" then
      bid = "OS"
    elseif bid == "3" then
      bid = "FLEX"
    elseif bid == "4" then
      bid = "TM"
    elseif bid == "5" then
      bid = "PASS"
    else
      bid = nil
    end
    if not self:inRaid(masterlooter) then
      masterlooter = nil
    end
    if (bid and masterlooter) then
      SendChatMessage(bid,"WHISPER",nil,masterlooter)
    end
    return
  end
  if IsShiftKeyDown() and sepgp_ui and sepgp_ui.TakeLink and string.sub(link, 1, 5) == "item:" then
    if sepgp_ui:TakeLink(name and string.find(name, "|H") and name or link) then return end
  end
  self.hooks["SetItemRef"](link, name, button)
  if (link and name and ItemRefTooltip) then
    if (strsub(link, 1, 4) == "item") then
      if (ItemRefTooltip:IsVisible()) then
        if (not DressUpFrame:IsVisible()) then
          self:AddDataToTooltip(ItemRefTooltip, link)
        end
        ItemRefTooltip.isDisplayDone = nil
      end
    end
  end
end

function sepgp:LootFrameItem_OnClick(button,data)
  if not IsAltKeyDown() then return end
  if not UnitInRaid("player") then return end
  if not (self:lootMaster()) then 
    self:defaultPrint(L["Need MasterLooter to perform Bid Calls!"])
    UIErrorsFrame:AddMessage(L["Need MasterLooter to perform Bid Calls!"],1,0,0)
    return 
  end
  local slot, quality
  if data ~= nil then
    slot,quality = data:GetID(), data.quality
    -- (a loot addon's slot may not keep the quality: ask the game)
    if quality == nil and GetLootSlotInfo then
      local _, _, _, q = GetLootSlotInfo(slot)
      quality = q
    end
  else
    slot = LootFrame.selectedSlot or 0
    quality = LootFrame.selectedQuality or -1
    if not (this._hasExtraClicks) then 
      this:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
      this._hasExtraClicks = true
    end
  end
  if LootSlotIsItem(slot) and (quality or -1) >= 3 then 
    local itemLink = GetLootSlotLink(slot)
    if (itemLink) then
      if button == "LeftButton" then
        self:widestAudience(string.format("Whisper %s MS, FLEX, OS, or TM for %s", sepgp._playerName, itemLink))
      elseif button == "RightButton" then
        self:widestAudience(string.format("Whisper %s OS for %s (offspec)", sepgp._playerName, itemLink))
      elseif button == "MiddleButton" then
        self:widestAudience(string.format("Whisper %s MS, FLEX, OS, or TM for %s", sepgp._playerName, itemLink))
      end
    end
  end
end

function sepgp:ContainerFrameItemButton_OnClick(button,ignoreModifiers)
  -- a BoW-EPGP item box is focused: the item goes there
  if IsShiftKeyDown() and button == "LeftButton" and sepgp_ui and sepgp_ui.TakeLink
    and sepgp_ui:TakeLink(GetContainerItemLink(this:GetParent():GetID(), this:GetID())) then
    return
  end
  if not IsAltKeyDown() then
    return self.hooks["ContainerFrameItemButton_OnClick"](button,ignoreModifiers)
  end
  if not UnitInRaid("player") then
    return self.hooks["ContainerFrameItemButton_OnClick"](button,ignoreModifiers)
  end
  if not (self:lootMaster()) then
    self:defaultPrint(L["Need MasterLooter to perform Bid Calls!"])
    UIErrorsFrame:AddMessage(L["Need MasterLooter to perform Bid Calls!"],1,0,0)
    return self.hooks["ContainerFrameItemButton_OnClick"](button,ignoreModifiers)
  end
  if not (this._hasExtraClicks) then
    this:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
    this._hasExtraClicks = true
  end
  local bag,slot = this:GetParent():GetID(), this:GetID()
  local itemLink = GetContainerItemLink(bag, slot)
  if (itemLink) then
    local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
    if (link_found) then
      local bind = self:itemBinding(itemString) or ""
      if (bind == self.VARS.boe) then
        if button == "LeftButton" then
          self:widestAudience(string.format("Whisper %s MS, FLEX, OS, or TM for %s", sepgp._playerName, itemLink))
          return
        elseif button == "RightButton" then
          self:widestAudience(string.format("Whisper %s OS for %s (offspec)", sepgp._playerName, itemLink))
          return
        elseif button == "MiddleButton" then
          self:widestAudience(string.format("Whisper %s MS, FLEX, OS, or TM for %s", sepgp._playerName, itemLink))
          return
        end
      end
    end
  end
  return self.hooks["ContainerFrameItemButton_OnClick"](button,ignoreModifiers)
end

function sepgp:pfUI_UpdateLootFrame()
  for slotid, pflootitem in pairs(pfUI.loot.slots) do
    if not self:IsHooked(pflootitem,"OnClick") then
      pflootitem:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
      self:HookScript(pflootitem,"OnClick",function()
          self:LootFrameItem_OnClick(arg1,this)
          self.hooks[this]["OnClick"](this,arg1)
        end)
    end
  end
end

-------------------
-- Communication
-------------------
function sepgp:flashFrame(frame)
  local tabFlash = getglobal(frame:GetName().."TabFlash")
  if ( not frame.isDocked or (frame == SELECTED_DOCK_FRAME) or UIFrameIsFlashing(tabFlash) ) then
    return
  end
  tabFlash:Show()
  UIFrameFlash(tabFlash, 0.25, 0.25, 60, nil, 0.5, 0.5)
end

function sepgp:debugPrint(msg)
  if (shooty_debugchat) then
    shooty_debugchat:AddMessage(string.format(out,msg))
    self:flashFrame(shooty_debugchat)
  else
    self:defaultPrint(msg)
  end
end

function sepgp:defaultPrint(msg)
  if not DEFAULT_CHAT_FRAME:IsVisible() then
    FCF_SelectDockFrame(DEFAULT_CHAT_FRAME)
  end
  DEFAULT_CHAT_FRAME:AddMessage(string.format(out,msg))
end

function sepgp:bidPrint(link,masterlooter,need,greed,bid)
  local mslink = string.gsub(bidlink["ms"],"$ML",masterlooter)
  local flexlink = string.gsub(bidlink["flex"],"$ML",masterlooter)
  local oslink = string.gsub(bidlink["os"],"$ML",masterlooter)
  local tmlink = string.gsub(bidlink["tm"],"$ML",masterlooter)
  local passlink = string.gsub(bidlink["pass"],"$ML",masterlooter)
  local msg = string.format("Click to bid on %s: %s %s %s %s %s", link, mslink, flexlink, oslink, tmlink, passlink)
  local chatframe
  if (SELECTED_CHAT_FRAME) then
    chatframe = SELECTED_CHAT_FRAME
  else
    if not DEFAULT_CHAT_FRAME:IsVisible() then
      FCF_SelectDockFrame(DEFAULT_CHAT_FRAME)
    end
    chatframe = DEFAULT_CHAT_FRAME
  end
  if (chatframe) then
    chatframe:AddMessage(" ")
    chatframe:AddMessage(string.format(out,msg),NORMAL_FONT_COLOR.r,NORMAL_FONT_COLOR.g,NORMAL_FONT_COLOR.b)
  end
end

function sepgp:simpleSay(msg)
  SendChatMessage(string.format("BoW-EPGP: %s",msg), sepgp_saychannel)
end

function sepgp:adminSay(msg)
  -- Strip stray color codes to prevent ChatThrottleLib errors from aux-addons,
  -- but keep real item hyperlinks (|cff..|Hitem:..|h[Name]|h|r) intact so the
  -- item stays clickable/hoverable in officer chat.
  local links = {}
  local protected = string.gsub(msg or "", "|c%x%x%x%x%x%x%x%x|Hitem:[%d:%-]+|h%[[^%]]*%]|h|r", function(link)
    table.insert(links, link)
    return "\1LINK" .. table.getn(links) .. "\2"
  end)
  local cleanMsg = self:stripColors(protected)
  cleanMsg = string.gsub(cleanMsg, "\1LINK(%d+)\2", function(i) return links[tonumber(i)] end)
  SendChatMessage(string.format("BoW-EPGP: %s", cleanMsg), "OFFICER")
end

function sepgp:widestAudience(msg)
  local channel = "SAY"
  if UnitInRaid("player") then
    if (IsRaidLeader() or IsRaidOfficer()) then
      channel = "RAID_WARNING"
    else
      channel = "RAID"
    end
  elseif UnitExists("party1") then
    channel = "PARTY"
  end
  SendChatMessage(msg, channel)
end

function sepgp:addonMessage(message,channel,sender)
  SendAddonMessage(self.VARS.prefix,message,channel,sender)
end

-- Bid sync (BID;...) is sent by the master looter / raid leader on the RAID
-- addon channel. Raiders from OTHER guilds (external mains) can't find that
-- sender in THEIR guild roster, so the plain guild check used to drop every
-- bid message and their bid window never opened. Accept the sender if they
-- are a guild member (old behaviour) OR hold authority in our raid: raid
-- leader, assistant, or the current master looter.
function sepgp:isBidSyncSender(sender)
  if not sender or sender == "" then return false end
  -- Bid windows are only run by the raid leader / master looter (test bids
  -- by officers). Any other guild member used to be accepted, which let
  -- anyone open, close or fill other raiders' bid windows.
  if not self:inRaid(sender) then return false end
  if self:isOfficerSender(sender) then return true end
  for i=1,GetNumRaidMembers() do
    local name, rank = GetRaidRosterInfo(i)
    if name == sender then
      if rank and rank >= 1 then return true end -- 2 = leader, 1 = assistant
      break
    end
  end
  local method, partyID, raidID = GetLootMethod()
  if method == "master" and raidID and raidID > 0 then
    if UnitName("raid"..raidID) == sender then return true end
  end
  return false
end

function sepgp:addonComms(prefix,message,channel,sender)
  if prefix ~= self.VARS.prefix then return end -- we don't care for messages from other addons
  if sender == self._playerName then return end -- we don't care for messages from ourselves

  -- Raid addon check (tools.lua): anyone in the raid asks / answers
  local T = sepgp_toolsMod
  if T and message == "VERQ;G" then
    if channel == "GUILD" then T:OnGuildQuery() end
    return
  end
  if T and string.sub(message, 1, 5) == "VERQ;" then
    if self:inRaid(sender) then T:OnQuery(sender) end
    return
  end
  if T and string.sub(message, 1, 5) == "VERA;" then
    if channel == "GUILD" or self:inRaid(sender) then T:Seen(sender, string.sub(message, 6)) end
    if self:inRaid(sender) then T:OnAnswer(sender, string.sub(message, 6)) end
    return
  end
  -- Wishlists for tonight's raid (wishlist.lua)
  if sepgp_wishMod and string.sub(message, 1, 5) == "WISH;" then
    if self:inRaid(sender) then sepgp_wishMod:ReceiveShare(sender, message) end
    return
  end
  if sepgp_wishMod and string.sub(message, 1, 6) == "WISHQ;" then
    if self:isBidSyncSender(sender) then sepgp_wishMod:Share(GetRealZoneText()) end
    return
  end
  -- Item prices and priority notes (iteminfo.lua)
  if sepgp_itemInfo and string.sub(message, 1, 6) == "IINFO;" then
    sepgp_itemInfo:Receive(sender, message)
    return
  end
  if sepgp_itemInfo and string.sub(message, 1, 7) == "IINFOQ;" then
    sepgp_itemInfo:Answer(string.sub(message, 8))
    return
  end
  -- Officers comparing guild settings (tools.lua)
  if T and string.sub(message, 1, 5) == "SETQ;" then
    if admin() and self:isOfficerSender(sender) then T:Answer() end
    return
  end
  if T and string.sub(message, 1, 9) == "SETSTATE;" then
    if self:isOfficerSender(sender) then
      local _, _, what, ts = string.find(message, "^SETSTATE;([^;]*);(%d+)")
      if what then T:Record(sender, what, ts) end
    end
    return
  end

  -- Feature 1: Handle bid sync messages from master looter (guild OR raid authority,
  -- so external-guild raiders get the bid window too)
  local bid_prefix = string.sub(message, 1, 4)
  if bid_prefix == "BID;" then
    -- Any raider can ask the master looter to send the current bid window
    -- again (dead / zoning / missed message). Only the client running the
    -- active bid answers, and only to someone in the raid.
    if string.sub(message, 1, 8) == "BID;REQ;" then
      if (IsRaidLeader() or self:lootMaster()) and self:inRaid(sender) then
        self:sendBidItem(sender)
      end
      return
    end
    -- What a bidder wears in the item's slot (bidpopup.lua: PlaceBid)
    if string.sub(message, 1, 9) == "BID;WORN;" then
      if self:inRaid(sender) then
        local ids = {}
        for id in string.gfind(string.sub(message, 10), "(%d+)") do table.insert(ids, tonumber(id)) end
        self.bid_worn = self.bid_worn or {}
        self.bid_worn[sender] = ids
      end
      return
    end
    -- A raider has the item on their wishlist (wishlist.lua)
    if string.sub(message, 1, 9) == "BID;WANT;" then
      if self:inRaid(sender) and sepgp_wishMod then sepgp_wishMod:Receive(sender, string.sub(message, 10)) end
      return
    end
    if self:isBidSyncSender(sender) then
      self:handleBidSync(message, sender, channel)
    end
    return
  end

  -- Soft-reserve rolls run by the master looter (rolls.lua -> rollpopup.lua)
  if string.sub(message, 1, 5) == "ROLL;" then
    if self:isBidSyncSender(sender) and sepgp_rollPopup then sepgp_rollPopup:Handle(message, sender) end
    return
  end

  -- Trade completion reports (from the giver or receiver, any raid member)
  if string.sub(message, 1, 10) == "TRADEDONE;" then
    if self:inRaid(sender) then self:handleTradeDone(message, sender) end
    return
  end

  local name_g,class,rank = self:verifyGuildMember(sender,true)
  if not (name_g) then return end -- all other addon messages: guild members only

  local who,what,amount
  for name,epgp,change in string.gfind(message,"([^;]+);([^;]+);([^;]+)") do
    who=name
    what=epgp
    amount=tonumber(change)
  end
  if (who) and (what) and (amount) then
    local msg
    local for_main = (sepgp_main and (who == sepgp_main))
    if (who == self._playerName) or (for_main) then
      if what == "EP" then
        if amount < 0 then
          msg = string.format(L["You have received a %d EP penalty."],amount)
        else
          msg = string.format(L["You have been awarded %d EP."],amount)
        end
      elseif what == "GP" then
        msg = string.format(L["You have gained %d GP."],amount)
      end
    elseif who == "ALL" and what == "DECAY" then
      msg = string.format(L["%s%% decay to EP and GP."],amount)
      if self:isOfficerSender(sender) then self:noteDecay(sender, amount) end
    elseif who == "RAID" and what == "AWARD" then
      msg = string.format(L["%d EP awarded to Raid."],amount)
    elseif who == "VERSION" then
      if sepgp_toolsMod then sepgp_toolsMod:Seen(sender, what) sepgp_toolsMod:OnVersion(sender, what) end
      local out_of_date, version_type = self:parseVersion(self._versionString,what)
      if (out_of_date) and self._newVersionNotification == nil then
        self._newVersionNotification = true -- only inform once per session
        self:defaultPrint(string.format(L["New %s version available: |cff00ff00%s|r"],version_type,what))
        self:defaultPrint(string.format(L["Visit %s to update."],self._websiteString))
      end
      if (IsGuildLeader()) then
        self:shareSettings()
      end
    elseif who == "SETTINGS" then
      -- Only officers (ranks that can edit officer notes) may push settings.
      -- Anyone else is ignored, otherwise any guild member could push e.g. a
      -- 0% decay factor that wipes the roster on the next officer decay.
      -- `amount` is when the settings were last changed: older ones are
      -- ignored, so an officer's change is not undone by someone (e.g. the
      -- GM logging in) still holding the previous values.
      local s_ok = self:isOfficerSender(sender)
      if s_ok and sepgp_toolsMod then sepgp_toolsMod:Record(sender, what, amount) end
      if s_ok and amount < (sepgp_settings_ts or 0) then
        s_ok = false
        -- the sender is behind: answer with ours so they catch up
        if admin() then self:shareSettings() end
      end
      if s_ok then sepgp_settings_ts = amount end
      for progress,discount,decay,minep,alts,altspct in string.gfind(s_ok and what or "", "([^:]+):([^:]+):([^:]+):([^:]+):([^:]+):([^:]+)") do
        discount = tonumber(discount)
        decay = tonumber(decay)
        minep = tonumber(minep)
        alts = (alts == "true") and true or false
        altspct = tonumber(altspct)
        local validTier = { ["T1"]=true, ["T2"]=true, ["T2.5"]=true, ["T3"]=true }
        if not validTier[progress] then progress = nil end
        if discount and (discount < 0 or discount > 1) then discount = nil end
        if decay and (decay < 0.5 or decay >= 1) then decay = nil end
        if minep and (minep < 0 or minep > sepgp.VARS.max) then minep = nil end
        if altspct and (altspct < 0 or altspct > 1) then altspct = nil end
        local settings_notice
        if progress and progress ~= sepgp_progress then
          sepgp_progress = progress
          settings_notice = L["New raid progress"]
        end
        if discount and discount ~= sepgp_discount then
          sepgp_discount = discount
          if (settings_notice) then
            settings_notice = settings_notice..L[", offspec price %"]
          else
            settings_notice = L["New offspec price %"]
          end
        end
        if minep and minep ~= sepgp_minep then
          sepgp_minep = minep
          settings_notice = L["New Minimum EP"]
          sepgp:refreshPRTablets()
        end
        if decay and decay ~= sepgp_decay then
          sepgp_decay = decay
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", decay %"]
            else
              settings_notice = L["New decay %"]
            end
          end
        end
        if alts ~= nil and alts ~= sepgp_altspool then
          sepgp_altspool = alts
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", alts"]
            else
              settings_notice = L["New Alts"]
            end
          end          
        end
        if altspct and altspct ~= sepgp_altpercent then
          sepgp_altpercent = altspct
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", alts EP %"]
            else
              settings_notice = L["New Alts EP %"]
            end
          end          
        end
        if (settings_notice) and settings_notice ~= "" then
          local sender_rank = string.format("%s(%s)",C:Colorize(BC:GetHexColor(class),sender),rank)
          settings_notice = settings_notice..string.format(L[" settings accepted from %s"],sender_rank)
          self:defaultPrint(settings_notice)
          if sepgp_ui then sepgp_ui:Refresh(nil, true) end
        end
      end
    end
    if msg and msg~="" then
      self:defaultPrint(msg)
      self:my_epgp(for_main)
    end
  end
end

-- A guild-wide setting was changed on this client: stamp it (never going
-- backwards, in case another officer's clock ran ahead) and, when we are an
-- officer, push it to the guild.
function sepgp:settingsChanged()
  sepgp_settings_ts = math.max(time(), (sepgp_settings_ts or 0) + 1)
  if (admin()) then
    self:shareSettings(true)
  end
end

-- True when sender is the Guild Master or in a guild rank allowed to edit
-- officer notes (the same right admin() checks on our own character).
-- Rank flags: GuildControlSetRank takes the 1-based rank, flag 12 of
-- GuildControlGetRankFlags is "Edit Officer Note".
function sepgp:isOfficerSender(sender)
  local idx = self:guildIndex(sender)
  if not idx then return false end
  local _, _, rankIndex = GetGuildRosterInfo(idx)
  if rankIndex == nil then return false end
  if rankIndex == 0 then return true end
  if not (GuildControlSetRank and GuildControlGetRankFlags) then return false end
  -- GuildControlSetRank changes the rank the Guild Control window shows: put
  -- it back if that window is open.
  local shown = GuildControlPopupFrame and GuildControlPopupFrame:IsVisible() and GuildControlPopupFrame.rank
  local ok, flags = pcall(function()
    GuildControlSetRank(rankIndex + 1)
    return { GuildControlGetRankFlags() }
  end)
  if shown then pcall(GuildControlSetRank, shown) end
  return ok and flags and (flags[12] == 1 or flags[12] == true) or false
end

function sepgp:shareSettings(force)
  local now = GetTime()
  if self._lastSettingsShare == nil or (now - self._lastSettingsShare > 30) or (force) then
    self._lastSettingsShare = now
    local addonMsg = string.format("SETTINGS;%s:%s:%s:%s:%s:%s;%d",sepgp_progress,sepgp_discount,sepgp_decay,sepgp_minep,tostring(sepgp_altspool),sepgp_altpercent,sepgp_settings_ts or 0)
    self:addonMessage(addonMsg,"GUILD")
  end
end

-- Explicit refresh (button clicks, awards, ...): immediate, exactly as before.
-- Tablet:Refresh itself does nothing while the standings window is closed.
function sepgp:refreshPRTablets()
  self._lastPRRefresh = GetTime()
  sepgp_standings:Refresh()
end

-- Event-driven refresh (guild roster / raid roster / party changes).
-- Officer-note edits (EP awards) flood every member with guild roster
-- updates; each one used to rebuild the whole standings table. Now:
--  * nothing at all happens while the standings window is closed (it is built
--    from scratch when it is opened anyway), and
--  * while it is open, bursts are coalesced to at most one rebuild per 1.5s
--    (the first one runs immediately, the last one of a burst is never lost).
local PR_REFRESH_GAP = 1.5
function sepgp:refreshPRTabletsSoon()
  local reg = T.registry and T.registry.sepgp_standings
  local tt = reg and reg.tooltip
  if not (tt and tt:IsShown()) then return end
  local now = GetTime()
  local since = now - (self._lastPRRefresh or 0)
  if since >= PR_REFRESH_GAP then
    self._lastPRRefresh = now
    sepgp_standings:Refresh()
  elseif not self:IsEventScheduled("shootyepgpPRRefresh") then
    self:ScheduleEvent("shootyepgpPRRefresh", function()
      sepgp._lastPRRefresh = GetTime()
      sepgp_standings:Refresh()
    end, PR_REFRESH_GAP - since)
  end
end

---------------------
-- EPGP Operations
---------------------
---------------------------------------------------------------------------
-- Notes we just wrote (read-your-own-writes)
--
-- EP/GP are read from this client's copy of the guild roster, which only
-- shows a new officer note once the server sends the roster back. Two
-- changes to the same player before that (two items charged back to back,
-- an award right before decay) would both start from the old note, and the
-- first change would be lost. So every note we write is remembered until the
-- roster shows it, and reads use it in the meantime. If the roster shows
-- anything else instead (another officer's edit), or after 30s, the roster
-- wins again.
---------------------------------------------------------------------------
local pendingNotes = {}
local PENDING_NOTE_TTL = 30

function sepgp:clearPendingNotes()
  pendingNotes = {}
  if sepgp_guard then sepgp_guard:Reset() end
end

-- Officer note of roster index idx as it stands after our own recent writes.
function sepgp:currentOfficerNote(idx)
  local name,_,_,_,_,_,_,rosterNote = GetGuildRosterInfo(idx)
  if not name then return nil end
  rosterNote = rosterNote or ""
  local key = string.lower(name)
  local p = pendingNotes[key]
  if p then
    if rosterNote == p.note or rosterNote ~= p.before or (GetTime() - p.t) > PENDING_NOTE_TTL then
      pendingNotes[key] = nil   -- roster caught up, or someone else changed it
    else
      return p.note
    end
  end
  return rosterNote
end

-- Write an officer note and remember it until the roster shows it.
function sepgp:writeOfficerNote(idx, note)
  local name,_,_,_,_,_,_,rosterNote = GetGuildRosterInfo(idx)
  if name then
    local key = string.lower(name)
    local p = pendingNotes[key]
    -- keep the original "before" while an earlier write is still pending
    local before = (p and self:currentOfficerNote(idx) == p.note) and p.before or (rosterNote or "")
    pendingNotes[key] = { note = note, before = before, t = GetTime() }
    -- looked at again once the roster catches up (guard.lua)
    if sepgp_guard then sepgp_guard:Wrote(name, before, note) end
  end
  GuildRosterSetOfficerNote(idx, note, true)
end

function sepgp:init_notes_v3(guild_index,name,officernote)
  local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
  if not (ep and gp) then
    local initstring = string.format("{%d:%d}",0,sepgp.VARS.basegp)
    local newnote = string.format("%s%s",officernote,initstring)
    newnote = string.gsub(newnote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
    officernote = newnote
  else
    officernote = string.gsub(officernote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
  end
  self:writeOfficerNote(guild_index,officernote)
  return officernote
end

function sepgp:update_epgp_v3(ep,gp,guild_index,name,officernote,special_action)
  officernote = self:init_notes_v3(guild_index,name,officernote)
  local newnote
  if (ep) then
    ep = math.max(0,self:num_round(ep))
    newnote = string.gsub(officernote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
      return string.format("%s%s%s%s%s",head,ep,divider,oldgp,tail)
      end)
  end
  if (gp) then
    gp =  math.max(sepgp.VARS.basegp,self:num_round(gp))
    if (newnote) then
      newnote = string.gsub(newnote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
        return string.format("%s%s%s%s%s",head,oldep,divider,gp,tail)
        end)
    else
      newnote = string.gsub(officernote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
        return string.format("%s%s%s%s%s",head,oldep,divider,gp,tail)
        end)
    end
  end
  if (newnote) then
    -- the new numbers can be wider than the old ones: clip again to stay within 31
    newnote = string.gsub(newnote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
    self:writeOfficerNote(guild_index,newnote)
  end
end

function sepgp:update_ep_v3(getname,ep)
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local officernote = self:currentOfficerNote(idx)
    self:update_epgp_v3(ep,nil,idx,g,officernote)
  end
end

function sepgp:update_gp_v3(getname,gp)
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local officernote = self:currentOfficerNote(idx)
    self:update_epgp_v3(nil,gp,idx,g,officernote)
  end
end

function sepgp:get_ep_v2(getname,note) -- gets ep by name or note
  if (note) then
    if tonumber(note)==nil then return 0 end
  end
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, note, officernote, _, _ = GetGuildRosterInfo(i)
    if tonumber(note)==nil then note=0 end
    if (name==getname) then return tonumber(note) end
  end
  return(0)
end

---------------------------------------------------------------------------
-- Guild roster lookup cache (PERF)
--
-- Looking a member up by name used to walk the whole guild roster and (for the
-- EP/GP getters) run a pattern match on every officer note on the way. That
-- ran for every addon message, every tooltip, every award and, worst of all,
-- once per alt while the standings were built (guild size x alts x string.lower
-- garbage). Now: one name -> index map, rebuilt lazily, and every hit is
-- re-validated against the live roster so it can never return a wrong member.
---------------------------------------------------------------------------
local rosterIdx, rosterIdxN, rosterIdxDirty, rosterIdxT = nil, 0, true, 0
sepgp._noteVer = 0

-- Called when the client's copy of the roster/notes may have changed.
function sepgp:rosterChanged()
  rosterIdxDirty = true
  self._noteVer = (self._noteVer or 0) + 1
  self._tipEPGP = nil -- tooltip's own EP/GP may have changed
end

local function rebuildRosterIdx()
  local n = GetNumGuildMembers(1)
  local map = {}
  for i = 1, n do
    local nm = GetGuildRosterInfo(i)
    if nm then map[string.lower(nm)] = i end
  end
  rosterIdx, rosterIdxN, rosterIdxDirty, rosterIdxT = map, n, false, GetTime()
end

-- Returns roster index, exact roster name  (or nil when not in the guild).
-- Case-insensitive, like verifyGuildMember always was.
function sepgp:guildIndex(name)
  if type(name) ~= "string" or name == "" then return nil end
  if (not rosterIdx) or rosterIdxN ~= GetNumGuildMembers(1) then rebuildRosterIdx() end
  local key = string.lower(name)
  local idx = rosterIdx[key]
  if idx then
    local g = GetGuildRosterInfo(idx)
    if g and string.lower(g) == key then return idx, g end
    -- roster was re-sorted / changed under us
    rebuildRosterIdx()
    idx = rosterIdx[key]
    if idx then
      g = GetGuildRosterInfo(idx)
      if g then return idx, g end
    end
    return nil
  end
  if rosterIdxDirty or (GetTime() - rosterIdxT) > 5 then
    -- something changed since the map was built (or it is simply old - safety
    -- net, at most one rebuild per 5s): a miss may be a new member
    rebuildRosterIdx()
    idx = rosterIdx[key]
    if idx then
      local g = GetGuildRosterInfo(idx)
      if g then return idx, g end
    end
  end
  return nil
end

-- {EP:GP} out of an officer note. Same result as the two old patterns
-- (".*{(%d+):%d+}.*" / ".*{%d+:(%d+)}.*"), but notes without any "{" - most of
-- the guild - are rejected with one plain-text search instead of a pattern.
function sepgp:parseEPGP(officernote)
  if (not officernote) or (not string.find(officernote,"{",1,true)) then return nil, nil end
  local _,_,ep,gp = string.find(officernote,".*{(%d+):(%d+)}.*")
  ep, gp = tonumber(ep), tonumber(gp)
  -- GP is never below base GP (update_epgp_v3 enforces it); a hand-edited
  -- note with less would otherwise make PR = ep/0.
  if gp then gp = math.max(gp, sepgp.VARS.basegp, 1) end
  return ep, gp
end

function sepgp:get_ep_v3(getname,officernote) -- gets ep by name or note
  if (officernote) then
    return (self:parseEPGP(officernote))
  end
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local on = self:currentOfficerNote(idx)
    if on then return (self:parseEPGP(on)) end
  end
  return
end

function sepgp:get_gp_v2(getname,officernote) -- gets gp by name or officernote
  if (officernote) then
    if tonumber(officernote)==nil then return sepgp.VARS.basegp end
  end
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, note, officernote, _, _ = GetGuildRosterInfo(i)
    if tonumber(officernote)==nil then officernote=sepgp.VARS.basegp end
    if (name==getname) then return tonumber(officernote) end
  end
  return(sepgp.VARS.basegp)
end

function sepgp:get_gp_v3(getname,officernote) -- gets gp by name or officernote
  if (officernote) then
    local _,gp = self:parseEPGP(officernote)
    return gp
  end
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local on = self:currentOfficerNote(idx)
    if on then
      local _,gp = self:parseEPGP(on)
      return gp
    end
  end
  return
end

function sepgp:award_raid_ep(ep, reason) -- awards ep to raid members in zone
  ep = self:num_round(tonumber(ep) or 0) -- notes hold whole numbers; announce what is saved
  if GetNumRaidMembers()>0 then
    if self.historyBegin then self:historyBegin("EP", reason or "Raid EP") end
    -- Offline raiders are skipped unless the "Raid EP: online only" option
    -- is turned off (nil = on, the default).
    local onlineOnly = (sepgp_raid_ep_online_only ~= false)
    local awarded, skipped = {}, {}
    for i = 1, GetNumRaidMembers(true) do
      local name, rank, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i)
      if name and (tonumber(level) or 0) >= sepgp.VARS.minlevel then
        if online or not onlineOnly then
          self:givename_ep(name,ep)
          table.insert(awarded, name)
        else
          table.insert(skipped, name)
        end
      end
    end
    -- the standby list gets the same EP (standby.lua)
    local standby = {}
    if sepgp_standbyMod and sepgp_standbyMod:IncludeInRaidEP() then
      for _, n in ipairs(sepgp_standbyMod:NotInRaid()) do
        self:givename_ep(n, ep)
        table.insert(standby, n)
      end
    end
    if self.historyEnd then self:historyEnd() end
    self:simpleSay(string.format(L["Giving %d EP to all raidmembers"],ep))
    if table.getn(standby) > 0 then
      local line = string.format("Standby also gets %d EP: %s", ep, table.concat(standby, ", "))
      if string.len(line) > 230 then line = string.sub(line, 1, 227) .. "..." end
      self:simpleSay(line)
    end
    self:adminSay(string.format("[EPGP-AUDIT] %s awarded %d EP to %d raid members", UnitName("player"), ep, table.getn(awarded)))
    if table.getn(skipped) > 0 then
      local line = string.format("[EPGP-AUDIT] No EP (offline): %s", table.concat(skipped, ", "))
      if string.len(line) > 230 then line = string.sub(line, 1, 227) .. "..." end
      self:adminSay(line)
    end
    self:addToLog(string.format(L["Giving %d EP to all raidmembers"],ep))
    local addonMsg = string.format("RAID;AWARD;%s",ep)
    self:addonMessage(addonMsg,"RAID")
    self:refreshPRTablets()
  else UIErrorsFrame:AddMessage(L["You aren't in a raid dummy"],1,0,0)end
end

function sepgp:givename_ep(getname,ep,reason) -- awards ep to a single character
  if not (admin()) then return end
  ep = self:num_round(tonumber(ep) or 0) -- notes hold whole numbers; messages show what is saved
  local postfix, alt = ""
  local ext_orig
  local ext_alt = self:resolveExternalMain(getname)
  if (ext_alt) then
    ext_orig = getname
    getname = ext_alt
    postfix = string.format(" (banker alt for %s)",ext_orig)
  end
  if (sepgp_altspool) then
    local main = self:parseAlt(getname)
    if (main) then
      alt = getname
      getname = main
      ep = self:num_round(sepgp_altpercent*ep)
      postfix = string.format(L[", %s\'s Main."],alt)
    end
  end
  local oldep = (self:get_ep_v3(getname) or 0)
  local newep = ep + oldep
  self:update_ep_v3(getname,newep)
  if self.historyRow then self:historyRow("EP", getname, ep, alt or ext_orig, nil, nil, reason or "Manual") end
  self:debugPrint(string.format(L["Giving %d EP to %s%s."],ep,getname,postfix))
  if ep < 0 then -- inform admins and victim of penalties
    local msg = string.format(L["%s EP Penalty to %s%s."],ep,getname,postfix)
    self:adminSay(msg)
    self:addToLog(msg)
    local addonMsg = string.format("%s;%s;%s",getname,"EP",ep)
    self:addonMessage(addonMsg,"GUILD")
  end
end

-- ItemName parameter replaces bid_item global lookup.
-- All callers now pass the item name from their own data table, not from
-- the shared bid_item which gets overwritten when multiple items are looted.
-- Added routeInfo parameter for enhanced officer chat messages.
-- routeInfo is an optional string like "TM: Fieldwalker - Route: Fieldwalker(TM) -> Morow(MS)"
function sepgp:givename_gp(getname, gp, itemName, specType, routeInfo) -- assigns gp to a single character
  if not (admin()) then return end
  gp = self:num_round(tonumber(gp) or 0) -- notes hold whole numbers; messages show what is saved
  local postfix, alt = ""
  local ext_orig
  local ext_alt = self:resolveExternalMain(getname)
  if (ext_alt) then
    ext_orig = getname
    getname = ext_alt
    postfix = string.format(" (banker alt for %s)",ext_orig)
  end
  if (sepgp_altspool) then
    local main = self:parseAlt(getname)
    if (main) then
      alt = getname
      getname = main
      postfix = string.format(L[", %s\'s Main."],alt)
    end
  end
  local oldgp = (self:get_gp_v3(getname) or sepgp.VARS.basegp)
  local newgp = gp + oldgp
  self:update_gp_v3(getname,newgp)
  if self.historyRow then
    self:historyRow("GP", getname, gp, alt or ext_orig,
      itemName or (sepgp.bid_item and sepgp.bid_item.name) or nil, specType,
      routeInfo or ((not itemName) and "Manual") or nil)
  end
  self:debugPrint(string.format(L["Giving %d GP to %s%s."],gp,getname,postfix))
  local msg = string.format(L["Awarding %d GP to %s%s. (Previous: %d, New: %d)"],gp,getname,postfix,oldgp,math.max(sepgp.VARS.basegp,newgp))
  -- Use passed itemName (from popup data), fall back to bid_item only as last resort
  local itemInfo = ""
  if itemName and itemName ~= "" then
    itemInfo = " for " .. itemName
  elseif itemName == nil and sepgp.bid_item and sepgp.bid_item.name and sepgp.bid_item.name ~= "" then
    itemInfo = " for " .. sepgp.bid_item.name
  end
  local specInfo = ""
  if specType and specType ~= "" then
    specInfo = " (" .. specType .. ")"
  end
  -- Enhanced officer chat with route info
  local routeSuffix = ""
  if routeInfo and routeInfo ~= "" then
    routeSuffix = " - " .. routeInfo
  end
  self:adminSay(string.format("[EPGP-AUDIT] %s awarded %d GP to %s%s%s%s (was %d, now %d)%s", UnitName("player"), gp, getname, postfix, itemInfo, specInfo, oldgp, math.max(sepgp.VARS.basegp,newgp), routeSuffix))
  self:addToLog(msg)
  -- Debug log
  sepgp:writeDebugLog(string.format("GP_CHARGE | %s | +%d GP | %s | %s | was=%d now=%d | %s", getname, gp, specType or "?", itemName or "?", oldgp, math.max(sepgp.VARS.basegp, newgp), routeInfo or ""))
  local addonMsg = string.format("%s;%s;%s",getname,"GP",gp)
  self:addonMessage(addonMsg,"GUILD")
end

function sepgp:decay_epgp_v3()
  if not (admin()) then return end
  self:backupNotes(string.format("before decay %s%%", (1-sepgp_decay)*100))
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local officernote = self:currentOfficerNote(i)
    local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
    if (ep and gp) then
      ep = self:num_round(ep*sepgp_decay)
      gp = self:num_round(gp*sepgp_decay)
      self:update_epgp_v3(ep,gp,i,name,officernote)
    end
  end
  local msg = string.format(L["All EP and GP decayed by %s%%"],(1-sepgp_decay)*100)
  self:simpleSay(msg)
  if not (sepgp_saychannel=="OFFICER") then self:adminSay(msg) end
  -- also announce the decay in guild chat (skip if it was already sent there)
  if sepgp_saychannel ~= "GUILD" and IsInGuild() then
    SendChatMessage(string.format("[EPGP] %s", self:stripColors(msg)), "GUILD")
  end
  self:adminSay(string.format("[EPGP-AUDIT] %s applied decay %s%%", UnitName("player"), (1-sepgp_decay)*100))
  self:noteDecay(UnitName("player"), (1-sepgp_decay)*100)
  if self.historyNote then self:historyNote(string.format("Decay %s%%", (1-sepgp_decay)*100)) end
  local addonMsg = string.format("ALL;DECAY;%s",(1-(sepgp_decay or sepgp.VARS.decay))*100)
  self:addonMessage(addonMsg,"GUILD")
  self:addToLog(msg)
  self:refreshPRTablets()
end

function sepgp:gp_reset_v3()
  if (IsGuildLeader()) then
    self:backupNotes("before reset")
    for i = 1, GetNumGuildMembers(1) do
      local name = GetGuildRosterInfo(i)
      local officernote = self:currentOfficerNote(i)
      local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
      if (ep and gp) then
        self:update_epgp_v3(0,sepgp.VARS.basegp,i,name,officernote)
      end
    end
    local msg = L["All EP and GP has been reset to 0/%d."]
    self:debugPrint(string.format(msg,sepgp.VARS.basegp))
    self:adminSay(string.format("[EPGP-AUDIT] %s reset all EP/GP to 0/%d", UnitName("player"), sepgp.VARS.basegp))
    self:addToLog(string.format(msg,sepgp.VARS.basegp))
    if self.historyNote then self:historyNote(string.format("Reset to 0/%d", sepgp.VARS.basegp)) end
  end
end

function sepgp:capcalc(ep,gp,gain)
  -- CAP_EP = EP_GAIN*DECAY/(1-DECAY) CAP_PR = CAP_EP/base_gp
  local pr = ep/gp
  local ep_decayed = self:num_round(ep*sepgp_decay)
  local gp_decayed = math.max(sepgp.VARS.basegp,self:num_round(gp*sepgp_decay))
  local pr_decay = tonumber(string.format("%.03f",pr))-tonumber(string.format("%.03f",ep_decayed/gp_decayed))
  if (pr_decay < 0.5) then 
    pr_decay = 0 
  else
    pr_decay = -tonumber(string.format("%.02f",pr_decay))
  end
  local cycle_gain = tonumber(gain)
  local cap_ep, cap_pr
  if (cycle_gain) then
    cap_ep = self:num_round(cycle_gain*sepgp_decay/(1-sepgp_decay))
    cap_pr = tonumber(string.format("%.03f",cap_ep/sepgp.VARS.basegp))
  end
  return pr_decay, cap_ep, cap_pr
end

function sepgp:my_epgp_announce(use_main)
  local ep,gp
  if (use_main) then
    ep,gp = (self:get_ep_v3(sepgp_main) or 0), (self:get_gp_v3(sepgp_main) or sepgp.VARS.basegp)
  else
    ep,gp = (self:get_ep_v3(self._playerName) or 0), (self:get_gp_v3(self._playerName) or sepgp.VARS.basegp)
  end
  local pr = ep/gp
  local msg = string.format(L["You now have: %d EP %d GP |cffffff00%.03f|r|cffff7f00PR|r."], ep,gp,pr)
  self:defaultPrint(msg)
  local pr_decay, cap_ep, cap_pr = self:capcalc(ep,gp)
  if pr_decay < 0 then
    msg = string.format(L["Close to EPGP Cap. Next Decay will change your |cffff7f00PR|r by |cffff0000%.4g|r."],pr_decay)
    self:defaultPrint(msg)
  end
end

function sepgp:my_epgp(use_main)
  GuildRoster()
  self:ScheduleEvent("shootyepgpRosterRefresh",self.my_epgp_announce,3,self,use_main)
end

---------
-- Menu
---------
sepgp.hasIcon = "Interface\\PetitionFrame\\GuildCharter-Icon"
sepgp.title = "BoW-EPGP"
sepgp.defaultMinimapPosition = 180
sepgp.defaultPosition = "RIGHT"
sepgp.cannotDetachTooltip = true
sepgp.tooltipHiddenWhenEmpty = false
sepgp.independentProfile = true
-- OnTooltipUpdate / OnClick / OnMenuRequest (the minimap icon) are in ui.lua.

function sepgp:SetRefresh(flag, soon)
  if (flag) then
    if (soon) then
      self:refreshPRTabletsSoon()
    else
      self:refreshPRTablets()
    end
  end
end

function sepgp:buildRosterTable()
  local g, r = { }, { }
  local numGuildMembers = GetNumGuildMembers(1)
  self:buildExternalMainsTable()
  if (sepgp_raidonly) and GetNumRaidMembers() > 0 then
    for i = 1, GetNumRaidMembers(true) do
      local name, rank, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i) 
      if (name) then
        r[name] = true
      end
    end
  end
  sepgp.alts = {}
  for i = 1, numGuildMembers do
    local member_name,_,_,level,class,_,note,officernote,_,_ = GetGuildRosterInfo(i)
    local main, main_class, main_rank = self:parseAlt(member_name,officernote)
    local is_raid_level = tonumber(level) and level >= sepgp.VARS.minlevel
    if (main) then
      if ((self._playerName) and (member_name == self._playerName)) then
        if (not sepgp_main) or (sepgp_main and sepgp_main ~= main) then
          sepgp_main = main
          self:defaultPrint(L["Your main has been set to %s"],sepgp_main)
        end
      end
      main = C:Colorize(BC:GetHexColor(main_class), main)
      sepgp.alts[main] = sepgp.alts[main] or {}
      sepgp.alts[main][member_name] = class
    end
    if (sepgp_raidonly) and next(r) then
      if r[member_name] and is_raid_level then
        table.insert(g,{["name"]=member_name,["class"]=class})
      end
    else
      if is_raid_level then
        table.insert(g,{["name"]=member_name,["class"]=class})
      end
    end    
  end
  for extname_lower, entry in pairs(sepgp.external_mains or {}) do
    if (sepgp_raidonly) and next(r) then
      if r[entry.ext_name] then
        table.insert(g,{["name"]=entry.ext_name,["class"]=entry.class})
      end
    else
      table.insert(g,{["name"]=entry.ext_name,["class"]=entry.class})
    end
  end
  return g
end

---------------
-- Alts
---------------
function sepgp:parseAlt(name,officernote)
  if (officernote) then
    -- a main tag needs "{" + two letters; almost no note has one
    if not string.find(officernote,"{%a%a") then return nil end
    local _,_,_,main,_ = string.find(officernote or "","(.*){([%a][%a]%a*)}(.*)")
    if type(main)=="string" and (string.len(main) < 13) then
      main = self:camelCase(main)
      local g_name, g_class, g_rank, g_officernote = self:verifyGuildMember(main)
      if (g_name) then
        return g_name, g_class, g_rank, g_officernote
      else
        return nil
      end
    else
      return nil
    end
  else
    local idx, g_name = self:guildIndex(name)
    if idx and g_name == name then
      local _,_,_,_,_,_,_,g_officernote = GetGuildRosterInfo(idx)
      return self:parseAlt(g_name, g_officernote or "")
    end
  end
  return nil
end

---------------
-- External Mains (banker alts holding EPGP for players in other guilds)
---------------
-- Tag format: on a low-level "banker" alt that IS in this guild, add
-- {X:Name} to its officer note, alongside the normal {EP:GP} block, e.g.
--   {120:45}{X:Grimtooth}
-- "Grimtooth" is the real character name of the person's main, which
-- lives in a different guild. All EPGP for "Grimtooth" is then stored
-- and read from this alt's officer note.
function sepgp:parseExternalTag(officernote)
  if not officernote then return nil end
  local _,_,ext = string.find(officernote,"{X:([%a][%a]*)}")
  if ext then
    return self:camelCase(ext)
  end
  return nil
end

function sepgp:buildExternalMainsTable()
  local numGuildMembers = GetNumGuildMembers(1)
  if (numGuildMembers == 0) then
    -- Roster isn't loaded yet. Request it and leave the cache unset so the
    -- next lookup rebuilds, instead of caching an empty table for the
    -- whole session and silently failing every external main lookup.
    GuildRoster()
    sepgp.external_mains = nil
    sepgp.external_mains_reverse = nil
    return
  end
  -- PERF: this runs for every standings build / bid / award. The result only
  -- changes when the roster or a note changes (_noteVer), so reuse it.
  if sepgp.external_mains and sepgp.external_mains_reverse
     and sepgp._extVer == sepgp._noteVer and sepgp._extN == numGuildMembers then
    return
  end
  sepgp.external_mains = {}
  sepgp.external_mains_reverse = {}
  for i = 1, numGuildMembers do
    local name, _, _, _, class, _, _, officernote, _, _ = GetGuildRosterInfo(i)
    -- tag looks like {X:Name}: skip the pattern for notes that cannot hold one
    if name and officernote and string.find(officernote,"{X:",1,true) then
      local ext = self:parseExternalTag(officernote)
      if ext then
        sepgp.external_mains[string.lower(ext)] = {alt = name, class = class, officernote = officernote, ext_name = ext}
        sepgp.external_mains_reverse[name] = ext
      end
    end
  end
  sepgp._extVer, sepgp._extN = sepgp._noteVer, numGuildMembers
end

-- Given a real character name (which may not be in this guild), returns
-- the in-guild "banker alt" name/class/officernote holding their EPGP,
-- or nil if `name` isn't a registered external main.
function sepgp:resolveExternalMain(name)
  if not name then return nil end
  if not sepgp.external_mains then self:buildExternalMainsTable() end
  if not sepgp.external_mains then return nil end
  local entry = sepgp.external_mains[string.lower(name)]
  if entry then
    return entry.alt, entry.class, entry.officernote
  end
  return nil
end

-- Returns the class for a looter name, whether they are a direct guild
-- member or a registered external main (EPGP held on an in-guild banker
-- alt). Second return is true when the name resolved as an external main.
-- Used by the loot capture chain so external mains are not dropped before
-- the award GP window is shown.
function sepgp:resolveLooterClass(name)
  if not name then return nil end
  local _, class = self:verifyGuildMember(name, true)
  if (class) then return class, false end
  local ext_alt, ext_class = self:resolveExternalMain(name)
  if (ext_alt) then return ext_class, true end
  return nil
end

function sepgp:externalMainsList()
  self:buildExternalMainsTable()
  local found = false
  self:defaultPrint("External mains linked to banker alts:")
  for extname, entry in pairs(sepgp.external_mains or {}) do
    found = true
    local ep = self:get_ep_v3(entry.alt, entry.officernote) or 0
    local gp = self:get_gp_v3(entry.alt, entry.officernote) or sepgp.VARS.basegp
    self:defaultPrint(string.format("  %s -> banker alt %s (EP %d, GP %d)", extname, entry.alt, ep, gp))
  end
  if not found then
    self:defaultPrint("  (none registered)")
  end
end

---------
-- Bids
---------
local lootCall = {}
lootCall.whisp = {
  "^(w)[%s%p%c]+.+",".+[%s%p%c]+(w)$",".+[%s%p%c]+(w)[%s%p%c]+.*",".*[%s%p%c]+(w)[%s%p%c]+.+",
  "^(whisper)[%s%p%c]+.+",".+[%s%p%c]+(whisper)$",".+[%s%p%c]+(whisper)[%s%p%c]+.*",".*[%s%p%c]+(whisper)[%s%p%c]+.+",
  ".+[%s%p%c]+(bid)[%s%p%c]*.*",".*[%s%p%c]*(bid)[%s%p%c]+.+"
}
lootCall.ms = {
  ".+(%+).*",".*(%+).+", 
  "^(ms)[%s%p%c]+.+",".+[%s%p%c]+(ms)$",".+[%s%p%c]+(ms)[%s%p%c]+.*",".*[%s%p%c]+(ms)[%s%p%c]+.+", 
  ".+(mainspec).*",".*(mainspec).+"
}
lootCall.os = {
  ".+(%-).*",".*(%-).+", 
  "^(os)[%s%p%c]+.+",".+[%s%p%c]+(os)$",".+[%s%p%c]+(os)[%s%p%c]+.*",".*[%s%p%c]+(os)[%s%p%c]+.+", 
  ".+(offspec).*",".*(offspec).+"
}
lootCall.bs = { -- blacklist
  "^(roll)[%s%p%c]+.+",".+[%s%p%c]+(roll)$",".*[%s%p%c]+(roll)[%s%p%c]+.*"
}
-- Builds and sends the BID;ITEM message for the active round. target = nil
-- broadcasts to the raid; target = a name whispers it to just that raider.
function sepgp:sendBidItem(target)
  local item = self.bid_item
  if not (sepgp._runningBid and not self._bidsLocked and item and item.link) then return end
  local copies = tonumber(item.copies) or 1
  local copiesTxt = (copies > 1) and string.format(" x%d", copies) or ""
  local left = 0
  if self._bidEndsAt then
    left = math.floor(self._bidEndsAt - GetTime())
    if left < 0 then left = 0 end
  end
  local msg = string.format("BID;ITEM;%s;%s;%s;%s;%s;%d;%d",
    item.link, self._playerName, tostring(item.price or "?"),
    (item.name or "") .. copiesTxt, item.linkFull or "", left, self._bidRoundId or 0)
  if target then
    self:addonMessage(msg, "WHISPER", target)
  else
    self:addonMessage(msg, "RAID")
  end
end

-- While bids are open, re-send the item to the raid every few seconds so
-- raiders who missed the first message (dead, zoning, chat throttle during
-- fast listing) still get the bid window. Raiders who already have it ignore
-- the repeat (same round id).
function sepgp:BidResyncTick()
  if not (sepgp._runningBid and not self._bidsLocked and self.bid_item and self.bid_item.link and GetNumRaidMembers() > 0) then
    self:StopBidResync()
    return
  end
  self:sendBidItem(nil)
end

function sepgp:StartBidResync()
  self:StopBidResync()
  self:ScheduleRepeatingEvent("shootyepgpBidResync", self.BidResyncTick, 4, self)
end

function sepgp:StopBidResync()
  if self:IsEventScheduled("shootyepgpBidResync") then
    self:CancelScheduledEvent("shootyepgpBidResync")
  end
end

-- Opens a bidding round for an item (used for new bids AND for Re-bid).
function sepgp:startBidRound(itemString, itemLink, coloredName, gp_cost, copies, isRebid)
  copies = tonumber(copies) or 1
  sepgp.bid_item.link = itemString
  sepgp.bid_item.linkFull = itemLink
  sepgp.bid_item.name = coloredName
  sepgp.bid_item.price = gp_cost
  sepgp.bid_item.off_price = gp_cost and math.floor(gp_cost * sepgp_discount) or nil
  sepgp.bid_item.copies = copies
  sepgp._bidsLocked = false
  self:ScheduleEvent("shootyepgpBidTimeout",self.clearBids,300,self)
  sepgp._runningBid = true
  self:debugPrint("Capturing Bids for 5min.")
  local item_display = sepgp.bid_item.linkFull or sepgp.bid_item.name or "Unknown"
  local copiesTxt = (copies > 1) and string.format(" x%d", copies) or ""
  local verb = isRebid and "Bids reopened" or "Bids open"
  local gp_txt = gp_cost or "?"
  SendChatMessage(string.format("[EPGP] %s: %s%s (GP: %s) - Whisper me MS, FLEX, OS, or TM to bid!", verb, item_display, copiesTxt, tostring(gp_txt)), "RAID_WARNING")
  self:ScheduleEvent("shootyepgpBidMsg2", function()
    SendChatMessage("[EPGP] MS = Main Spec, FLEX = MS but willing to pass, OS = Off Spec, TM = Transmog (0 GP), PASS = withdraw current bid", "RAID")
  end, 1.5)
  self:addonMessage("BID;CLEAR;0", "RAID")
  local bidName = (sepgp.bid_item.name or "") .. copiesTxt
  local bidLink = sepgp.bid_item.linkFull or ""
  local bidDuration = math.floor(tonumber(sepgp_bidtimer or sepgp.VARS.bidtimer) or 0)
  self._bidRoundId = math.floor(GetTime() * 10)
  self._bidEndsAt = (bidDuration > 0) and (GetTime() + bidDuration) or nil
  local item_msg = string.format("BID;ITEM;%s;%s;%s;%s;%s;%d;%d", itemString, self._playerName, tostring(gp_txt), bidName, bidLink, bidDuration, self._bidRoundId)
  self:addonMessage(item_msg, "RAID")
  self:StartBidResync()
  self:ShowBidPopup(itemLink, bidName, gp_txt, self._playerName)
  sepgp_bids:bidCountdown()
end

function sepgp:captureLootCall(text, sender)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  -- PERF: every path below needs an item link; nearly all raid chat has none.
  if (not text) or (not string.find(text, "|Hitem:", 1, true)) then return end
  -- Skip our own [EPGP] announcements to prevent cascade: our RAID_WARNING
  -- messages contain |Hitem: links which would re-trigger this handler.
  if string.find(text, "^%[EPGP%]") then return end
  -- "Random Rolling [item]" raid warning: the item is being decided by a plain
  -- /roll, not by bids. Remember it so that when the master looter then hands
  -- the item to the roll winner we don't treat it as "no bids -> bank/DE".
  if string.find(string.lower(text), "random%s+roll", 1) and string.find(text, "|Hitem:", 1, true) then
    local _, _, rrLink = string.find(text, "(|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r)")
    if rrLink then
      self._randomRollItems = self._randomRollItems or {}
      self._randomRollItems[rrLink] = GetTime()
      self:writeDebugLog("RANDOM_ROLL_ANNOUNCED | " .. tostring(rrLink))
    end
    return
  end
  -- Skip our own Boss Loot list lines ("<item> - GP: 14 (OS: 7)"). They no
  -- longer start with [EPGP], and their " - " dash was being read as an OS
  -- bid call, which opened bids for every item in the list.
  if string.find(text, "GP: %d+ %(OS: %d+%)") then return end
  if not (string.find(text, "|Hitem:", 1, true)) then return end
  local linkstriptext, count = string.gsub(text,"|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r"," ; ")
  if count > 1 then return end
  local lowtext = string.lower(linkstriptext)
  local whisperkw_found, mskw_found, oskw_found, link_found, blacklist_found
  for _,f in ipairs(lootCall.bs) do
    blacklist_found = string.find(lowtext,f)
    if (blacklist_found) then return end
  end
  local _, itemLink, itemColor, itemString, itemName
  for _,f in ipairs(lootCall.whisp) do
    whisperkw_found = string.find(lowtext,f)
    if (whisperkw_found) then break end
  end
  for _,f in ipairs(lootCall.ms) do
    mskw_found = string.find(lowtext,f)
    if (mskw_found) then break end
  end
  for _,f in ipairs(lootCall.os) do
    oskw_found = string.find(lowtext,f)
    if (oskw_found) then break end
  end
  if (whisperkw_found) or (mskw_found) or (oskw_found) then
    _,_,itemLink = string.find(text,"(|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r)")
    if (itemLink) and (itemLink ~= "") then
      link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
    end
    if (link_found) then
      local quality = hexColorQuality[itemColor] or -1
      local gp_cost = sepgp_prices:GetPrice(itemString, sepgp_progress)
      -- FIX: quest-trophy items like Head of Onyxia (both faction
      -- versions) are below rare quality, so the old "quality >= 3"
      -- check silently blocked bid calls for them even though
      -- prices.lua explicitly prices them for GP bidding. Now the
      -- item is also let through if it has a real GP price, regardless
      -- of its native item quality.
      if (quality >= 3) or (gp_cost and gp_cost > 0) then
        if (IsRaidLeader() or self:lootMaster()) and (sender == self._playerName) then
          -- Multiple copies: put "x2" (or "2x") in the call, e.g.
          -- "[Judgement Legplates] x2 MS/OS". Top N bidders win (MS > FLEX > OS, then PR).
          local copies = 1
          local ctext = " " .. lowtext .. " "
          local _, _, cn = string.find(ctext, "[%s%p]x%s?(%d+)[%s%p]")
          if not cn then _, _, cn = string.find(ctext, "[%s%p](%d+)%s?x[%s%p]") end
          cn = tonumber(cn)
          if cn and cn >= 1 and cn <= 5 then
            copies = cn   -- typed x1..x5 always wins
          else
            -- automatic: count how many of this item are in the open loot window
            local _, _, wantId = string.find(itemString, "item:(%d+)")
            local n = GetNumLootItems and GetNumLootItems() or 0
            local found = 0
            if wantId then
              for i = 1, n do
                local l = GetLootSlotLink(i)
                if l then
                  local _, _, id = string.find(l, "item:(%d+)")
                  if id == wantId then found = found + 1 end
                end
              end
            end
            if found >= 2 then copies = math.min(found, 5) end
          end
          self:clearBids(true)
          self:startBidRound(itemString, itemLink, string.format("%s%s|r",itemColor,itemName), gp_cost, copies, false)
        end
        self:bidPrint(itemLink,sender,mskw_found,oskw_found,whisperkw_found)
      end
    end
  end
end

-- Bid keyword matching: exact match only after stripping spaces and lowercasing.
-- Case insensitive, space tolerant (e.g., "M S" or " ms " both match "ms").
-- Only these exact keywords register: ms, os, tm, flex, pass. All else silently ignored.
local function parseBidKeyword(text)
  if not text then return nil end
  local stripped = string.gsub(string.lower(text), "%s", "")
  if stripped == "ms" or stripped == "need" then return "ms"
  elseif stripped == "flex" then return "flex"
  elseif stripped == "os" or stripped == "greed" then return "os"
  elseif stripped == "tm" or stripped == "transmog" then return "tm"
  elseif stripped == "pass" then return "pass"
  else return nil end
end
sepgp._parseBidKeyword = parseBidKeyword -- testmode.lua
function sepgp:captureBid(text, sender)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not (sepgp._runningBid) then return end
  if sepgp._bidsLocked then return end -- countdown over, waiting for Award / Re-bid
  if not (IsRaidLeader() or self:lootMaster()) then return end
  if not sepgp.bid_item.link then return end

  local keyword = parseBidKeyword(text)
  if not keyword then return end -- silently ignore non-bid whispers

  -- Handle PASS: remove sender from all bid lists
  if keyword == "pass" then
    local function removeBid(list)
      for i = table.getn(list), 1, -1 do
        if list[i][1] == sender then
          table.remove(list, i)
        end
      end
    end
    removeBid(sepgp.bids_main)
    removeBid(sepgp.bids_flex)
    removeBid(sepgp.bids_off)
    removeBid(sepgp.bids_tm)
    sepgp._bidsBlacklist[sender] = nil -- allow re-bidding after pass
    self:addonMessage(string.format("BID;PASS;%s", sender), "RAID")
    self:UpdateBidPopupList()
    return
  end

  if not self:inRaid(sender) then return end
  if sepgp._bidsBlacklist[sender] ~= nil then return end -- already bid

  -- Handle TM: just name and class, no PR needed
  if keyword == "tm" then
    local class = self:bidderClass(sender)
    if class then
      sepgp._bidsBlacklist[sender] = true
      table.insert(sepgp.bids_tm, {sender, class})
      self:addonMessage(string.format("BID;TM;%s;%s", sender, class), "RAID")
      self:UpdateBidPopupList()
    end
    return
  end

  -- MS, FLEX, OS: need PR data
  local idx, g_name = self:guildIndex(sender)
  if idx and g_name == sender then
    local _, _, _, _, class = GetGuildRosterInfo(idx)
    local officernote = self:currentOfficerNote(idx)
    local ep = (self:get_ep_v3(sender, officernote) or 0)
    local gp = (self:get_gp_v3(sender, officernote) or sepgp.VARS.basegp)
    local main_name
    if (sepgp_altspool) then
      local main, main_class, main_rank, main_offnote = self:parseAlt(sender, officernote)
      if (main) then
        ep = (self:get_ep_v3(main) or 0)
        gp = (self:get_gp_v3(main) or sepgp.VARS.basegp)
        main_name = main
      end
    end
    self:recordBid(keyword, sender, class, ep, gp, main_name)
    return
  end

  -- sender isn't a direct guild member; check if they're a registered
  -- external main (their EPGP lives on a banker alt inside this guild)
  local ext_alt, ext_class = self:resolveExternalMain(sender)
  if (ext_alt) then
    local ep = (self:get_ep_v3(ext_alt) or 0)
    local gp = (self:get_gp_v3(ext_alt) or sepgp.VARS.basegp)
    self:recordBid(keyword, sender, ext_class, ep, gp)
  end
end

-- Class of a bidder: guild member, or external main (banker alt's class).
function sepgp:bidderClass(name)
  local idx, g_name = self:guildIndex(name)
  if idx and g_name == name then
    local _, _, _, _, class = GetGuildRosterInfo(idx)
    return class
  end
  local ext_alt, ext_class = self:resolveExternalMain(name)
  if ext_alt then return ext_class end
end

-- Store an MS/FLEX/OS bid and tell the raid (other clients fill their bid
-- windows from this). main_name is set for an alt bidding on its main's EPGP.
local bidSpecs = { ms = { "bids_main", "MS" }, flex = { "bids_flex", "FLEX" }, os = { "bids_off", "OS" } }
function sepgp:recordBid(keyword, name, class, ep, gp, main_name)
  local spec = bidSpecs[keyword]
  if not spec then return end
  sepgp._bidsBlacklist[name] = true
  local pr = ep / gp
  local entry = { name, class, ep, gp, pr }
  if main_name then entry[6] = main_name end
  table.insert(sepgp[spec[1]], entry)
  local msg = string.format("BID;%s;%s;%s;%d;%d;%.2f", spec[2], name, tostring(class), ep, gp, pr)
  if main_name then msg = msg .. ";" .. main_name end
  self:addonMessage(msg, "RAID")
  self:UpdateBidPopupList()
end

-- Tell every raider's client to close the bid popup. Only the client that
-- ran the bid (master looter / raid leader) broadcasts; receivers handle
-- BID;CLEAR in handleBidSync (HideBidPopup + wipe local bid state).
function sepgp:broadcastBidClear()
  if GetNumRaidMembers() > 0 and (IsRaidLeader() or self:lootMaster()) then
    self:addonMessage("BID;CLEAR;0", "RAID")
  end
end

function sepgp:clearBids(reset)
  if reset~=nil then
    self:debugPrint(L["Clearing old Bids"])
  end
  -- Feature 2: Announce bid results before clearing (only if we have bids and are master looter)
  if (IsRaidLeader() or self:lootMaster()) then
    self:announceBidResults()
  end
  sepgp.bid_item = {}
  sepgp.bids_main = {}
  sepgp.bids_flex = {}
  sepgp.bids_off = {}
  sepgp.bids_tm = {}
  -- Clear TM roll state so the next bid item gets a fresh roll
  sepgp.tm_winner = nil
  sepgp.tm_winner2 = nil
  sepgp.tm_roll_id = nil
  sepgp._bidsBlacklist = {}
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end
  sepgp._runningBid = false
  sepgp._bidsLocked = false
  sepgp._awaitingAward = nil
  self:StopBidResync()
  if self.HideAwardWindow then self:HideAwardWindow() end
  sepgp_bids._counterText = ""
  self:UpdateBidPopupList()
  self:HideBidPopup()
  self:broadcastBidClear()
end

-- /bowepgp bids: local-only status printout for the ML. The old bids window
-- showed this live in a Tablet frame; now everything below already gets
-- broadcast to raid chat as it happens (bid announcements, countdown ticks,
-- winner announcement), so this is just a manual "where do things stand
-- right now" check that only the caller sees.
function sepgp:printBidStatus()
  if not (sepgp.bid_item and (sepgp.bid_item.link or sepgp.bid_item.name)) then
    self:defaultPrint("No active bid.")
    return
  end
  self:defaultPrint(string.format("Current bid: %s (GP: %s)", sepgp.bid_item.linkFull or sepgp.bid_item.name or "?", tostring(sepgp.bid_item.price or "?")))
  local function listBids(label, list)
    if table.getn(list) == 0 then return end
    local names = {}
    for i = 1, table.getn(list) do
      table.insert(names, list[i][1])
    end
    self:defaultPrint(string.format("%s: %s", label, table.concat(names, ", ")))
  end
  listBids("MS", sepgp.bids_main)
  listBids("FLEX", sepgp.bids_flex)
  listBids("OS", sepgp.bids_off)
  listBids("TM", sepgp.bids_tm)
  if table.getn(sepgp.bids_main) == 0 and table.getn(sepgp.bids_flex) == 0 and table.getn(sepgp.bids_off) == 0 and table.getn(sepgp.bids_tm) == 0 then
    self:defaultPrint("No bids yet.")
  end
end

-- Order of bids within one spec (entries are {name, class, ep, gp, pr, ...}).
-- Same rule as the standings window: when a Minimum EP is set, bidders who
-- reach it always rank above those who don't; then highest PR; then name,
-- so ties are resolved the same way on every client.
function sepgp.bidSort(a, b)
  local minep = tonumber(sepgp_minep) or 0
  if minep > 0 then
    local a_over = (tonumber(a[3]) or 0) >= minep
    local b_over = (tonumber(b[3]) or 0) >= minep
    if a_over ~= b_over then return a_over end
  end
  local pa, pb = tonumber(a[5]) or 0, tonumber(b[5]) or 0
  if pa ~= pb then return pa > pb end
  return tostring(a[1]) < tostring(b[1])
end

---------------------------------
-- Feature 2: Bid Results Announce
---------------------------------
function sepgp:announceBidResults()
  local has_ms = table.getn(sepgp.bids_main) > 0
  local has_flex = table.getn(sepgp.bids_flex) > 0
  local has_os = table.getn(sepgp.bids_off) > 0
  local has_tm = table.getn(sepgp.bids_tm) > 0
  if (not has_ms) and (not has_flex) and (not has_os) and (not has_tm) then return end

  -- Sort bids by PR descending before announcing
  local pr_sort = sepgp.bidSort

  -- One line per spec, "Name (PR)" highest first, split to fit chat.
  local function announceSpec(list, label)
    if table.getn(list) == 0 then return end
    table.sort(list, pr_sort)
    local head = "[EPGP] " .. label .. " Bids: "
    local line = head
    for i = 1, table.getn(list) do
      local part = string.format("%s (%.2f)", list[i][1], list[i][5])
      if line == head then
        line = line .. part
      elseif string.len(line) + 2 + string.len(part) > 240 then
        self:widestAudience(line)
        line = "[EPGP] " .. label .. " Bids (cont): " .. part
      else
        line = line .. ", " .. part
      end
    end
    self:widestAudience(line)
  end
  announceSpec(sepgp.bids_main, "MS")
  announceSpec(sepgp.bids_flex, "FLEX")
  announceSpec(sepgp.bids_off, "OS")

  -- TM roll (if any TM bids). 2026-04-06: Now uses shared rollTmWinners()
  -- helper. Previously this function had its own math.random calls separate
  -- from rollAndAnnounceTM and analyzeLootResolution.
  if has_tm then
    local tm_count = table.getn(sepgp.bids_tm)

    -- Get the (possibly already-rolled) winners from the shared helper.
    self:rollTmWinners()

    local tm_names = {}
    for i = 1, tm_count do
      table.insert(tm_names, string.format("[%d]:%s", i, sepgp.bids_tm[i][1]))
    end
    self:widestAudience("[EPGP] TM Bidders: " .. table.concat(tm_names, ", "))

    if tm_count == 1 then
      self:widestAudience(string.format("[EPGP] Transmog: %s wins (auto-win, 1 bidder) - %s", sepgp.tm_winner, (sepgp.bid_item and sepgp.bid_item.linkFull) or "item"))
    else
      -- Show assignments so raid can see who is what number
      local assignMsg = "[EPGP] TM Roll: "
      for i = 1, tm_count do
        if i > 1 then assignMsg = assignMsg .. ", " end
        assignMsg = assignMsg .. string.format("%s=#%d", sepgp.bids_tm[i][1], i)
      end
      self:widestAudience(assignMsg)
      -- Find tm_winner's position in bids_tm so the announcement matches reality
      local roll1Idx, roll2Idx
      for i = 1, tm_count do
        if sepgp.bids_tm[i][1] == sepgp.tm_winner then roll1Idx = i; break end
      end
      self:widestAudience(string.format("[EPGP] Rolling 1-%d ... result: %d -> %s wins TM#1", tm_count, roll1Idx or 0, sepgp.tm_winner))
      if sepgp.tm_winner2 then
        local remCount = tm_count - 1
        local pos = 0
        for i = 1, tm_count do
          if i ~= roll1Idx then
            pos = pos + 1
            if sepgp.bids_tm[i][1] == sepgp.tm_winner2 then roll2Idx = pos; break end
          end
        end
        self:widestAudience(string.format("[EPGP] Rolling 1-%d (remaining) ... result: %d -> %s wins TM#2", remCount, roll2Idx or 0, sepgp.tm_winner2))
      end
      self:widestAudience(string.format("[EPGP] Transmog winners: TM#1 %s, TM#2 %s - 0 GP - %s", sepgp.tm_winner, sepgp.tm_winner2 or "none", (sepgp.bid_item and sepgp.bid_item.linkFull) or "item"))
    end
  end
end

----------------------------------------------
-- Winner announcement (single player to /raid)
----------------------------------------------
-- Name of the character whose officer note holds playerName's EPGP: the
-- in-guild banker alt for an external main, then the main when alts share
-- their main's pool. Same resolution order as givename_ep / givename_gp.
-- Second return: the main's name when name is an alt using the main's pool.
function sepgp:epgpHolder(name)
  local ext_alt = self:resolveExternalMain(name)
  if ext_alt then name = ext_alt end
  if (sepgp_altspool) then
    local main = self:parseAlt(name)
    if main then return main, (not ext_alt) and main or nil end
  end
  return name
end

-- ItemDisplayName parameter replaces bid_item global lookup.
-- gpCharged (optional): the GP just awarded/charged for this item; when given,
-- it is shown in the raid announcement.
function sepgp:announceWinner(playerName, specType, itemDisplayName, gpCharged)
  if not UnitInRaid("player") then return end
  local holder, main = self:epgpHolder(playerName)
  local ep = self:get_ep_v3(holder) or 0
  local gp = self:get_gp_v3(holder) or sepgp.VARS.basegp
  local pr = ep / gp
  -- Use passed itemDisplayName (now expected to be the real |Hitem:..|h
  -- link, not the color-only extractItemName output), fall back to
  -- bid_item.linkFull (also a real link) and only then the non-clickable
  -- bid_item.name as a last resort.
  local itemName = ""
  if itemDisplayName and itemDisplayName ~= "" then
    itemName = " " .. itemDisplayName
  elseif sepgp.bid_item and sepgp.bid_item.linkFull and sepgp.bid_item.linkFull ~= "" then
    itemName = " " .. sepgp.bid_item.linkFull
  elseif sepgp.bid_item and sepgp.bid_item.name and sepgp.bid_item.name ~= "" then
    itemName = " " .. sepgp.bid_item.name
  end
  -- Colored/bracketed item name (from extractItemName) is kept as-is now,
  -- so the item shows highlighted in raid chat just like the TRADE ALERT
  -- and bid-open messages do -- previously this stripped the color codes
  -- right before sending, so only this message came out plain.
  local gpText = ""
  local gpNum = tonumber(gpCharged)
  if gpNum then
    gpText = string.format(" - Awarded %d GP", gpNum)
  end
  -- an alt on its main's points is shown as Main(Alt)
  local shownName = main and main ~= playerName and string.format("%s(%s)", main, playerName) or playerName
  local msg = string.format("[EPGP] %s won%s (%s)%s - PR: %.2f (EP: %d / GP: %d)", shownName, itemName, specType, gpText, pr, ep, gp)
  SendChatMessage(msg, "RAID")
  sepgp:writeDebugLog(string.format("ANNOUNCE | %s won%s (%s) GP=%s PR=%.2f", playerName, itemName, specType, tostring(gpNum), pr))
end

-- Clear bids without announcing results (used after GP is awarded and winner announced)
function sepgp:clearBidsQuiet()
  sepgp.bid_item = {}
  sepgp.bids_main = {}
  sepgp.bids_flex = {}
  sepgp.bids_off = {}
  sepgp.bids_tm = {}
  sepgp._awardPick = nil
  -- Clear TM roll state so the next bid item gets a fresh roll
  sepgp.tm_winner = nil
  sepgp.tm_winner2 = nil
  sepgp.tm_roll_id = nil
  sepgp._bidsBlacklist = {}
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end
  sepgp._runningBid = false
  sepgp._bidsLocked = false
  sepgp._awaitingAward = nil
  self:StopBidResync()
  if self.HideAwardWindow then self:HideAwardWindow() end
  sepgp_bids._counterText = ""
  self:HideBidPopup()
  self:broadcastBidClear()
end

-- (moved to bidpopup.lua)

-- (moved to testmode.lua)

-- (moved to bidsync.lua)

------------------------------
-- Feature 3: Loot Display
------------------------------
-- (The "EPGP Loot Drops" window was removed: the loot list is only
-- announced to raid warning now, nothing is shown on screen.)

-- Remembers which loot was already announced so that closing and reopening
-- the loot window on the same corpse does not announce it again.
-- Each record: { time = GetTime(), items = { [itemLink] = count } }
sepgp._announcedLoot = sepgp._announcedLoot or {}
local ANNOUNCE_MEMORY_SECONDS = 900

function sepgp:onLootOpened()
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not UnitInRaid("player") then return end
  if not (self:lootMaster() and admin()) then return end

  local epic_items = {}
  local num_slots = GetNumLootItems()
  if not num_slots or num_slots == 0 then return end

  for slot = 1, num_slots do
    if LootSlotIsItem(slot) then
      local texture, itemname, quantity, quality = GetLootSlotInfo(slot)
      -- quality >= 4 is epic (purple), 3 is rare (blue) - show epic+
      if quality and quality >= 4 then
        local itemLink = GetLootSlotLink(slot)
        if itemLink then
          local price
          -- Extract item string for price lookup (Lua 5.0 compatible)
          local _, _, itemString = string.find(itemLink, "|H(item:[%d:]+)|h")
          if itemString then
            price = sepgp_prices:GetPrice(itemString, sepgp_progress)
          end
          table.insert(epic_items, {
            link = itemLink,
            name = itemname,
            quality = quality,
            texture = texture,
            price = price,
            slot = slot
          })
        end
      end
    end
  end

  if table.getn(epic_items) == 0 then return end

  -- Count the items currently in the window
  local current = {}
  for i = 1, table.getn(epic_items) do
    local key = epic_items[i].link
    current[key] = (current[key] or 0) + 1
  end

  -- Drop expired records, then check whether everything in this window was
  -- already announced (reopened window, or some items already looted).
  local now = GetTime()
  local kept = {}
  local already = false
  for i = 1, table.getn(sepgp._announcedLoot) do
    local rec = sepgp._announcedLoot[i]
    if now - rec.time < ANNOUNCE_MEMORY_SECONDS then
      table.insert(kept, rec)
      if not already then
        local subset = true
        for link, cnt in pairs(current) do
          if (rec.items[link] or 0) < cnt then
            subset = false
            break
          end
        end
        if subset then already = true end
      end
    end
  end
  sepgp._announcedLoot = kept
  if already then return end

  table.insert(sepgp._announcedLoot, { time = now, items = current })

  -- Broadcast loot list + GP costs to raid warning so all raiders can see
  local item_count = table.getn(epic_items)
  local count_word = (item_count == 1) and "item" or "items"
  SendChatMessage(string.format("~ Boss Loot (%d %s) ~", item_count, count_word), "RAID_WARNING")
  for i = 1, item_count do
    local item = epic_items[i]
    local cost_str = ""
    if item.price and item.price > 0 then
      local off_price = math.floor(item.price * (sepgp_discount or 0.5))
      cost_str = string.format(" - GP: %d (OS: %d)", item.price, off_price)
    end
    SendChatMessage(string.format("%s%s", item.link or item.name, cost_str), "RAID_WARNING")
  end
end

----------------------------------------------
-- Utility Functions
----------------------------------------------

-- Extract displayable item name from an item link string.
-- Input:  "|cffa335ee|Hitem:21682:0:0:0|h[Bile-Covered Gauntlets]|h|r"
-- Output: "|cffa335ee[Bile-Covered Gauntlets]|r"
function sepgp:extractItemName(itemLink)
  if not itemLink or itemLink == "" then return nil end
  local _, _, color, name = string.find(itemLink, "(|c%x+).-(%[.+%])")
  if color and name then
    return color .. name .. "|r"
  end
  return itemLink
end

-- Persistent debug log. Writes to SEPGP_DEBUG_LOG SavedVariable.
-- Survives /reload and logout. Check WTF/Account/<acct>/SavedVariables/BoW-EPGP.lua
function sepgp:writeDebugLog(msg)
  if not SEPGP_DEBUG_LOG then SEPGP_DEBUG_LOG = {} end
  local timestamp = date("%Y-%m-%d %H:%M:%S")
  table.insert(SEPGP_DEBUG_LOG, timestamp .. " | " .. msg)
  -- Cap at 2000 entries to prevent SavedVariables bloat. Trimmed in one
  -- batch (every 200 writes) instead of shifting the whole table on every write.
  local n = table.getn(SEPGP_DEBUG_LOG)
  if n > 2200 then
    local drop = n - 2000
    for i = 1, 2000 do SEPGP_DEBUG_LOG[i] = SEPGP_DEBUG_LOG[i + drop] end
    for i = n, 2001, -1 do SEPGP_DEBUG_LOG[i] = nil end
  end
end

-- Who may change banker / disenchanter / no-bid settings: raid leader, raid
-- assistants (officers) or the master looter. Outside a group everyone may
-- (it only touches their own saved settings).
function sepgp:canManageLoot()
  if GetNumRaidMembers() > 0 then
    return (IsRaidLeader() or IsRaidOfficer() or self:lootMaster()) and true or false
  end
  if GetNumPartyMembers() > 0 then
    return ((IsPartyLeader and IsPartyLeader()) or self:lootMaster()) and true or false
  end
  return true
end

function sepgp:denyLootManage()
  self:defaultPrint("|cffff0000Only the raid leader, an assistant or the master looter can change the banker / disenchanter.|r")
end

-- DE Roster: tracks which raid members can disenchant.
-- Stored in sepgp_de_roster SavedVariable (per-character).
-- Usage: /bowepgp de add Fieldwalker
--        /bowepgp de remove Fieldwalker
--        /bowepgp de list
if not sepgp_de_roster then sepgp_de_roster = {} end

-- Strip WoW color codes from a string for clean chat messages
function sepgp:stripColors(str)
  if not str then return "" end
  str = string.gsub(str, "|c%x%x%x%x%x%x%x%x", "")
  str = string.gsub(str, "|r", "")
  str = string.gsub(str, "|H[^|]*|h", "")
  str = string.gsub(str, "|h", "")
  return str
end

-- Normalize player name: first letter uppercase, rest lowercase (WoW standard)
function sepgp:normalizeName(name)
  if not name or name == "" then return nil end
  name = string.gsub(name, "^%s+", "")
  name = string.gsub(name, "%s+$", "")
  if name == "" then return nil end
  return string.upper(string.sub(name, 1, 1)) .. string.lower(string.sub(name, 2))
end

function sepgp:deRosterAdd(name)
  if not self:canManageLoot() then self:denyLootManage() return false end
  name = self:normalizeName(name)
  if not name then
    self:defaultPrint("Usage: /deadd PlayerName")
    return
  end
  -- Only one disenchanter at a time: adding someone replaces whoever was set
  for k in pairs(sepgp_de_roster) do sepgp_de_roster[k] = nil end
  sepgp_de_roster[name] = true
  sepgp_de_primary = name
  self:defaultPrint(string.format("Added %s to DE roster.", name))
  self:writeDebugLog("DE_ROSTER_ADD | " .. name)
  return true
end

function sepgp:deRosterRemove(name)
  if not self:canManageLoot() then self:denyLootManage() return false end
  name = self:normalizeName(name)
  if not name then
    self:defaultPrint("Usage: /deremove PlayerName")
    return
  end
  -- Remove all case variants
  self:deRosterClean(name)
  self:defaultPrint(string.format("Removed %s from DE roster.", name))
  self:writeDebugLog("DE_ROSTER_REMOVE | " .. name)
  return true
end

-- Remove all case variants of a name from the roster
function sepgp:deRosterClean(normalized)
  local lower = string.lower(normalized)
  local toRemove = {}
  for existing, _ in pairs(sepgp_de_roster) do
    if string.lower(existing) == lower then
      table.insert(toRemove, existing)
    end
  end
  for _, key in ipairs(toRemove) do
    sepgp_de_roster[key] = nil
  end
end

function sepgp:deRosterList()
  local names = {}
  for name, _ in pairs(sepgp_de_roster) do
    table.insert(names, name)
  end
  if table.getn(names) == 0 then
    self:defaultPrint("DE roster is empty. Use /deadd PlayerName")
  else
    self:defaultPrint("DE roster: " .. table.concat(names, ", "))
  end
end

-- Who gets an item nobody bid on: the banker or a disenchanter.
-- /banker Name sets the banker, /deadd Name adds disenchanters, and
-- /nobid banker|de picks which one is tried first (default: de).
-- Falls back to the other one when the preferred one isn't set.
-- First-choice disenchanter: the one picked via "Set Disenchanter" when still
-- on the roster, otherwise the first name on the roster alphabetically.
-- is name in your raid or party now? (not in a group: yes, nothing to check)
function sepgp:InMyGroup(name)
  if not name then return false end
  local ln = string.lower(name)
  local nr = (GetNumRaidMembers and GetNumRaidMembers()) or 0
  if nr > 0 then
    for i = 1, nr do
      local n = GetRaidRosterInfo(i)
      if n and string.lower(n) == ln then return true end
    end
    return false
  end
  local np = (GetNumPartyMembers and GetNumPartyMembers()) or 0
  if np > 0 then
    if string.lower(UnitName("player") or "") == ln then return true end
    for i = 1, np do
      if string.lower(UnitName("party" .. i) or "") == ln then return true end
    end
    return false
  end
  return true
end

-- The banker and the disenchanter count only while they are in your group:
-- loot can't be given to someone who isn't there (a disenchanter set on an
-- earlier night stayed the D/E target). anywhere = true: the setting as saved.
-- Settings > Loot: "Award to Name" (one click gives it to the winner) in
-- place of Give to... (a menu). Either way the master looter clicks.
function sepgp:OneClickAward()
  return sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref("awardMode") == "award" or false
end

function sepgp:GetBanker(anywhere)
  local b = sepgp_banker
  if b == "" then b = nil end
  if b and not anywhere and not self:InMyGroup(b) then return nil end
  return b
end

function sepgp:GetDisenchanter(anywhere)
  local de = self:GetDisenchanterSaved()
  if de and not anywhere and not self:InMyGroup(de) then return nil end
  return de
end

function sepgp:GetDisenchanterSaved()
  local de = nil
  if sepgp_de_roster then
    local names = {}
    for name, v in pairs(sepgp_de_roster) do
      if v == true then table.insert(names, name) end
    end
    table.sort(names)
    de = names[1]
    if sepgp_de_primary and sepgp_de_roster[sepgp_de_primary] == true then de = sepgp_de_primary end
  end
  return de
end

function sepgp:GetNoBidRecipient()
  local de = self:GetDisenchanter()
  local bank = self:GetBanker()
  if sepgp_nobid_target == "banker" then
    if bank then return bank, "bank" end
    if de then return de, "DE" end
  else
    if de then return de, "DE" end
    if bank then return bank, "bank" end
  end
  return nil, nil
end

function sepgp:SetBanker(msg)
  msg = msg or ""
  local name = self:normalizeName(msg)
  if not name then
    if sepgp_banker and sepgp_banker ~= "" then
      self:defaultPrint("Banker: " .. sepgp_banker .. "  (/banker clear to remove)")
    else
      self:defaultPrint("No banker set. Usage: /banker PlayerName")
    end
    return
  end
  if not self:canManageLoot() then self:denyLootManage() return false end
  if string.lower(name) == "clear" then
    sepgp_banker = nil
    self:defaultPrint("Banker cleared.")
    return
  end
  sepgp_banker = name
  self:defaultPrint(string.format("Banker set to %s.", name))
  return true
end

function sepgp:SetNoBidTarget(msg)
  msg = string.lower(msg or "")
  if (string.find(msg, "bank") or string.find(msg, "de")) and not self:canManageLoot() then
    self:denyLootManage()
    return
  end
  if string.find(msg, "bank") then
    sepgp_nobid_target = "banker"
    self:defaultPrint("Unbid items now go to the banker first (disenchanter if no banker is set).")
  elseif string.find(msg, "de") then
    sepgp_nobid_target = "de"
    self:defaultPrint("Unbid items now go to the disenchanter first (banker if no disenchanter is set).")
  else
    self:defaultPrint("Usage: /nobid banker  or  /nobid de   (now: " .. (sepgp_nobid_target or "de") .. ")")
  end
end

function sepgp:isDisenchanter(name)
  if not name then return false end
  local normalized = self:normalizeName(name)
  return sepgp_de_roster[name] == true or (normalized and sepgp_de_roster[normalized] == true)
end

-- Set up item tooltip hover on a StaticPopup dialog frame.
-- Must be called AFTER dialog.data is assigned.
function sepgp:setupPopupTooltip(dialog)
  if not dialog or not dialog.data then return end
  local itemLink = dialog.data[sepgp.loot_index.item]
  if not itemLink then return end
  -- Create a transparent Button overlay on the popup text area.
  -- This is exactly how the bid popup does it (line 2304-2318):
  -- a Button frame catches OnEnter/OnLeave and shows GameTooltip.
  if not dialog._sepgpTooltipBtn then
    local btn = CreateFrame("Button", nil, dialog)
    -- Single anchor + explicit size. Two-point anchoring (TOPLEFT+BOTTOMRIGHT)
    -- to a FontString yields zero-size buttons in vanilla 1.12 because the
    -- layout engine hasn't computed FontString bounds yet. This matches the
    -- working bid popup pattern (line 2304): one anchor + SetWidth/SetHeight.
    local textRegion = getglobal(dialog:GetName() .. "Text")
    if textRegion then
      btn:SetPoint("CENTER", textRegion, "CENTER", 0, 0)
    else
      btn:SetPoint("TOP", dialog, "TOP", 0, -10)
    end
    btn:SetWidth(250)
    btn:SetHeight(40)
    btn:SetFrameLevel(dialog:GetFrameLevel() + 10)
    btn:SetScript("OnEnter", function()
      if this._itemLink then
        -- Extract bare link ref (item:ID:0:0:0) from full hyperlink.
        -- Native SetHyperlink rejects the full |c..|H..|h format ("unknown link type").
        local _, _, linkRef = string.find(this._itemLink, "|H([^|]+)|h")
        GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(linkRef or this._itemLink)
        GameTooltip:Show()
      end
    end)
    btn:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    dialog._sepgpTooltipBtn = btn
  end
  dialog._sepgpTooltipBtn._itemLink = itemLink
  dialog._sepgpTooltipBtn:Show()
  self:writeDebugLog("POPUP_TOOLTIP | " .. tostring(itemLink))
end

-- (moved to lootresolve.lua)

-- (moved to trade.lua)

function sepgp:tradeLoot(playerState,targetState)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not (UnitInRaid("player") and self:lootMaster() and admin()) then return end
  if (playerState ~= nil and targetState ~= nil) and playerState == 1 and targetState == 1 then
    local itemLink
    for id=1,MAX_TRADABLE_ITEMS do
      itemLink = GetTradePlayerItemLink(id)
      if (itemLink) then
        break  
      end
    end
    if (itemLink) then
      local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
      if (link_found) then
        local price = sepgp_prices:GetPrice(itemString,sepgp_progress)
        if not (price) or price == 0 then
          return
        end
        local bind = self:itemBinding(itemString)
        if (not bind) or (bind ~= self.VARS.boe) then return end
        if UnitExists("target") and UnitIsPlayer("target") and UnitCanCooperate("player","target") and (not UnitIsUnit("player","target")) then
          local tradeTarget = UnitName("target")
          local class = self:resolveLooterClass(tradeTarget)
          if not (class) then return end
          local target_color = C:Colorize(BC:GetHexColor(class),tradeTarget)
          local timestamp = date("%b/%d %H:%M:%S")
          local data = self:findLootReminder(itemLink)
          if (data) then
            data[self.loot_index.time] = timestamp
            data[self.loot_index.player] = tradeTarget
            data[self.loot_index.player_c] = target_color
            data[self.loot_index.update] = 1
            local dialog = StaticPopup_Show("SHOOTY_EPGP_AUTO_GEARPOINTS",data[self.loot_index.player_c],data[self.loot_index.item],data)
            if (dialog) then
              dialog.data = data
      sepgp:setupPopupTooltip(dialog)
            end
          end
        end
      end
    end
  end
end

sepgp.item_bind_patterns = {
  CRAFT = "("..ITEM_SPELL_TRIGGER_ONUSE..")",
  BOP = "("..ITEM_BIND_ON_PICKUP..")",
  QUEST = "("..ITEM_BIND_QUEST..")",
  BOU = "("..ITEM_BIND_ON_EQUIP..")",
  BOE = "("..ITEM_BIND_ON_USE..")"
}
function sepgp:itemBinding(item)
  G:SetHyperlink(item)
  if G:Find(self.item_bind_patterns.CRAFT,2,4,nil,true) then
  else
    if G:Find(self.item_bind_patterns.BOP,2,4,nil,true) then
      return sepgp.VARS.bop
    elseif G:Find(self.item_bind_patterns.QUEST,2,4,nil,true) then
      return sepgp.VARS.bop
    elseif G:Find(self.item_bind_patterns.BOE,2,4,nil,true) then
      return sepgp.VARS.boe
    elseif G:Find(self.item_bind_patterns.BOU,2,4,nil,true) then
      return sepgp.VARS.boe
    else
      return sepgp.VARS.nobind
    end
  end
  return
end

function sepgp:addOrUpdateLoot(data,update)
  if not (update) then
    -- the zone, for the Loot tab's nights ("Thu Dec 05 · Molten Core")
    if data[self.loot_index.zone] == nil and GetRealZoneText then
      local z = GetRealZoneText()
      if z and z ~= "" then data[self.loot_index.zone] = z end
    end
    table.insert(sepgp_looted,data)
  end
end

function sepgp:testLootPrompt()
  raidStatus = UnitInRaid("player") and true or false
  if lastRaidStatus == nil then
    lastRaidStatus = raidStatus
  end
  if (raidStatus == false) and (lastRaidStatus == true) then
    local hasLoot = table.getn(sepgp_looted)
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_CLEAR_LOOT")
    if (not (dialog)) and (hasLoot > 0) then
      StaticPopup_Show("SHOOTY_EPGP_CLEAR_LOOT",hasLoot)
    end
  end
  lastRaidStatus = raidStatus
end

------------
-- Logging
------------
function sepgp:addToLog(line,skipTime)
  local over = table.getn(sepgp_log)-sepgp.VARS.maxloglines+1
  if over > 0 then
    for i=1,over do
      table.remove(sepgp_log,1)
    end
  end
  local timestamp
  if (skipTime) then
    timestamp = ""
  else
    timestamp = date("%b/%d %H:%M:%S")
  end
  table.insert(sepgp_log,{timestamp,line})
end

------------
-- Utility 
------------
function sepgp:num_round(i)
  return math.floor(i+0.5)
end

function sepgp:strsplit(delimiter, subject)
  local delimiter, fields = delimiter or ":", {}
  local pattern = string.format("([^%s]+)", delimiter)
  string.gsub(subject, pattern, function(c) fields[table.getn(fields)+1] = c end)
  return unpack(fields)
end

function sepgp:processLootDupe(player,itemName,source)
  local now = GetTime()
  local player_name = player == YOU and self._playerName or player
  local player_item = string.format("%s%s",player_name,itemName)
  if ((self._lastPlayerItem) and self._lastPlayerItem == player_item)
  and ((self._lastPlayerItemTime) and (now - self._lastPlayerItemTime) < 3)
  and ((self._lastPlayerItemSource) and self._lastPlayerItemSource ~= source) then
    return true, player_item, now
  end
  return false, player_item, now
end

function sepgp:processLoot(player,itemLink,source)
  local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
  if link_found then
    -- Award window is open for this item: it decides, loot capture must not charge GP on its own
    if self._awaitingAward and self.bid_item and self.bid_item.linkFull == itemLink then
      self:writeDebugLog("PROCESS_LOOT_SKIP | award window pending | " .. tostring(itemLink))
      return
    end
    -- Skip queueing if a popup was already shown for
    -- this exact item link via the bid window winner click within the
    -- last 60 seconds. Prevents the loot capture chain from creating a
    -- duplicate popup when the officer assigns the loot via WoW's
    -- master loot UI after already triggering the popup from bids.
    if self._popupShownLinks and self._popupShownLinks[itemLink] then
      local age = GetTime() - self._popupShownLinks[itemLink]
      if age < 60 then
        self:writeDebugLog(string.format("PROCESS_LOOT_SKIP_DUPE | %s | already shown via bid window %.1fs ago", itemLink, age))
        return
      end
    end
    -- Item was announced as a random roll: the roll winner just got it. No bids
    -- exist, so do NOT run the no-bid (bank/DE) resolution and do not charge GP.
    self._randomRollItems = self._randomRollItems or {}
    self._randomRollDone = self._randomRollDone or {}
    local rrNow = GetTime()
    local rrWho = (player == YOU) and self._playerName or player
    local rrDone = self._randomRollDone[itemLink]
    if rrDone and rrDone.player == rrWho and (rrNow - rrDone.t) < 5 then
      return -- second event (chat + masterloot) for the same hand-out
    end
    local rrT = self._randomRollItems[itemLink]
    if rrT then
      self._randomRollItems[itemLink] = nil
      if (rrNow - rrT) < 300 then
        self._randomRollDone[itemLink] = { player = rrWho, t = rrNow }
        self:defaultPrint(string.format("Random roll: %s went to %s - no GP charged, not sent to bank/DE.", itemLink, tostring(rrWho)))
        self:adminSay(string.format("[EPGP-AUDIT] %s: %s -> %s (random roll, 0 GP)", UnitName("player"), itemLink, tostring(rrWho)))
        self:writeDebugLog(string.format("PROCESS_LOOT_SKIP | random roll | %s | %s", tostring(rrWho), itemLink))
        return
      end
    end
    local dupe, player_item, now = self:processLootDupe(player,itemName,source)
    if dupe then
      return
    end
    local bind = self:itemBinding(itemString)
    if not (bind) then return end
    local price = sepgp_prices:GetPrice(itemString,sepgp_progress)
    if (not (price)) or (price == 0) then
      return
    end
    local class,_
    if player == YOU then player = self._playerName end
    if player == self._playerName then 
      class = UnitClass("player") -- localized
    else
      class = self:resolveLooterClass(player) -- localized
    end
    if not (class) then return end
    self._lastPlayerItem, self._lastPlayerItemTime, self._lastPlayerItemSource = player_item, now, source
    -- Ensure bid_item is populated so the bid window path can find the price
    if not sepgp.bid_item then sepgp.bid_item = {} end
    if not sepgp.bid_item.link then
      sepgp.bid_item.link = itemString
      sepgp.bid_item.linkFull = itemLink
      sepgp.bid_item.name = string.format("%s%s|r", itemColor, itemName)
    end
    -- Always store/update the price on bid_item
    sepgp.bid_item.price = price
    sepgp.bid_item.off_price = math.floor(price * sepgp_discount)
    local player_color = C:Colorize(BC:GetHexColor(class),player)
    local off_price = math.floor(price*sepgp_discount)
    local quality = hexColorQuality[itemColor] or -1
    local timestamp = date("%b/%d %H:%M:%S")
    local data = {[self.loot_index.time]=timestamp,[self.loot_index.player]=player,[self.loot_index.player_c]=player_color,[self.loot_index.item]=itemLink,[self.loot_index.bind]=bind,[self.loot_index.price]=price,[self.loot_index.off_price]=off_price}
    self:writeDebugLog(string.format("PROCESS_LOOT | %s | %s | price=%s | os=%s | source=%s", player, itemLink or "?", tostring(price), tostring(off_price), source or "?"))
    -- Queue loot instead of showing popup immediately.
    -- Each item gets its own self-contained data entry. No globals overwritten.
    self:queueLootPopup(data)
  end
end

----------------------------------------------
-- Loot Queue System
----------------------------------------------
-- FIFO queue for loot popups. Each item's data is self-contained.
-- Popups process one at a time. Next popup shows when current is resolved.
sepgp._lootQueue = {}
sepgp._lootQueueActive = false

function sepgp:queueLootPopup(data)
  table.insert(self._lootQueue, data)
  self:writeDebugLog(string.format("QUEUE_ADD | %s | %s | queue_size=%d", data[self.loot_index.player], data[self.loot_index.item] or "?", table.getn(self._lootQueue)))
  -- If no popup is currently active, show the first queued item
  if not self._lootQueueActive then
    self:showNextLootPopup()
  end
end

function sepgp:showNextLootPopup()
  if table.getn(self._lootQueue) == 0 then
    self._lootQueueActive = false
    return
  end
  local data = self._lootQueue[1]
  table.remove(self._lootQueue, 1)
  self._lootQueueActive = true
  self:writeDebugLog(string.format("QUEUE_SHOW | %s | %s | remaining=%d", data[self.loot_index.player], data[self.loot_index.item] or "?", table.getn(self._lootQueue)))
  -- Auto-resolve immediately, no popup.
  self:AutoResolveLoot(data)
end

-- Called after any resolution (auto or legacy popup) to advance the queue.
-- Idempotent -- cancels any existing pending schedule before scheduling a
-- new one, so calling it more than once for the same item is harmless.
function sepgp:advanceLootQueue()
  self._lootQueueActive = false
  if self:IsEventScheduled("sepgpLootQueueNext") then
    self:CancelScheduledEvent("sepgpLootQueueNext")
  end
  if table.getn(self._lootQueue) > 0 then
    -- Small delay so the previous popup fully closes before the next opens
    self:ScheduleEvent("sepgpLootQueueNext", self.showNextLootPopup, 0.3, self)
  end
end

function sepgp:verifyGuildMember(name,silent)
  if not name then return end
  local idx = self:guildIndex(name)
  if idx then
    local g_name, g_rank, g_rankIndex, g_level, g_class, g_zone, g_note, g_officernote, g_online = GetGuildRosterInfo(idx)
    if (tonumber(g_level) or 0) >= sepgp.VARS.minlevel then
      return g_name, g_class, g_rank, g_officernote
    end
  end
  if (name) and name ~= "" and not (silent) then
    self:defaultPrint(string.format(L["%s not found in the guild or not max level!"],name))
  end
  return
end

function sepgp:inRaid(name)
  for i=1,GetNumRaidMembers() do
    if name == (UnitName(raidUnit[i])) then
      return true
    end
  end
  return false
end

function sepgp:lootMaster()
  local method, lootmasterID = GetLootMethod()
  if method == "master" and lootmasterID == 0 then
    return true
  else
    return false
  end
end

function sepgp:make_escable(framename,operation)
  local found
  for i,f in ipairs(UISpecialFrames) do
    if f==framename then
      found = i
    end
  end
  if not found and operation=="add" then
    table.insert(UISpecialFrames,framename)
  elseif found and operation=="remove" then
    table.remove(UISpecialFrames,found)
  end
end

local raidZones = {[L["Molten Core"]]="T1",[L["Onyxia\'s Lair"]]="T1.5",[L["Blackwing Lair"]]="T2",[L["Ahn\'Qiraj"]]="T2.5",[L["Naxxramas"]]="T3"}
local zone_multipliers = {
  ["T3"] =   {["T3"]=1,["T2.5"]=0.75,["T2"]=0.5,["T1.5"]=0.25,["T1"]=0.25},
  ["T2.5"] = {["T3"]=1,["T2.5"]=1,   ["T2"]=0.7,["T1.5"]=0.4, ["T1"]=0.4},
  ["T2"] =   {["T3"]=1,["T2.5"]=1,   ["T2"]=1,  ["T1.5"]=0.5, ["T1"]=0.5},
  ["T1"] =   {["T3"]=1,["T2.5"]=1,   ["T2"]=1,  ["T1.5"]=1,   ["T1"]=1}
}
function sepgp:suggestedAwardEP()
  local currentTier, zoneEN, zoneLoc, checkTier, multiplier
  local inInstance, instanceType = IsInInstance()
  if (inInstance == nil) or (instanceType ~= nil and instanceType == "none") then
    currentTier = "T1.5"   
  end
  if (inInstance) and (instanceType == "raid") then
    zoneLoc = GetRealZoneText()
    if (BZ:HasReverseTranslation(zoneLoc)) then
      zoneEN = BZ:GetReverseTranslation(zoneLoc)
      checkTier = raidZones[zoneEN]
      if (checkTier) then
        currentTier = checkTier
      end
    end
  end
  if not currentTier then 
    return sepgp.VARS.baseaward_ep
  else
    multiplier = zone_multipliers[sepgp_progress][currentTier]
  end
  if (multiplier) then
    return multiplier*sepgp.VARS.baseaward_ep
  else
    return sepgp.VARS.baseaward_ep
  end
end

function sepgp:parseVersion(version,otherVersion)
  if not sepgp._version then sepgp._version = {} end
  for major,minor,patch in string.gfind(version,"(%d+)[^%d]?(%d*)[^%d]?(%d*)") do
    sepgp._version.major = tonumber(major)
    sepgp._version.minor = tonumber(minor)
    sepgp._version.patch = tonumber(patch)
  end
  if (otherVersion) then
    if not sepgp._otherversion then sepgp._otherversion = {} end
    for major,minor,patch in string.gfind(otherVersion,"(%d+)[^%d]?(%d*)[^%d]?(%d*)") do
      sepgp._otherversion.major = tonumber(major)
      sepgp._otherversion.minor = tonumber(minor)
      sepgp._otherversion.patch = tonumber(patch)      
    end
    if (sepgp._otherversion.major ~= nil and sepgp._version.major ~= nil) then
      if (sepgp._otherversion.major < sepgp._version.major) then -- we are newer
        return
      elseif (sepgp._otherversion.major > sepgp._version.major) then -- they are newer
        return true, "major"        
      else -- tied on major, go minor
        if (sepgp._otherversion.minor ~= nil and sepgp._version.minor ~= nil) then
          if (sepgp._otherversion.minor < sepgp._version.minor) then -- we are newer
            return
          elseif (sepgp._otherversion.minor > sepgp._version.minor) then -- they are newer
            return true, "minor"
          else -- tied on minor, go patch
            if (sepgp._otherversion.patch ~= nil and sepgp._version.patch ~= nil) then
              if (sepgp._otherversion.patch < sepgp._version.patch) then -- we are newer
                return
              elseif (sepgp._otherversion.patch > sepgp._version.patch) then -- they are newwer
                return true, "patch"
              end
            elseif (sepgp._otherversion.patch ~= nil and sepgp._version.patch == nil) then -- they are newer
              return true, "patch"
            end
          end    
        elseif (sepgp._otherversion.minor ~= nil and sepgp._version.minor == nil) then -- they are newer
          return true, "minor"
        end
      end
    end
  end
end

function sepgp:camelCase(word)
  return string.gsub(word,"(%a)([%w_']*)",function(head,tail) 
    return string.format("%s%s",string.upper(head),string.lower(tail)) 
    end)
end

admin = function()
  return (CanEditOfficerNote() --[[and CanEditPublicNote()]])
end
sepgp._isAdmin = admin -- for the split-out files

sanitizeNote = function(prefix,epgp,postfix)
  -- officer notes hold at most 31 chars: keep the whole {EP:GP} block and
  -- clip the rest of the note to whatever room is left
  local remainder = string.format("%s%s",prefix,postfix)
  local clip = math.max(0, math.min(31-string.len(epgp),string.len(remainder)))
  local prepend = string.sub(remainder,1,clip)
  return string.format("%s%s",prepend,epgp)
end

-------------
-- Dialogs
-------------
StaticPopupDialogs["SHOOTY_EPGP_CLEAR_LOOT"] = {
  text = L["There are %d loot drops stored. It is recommended to clear loot info before a new raid. Do you want to clear it now?"],
  button1 = TEXT(YES),
  button2 = L["Show me"],
  OnAccept = function()
    sepgp_looted = {}
    sepgp:defaultPrint(L["Loot info cleared"])
  end,
  OnCancel = function(_,reason)
    if reason == "clicked" then
      sepgp_loot:Toggle(true)
      sepgp:defaultPrint(L["Loot info can be cleared at any time from the Tablet context menu or '/bowepgp clearloot' command"])
    end
  end,
  timeout = 0,
  whileDead = 1,
  exclusive = 0,
  hideOnEscape = 1
}
StaticPopupDialogs["SHOOTY_EPGP_CONFIRM_RESET"] = {
  text = L["|cffff0000Are you sure you want to Reset ALL EPGP?|r"],
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function()
    sepgp:gp_reset_v3()
  end,
  timeout = 0,
  whileDead = 1,
  exclusive = 1,
  showAlert = 1,
  hideOnEscape = 1
}

-- Guard flag prevents double-click on loot popup menu items.
-- WHY: The loot popup is the SOLE place where GP is charged (bid window only
--   announces winners). Each popup's data table carries a _gp_charged flag
--   to prevent double-charging. Set AFTER GP is applied so errors before
--   that point allow retry. Per-data flag means reopening the menu or
--   erroring in a later step (announceWinner, SendChatMessage) never blocks
--   subsequent clicks.

local sepgp_auto_gp_menu = {
  --{text = "Choose an Action", isTitle = true},
  {text = L["Add MainSpec GP"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    sepgp:writeDebugLog("MS_CLICK | charged=" .. tostring(data._gp_charged) .. " | admin=" .. tostring(admin()))
    if data._gp_charged then return end
    if (dialog) then
      local price = data[sepgp.loot_index.price]
      -- If MS bids exist, charge the top MS bidder (not the looter/TM holder)
      local actual_name
      if table.getn(sepgp.bids_main) > 0 then
        table.sort(sepgp.bids_main, sepgp.bidSort)
        actual_name = sepgp.bids_main[1][1]
      else
        local player = data[sepgp.loot_index.player]
        actual_name = (player==YOU and sepgp._playerName or player)
      end
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      -- Build routeInfo if TM bids exist (paper trail for officer chat)
      -- Use shared rollTmWinners() helper instead of inline math.random
      local routeInfo = nil
      if table.getn(sepgp.bids_tm) > 0 then
        sepgp:rollTmWinners()
        local tm_name = sepgp.tm_winner
        routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(MS)", tm_name, tm_name, actual_name)
      end
      sepgp:givename_gp(actual_name, price, itemLink or itemDisplayName, "MS", routeInfo)
      data._gp_charged = true
      -- Cancel the 5-min bid timeout so it doesn't re-announce all bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      -- Announce winner to /raid with the real item link (clickable/hoverable),
      -- not itemDisplayName -- extractItemName() strips the |H..|h hyperlink
      -- markup, leaving colored text that isn't an actual item link.
      sepgp:announceWinner(actual_name, "MS", itemLink, price)
      -- Clear bids without re-announcing (bids resolved)
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.msgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | MS | %s | %d GP | %s | %s", actual_name, price, itemDisplayName or "?", routeInfo or "no TM"))
    end
  end},
  {text = L["Add OffSpec GP"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    if data._gp_charged then return end
    if (dialog) then
      local off_price = data[sepgp.loot_index.off_price]
      -- If OS bids exist, charge the top OS bidder (not the looter/TM holder)
      local actual_name
      if table.getn(sepgp.bids_off) > 0 then
        table.sort(sepgp.bids_off, sepgp.bidSort)
        actual_name = sepgp.bids_off[1][1]
      elseif table.getn(sepgp.bids_flex) > 0 then
        table.sort(sepgp.bids_flex, sepgp.bidSort)
        actual_name = sepgp.bids_flex[1][1]
      else
        local player = data[sepgp.loot_index.player]
        actual_name = (player==YOU and sepgp._playerName or player)
      end
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      -- Build routeInfo if TM bids exist (paper trail for officer chat)
      -- Use shared rollTmWinners() helper instead of inline math.random
      local routeInfo = nil
      if table.getn(sepgp.bids_tm) > 0 then
        sepgp:rollTmWinners()
        local tm_name = sepgp.tm_winner
        routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(OS)", tm_name, tm_name, actual_name)
      end
      sepgp:givename_gp(actual_name, off_price, itemLink or itemDisplayName, "OS", routeInfo)
      data._gp_charged = true
      -- Cancel the 5-min bid timeout so it doesn't re-announce all bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      -- Announce winner to /raid with the real item link (clickable/hoverable),
      -- not itemDisplayName -- extractItemName() strips the |H..|h hyperlink
      -- markup, leaving colored text that isn't an actual item link.
      sepgp:announceWinner(actual_name, "OS", itemLink, off_price)
      -- Clear bids without re-announcing (bids resolved)
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.osgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | OS | %s | %d GP | %s | %s", actual_name, off_price, itemDisplayName or "?", routeInfo or "no TM"))
    end
  end},
  {text = "Transmog (0 GP)", func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if not dialog or not dialog.data then return end
    local data = dialog.data
    if data._gp_charged then return end
    if (dialog) then
      -- Transmog: the loot holder is NOT the real winner.
      -- If there's an MS/FLEX/OS winner, charge THEM the GP.
      -- The transmog holder (who looted the item) pays 0 GP.
      local tm_holder = data[sepgp.loot_index.player]
      if tm_holder == YOU then tm_holder = sepgp._playerName end

      -- Find the MS/FLEX/OS winner (highest priority bidder)
      local real_winner = nil
      local spec_type = nil
      local gp_cost = 0
      if table.getn(sepgp.bids_main) > 0 then
        table.sort(sepgp.bids_main, sepgp.bidSort)
        real_winner = sepgp.bids_main[1][1]
        spec_type = "Main Spec"
        gp_cost = data[sepgp.loot_index.price] or 0
      elseif table.getn(sepgp.bids_flex) > 0 then
        table.sort(sepgp.bids_flex, sepgp.bidSort)
        real_winner = sepgp.bids_flex[1][1]
        spec_type = "Flex"
        gp_cost = data[sepgp.loot_index.price] or 0
      elseif table.getn(sepgp.bids_off) > 0 then
        table.sort(sepgp.bids_off, sepgp.bidSort)
        real_winner = sepgp.bids_off[1][1]
        spec_type = "Off Spec"
        gp_cost = data[sepgp.loot_index.off_price] or 0
      end

      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)

      if real_winner and gp_cost > 0 then
        -- Build route string for enhanced officer chat
        local routeInfo = string.format("TM: %s - Route: %s(TM) -> %s(%s)", tm_holder, tm_holder, real_winner, spec_type)
        sepgp:givename_gp(real_winner, gp_cost, itemLink or itemDisplayName, spec_type, routeInfo)
        data._gp_charged = true
        -- Announce with the real item link (clickable/hoverable), not
        -- itemDisplayName -- extractItemName() strips the |H..|h hyperlink
        -- markup, leaving colored text that isn't an actual item link.
        sepgp:announceWinner(real_winner, spec_type, itemLink, gp_cost)
        -- Use dash instead of pipe to avoid ChatThrottleLib "invalid escape code" from aux-addons
        SendChatMessage(string.format("[EPGP] Transmog: %s - Trade to %s (%s, %d GP) within 10 min - %s", tm_holder, real_winner, spec_type, gp_cost, itemLink or "item"), "RAID")
        sepgp:writeDebugLog(string.format("TM_RAID_MSG | holder=%s winner=%s spec=%s GP=%d", tm_holder, real_winner, spec_type, gp_cost))
        -- Track pending trade
        sepgp:trackPendingTrade(tm_holder, real_winner, itemDisplayName, spec_type, itemLink)
        sepgp:writeDebugLog(string.format("POPUP_ACTION | TM+%s | holder=%s | winner=%s | %d GP | %s | %s", spec_type, tm_holder, real_winner, gp_cost, itemDisplayName or "?", routeInfo))
      else
        -- TM only (no MS/FLEX/OS bids). Handle all TM+DE scenarios.
        data._gp_charged = true
        local tm_count = table.getn(sepgp.bids_tm)

        if tm_count >= 2 and sepgp.tm_winner2 then
          -- 2+ TM bidders: TM#1 transmogs, trades to TM#2
          local tm1 = sepgp.tm_winner or tm_holder
          local tm2_name = sepgp.tm_winner2

          -- Check DE capability and swap if needed
          local tm1_de = sepgp:isDisenchanter(tm1)
          local tm2_de = sepgp:isDisenchanter(tm2_name)
          local swapped = false
          if tm1_de and not tm2_de then
            -- Swap: DE-capable player should be last in chain
            tm1, tm2_name = tm2_name, tm1
            tm1_de, tm2_de = tm2_de, tm1_de
            swapped = true
          end

          local deTag = ""
          local raidMsg
          local auditMsg
          if tm2_de then
            deTag = string.format(" - DE: %s", tm2_name)
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (TM+DE) - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s%s - Route: %s(TM) -> %s(TM+DE)", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, deTag, tm1, tm2_name)
          elseif tm1_de then
            -- shouldn't happen after swap, but safety
            deTag = string.format(" - DE: %s", tm1)
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s (TM+DE) -> trades to %s - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s%s - Route: %s(TM+DE) -> %s(TM)", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, deTag, tm1, tm2_name)
          else
            -- Neither can DE
            raidMsg = string.format("[EPGP] Transmog (0 GP): %s -> trades to %s (NO DE available) - %s", tm1, tm2_name, itemLink or "item")
            auditMsg = string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s, %s - Route: %s(TM) -> %s(TM) - NO DE", UnitName("player"), itemLink or itemDisplayName or "?", tm1, tm2_name, tm1, tm2_name)
            sepgp:defaultPrint("|cffFF0000[WARNING]|r No disenchanter in TM chain for " .. (itemLink or itemDisplayName or "item"))
          end
          if swapped then
            sepgp:defaultPrint(string.format("|cffFFFF00[SWAP]|r TM order swapped: %s has DE, moved to last position", tm2_name))
          end
          SendChatMessage(raidMsg, "RAID")
          sepgp:adminSay(auditMsg)
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_2 | tm1=%s | tm2=%s | de=%s | swapped=%s | %s", tm1, tm2_name, tostring(tm2_de or tm1_de), tostring(swapped), itemDisplayName or "?"))

        elseif tm_count == 1 or tm_holder then
          -- 1 TM bidder
          local tm_name = tm_holder
          local tm_is_de = sepgp:isDisenchanter(tm_name)

          if tm_is_de then
            -- Self-DE: TM winner transmogs and disenchants
            SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s (TM+DE) - %s", tm_name, itemLink or "item"), "RAID")
            sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM+DE: %s", UnitName("player"), itemLink or itemDisplayName or "?", tm_name))
          else
            -- Find a DE player from roster to trade to
            local de_player = sepgp:GetDisenchanter()
            if de_player == tm_name then de_player = nil end
            if de_player then
              SendChatMessage(string.format("[EPGP] Transmog (0 GP): %s -> trade to %s for DE - %s", tm_name, de_player, itemLink or "item"), "RAID")
              sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s - DE: %s - Route: %s(TM) -> %s(DE)", UnitName("player"), itemLink or itemDisplayName or "?", tm_name, de_player, tm_name, de_player))
              -- Track pending trade
              sepgp:trackPendingTrade(tm_name, de_player, itemDisplayName, "DE", itemLink)
            else
              SendChatMessage(string.format("[EPGP] Transmog only (0 GP) - %s - %s", tm_name, itemLink or "item"), "RAID")
              sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s (no DE assigned)", UnitName("player"), itemLink or itemDisplayName or "?", tm_name))
            end
          end
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_1 | holder=%s | de=%s | %s", tm_name, tostring(tm_is_de), itemDisplayName or "?"))

        else
          -- Fallback: no TM info at all
          SendChatMessage(string.format("[EPGP] Transmog only (0 GP) - %s - %s", tm_holder, itemLink or "item"), "RAID")
          sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s (0 GP) - TM: %s", UnitName("player"), itemLink or itemDisplayName or "?", tm_holder))
          sepgp:writeDebugLog(string.format("POPUP_ACTION | TM_ONLY_FALLBACK | holder=%s | %s", tm_holder, itemDisplayName or "?"))
        end
      end

      -- Cancel timer and clear bids
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp:clearBidsQuiet()
      sepgp:refreshPRTablets()
      data[sepgp.loot_index.action] = sepgp.VARS.tmgp
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
    end
  end},
  {text = L["Bank or D/E"], func = function()
    local dialog = StaticPopup_FindVisible("SHOOTY_EPGP_AUTO_GEARPOINTS")
    if (dialog) then
      local data = dialog.data
      local itemLink = data[sepgp.loot_index.item]
      local itemDisplayName = sepgp:extractItemName(itemLink)
      local player = data[sepgp.loot_index.player]
      if player == YOU then player = sepgp._playerName end
      -- Cancel bid timer and clear bids (item is done)
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp._runningBid = false
      sepgp:clearBidsQuiet()
      data[sepgp.loot_index.action] = sepgp.VARS.bankde
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      -- Post DE to officer chat for tracking
      sepgp:adminSay(string.format("[EPGP-AUDIT] %s: %s -> DE (%s)", UnitName("player"), itemLink or itemDisplayName or "?", player))
      StaticPopup_Hide("SHOOTY_EPGP_AUTO_GEARPOINTS")
      sepgp:advanceLootQueue()
      sepgp_loot:Refresh()
      sepgp:writeDebugLog(string.format("POPUP_ACTION | BANK_DE | %s | %s", player, itemDisplayName or "?"))
    end
  end}
}
StaticPopupDialogs["SHOOTY_EPGP_AUTO_GEARPOINTS"] = {
  text = L["%s looted %s. What do you want to do?"],
  button1 = L["GP Actions"],
  button2 = L["Remind me Later"],
  OnAccept = function()
    -- Guard is per-data (_gp_charged), no global reset needed
    sepgp:EasyMenu(sepgp_auto_gp_menu, sepgp._menuFrame, this, 0, 0, "MENU", 1)
    return true
  end,
  OnCancel = function(data,reason)
    if reason == "override" or reason == "clicked" then
      -- Cancel bid timer so stale announcements don't fire
      if sepgp:IsEventScheduled("shootyepgpBidTimeout") then
        sepgp:CancelScheduledEvent("shootyepgpBidTimeout")
      end
      sepgp._runningBid = false
      data[sepgp.loot_index.action] = sepgp.VARS.reminder
      local update = data[sepgp.loot_index.update] ~= nil
      sepgp:addOrUpdateLoot(data,update)
      sepgp_loot:Refresh()
      sepgp:writeDebugLog("POPUP_ACTION | REMIND_LATER | " .. (data[sepgp.loot_index.item] or "?"))
      sepgp:advanceLootQueue()
      return
    elseif reason == "timeout" then
      return
    end
  end,
  OnShow = function()
    -- Guard is per-data (_gp_charged), no global reset needed
    sepgp._menuFrame = sepgp._menuFrame or CreateFrame("Frame", "sepgp_auto_gp_menuframe", UIParent, "UIDropDownMenuTemplate")
  end,
  OnHide = function()
    CloseDropDownMenus()
  end,
  timeout = 0,
  exclusive = 1,
  whileDead = 1,
  hideOnEscape = 1
}
function sepgp:EasyMenu_Initialize(level, menuList)
  for i, info in ipairs(menuList) do
    if (info.text) then
      info.index = i
      UIDropDownMenu_AddButton( info, level )
    end
  end
end
function sepgp:EasyMenu(menuList, menuFrame, anchor, x, y, displayMode, level)
  if ( displayMode == "MENU" ) then
    menuFrame.displayMode = displayMode
  end
  UIDropDownMenu_Initialize(menuFrame, function() sepgp:EasyMenu_Initialize(level, menuList) end, displayMode, level)
  ToggleDropDownMenu(1, nil, menuFrame, anchor, x, y)
end

----------------------------------------------
-- Master loot menu ("Give Loot To:") shortcuts: Banker and Disenchanter
----------------------------------------------
local lootDDOrig
local function lootDDWrapper(level)
  if lootDDOrig then lootDDOrig(level) end
  if (level or UIDROPDOWNMENU_MENU_LEVEL or 1) == 1 then
    sepgp:AddLootDropdownEntries()
  end
end

function sepgp:GiveSelectedLootTo(name)
  local slot = LootFrame and LootFrame.selectedSlot
  if not slot then
    self:defaultPrint("Could not tell which loot slot is selected. Right-click the item again.")
    return
  end
  local cand
  for i = 1, 40 do
    local n = GetMasterLootCandidate(i)
    if n and string.lower(n) == string.lower(name) then cand = i; break end
  end
  if not cand then
    self:defaultPrint(string.format("%s is out of range / not eligible for this loot.", name))
    return
  end
  local link = GetLootSlotLink(slot)
  GiveMasterLoot(slot, cand)
  self:defaultPrint(string.format("Giving %s to %s.", link or "item", name))
  CloseDropDownMenus()
end

function sepgp:AddLootDropdownEntries()
  local bank = self:GetBanker()
  local de = self:GetDisenchanter()
  if bank then
    local info = {}
    info.text = "|cff00ff00Banker:|r " .. bank
    info.notCheckable = 1
    info.func = function() sepgp:GiveSelectedLootTo(bank) end
    UIDropDownMenu_AddButton(info, 1)
  end
  if de then
    local info = {}
    info.text = "|cff00ccffDisenchanter:|r " .. de
    info.notCheckable = 1
    info.func = function() sepgp:GiveSelectedLootTo(de) end
    UIDropDownMenu_AddButton(info, 1)
  end
end

function sepgp:HookLootDropdown()
  if self._lootDDHooked then return end
  if not (GroupLootDropDown and UIDropDownMenu_Initialize) then return end
  self._lootDDHooked = true
  -- the menu may already have been initialised with Blizzard's function
  if GroupLootDropDown.initialize and GroupLootDropDown.initialize ~= lootDDWrapper then
    lootDDOrig = GroupLootDropDown.initialize
    GroupLootDropDown.initialize = lootDDWrapper
  end
  -- and it can be re-initialised later, so catch that too
  local origInit = UIDropDownMenu_Initialize
  UIDropDownMenu_Initialize = function(frame, initFunction, displayMode, level)
    if frame == GroupLootDropDown and initFunction and initFunction ~= lootDDWrapper then
      lootDDOrig = initFunction
      initFunction = lootDDWrapper
    end
    return origInit(frame, initFunction, displayMode, level)
  end
end


-- GLOBALS: sepgp_saychannel,sepgp_groupbyclass,sepgp_groupbyarmor,sepgp_groupbyrole,sepgp_raidonly,sepgp_decay,sepgp_minep,sepgp_bidtimerchannel,sepgp_main,sepgp_progress,sepgp_discount,sepgp_altspool,sepgp_altpercent,sepgp_log,sepgp_dbver,sepgp_looted,sepgp_debug,sepgp_fubar
-- GLOBALS: sepgp,sepgp_prices,sepgp_standings,sepgp_bids,sepgp_loot,sepgp_alts,sepgp_logs
