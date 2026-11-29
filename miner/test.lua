-- Self-check outside Minecraft: lua5.4 test.lua  (mock world; plain pickaxe and HBM vein-miner pickaxe)
package.path = "./?.lua;" .. package.path
if not bit32 then
  local M = 0xffffffff
  bit32 = { bnot = function(a) return ~a & M end, rshift = function(a, n) return (a & M) >> n end,
    rrotate = function(a, n) a = a & M; return ((a >> n) | (a << (32 - n))) & M end }
  function bit32.band(a, b) return a & b & M end
  function bit32.bxor(a, ...) for _, b in ipairs({ ... }) do a = a ~ b end return a & M end
end
local function ser(v)
  if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v) or tostring(v) end
  local t = {}
  for k, x in pairs(v) do t[#t + 1] = "[" .. ser(k) .. "]=" .. ser(x) end
  return "{" .. table.concat(t, ",") .. "}"
end
textutils = { serialize = ser, unserialize = function(s) local f = load("return " .. s); return f and f() end }
local files, out = {}, {}
fs = { exists = function(p) return files[p] ~= nil end, delete = function(p) files[p] = nil end,
  move = function(a, b) files[b], files[a] = files[a], nil end,
  open = function(p, m) return { readAll = function() return files[p] end, close = function() end,
    write = function(s) files[p] = (m == "w" and s) or files[p] .. s end } end }
local now = 1e12
os.epoch = function() now = now + 1; return now end
os.getComputerID, os.getComputerLabel = function() return 7 end, function() return "T" end
shell = { getRunningProgram = function() return "ntmmine.lua" end }
sleep = function() end
local realprint = print
print = function(...) out[#out + 1] = table.concat({ ... }, " ") end

local function run(hbm, ...)
  local W, X, Y, Z, H, inv, chest, junk, dug = {}, 0, 0, 0, 0, {}, {}, {}, {}
  local DX, DZ = { [0] = 0, 1, 0, -1 }, { [0] = 1, 0, -1, 0 }
  local function k(x, y, z) return x .. "," .. y .. "," .. z end
  local function get(x, y, z)
    local n = W[k(x, y, z)]
    if n == nil then return y < 0 and "minecraft:stone" or nil end
    return n or nil
  end
  W["0,0,-1"], W["0,-6,20"], W["3,-6,8"] = "minecraft:chest", "minecraft:chest", "hbm:ore_oil"
  for _, p in ipairs({ { 4, -6, 5 }, { 4, -6, 6 }, { 4, -5, 6 } }) do W[k(table.unpack(p))] = "hbm:ore_lignite" end
  for _, p in ipairs({ { -3, -4, 10 }, { -3, -4, 11 }, { -3, -3, 11 } }) do W[k(table.unpack(p))] = "minecraft:copper_ore" end
  W["0,-6,12"], W["0,-6,13"] = "hbm:ore_lignite", "hbm:ore_lignite" -- on the way
  local function add(n)
    for i = 1, 14 do if inv[i] and inv[i].name == n and inv[i].count < 64 then inv[i].count = inv[i].count + 1; return end end
    for i = 1, 14 do if not inv[i] then inv[i] = { name = n, count = 1 }; return end end
    error("items lost: " .. n)
  end
  local sel, fuel = 1, 20000
  local function front(d)
    if d == "u" then return X, Y + 1, Z elseif d == "d" then return X, Y - 1, Z end
    return X + DX[H], Y, Z + DZ[H]
  end
  local function inspect(d) return function()
    local n = get(front(d)); if n then return true, { name = n, tags = {} } end
    return false, "No block to inspect"
  end end
  local function brk(x, y, z) local n = get(x, y, z); W[k(x, y, z)] = false; dug[n] = (dug[n] or 0) + 1; add(n:gsub("ore_lignite", "lignite"), nil) end
  local function dig(d) return function()
    local x, y, z = front(d); local n = get(x, y, z)
    if not n then return false, "Nothing to dig here" end
    assert(not n:find("chest") and not n:find("oil"), "dug " .. n)
    brk(x, y, z)
    if not hbm then return true end
    local q = { { x, y, z } }
    while n ~= "minecraft:stone" and #q > 0 do
      local p = table.remove(q)
      for a = -1, 1 do for b = -1, 1 do for c = -1, 1 do
        local ax, ay, az = p[1] + a, p[2] + b, p[3] + c
        if get(ax, ay, az) == n then brk(ax, ay, az); q[#q + 1] = { ax, ay, az } end
      end end end
    end
    return false, "Cannot break protected block"
  end end
  local function mv(d) return function()
    local x, y, z = front(d); if get(x, y, z) then return false, "Movement obstructed" end
    X, Y, Z, fuel = x, y, z, fuel - 1; return true
  end end
  local function drop(to) return function()
    local it = inv[sel]; if not it then return false end
    to[it.name] = (to[it.name] or 0) + it.count; inv[sel] = nil; return true
  end end
  local no = function() return false end
  turtle = { inspect = inspect("f"), inspectUp = inspect("u"), inspectDown = inspect("d"),
    dig = dig("f"), digUp = dig("u"), digDown = dig("d"), forward = mv("f"), up = mv("u"), down = mv("d"),
    attack = no, attackUp = no, attackDown = no, refuel = no, suckUp = no, suck = no, suckDown = no,
    turnLeft = function() H = (H + 3) % 4; return true end, turnRight = function() H = (H + 1) % 4; return true end,
    select = function(i) sel = i; return true end, getFuelLevel = function() return fuel end, getFuelLimit = function() return 1e5 end,
    getItemDetail = function(i) return inv[i or sel] end, getItemCount = function(i) return inv[i or sel] and inv[i or sel].count or 0 end,
    drop = drop(chest), dropDown = drop(junk), dropUp = no,
    getEquippedLeft = function() return { name = "hbm:desh_pickaxe" } end,
    getEquippedRight = function() return { name = "advancedperipherals:geo_scanner" } end }
  local geo = { scanBlocks = function(r)
    local t = {}
    for x = -r, r do for y = -r, r do for z = -r, r do
      local n = get(X + x, Y + y, Z + z)
      if n then -- mock faces south at h0: world x = -x, world z = z
        t[#t + 1] = { name = n, tags = {}, x = -x, y = y, z = z, u = y,
          f = x * DX[H] + z * DZ[H], r = x * DX[(H + 1) % 4] + z * DZ[(H + 1) % 4] }
      end
    end end end
    return t
  end }
  peripheral = { getType = function() return "geo_scanner" end, wrap = function() return geo end }
  assert(loadfile("ntmmine.lua"))(...)
  if hbm ~= nil and tonumber((...)) then
    assert(X == 0 and Y == 0 and Z == 0 and H == 0, "not home")
    assert((chest["minecraft:copper_ore"] or 0) == 3, "copper missing")
    assert((chest["minecraft:stone"] or 0) < 5, "junk brought home: " .. tostring(chest["minecraft:stone"]))
  end
  return dug, chest
end

for _, hbm in ipairs({ false, true }) do
  files = {}
  local dug = run(hbm, "6", "24", "1")
  assert(dug["hbm:ore_lignite"] == 2, "banned lignite mined: " .. tostring(dug["hbm:ore_lignite"])) -- only the 2 on the way
  run(nil, "unban", "hbm:ore_lignite")
  assert(out[#out] == "Banned: none", out[#out])
  dug = run(hbm, "6", "24", "1")
  assert(dug["hbm:ore_lignite"] == 5, "unbanned lignite not mined")
end
files = {}
local T = assert(loadfile("ntmmine.lua"))("__test__")
assert(T.banned("hbm:lignite") and T.banned("hbm:ore_lignite_deepslate") and not T.isOre("hbm:ore_lignite"))
T.command({ ban = { coal = true, lignite = false, ore = true, [5] = true } })
assert(T.banned("minecraft:coal") and T.banned("minecraft:deepslate_coal_ore") and not T.banned("minecraft:charcoal"))
assert(not T.banned("hbm:ore_lignite") and T.isOre("minecraft:iron_ore"))
T = assert(loadfile("ntmmine.lua"))("__test__"); T.loadBan()
assert(T.banned("minecraft:coal") and not T.banned("hbm:lignite"), "blacklist not saved")

-- pocket: tap an ore, type a ban, queue home; everything must arrive in one command
local net = require("ntmnet")
files["/.ntmkey"] = "ABCDEFGH2345"
local KEY, sent, screen = net.loadKey(), {}, {}
colors = setmetatable({}, { __index = function() return 1 end })
term = { getSize = function() return 26, 20 end, isColor = function() return true end, setTextColor = function() end,
  setBackgroundColor = function() end, setCursorPos = function(_, y) term.y = y end, clear = function() end, clearLine = function() end,
  write = function(s) screen[term.y] = s end }
textutils.formatTime = function() return "0:00" end
peripheral = { find = function() return { open = function() end, close = function() end, isWireless = function() return true end,
  transmit = function(_, _, m) sent[#sent + 1] = m end } end }
os.startTimer = function() return 1 end
read = function() return "coal" end
local st = { label = "T", st = "mining", fuel = 1, lim = 2, free = 3, mode = "scan", lane = 0, lanes = 1, prog = 1, len = 9, depth = 5,
  dist = 4, total = 3, ores = { copper_ore = 3 }, ban = { lignite = true } }
os.getComputerID = function() return 7 end
local m1, m2 = net.seal(KEY, "st", nil, st), net.seal(KEY, "st", nil, st)
os.getComputerID = function() return 99 end
local ch = net.channel(KEY)
local evs = { { "modem_message", "back", ch, ch, m1 }, { "char", "1" }, { "mouse_click", 1, 2, 11 }, { "char", "x" }, { "char", "h" },
  { "modem_message", "back", ch, ch, m2 }, { "char", "b" }, { "char", "q" } }
os.pullEvent = function() return table.unpack(table.remove(evs, 1)) end
assert(loadfile("ntmpocket.lua"))()
assert(#sent == 1, "one command expected")
local kind, data = net.open(KEY, sent[1], 7, {})
assert(kind == "cmd" and data.c == "home" and data.ban.copper and data.ban.coal and data.ban.lignite == nil)
realprint("all ok")
