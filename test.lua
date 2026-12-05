-- Installer self-check outside Minecraft, run from the repository root: lua5.4 test.lua
local function run(device, disk, typed, ...)
  local out, ran = {}, {}
  local env = setmetatable({
    turtle = device == "turtle" and {} or nil, pocket = device == "pocket" and {} or nil,
    print = function(s) out[#out + 1] = s end, write = function() end, read = function() return typed end,
    shell = { run = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end },
    os = { epoch = function() return 1 end, getComputerID = function() return 7 end,
      getComputerLabel = function() return "L" end, setComputerLabel = function() end },
    fs = { exists = function(p) return disk[p] ~= nil end,
      open = function(p) return { write = function(s) disk[p] = s end, close = function() end } end },
    http = { get = function(u)
      local f = io.open((u:match("/main/(.-)%?")), "r"); if not f or disk.offline == u:match("[^/]+%?"):sub(1, -2) then return nil, "404" end
      return { readAll = function() return f:read("a") end, close = function() f:close() end }
    end },
  }, { __index = _G })
  local ok, err = pcall(assert(loadfile("install.lua", "t", env)), ...)
  return ok, err, ran
end
local d = {}
assert(run("turtle", d, "")); assert(d["/ntmmine.lua"] and d["/ntmnet.lua"] and not d["/ntmpower.lua"])
d = {}
assert(run("pocket", d)); assert(d["/ntmpocket.lua"] and not d["/ntmmine.lua"])
d = {}
assert(run("computer", d, "1")); assert(d["/ntmpower.lua"] and d["/startup/ntmpower.lua"] and not d["/ntmpocket.lua"])
assert(d["/ntmupdate.lua"]:find("install.lua", 1, true) and load(d["/ntmupdate.lua"]))
d["/startup/ntmpower.lua"] = nil; assert(run("computer", d)) -- an update does not bring back a removed autostart
assert(not d["/startup/ntmpower.lua"])
assert(run("computer", d, nil, "remote")); assert(d["/ntmpocket.lua"]) -- add a second script
d = {}
assert(run("computer", d, "3")); assert(d["/ntmsort.lua"] and d["/startup/ntmsort.lua"])
assert(run("computer", d, nil, "sorter")); assert(d["/ntmsort.lua"])
d = {}
assert(run("turtle", d, nil, "farm"))
assert(d["/ntmfarm.lua"] and d["/startup/ntmfarm.lua"] and not d["/ntmmine.lua"])
-- devices installed before the scripts were split into folders
d = { ["/ntmmine.lua"] = "old", ["/ntmnet.lua"] = "old", ["/.ntmkey"] = "k" }
assert(run("turtle", d)); assert(d["/ntmmine.lua"] ~= "old" and d["/.ntmkey"] == "k")
d = { ["/ntmpocket.lua"] = "old", ["/ntmnet.lua"] = "old" }
assert(run("computer", d)); assert(d["/ntmpocket.lua"] ~= "old" and not d["/ntmpower.lua"])
-- a failed download writes nothing; bad names are refused
d = { ["/ntmmine.lua"] = "old", ["/ntmnet.lua"] = "old", offline = "ntmmine.lua" }
assert(not run("turtle", d)); assert(d["/ntmnet.lua"] == "old" and not d["/ntmupdate.lua"])
assert(not run("computer", {}, nil, "nope")); assert(not run("computer", {}, "9"))
print("installer ok")
