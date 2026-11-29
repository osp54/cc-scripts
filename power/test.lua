-- Self-check outside Minecraft: lua5.4 test.lua  (mock grid: generator, consumers, battery)
local W, H, screen, cx, cy = 57, 24, {}, 1, 1
colors = setmetatable({}, { __index = function(_, k) return k end })
local scr = { getSize = function() return W, H end, setTextScale = function() end, setVisible = function() end,
  setTextColor = function() end, setBackgroundColor = function() end,
  setCursorPos = function(x, y) cx, cy = x, y end,
  clear = function() for y = 1, H do screen[y] = {} for x = 1, W do screen[y][x] = " " end end end,
  write = function(s) for c in s:gmatch(".") do if screen[cy] and cx >= 1 and cx <= W then screen[cy][cx] = c end cx = cx + 1 end end }
window = { create = function() return scr end }
term = { current = function() return scr end }
local now, devs = 0, {}
os.clock = function() return now end
peripheral = { getName = function(p) return p.name end, find = function(t)
  local r = {} for _, d in ipairs(devs) do if d.t == t then r[#r + 1] = d end end return table.unpack(r) end }
local power, max, delta, mode, flow = 0, 1e7, 0, 1, 0
local bat = { t = "ntm_energy_storage", name = "bat", getEnergyInfo = function() return power, max, delta end,
  getModeInfo = function() return mode, 2, 0 end }
local gauge = { t = "ntm_power_gauge", name = "ntm_power_gauge_0", getTransfer = function() return flow / 20, flow end }
local mon = setmetatable({ t = "monitor", name = "top" }, { __index = scr })
local app = assert(loadfile("ntmpower.lua"))("test")
local function near(a, b, what) assert(a and math.abs(a - b) < 1, what .. ": " .. tostring(a) .. " ~= " .. b) end
local function run(n) local s for _ = 1, n do now = now + 1; s = app.frame() end return s end

run(2) -- nothing attached, no monitor
devs = { bat, gauge, mon }
-- production 1650, consumers 650, battery gets 1000 HE/t
power, delta = 2.5e6, 20000
mode, flow = 1, 650 * 20 -- buffer battery is a provider too: the gauge shows only the consumers
local s = run(100); near(s.use, 650, "buffer use"); near(s.gen, 1650, "buffer gen"); assert(s.eta == "full in 6m 15s", s.eta)
mode, flow = 0, 1650 * 20 -- input battery: the gauge includes its charging
s = run(100); near(s.use, 650, "input use"); near(s.gen, 1650, "input gen")
mode, flow, delta = 1, 2000 * 20, -10000 -- discharging
s = run(100); near(s.use, 2000, "dis use"); near(s.gen, 1500, "dis gen"); assert(s.eta == "EMPTY in 4m 10s", s.eta)
for y = 1, H do print(table.concat(screen[y]):gsub("[\128-\255]", "#"), nil) end
-- FEnSU: no maximum; a block that breaks mid-frame; a battery socket with no pack
bat.getEnergyInfo = function() return 5e15, -200 end; s = run(1); assert(s.unlimited and not s.frac)
gauge.getTransfer = function() error("detached") end; run(1)
bat.getEnergyInfo = function() return 0, 0, 0 end; s = run(1); assert(s.power == 0)
-- every monitor size
bat.getEnergyInfo = function() return power, max, delta end
for _, z in ipairs { { 7, 5 }, { 15, 10 }, { 36, 24 }, { 164, 81 } } do W, H = z[1], z[2]; run(3) end
assert(app.fmt(1234567) == "1.23M" and app.eta(7260) == "2h 01m")
print("ok")
