-- bidpopup.lua
-- Raider bid window: shown to every raider while the master looter runs a bid.
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local DF = AceLibrary("Deformat-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

----------------------------------------------
-- Raider Bid Popup (shown to all raiders when ML opens bids)
----------------------------------------------
local sepgp_bid_popup = nil
local sepgp_bid_popup_ml = nil -- master looter name for whispers

function sepgp:CreateBidPopup()
  if sepgp_bid_popup then return sepgp_bid_popup end

  -- Layout constants (also used by LayoutBidPopup/UpdateBidPopupList below)
  sepgp.BID_POPUP_HEADER_H = 82   -- f TOP down to bottom of statusText
  sepgp.BID_POPUP_GAP = 6
  sepgp.BID_POPUP_BUTTONBAR_H = 30
  sepgp.BID_POPUP_DIVIDER_H = 2
  sepgp.BID_POPUP_ROW_H = 14
  sepgp.BID_POPUP_BOTTOM_PAD = 10
  sepgp.BID_POPUP_MIN_H_EXPANDED = 152
  sepgp.BID_POPUP_MIN_H_COLLAPSED = 102

  local f = CreateFrame("Frame", "SepgpBidPopup", UIParent)
  f:SetWidth(280)
  f:SetHeight(sepgp.BID_POPUP_MIN_H_EXPANDED)
  -- Moved down from -120 so it clears Blizzard's RaidWarningFrame /
  -- countdown text near the top-center of the screen.
  f:SetPoint("TOP", UIParent, "TOP", 0, -260)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 }
  })
  f:SetBackdropColor(0.1, 0.05, 0.15, 0.92)
  f:SetBackdropBorderColor(0.6, 0.4, 0.8, 0.8)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:Hide()

  -- Title
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOP", f, "TOP", 0, -8)
  title:SetText("|cffFFCC00[EPGP] Bid on Loot|r")
  f.title = title

  -- Item text (clickable)
  local itemBtn = CreateFrame("Button", "SepgpBidPopupItem", f)
  itemBtn:SetPoint("TOP", title, "BOTTOM", 0, -18)   -- room for the timer line
  itemBtn:SetWidth(260)
  itemBtn:SetHeight(20)
  local itemText = itemBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  itemText:SetAllPoints()
  itemText:SetText("")
  itemBtn.text = itemText
  itemBtn:SetScript("OnEnter", function()
    if f.itemLink then
      -- Extract bare link ref (item:ID:0:0:0) from full hyperlink.
      -- Native SetHyperlink rejects the full |c..|H..|h format ("unknown link type").
      local _, _, linkRef = string.find(f.itemLink, "|H([^|]+)|h")
      GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
      GameTooltip:SetHyperlink(linkRef or f.itemLink)
      GameTooltip:Show()
    end
  end)
  itemBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  itemBtn:SetScript("OnClick", function()
    if f.itemLink then
      if IsShiftKeyDown() and ChatFrameEditBox:IsVisible() then
        ChatFrameEditBox:Insert(f.itemLink)
      end
    end
  end)
  f.itemBtn = itemBtn

  -- GP cost line
  local gpText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  gpText:SetPoint("TOP", itemBtn, "BOTTOM", 0, -2)
  gpText:SetText("")
  gpText:SetTextColor(0.6, 0.8, 0.6)
  f.gpText = gpText

  -- Status text (shows your current bid). Wrapped in a button so, once the
  -- bid buttons are collapsed, clicking it brings them back to change your
  -- bid instead of having to close/reopen the whole popup.
  local statusBtn = CreateFrame("Button", nil, f)
  statusBtn:SetPoint("TOP", gpText, "BOTTOM", 0, -4)
  statusBtn:SetWidth(260)
  statusBtn:SetHeight(14)
  local statusText = statusBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  statusText:SetAllPoints()
  statusText:SetText("")
  statusText:SetTextColor(0.7, 0.7, 0.7)
  statusBtn.text = statusText
  statusBtn:SetScript("OnClick", function()
    if f.buttonBar and not f.buttonBar:IsShown() and not sepgp._bidsLocked then
      f.buttonBar:Show()
      sepgp:LayoutBidPopup()
    end
  end)
  f.statusBtn = statusBtn
  f.statusText = statusText -- kept for backwards compatibility with existing callers

  -- Bid buttons, grouped in a single bar so they can be shown/hidden as one
  -- unit once the player has made a choice.
  local buttonBar = CreateFrame("Frame", nil, f)
  buttonBar:SetWidth(270)
  buttonBar:SetHeight(sepgp.BID_POPUP_BUTTONBAR_H)
  buttonBar:SetPoint("TOP", statusBtn, "BOTTOM", 0, -sepgp.BID_POPUP_GAP)
  f.buttonBar = buttonBar

  local btnWidth = 46
  local btnHeight = 22
  local buttons = {
    {label = "|cffFF3333MS|r", keyword = "MS", xoff = -108},
    {label = "|cffFFAA00FLEX|r", keyword = "FLEX", xoff = -54},
    {label = "|cff00CC00OS|r", keyword = "OS", xoff = 0},
    {label = "|cff00FFFFTM|r", keyword = "TM", xoff = 54},
    {label = "|cff999999PASS|r", keyword = "PASS", xoff = 108},
  }
  local bidButtons = {}

  for _, bdata in ipairs(buttons) do
    local btn = CreateFrame("Button", nil, buttonBar, "UIPanelButtonTemplate")
    btn:SetWidth(btnWidth)
    btn:SetHeight(btnHeight)
    btn:SetPoint("TOP", buttonBar, "TOP", bdata.xoff, 0)
    btn:SetText(bdata.keyword)
    btn.keyword = bdata.keyword
    btn:SetScript("OnClick", function()
      if sepgp_bid_popup_ml then
        -- If changing bid (not passing), auto-send PASS first to clear blacklist
        if this.keyword ~= "PASS" and f.currentBid and f.currentBid ~= this.keyword then
          SendChatMessage("PASS", "WHISPER", nil, sepgp_bid_popup_ml)
        end
        SendChatMessage(this.keyword, "WHISPER", nil, sepgp_bid_popup_ml)
        if this.keyword == "PASS" then
          f.statusText:SetText("|cff999999You withdrew your bid|r  |cff66aaff(click to change)|r")
          f.currentBid = nil
          -- PASS also closes the bid window
          f:Hide()
          return
        else
          f.statusText:SetText("Your bid: |cffFFCC00" .. this.keyword .. "|r  |cff66aaff(click to change)|r")
          f.currentBid = this.keyword
        end
        -- Collapse the button row once a choice is made. The people who
        -- aren't interested can just close the window now; everyone else
        -- can keep watching who else bids, below, in the same window.
        f.buttonBar:Hide()
        sepgp:LayoutBidPopup()
      end
    end)
    table.insert(bidButtons, btn)
  end

  -- Divider between the buttons and the live "who bid what" list. Only
  -- shown while the button bar is shown, matching the mockup.
  local divider = f:CreateTexture(nil, "ARTWORK")
  divider:SetHeight(sepgp.BID_POPUP_DIVIDER_H)
  divider:SetWidth(260)
  -- Dark gray (same gray as the column separators in the list below).
  divider:SetTexture(0.15, 0.15, 0.15, 1)
  f.divider = divider

  -- Live list of who has bid what so far, pulled from the same
  -- sepgp.bids_main/flex/off/tm tables the officer bid window uses.
  f.listRows = {}
  f.listRowCount = 0

  -- Close button
  local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
  closeBtn:SetWidth(20)
  closeBtn:SetHeight(20)

  -- Re-skin with pfUI's border/buttons when pfUI is detected as enabled,
  -- instead of the default Blizzard tooltip look set up above.
  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(f, function()
      sepgp_pfui.SkinFrame(f)
      sepgp_pfui.SkinCloseButton(closeBtn, f, -2, -2)
      for _, btn in ipairs(bidButtons) do
        sepgp_pfui.SkinButton(btn)
      end
    end)
  end

  sepgp_bid_popup = f
  return f
