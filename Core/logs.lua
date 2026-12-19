local T = AceLibrary("Tablet-2.0")
local D = AceLibrary("Dewdrop-2.0")
local C = AceLibrary("Crayon-2.0")
local CP = AceLibrary("Compost-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")

sepgp_logs = sepgp:NewModule("sepgp_logs", "AceDB-2.0")
sepgp_logs.tmp = CP:Acquire()

function sepgp_logs:OnEnable()
  if not T:IsRegistered("sepgp_logs") then
    T:Register("sepgp_logs",
      "children", function()
        T:SetTitle(L["BoW-EPGP logs"])
        sepgp_logs:OnTooltipUpdate()
      end,
      "showTitleWhenDetached", true,
      "showHintWhenDetached", true,
      "cantAttach", true,
      "menu", function()
        D:AddLine(
          "text", "Find player...",
          "tooltipText", "Show only one player's EP/GP (alts included)",
          "func", function() StaticPopup_Show("SEPGP_HISTORY_FILTER") end
        )
        if sepgp_logs.filter then
          D:AddLine(
            "text", "Show everyone",
            "func", function() sepgp_logs.filter = nil sepgp_logs:Refresh() end
          )
        end
        D:AddLine(
          "text", sepgp_logs.textMode and "Show EP/GP history" or "Show text log",
          "tooltipText", "Switch between the EP/GP history and the old text log",
          "func", function() sepgp_logs.textMode = not sepgp_logs.textMode sepgp_logs:Refresh() end
        )
        D:AddLine(
          "text", L["Refresh"],
          "tooltipText", L["Refresh window"],
          "func", function() sepgp_logs:Refresh() end
        )
        if sepgp_logs.textMode then
          D:AddLine(
            "text", L["Clear"],
            "tooltipText", L["Clear Logs."],
            "func", function() sepgp_log = {} sepgp_logs:Refresh() end
          )
        end
      end      
    )
  end
  if not T:IsAttached("sepgp_logs") then
    T:Open("sepgp_logs")
  end
end

function sepgp_logs:OnDisable()
  T:Close("sepgp_logs")
end

function sepgp_logs:Refresh()
  T:Refresh("sepgp_logs")
end

function sepgp_logs:setHideScript()
  local i = 1
  local tablet = getglobal(string.format("Tablet20DetachedFrame%d",i))
  while (tablet) and i<100 do
    if tablet.owner ~= nil and tablet.owner == "sepgp_logs" then
      sepgp:make_escable(string.format("Tablet20DetachedFrame%d",i),"add")
      tablet:SetScript("OnHide",nil)
      tablet:SetScript("OnHide",function()
          if not T:IsAttached("sepgp_logs") then
            T:Attach("sepgp_logs")
            this:SetScript("OnHide",nil)
          end
        end)
      break
    end    
    i = i+1
    tablet = getglobal(string.format("Tablet20DetachedFrame%d",i))
  end  
end

function sepgp_logs:Top()
  if T:IsRegistered("sepgp_logs") and (T.registry.sepgp_logs.tooltip) then
    T.registry.sepgp_logs.tooltip.scroll=0
  end  
end

function sepgp_logs:Toggle(forceShow)
  self:Top()
  if T:IsAttached("sepgp_logs") then
    T:Detach("sepgp_logs") -- show
    if (T:IsLocked("sepgp_logs")) then
      T:ToggleLocked("sepgp_logs")
    end
    self:setHideScript()
  else
    if (forceShow) then
      sepgp_logs:Refresh()
    else
      T:Attach("sepgp_logs") -- hide
    end
  end  
end

function sepgp_logs:reverse(arr)
  CP:Recycle(sepgp_logs.tmp)
  for _,val in ipairs(arr) do
    table.insert(sepgp_logs.tmp,val)
  end
  local i, j = 1, table.getn(sepgp_logs.tmp)
  while i < j do
    sepgp_logs.tmp[i], sepgp_logs.tmp[j] = sepgp_logs.tmp[j], sepgp_logs.tmp[i]
    i = i + 1
    j = j - 1
  end
  return sepgp_logs.tmp
end

function sepgp_logs:BuildLogsTable()
  -- {timestamp,line}
  return self:reverse(sepgp_log)
end

-- EP/GP history view (history.lua): newest first, click a row for undo / move.
local MAX_SHOWN = 300

