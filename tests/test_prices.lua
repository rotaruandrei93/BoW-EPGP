-- The GP price list.
dofile((arg[1] or ".") .. "/tests/lib.lua")

test("no item ID is listed twice (only the last entry would count)", function()
  local seen, dupes = {}, {}
  for line in io.lines((arg[1] or ".") .. "/Loot/prices.lua") do
    local _, _, id = string.find(line, "^%s*%[(%d+)%]%s*=")
    if id then
      if seen[id] then table.insert(dupes, id) end
      seen[id] = true
    end
  end
  eq(table.concat(dupes, ","), "", "duplicate IDs")
end)

test("Legguards of the Fallen Crusader and Elementium Reinforced Bulwark both have a price", function()
  eq(sepgp_prices:GetPrice("item:19402:0:0:0", "T3"), 14, "Legguards")
  eq(sepgp_prices:GetPrice("item:19349:0:0:0", "T3"), 14, "Bulwark")
end)

test("progress scaling applies to T3.5 items like T3 items", function()
  eq(sepgp_prices:GetPrice("item:55084:0:0:0", "T3"), 38, "at T3")
  eq(sepgp_prices:GetPrice("item:55084:0:0:0", "T2"), 76, "at T2: x2 like T3")
end)

test("unknown items have no price", function()
  eq(sepgp_prices:GetPrice("item:1:0:0:0", "T3"), nil)
end)

runTests()