end

-- Repositions the divider/button bar/list rows and resizes the window based
-- on whether the button bar is currently shown and how many bidders are
-- listed. Call after any change to f.buttonBar's visibility or to the row
-- list (UpdateBidPopupList calls this for you).
function sepgp:LayoutBidPopup()
  local f = sepgp_bid_popup
  if not f then return end

  local GAP = sepgp.BID_POPUP_GAP
  local ROW_H = sepgp.BID_POPUP_ROW_H
  local rowCount = f.listRowCount or 0
  local buttonsShown = f.buttonBar and f.buttonBar:IsShown()
  local listAnchorFrame, listAnchorOffset, listTopOffset

  -- The divider now stays visible in both states (previously it was hidden
  -- once the button bar collapsed after a bid) -- it just re-anchors to
  -- whatever is currently the bottom-most header element.
  if buttonsShown then
    f.divider:ClearAllPoints()
    f.divider:SetPoint("TOP", f.buttonBar, "BOTTOM", 0, -GAP)
    f.divider:Show()
    listAnchorFrame = f.divider
    listAnchorOffset = -GAP
    listTopOffset = sepgp.BID_POPUP_HEADER_H + GAP + sepgp.BID_POPUP_BUTTONBAR_H
      + GAP + sepgp.BID_POPUP_DIVIDER_H + GAP
  else
    f.divider:ClearAllPoints()
    f.divider:SetPoint("TOP", f.statusBtn, "BOTTOM", 0, -GAP)
    f.divider:Show()
    listAnchorFrame = f.divider
    listAnchorOffset = -GAP
    listTopOffset = sepgp.BID_POPUP_HEADER_H + GAP + sepgp.BID_POPUP_DIVIDER_H + GAP
  end

  local y = 0
  for i = 1, rowCount do
    local fs = f.listRows[i]
    fs:ClearAllPoints()
    -- Each row is a fixed-width container centered under the anchor, so the
    -- whole table stays centered in the popup.
    if i == 1 then
      fs:SetPoint("TOP", listAnchorFrame, "BOTTOM", 0, listAnchorOffset)
    else
      fs:SetPoint("TOP", f.listRows[i-1], "BOTTOM", 0, -2)
    end
    fs:Show()
  end
  for i = rowCount + 1, table.getn(f.listRows) do
    f.listRows[i]:Hide()
  end

  local minH = buttonsShown and sepgp.BID_POPUP_MIN_H_EXPANDED or sepgp.BID_POPUP_MIN_H_COLLAPSED
  local awardH = 0
  if f.awardSection and f.awardSection:IsShown() then awardH = f.awardSection:GetHeight() + 8 end
  local totalHeight = listTopOffset + (rowCount * ROW_H) + sepgp.BID_POPUP_BOTTOM_PAD + awardH
  if totalHeight < minH then totalHeight = minH end
  f:SetHeight(totalHeight)
