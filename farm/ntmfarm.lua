if not turtle then error("Run ntmfarm on a turtle.", 0) end

local configPath = "/.ntmfarm.json"
local hempTop, hempItem, cane = "hbm:plant_tall_weed", "hbm:plant_flower_weed", "minecraft:sugar_cane"
local crops = { [hempItem] = true, [cane] = true }
local fuel = { ["minecraft:coal"] = true, ["minecraft:charcoal"] = true, ["minecraft:coal_block"] = true }
local function below()
  local ok, block = turtle.inspectDown()
  return ok and block or nil
end
local function atDock()
  local block = below()
  return block and block.name == "minecraft:barrel"
end
local function valid(n, min, max)
  return type(n) == "number" and n % 1 == 0 and n >= min and n <= max
end
local function check(config)
  if type(config) ~= "table" or not valid(config.width, 1, 64)
      or not valid(config.hemp, 0, 64) or not valid(config.cane, 0, 64)
      or config.hemp + config.cane < 1 or config.hemp + config.cane > 64
      or not valid(config.pause, 5, 3600) then
    error("Usage: ntmfarm setup <width 1-64> <hemp rows> <cane rows> [pause 5-3600]", 0)
  end
end

local command, width, hempRows, caneRows, delay = ...
if command == "setup" then
  if not atDock() then error("Put the turtle directly above its barrel.", 0) end
  local config = { width = tonumber(width), hemp = tonumber(hempRows), cane = tonumber(caneRows),
    pause = tonumber(delay or "120") }
  check(config)
  local file = assert(fs.open(configPath, "w"))
  file.write(textutils.serializeJSON(config))
  file.close()
  print("Saved. Face the field and run ntmfarm once to test.")
  return
end
if command and command ~= "once" then error("Usage: ntmfarm [once | setup ...]", 0) end

local file = fs.open(configPath, "r")
if not file then print("Run ntmfarm setup at the barrel first."); return end
local config = textutils.unserializeJSON(file.readAll())
file.close()
check(config)
if not atDock() then error("Return the turtle to the barrel and face it into the field.", 0) end

local rows = config.hemp + config.cane
local fuelForTrip = config.width * rows + 2 * config.width * config.hemp + rows + config.width - 1
local x, z, y, heading = 0, 0, 0, 0
-- Directions are relative to the turtle's starting heading. The field widens to its left.
local function face(direction)
  while heading ~= direction do
    assert(turtle.turnRight())
    heading = (heading + 1) % 4
  end
end
local function step(direction)
  face(direction)
  local ok, reason = turtle.forward()
  if not ok then error("Path blocked: " .. tostring(reason), 0) end
  if direction == 0 then z = z + 1
  elseif direction == 2 then z = z - 1
  else x = x + (direction == 3 and 1 or -1) end
end
local function climb()
  local ok, reason = turtle.up()
  if not ok then error("Cannot climb: " .. tostring(reason), 0) end
  y = y + 1
end
local function goHome()
  while y < 0 do climb() end
  while x > 0 do step(1) end
  while z > 0 do step(2) end
  face(0)
end
local function unload()
  assert(atDock(), "Dock barrel is missing.")
  local empty = true
  for slot = 1, 16 do
    local item = turtle.getItemDetail(slot)
    if item and crops[item.name] then
      turtle.select(slot)
      turtle.dropDown()
      if turtle.getItemCount(slot) > 0 then empty = false end
    end
  end
  return empty
end
local function enoughFuel()
  local level = turtle.getFuelLevel()
  if level == "unlimited" then return true end
  for slot = 1, 16 do
    if turtle.getFuelLevel() >= fuelForTrip then return true end
    local item = turtle.getItemDetail(slot)
    if item and fuel[item.name] then
      turtle.select(slot)
      while turtle.getFuelLevel() < fuelForTrip and turtle.refuel(1) do end
    end
  end
  return turtle.getFuelLevel() >= fuelForTrip
end
local function harvest(block, output)
  for slot = 1, 16 do
    local item = turtle.getItemDetail(slot)
    if not item or (item.name == output and turtle.getItemSpace(slot) > 0) then
      turtle.select(slot)
      local ok, reason = turtle.digDown()
      if not ok then error("Cannot harvest " .. block.name .. ": " .. tostring(reason), 0) end
      return true
    end
  end
  return false
end
local function field()
  for row = 1, rows do
    step(0)
    for column = 1, config.width do
      local level = below()
      if row <= config.hemp then
        if not level and turtle.down() then
          y = y - 1
          local top = below()
          if top and top.name == hempTop and top.state and top.state.half == "upper"
              and not harvest(top, hempItem) then return false end
          climb()
        end
      elseif level and level.name == cane then
        -- The flight layer is three blocks above the planted base.
        if not harvest(level, cane) then return false end
      end
      if column < config.width then step(row % 2 == 1 and 3 or 1) end
    end
  end
  return true
end

while true do
  if not unload() then
    print("Barrel backed up. Check the ME Import Bus.")
  elseif not enoughFuel() then
    print("Add coal or charcoal. Trip needs " .. fuelForTrip .. " fuel.")
  else
    local ok, problem = pcall(field)
    if not ok and problem == "Terminated" then error(problem, 0) end
    goHome()
    unload()
    if not ok then error(problem, 0) end
    print(problem and "Harvest pass finished." or "Turtle inventory full. Returned to dock.")
  end
  if command == "once" then return end
  sleep(config.pause)
end
