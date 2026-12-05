-- Installer and updater: wget run https://raw.githubusercontent.com/osp54/cc-scripts/main/install.lua [script...]
-- With no script named: updates what is installed, or installs the default for this device.
local URL = "https://raw.githubusercontent.com/osp54/cc-scripts/main/"
local SCRIPTS = { -- the last file is the program itself: if it exists, the script is installed
  miner = { title = "mining turtle", "miner/ntmnet.lua", "miner/ntmmine.lua" },
  remote = { title = "remote for mining turtles", "miner/ntmnet.lua", "miner/ntmpocket.lua" },
  power = { title = "HBM power grid on a monitor", startup = true, "power/ntmpower.lua" },
  sorter = { title = "Ore sorter for three HBM crystallizers", startup = true, "sorter/ntmsort.lua" },
  farm = { title = "Harvest hemp and sugar cane", startup = true, "farm/ntmfarm.lua" },
}
local ORDER = { "miner", "remote", "power", "sorter", "farm" }

local function target(path) return "/" .. path:match("[^/]+$") end
local function main(s) return target(s[#s]) end
local function has(name) return fs.exists(main(SCRIPTS[name])) end

local chosen, named = {}, { ... }
for _, n in ipairs(named) do
  if not SCRIPTS[n] then error("Unknown script: " .. n .. ". Available: " .. table.concat(ORDER, ", "), 0) end
end
for _, n in ipairs(ORDER) do
  local want = has(n)
  for _, m in ipairs(named) do want = want or m == n end
  if want then chosen[#chosen + 1] = n end
end
if #chosen == 0 then
  if turtle then chosen = { "miner" }
  elseif pocket then chosen = { "remote" }
  else
    local menu = { "power", "remote", "sorter" }
    for i, n in ipairs(menu) do print(i .. ") " .. n .. " - " .. SCRIPTS[n].title) end
    write("Install number: ")
    local n = menu[tonumber(read())]
    if not n then error("Nothing installed", 0) end
    chosen = { n }
  end
end

-- everything is downloaded before anything is written: a failed download cannot mix versions
local fresh, files = {}, {}
for _, n in ipairs(chosen) do
  fresh[n] = not has(n)
  for _, path in ipairs(SCRIPTS[n]) do
    if not files[path] then
      local r, err = http.get(URL .. path .. "?t=" .. os.epoch("utc"))
      if not r then error("Download failed: " .. path .. ": " .. tostring(err), 0) end
      files[path] = r.readAll(); r.close()
    end
  end
end
local function save(path, body)
  local h, err = fs.open(path, "w")
  if not h then error("Cannot write " .. path .. ": " .. tostring(err), 0) end
  h.write(body); h.close()
end
for path, body in pairs(files) do save(target(path), body); print("ok  " .. target(path)) end
save("/ntmupdate.lua", ('shell.run("wget", "run", %q, ...)'):format(URL .. "install.lua"))

for _, n in ipairs(chosen) do
  local s = SCRIPTS[n]
  if s.startup and fresh[n] then
    save("/startup/" .. main(s):sub(2), ('shell.run(%q)'):format(main(s)))
  end
  if n == "miner" then
    -- a label keeps the program, fuel and key when the turtle is broken and picked up
    if not os.getComputerLabel() then os.setComputerLabel("Miner-" .. os.getComputerID()) end
    if not fs.exists("/.ntmkey") then
      write("Remote key from the pocket (Enter = none): ")
      local k = read()
      if k ~= "" then shell.run("/ntmmine.lua", "key", k) end
    end
    print("Start: ntmmine <depth> <length> [lanes]")
    print("   or: ntmmine   (wait for the remote)")
  elseif n == "remote" then
    if pocket and not os.getComputerLabel() then os.setComputerLabel("Remote-" .. os.getComputerID()) end
    shell.run("/ntmpocket.lua", "key")
    print("Start the remote: ntmpocket")
  elseif n == "power" then
    print("Start: ntmpower (runs by itself after a reboot)")
  elseif n == "sorter" then
    print("Configure chests: ntmsort setup")
  else
    print("Set up at the dock: ntmfarm setup <width> <hemp rows> <cane rows> [seconds]")
  end
end
print("Update later: ntmupdate")
