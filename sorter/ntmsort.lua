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

local totals = { peroxide = 0, sulfuric = 0, nitric = 0 }
local function sort()
  local input = peripheral.wrap(config.input)
  if not input or not input.list or not input.pushItems then error("Input chest is offline.", 0) end
  local pending, states, other, moved = {}, {}, 0, 0
  for role in pairs(totals) do
    pending[role] = 0
    states[role] = peripheral.hasType(config[role], "inventory") and "IDLE" or "OFF"
  end
  for slot in pairs(input.list()) do
    local item = input.getItemDetail(slot)
    local route = item and routeFor(item)
    if route then
      local sent = 0
      if states[route] ~= "OFF" then
        local ok, count = pcall(input.pushItems, config[route], slot)
        if ok then
          sent = count
          totals[route] = totals[route] + sent
          moved = moved + sent
          if sent < item.count then states[route] = "JAM"
          elseif states[route] == "IDLE" then states[route] = "OK" end
        else
          states[route] = peripheral.hasType(config[route], "inventory") and "RETRY" or "OFF"
        end
      end
      pending[route] = pending[route] + item.count - sent
    elseif item then
      other = other + item.count
    end
  end
  return { moved = moved, pending = pending, states = states, other = other }
end

local monitorSides = { "top", "bottom", "left", "right", "front", "back" }
local captions = { peroxide = "PEROX", sulfuric = "SULF", nitric = "NITRIC" }
local function compact(n)
  if n >= 1000000 then return ("%.1fM"):format(n / 1000000) end
  if n >= 10000 then return ("%.1fk"):format(n / 1000) end
  return tostring(n)
end

local function drawMonitor(result)
  local monitor
  for _, side in ipairs(monitorSides) do
    if peripheral.hasType(side, "monitor") then monitor = peripheral.wrap(side); break end
  end
  if not monitor then return end
  if monitor.getTextScale() ~= 0.5 then monitor.setTextScale(0.5) end
  local width, height = monitor.getSize()
  local lines = { "NTM ORE SORT" }
  for i = 2, #roles do
    local role = roles[i]
    lines[#lines + 1] = captions[role] .. " " .. (result and result.states[role] or "--")
    local queued = result and compact(result.pending[role]) or "?"
    lines[#lines + 1] = "Q" .. queued .. " >" .. compact(totals[role])
  end
  lines[#lines + 1] = result and "OTHER " .. compact(result.other) or "INPUT OFF"
  for i = 1, height do
    local line = (lines[i] or ""):sub(1, width)
    monitor.setCursorPos(1, i)
    monitor.write(line .. (" "):rep(width - #line))
  end
end

local total, lastError = 0
while true do
  local ok, result = pcall(sort)
  if ok then
    if lastError then print("Input reconnected.") end
    lastError = nil
    if result.moved > 0 then
      total = total + result.moved
      print("Sorted: " .. total)
    end
  elseif result ~= lastError then
    lastError = result
    print(result)
  end
  pcall(drawMonitor, ok and result or nil)
  sleep(2)
end