end

-- Rebuilds the "who bid what" list inside the raider bid popup from the
-- current sepgp.bids_main/flex/off/tm tables. Safe to call any time these
-- tables change; it's a no-op if the popup hasn't been created yet.
function sepgp:UpdateBidPopupList()
  local f = sepgp_bid_popup
  if not f then return end

  -- One entry per bidder: {name, pr, spec}. Each value gets its own cell.
  -- Grouped by priority (MS, FLEX, OS, then TM); inside each group the
  -- bidders are listed in winning order: highest PR first, with the same
  -- Minimum EP rule the award uses (sepgp.bidSort). Sorted on a copy so the
  -- live bid lists keep their order. TM has no PR and keeps its order.
  local rows = {}
  local function addRows(src, spec, hasPR)
    local list = {}
    for i = 1, table.getn(src) do table.insert(list, src[i]) end
    if hasPR then table.sort(list, sepgp.bidSort) end
    for i = 1, table.getn(list) do
      local entry = list[i]
      local name, class = entry[1], entry[2]
      local coloredName = C:Colorize(BC:GetHexColor(class), name)
      local prText = ""
      if hasPR then
        prText = string.format("PR %.2f", entry[5] or 0)
      end
      table.insert(rows, {coloredName, prText, "|cffFFCC00" .. spec .. "|r"})
    end
  end
  addRows(sepgp.bids_main or {}, "MS", true)
  addRows(sepgp.bids_flex or {}, "FLEX", true)
  addRows(sepgp.bids_off or {}, "OS", true)
  addRows(sepgp.bids_tm or {}, "TM", false)

  -- Column widths (cells are centered inside their column). Total = 240.
  -- Must be EQUAL widths -- unequal columns (previously 110/80/50, then
  -- 100/80/60) keep the whole block off-center even though each cell's
  -- own text is centered inside it, because the column separators end up
  -- unevenly spaced around the window's true center line.
  local COL_NAME_W, COL_PR_W, COL_SPEC_W = 80, 80, 80

  local rowCount = table.getn(rows)
  for i = 1, rowCount do
    local row = f.listRows[i]
    if not row then
      row = CreateFrame("Frame", nil, f)
      row:SetWidth(COL_NAME_W + COL_PR_W + COL_SPEC_W)
      row:SetHeight(12)
      local function makeCell(xoff, width)
        local cell = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cell:SetWidth(width)
        cell:SetHeight(12)
        cell:SetJustifyH("CENTER")
        cell:SetPoint("LEFT", row, "LEFT", xoff, 0)
        return cell
      end
      row.nameCell = makeCell(0, COL_NAME_W)
      row.prCell = makeCell(COL_NAME_W, COL_PR_W)
      row.specCell = makeCell(COL_NAME_W + COL_PR_W, COL_SPEC_W)

      -- Thin vertical separators between the Name/PR and PR/Spec columns,
      -- same dark gray as the header divider.
      local function makeColSep(xoff)
        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetWidth(1)
        sep:SetHeight(12)
        sep:SetPoint("LEFT", row, "LEFT", xoff, 0)
        sep:SetTexture(0.15, 0.15, 0.15, 1)
        return sep
      end
      row.colSep1 = makeColSep(COL_NAME_W)
      row.colSep2 = makeColSep(COL_NAME_W + COL_PR_W)

      f.listRows[i] = row
    end
    row.nameCell:SetText(rows[i][1])
    row.prCell:SetText(rows[i][2])
    row.specCell:SetText(rows[i][3])
  end
  f.listRowCount = rowCount

  self:LayoutBidPopup()
