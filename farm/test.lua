-- Run from this folder: lua5.4 test.lua
local config, x, z, y, dir, slot, fuel = nil, 0, 0, 0, 0, 1, 0
local world, bag, delivered = {}, {}, {}
local flower, tall, cane = "hbm:plant_flower_weed", "hbm:plant_tall_weed", "minecraft:sugar_cane"
local function key(px, py, pz) return px .. "," .. py .. "," .. pz end
local function put(px, py, pz, name, half)
  world[key(px, py, pz)] = { name = name, state = { half = half } }
end
local function move(px, py, pz)
  if world[key(px, py, pz)] then return false, "solid block" end
  assert(fuel > 0)
  x, y, z, fuel = px, py, pz, fuel - 1
  return true
end
local full, killAfter = false, nil
local equipped = { name = "minecraft:diamond_pickaxe" }
local turtle = {
  getEquippedLeft = function() return nil end,
  getEquippedRight = function() return equipped end,
  equipRight = function() equipped, bag[slot] = bag[slot], equipped; return true end,
  inspectDown = function()
    local block = world[key(x, y - 1, z)]
    return block ~= nil, block
  end,
  forward = function()
    local dx, dz = ({ 0, -1, 0, 1 })[dir + 1], ({ 1, 0, -1, 0 })[dir + 1]
    local ok, reason = move(x + dx, y, z + dz)
    -- Simulates a chunk unload right after a finished move: the Lua VM dies before the script saves.
    if ok and killAfter then killAfter = killAfter - 1; if killAfter == 0 then coroutine.yield("unloaded") end end
    return ok, reason
  end,
  turnRight = function() dir = (dir + 1) % 4; return true end,
  inspect = function()
    local block = world[key(x + ({ 0, -1, 0, 1 })[dir + 1], y, z + ({ 1, 0, -1, 0 })[dir + 1])]
    return block ~= nil, block
  end,
  dig = function()
    local pos = key(x + ({ 0, -1, 0, 1 })[dir + 1], y, z + ({ 1, 0, -1, 0 })[dir + 1])
    assert(world[pos].name == cane)
    world[pos] = nil
    bag[slot] = { name = cane, count = 1 + (bag[slot] and bag[slot].count or 0) }
    return true
  end,
  select = function(i) slot = i end,
  getItemDetail = function(i) return bag[i] end,
  getItemCount = function(i) return bag[i] and bag[i].count or 0 end,
  getItemSpace = function(i) return 64 - (bag[i] and bag[i].count or 0) end,
  getFuelLevel = function() return fuel end,
  refuel = function()
    assert(bag[slot] and bag[slot].name == "minecraft:coal")
    bag[slot] = nil
    fuel = fuel + 80
    return true
  end,
  digDown = function()
    local pos = key(x, y - 1, z)
    local block = assert(world[pos])
    local item
    if block.name == tall then
      assert(y == 0 and block.state.half == "upper")
      put(x, y - 2, z, flower)
      item = flower
    else
      assert(y == 0 and block.name == cane)
      item = cane
    end
    world[pos] = nil
    bag[slot] = { name = item, count = 1 + (bag[slot] and bag[slot].count or 0) }
    return true
  end,
  dropDown = function()
    assert(x == 0 and z == 0 and y == 0 and dir == 0)
    if full then return false end
    local item = bag[slot]
    delivered[item.name] = (delivered[item.name] or 0) + item.count
    bag[slot] = nil
    return true
  end,
}
local files = {}
local env = setmetatable({
  turtle = turtle,
  fs = {
    open = function(path, mode)
      if mode == "r" and files[path] == nil then return nil end
      return { write = function(v) files[path] = v end, readAll = function() return files[path] end, close = function() end }
    end,
    exists = function(path) return files[path] ~= nil end,
    delete = function(path) files[path] = nil end,
    move = function(from, to) files[to], files[from] = files[from], nil end,
  },
  textutils = { serializeJSON = function(v) return v end, unserializeJSON = function(v) return v end },
  print = function() end,
}, { __index = _G })
local run = assert(loadfile("ntmfarm.lua", "t", env))
assert(not pcall(run, "setup", "2", "1", "1"))
put(0, -1, 0, "minecraft:barrel")
run("setup", "2", "1", "1")
bag[16] = { name = "minecraft:coal", count = 1 }
put(0, -2, 1, tall, "lower")
put(0, -1, 1, tall, "upper")
put(1, -2, 1, flower)
put(0, -2, 2, cane)
put(0, -1, 2, cane)
put(0, 0, 2, cane)
put(1, -2, 2, cane)
put(1, -1, 2, cane)
run("once")
assert(x == 0 and z == 0 and y == 0 and dir == 0)
assert(delivered[flower] == 1 and delivered[cane] == 3)
assert(world[key(0, -2, 1)].name == flower and not world[key(0, -1, 1)])
assert(world[key(0, -2, 2)].name == cane and not world[key(0, -1, 2)] and not world[key(0, 0, 2)])
assert(world[key(1, -2, 2)].name == cane and not world[key(1, -1, 2)] and world[key(1, -2, 1)].name == flower)

full = true
bag[1] = { name = cane, count = 64 }
local before = fuel
run("once")
assert(fuel == before and bag[1].count == 64)
full = false
put(1, 0, 1, "minecraft:stone")
local ok, errorMessage = pcall(run, "once")
assert(not ok and errorMessage:find("Path blocked", 1, true))
assert(x == 0 and y == 0 and z == 0 and dir == 0)
world[key(1, 0, 1)] = nil

-- Unloaded mid-pass right after a move: the reboot flies home first.
for _, kill in ipairs({ 2, 3 }) do
  bag[15] = { name = "minecraft:coal", count = 1 }
  killAfter = kill
  local co = coroutine.create(run)
  assert(select(2, coroutine.resume(co, "once")) == "unloaded")
  assert(x ~= 0 or z ~= 0)
  killAfter = nil
  run("once")
  assert(x == 0 and y == 0 and z == 0 and dir == 0)
end
-- Carried back to the dock by hand: the stale position is ignored.
files["/.ntmfarm.pos"].x = 1
run("once")
assert(x == 0 and z == 0 and dir == 0)
-- A pickaxe left in the inventory gets equipped before the pass.
bag[14], equipped = equipped, nil
run("once")
assert(equipped.name == "minecraft:diamond_pickaxe" and not bag[14])
print("farm ok")