local function rowMenu(e)
  local H = sepgp_historyMod
  D:Open(UIParent, "children", function()
    D:AddLine("text", H:describe(e), "isTitle", true)
    D:AddLine("text", string.format("by %s, %s", e.by, date("%b/%d %H:%M", e.t)), "disabled", true)
    if table.getn(e.rows) > 1 then
      D:AddLine("text", "List players in chat", "func", function()
        local names = {}
        for _, r in ipairs(e.rows) do
          table.insert(names, string.format("%s %+d", (r[3] and r[3] ~= r[1]) and (r[1] .. "(" .. r[3] .. ")") or r[1], r[2]))
        end
        sepgp:defaultPrint(H:describe(e) .. ": " .. table.concat(names, ", "))
        D:Close()
      end)
    elseif e.rows[1] then
      local who = e.rows[1][3] or e.rows[1][1]
      D:AddLine("text", "Show only " .. who, "func", function()
        sepgp_logs.filter = who sepgp_logs:Refresh() D:Close()
      end)
    end
    if sepgp._isAdmin() and H:canUndo(e) then
      D:AddLine("text", "|cffff8080Undo|r", "func", function() D:Close() sepgp:confirmUndo(e) end)
      if e.kind == "GP" and table.getn(e.rows) == 1 then
        D:AddLine("text", "Move GP to another player...", "func", function() D:Close() sepgp:confirmMove(e) end)
      end
    end
  end, "cursorX", true, "cursorY", true)
end

sepgp_logs.rowMenu = rowMenu -- for tests

function sepgp_logs:HistoryUpdate()
  local H = sepgp_historyMod
  T:SetTitle(self.filter and ("EP/GP history: " .. self.filter) or "EP/GP history")
  local cat = T:AddCategory(
      "columns", 5,
      "text",  C:Orange(L["Time"]), "child_justify",  "LEFT",
      "text2", C:Orange("Player"),  "child_justify2", "LEFT",
      "text3", C:Orange("Change"),  "child_justify3", "RIGHT",
      "text4", C:Orange("For"),     "child_justify4", "LEFT",
      "text5", C:Orange("By"),      "child_justify5", "RIGHT"
    )
  local list = H:store()
  local shown = 0
  for i = table.getn(list), 1, -1 do
    local e = list[i]
    local rows = self.filter and H:rowsFor(e, self.filter) or e.rows
    if (e.kind == "NOTE" or table.getn(rows) > 0) and shown < MAX_SHOWN then
      shown = shown + 1
      local change = H:changeText(e, rows)
      if e.undone then
        change = C:Silver(change .. " (undone)")
      elseif e.undoOf then
        change = C:Yellow(change .. " undo")
      elseif e.kind == "EP" then
        change = C:Green(change)
      elseif e.kind == "GP" then
        change = C:Red(change)
      end
      cat:AddLine(
        "text", C:Silver(date("%b/%d %H:%M", e.t)),
        "text2", H:whoText(e, rows),
        "text3", change,
        "text4", (e.kind == "NOTE") and C:Yellow(e.reason or "") or H:forText(e),
        "text5", C:Silver(e.by),
        "func", rowMenu, "arg1", e
      )
    end
  end
  if shown == 0 then cat:AddLine("text", C:Silver("Nothing recorded yet.")) end
  T:SetHint("Click a row: details, undo, move GP. Right-click the title: find a player.")
end

StaticPopupDialogs["SEPGP_HISTORY_FILTER"] = {
  text = "Show the EP/GP history of which player?",
  button1 = ACCEPT or "Okay",
  button2 = CANCEL or "Cancel",
  hasEditBox = 1,
  maxLetters = 12,
  OnShow = function() getglobal(this:GetName() .. "EditBox"):SetFocus() end,
  OnAccept = function()
    local v = getglobal(this:GetParent():GetName() .. "EditBox"):GetText()
    sepgp_logs.filter = (v and v ~= "") and v or nil
    sepgp_logs:Refresh()
  end,
  EditBoxOnEnterPressed = function()
    local v = this:GetText()
    sepgp_logs.filter = (v and v ~= "") and v or nil
    sepgp_logs:Refresh()
    this:GetParent():Hide()
  end,
  EditBoxOnEscapePressed = function() this:GetParent():Hide() end,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

function sepgp_logs:OnTooltipUpdate()
  if not self.textMode and sepgp_historyMod then return self:HistoryUpdate() end
  local cat = T:AddCategory(
      "columns", 2,
      "text",  C:Orange(L["Time"]),   "child_textR",    1, "child_textG",    1, "child_textB",    1, "child_justify",  "LEFT",
      "text2", C:Orange(L["Action"]),     "child_text2R",   1, "child_text2G",   1, "child_text2B",   1, "child_justify2", "RIGHT"
    )
  local t = sepgp_logs:BuildLogsTable()
  for i = 1, table.getn(t) do
    local timestamp, line = unpack(t[i])
    cat:AddLine(
      "text", C:Silver(timestamp),
      "text2", line
    )
  end  
end

-- GLOBALS: sepgp_saychannel,sepgp_groupbyclass,sepgp_groupbyarmor,sepgp_groupbyrole,sepgp_raidonly,sepgp_decay,sepgp_minep,sepgp_reservechannel,sepgp_main,sepgp_progress,sepgp_discount,sepgp_log,sepgp_dbver,sepgp_looted
-- GLOBALS: sepgp,sepgp_prices,sepgp_standings,sepgp_bids,sepgp_loot,sepgp_reserves,sepgp_alts,sepgp_logs
