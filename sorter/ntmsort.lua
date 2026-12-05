local configPath = "/.ntmsort.json"
local roles = { "input", "peroxide", "sulfuric", "nitric" }

-- Ore blocks and raw items have separate recipes in HBM and NTM Space.
local routes = {
  peroxide = {
    ores = "aluminium beryllium certus_quartz cinnabar coal copper diamond fluorite gold iron lapis lead niter red_phosphorus redstone sulfur",
    raw_materials = "aluminium beryllium copper gold iron lead",
  },
  sulfuric = {
    ores = "cobalt lithium niobium plutonium rare schrabidium thorium titanium tungsten uranium",
    raw_materials = "cobalt lithium niobium plutonium schrabidium thorium titanium tungsten uranium",
  },
  nitric = { ores = "zinc", raw_materials = "zinc" },
}
local tags = { ["ntmspace:ores/ore_mineral"] = "peroxide" }
for route, groups in pairs(routes) do
  for group, names in pairs(groups) do
    for name in names:gmatch("%S+") do tags["c:" .. group .. "/" .. name] = route end
  end
end
local items = {
  ["hbm:ore_nether_fire"] = "peroxide",
  ["hbm:ore_tikite"] = "sulfuric",
  ["ntmspace:nickel_salts"] = "nitric",
}

local function routeFor(item)
  if items[item.name] then return items[item.name] end
  local route
  for tag in pairs(item.tags or {}) do
    local match = tags[tag]
    if match then
      if route and route ~= match then return nil end
      route = match
    end
  end
  return route
end

local function setup()
  local available = {}
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "inventory") then available[#available + 1] = name end
  end
  if #available < #roles then error("Connect four wired inventory modems first.", 0) end
  table.sort(available)
  local config = {}
  for _, role in ipairs(roles) do
    print("Choose the " .. role .. " chest")
    for i, name in ipairs(available) do print(i .. ") " .. name) end
    local index
    repeat
      write("Number: ")
      index = tonumber(read())
    until available[index]
    config[role] = table.remove(available, index)
  end
  local file = assert(fs.open(configPath, "w"))
  file.write(textutils.serializeJSON(config))
  file.close()
  print("Saved. Start with ntmsort. It also runs on reboot.")
end

local command = ...
if command == "setup" then setup(); return end
if command then error("Usage: ntmsort [setup]", 0) end
local file = fs.open(configPath, "r")
if not file then print("Connect the chests and run ntmsort setup."); return end
local config = textutils.unserializeJSON(file.readAll())
file.close()
local used = {}
for _, role in ipairs(roles) do
  local name = type(config) == "table" and config[role]
  if type(name) ~= "string" or name == "" or used[name] then
    error("Invalid chest configuration. Run ntmsort setup.", 0)
  end
  used[name] = true
  print(role .. " = " .. name)
end

local function sort()
  local input = peripheral.wrap(config.input)
  if not input or not input.list or not input.pushItems then error("Input chest is offline.", 0) end
  local moved = 0
  for slot in pairs(input.list()) do
    local item = input.getItemDetail(slot)
    local route = item and routeFor(item)
    if route and peripheral.hasType(config[route], "inventory") then
      -- Continue with other slots if this buffer is full or disconnects during a transfer.
      local ok, count = pcall(input.pushItems, config[route], slot)
      if ok then moved = moved + count end
    end
  end
  return moved
end

local total, lastError = 0
while true do
  local ok, result = pcall(sort)
  if ok then
    if lastError then print("Input reconnected.") end
    lastError = nil
    if result > 0 then
      total = total + result
      print("Sorted: " .. total)
    end
  elseif result ~= lastError then
    lastError = result
    print(result)
  end
  sleep(2)
end
