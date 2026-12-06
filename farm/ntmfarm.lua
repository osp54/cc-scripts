if not turtle then error("Run ntmfarm on a turtle.", 0) end

local configPath, statePath = "/.ntmfarm.json", "/.ntmfarm.pos"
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
  for _, path in ipairs({ statePath, statePath .. ".tmp" }) do if fs.exists(path) then fs.delete(path) end end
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

local rows = config.hemp + config.cane
local fuelForTrip = config.width * rows + rows + config.width - 1
local x, z, heading = 0, 0, 0
-- The position survives chunk unloads: the computer reboots and startup runs ntmfarm again.
local function save(fuel, direction)
  local file = assert(fs.open(statePath .. ".tmp", "w"))
  file.write(textutils.serializeJSON({ x = x, z = z, heading = heading, fuel = fuel, dir = direction }))
  file.close()
  if fs.exists(statePath) then fs.delete(statePath) end
  fs.move(statePath .. ".tmp", statePath)
end
local function load()
  for _, path in ipairs({ statePath, statePath .. ".tmp" }) do
    local file = fs.open(path, "r")
    if file then
      local state = textutils.unserializeJSON(file.readAll())
      file.close()
      if type(state) == "table" then return state end
    end
  end
end
-- Directions are relative to the turtle's starting heading. The field widens to its left.
local function face(direction)
  while heading ~= direction do
    assert(turtle.turnRight())
    -- shortcut: an unload between the turn and this save leaves the heading off by one; add GPS if it happens.
    heading = (heading + 1) % 4
    save()
  end
end
local function moved(direction)
  if direction == 0 then z = z + 1
  elseif direction == 2 then z = z - 1
  else x = x + (direction == 3 and 1 or -1) end
end
local harvest
local function step(direction)
  face(direction)
  save(turtle.getFuelLevel(), direction)
  local ok, reason = turtle.forward()
  if not ok then
    -- Fully grown cane reaches the flight layer: cut it and go on.
    local found, block = turtle.inspect()
    -- shortcut: with a full inventory this errors out away from the dock; move it back by hand.
    if found and block.name == cane and harvest(turtle.dig, cane) then ok, reason = turtle.forward() end
  end
  if not ok then error("Path blocked: " .. tostring(reason), 0) end
  moved(direction)
  save()
end
local function goHome()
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
local function isPickaxe(item) return item ~= nil and item.name:find("pickaxe") ~= nil end
local function pickaxe()
  if isPickaxe(turtle.getEquippedLeft()) or isPickaxe(turtle.getEquippedRight()) then return true end
  for slot = 1, 16 do
    if isPickaxe(turtle.getItemDetail(slot)) then
      turtle.select(slot)
      -- Prefer a free side so a modem on the other one stays put.
      local equip = turtle.getEquippedRight() and turtle.equipLeft or turtle.equipRight
      local ok, reason = equip()
      if ok then return true end
      print("Cannot equip the pickaxe: " .. tostring(reason))
    end
  end
  return false
end
function harvest(dig, output)
  for slot = 1, 16 do
    local item = turtle.getItemDetail(slot)
    if not item or (item.name == output and turtle.getItemSpace(slot) > 0) then
      turtle.select(slot)
      local ok, reason = dig()
      if not ok then error("Cannot harvest " .. output .. ": " .. tostring(reason), 0) end
      return true
    end
  end
  return false
end
local function field()
  for row = 1, rows do
    step(0)
    for column = 1, config.width do
      -- The flight layer is two blocks above the planted base: tall hemp tops and cane middles are right below.
      local block = below()
      if block and (block.name == cane or block.name == hempTop and block.state and block.state.half == "upper")
          and not harvest(turtle.digDown, block.name == cane and cane or hempItem) then return false end
      if column < config.width then step(row % 2 == 1 and 3 or 1) end
    end
  end
  return true
end

local state = load()
if state then
  x, z, heading = state.x, state.z, state.heading
  local fuel = turtle.getFuelLevel()
  -- The last move finished before the unload if it spent fuel.
  if state.dir and type(state.fuel) == "number" and type(fuel) == "number" and fuel < state.fuel then moved(state.dir) end
end
if atDock() and (x ~= 0 or z ~= 0) then x, z, heading = 0, 0, 0 end -- carried back by hand
if not atDock() then
  if not state then error("Return the turtle to the barrel and face it into the field.", 0) end
  print("Resuming: flying back to the dock.")
  pickaxe() -- grown cane may block the way home
  goHome()
  if not atDock() then error("Dock barrel is missing.", 0) end
end
face(0)

while true do
  if not unload() then
    print("Barrel backed up. Check the ME Import Bus.")
  elseif not pickaxe() then
    print("Put a diamond pickaxe into the turtle.")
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
