-- commands.lua
-- The /bowepgp commands.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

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
