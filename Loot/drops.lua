-- drops.lua
-- What a boss dropped, announced to the raid.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local function admin() return sepgp._isAdmin() end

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