end

function sepgp:ShowBidPopup(itemLink, itemName, gpCost, mlName)
  local f = self:CreateBidPopup()
  sepgp_bid_popup_ml = mlName
  f.itemLink = itemLink

  -- Set item text
  if itemName and itemName ~= "" then
    f.itemBtn.text:SetText(itemName)
  else
    f.itemBtn.text:SetText("|cffFF00FFUnknown Item|r")
  end

  -- Set GP cost
  if gpCost and gpCost ~= "" and gpCost ~= "?" then
    f.gpText:SetText("GP Cost: |cff50CD32" .. tostring(gpCost) .. "|r")
  else
    f.gpText:SetText("")
  end

  -- Reset status
  f.statusText:SetText("Whisper " .. (mlName or "ML") .. " or click a button")
  f.currentBid = nil

  -- A new item: re-show the button bar (in case it was collapsed for the
  -- previous item) and rebuild the who-bid-what list from scratch.
  f.buttonBar:Show()
  self:UpdateBidPopupList()

  f:Show()
end

-- /bowepgp bid: bring the bid window back. The master looter just re-shows
-- it; everyone else asks the master looter to send it again.
function sepgp:RequestBidPopup()
  if GetNumRaidMembers() == 0 then
    self:defaultPrint("You must be in a raid to get the bid window.")
    return
  end
  if (IsRaidLeader() or self:lootMaster()) and sepgp._runningBid and self.bid_item and self.bid_item.link then
    self:ShowBidPopup(self.bid_item.linkFull, self.bid_item.name, self.bid_item.price or "?", self._playerName)
    return
  end
  self:addonMessage("BID;REQ;0", "RAID")
  self:defaultPrint("Asked the master looter for the bid window (nothing appears if no bid is open).")
end

function sepgp:HideBidPopup()
  if self.StopBidTimer then self:StopBidTimer() end
  if sepgp_bid_popup and sepgp_bid_popup:IsShown() then
    sepgp_bid_popup:Hide()
  end
  sepgp_bid_popup_ml = nil
end
