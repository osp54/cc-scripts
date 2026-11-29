-- HBM power grid on a monitor (CC: Tweaked). Attach: a monitor, a Power Gauge (ntm_power_gauge)
-- and batteries, directly to the computer or through wired modems. One connection per battery.
-- Coordinates (getInfo) are never read or shown.
local INTERVAL, GRAPH_STEP = 1, 10 -- seconds
local C = colors
local ema, history, lastGraph, fitted = {}, {}, nil, nil

local function fmt(v)
  local a = math.abs(v)
  for _, u in ipairs { { 1e18, "E" }, { 1e15, "P" }, { 1e12, "T" }, { 1e9, "G" }, { 1e6, "M" }, { 1e3, "k" } } do
    if a >= u[1] then return ("%.2f%s"):format(v / u[1], u[2]) end
  end
  return ("%.0f"):format(v)
end

local function rate(v, f) return f(v) .. " HE/t  " .. f(v * 20) .. " HE/s" end

local function signed(v) return (v > 0 and "+" or "") .. fmt(v) end

local function eta(sec)
  if sec >= 360000 then return ">99h" end
  if sec >= 3600 then return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
  if sec >= 60 then return ("%dm %02ds"):format(math.floor(sec / 60), math.floor(sec % 60)) end
  return ("%ds"):format(math.floor(sec))
end

-- The gauge and the batteries measure slightly different seconds, so values are smoothed.
local function smooth(key, v)
  ema[key] = ema[key] and ema[key] + (v - ema[key]) * 0.25 or v
  return ema[key]
end

local function read()
  local bats, gauges = {}, {}
  for _, p in ipairs { peripheral.find("ntm_energy_storage") } do
    local ok, power, a, b = pcall(p.getEnergyInfo)
    local ok2, mode = pcall(p.getModeInfo)
    if ok and ok2 and power then
      -- socket: power, max, change per second; FEnSU (REDD): power, change per second
      local max, delta = b and a or nil, b or a
      if max ~= 0 then bats[#bats + 1] = { power = power, max = max, net = delta / 20, mode = mode } end
    end
  end
  for _, p in ipairs { peripheral.find("ntm_energy_storage_legacy") } do
    local ok, power, max = pcall(p.getEnergyInfo)
    if ok and power then
      local name = peripheral.getName(p)
      local now, prev = os.clock(), ema["p" .. name]
      ema["p" .. name] = { power, now }
      local net = prev and now > prev[2] and (power - prev[1]) / (now - prev[2]) / 20 or 0
      -- shortcut: legacy batteries do not report their mode, the default (input) is assumed
      bats[#bats + 1] = { power = power, max = max, net = net, mode = 0 }
    end
  end
  for _, p in ipairs { peripheral.find("ntm_power_gauge") } do
    local ok, _, sec = pcall(p.getTransfer)
    if ok and sec then
      local name = peripheral.getName(p)
      gauges[#gauges + 1] = { name = name, flow = smooth(name, sec / 20) }
    end
  end
  return bats, gauges
end

local function summary(bats, gauges)
  local s = { power = 0, max = 0, net = 0, unlimited = false }
  local charging = 0
  for _, b in ipairs(bats) do
    s.power, s.net = s.power + b.power, s.net + b.net
    if b.max then s.max = s.max + b.max else s.unlimited = true end
    -- shortcut: redstone-switched mode is not visible to computers, the no-signal mode is used
    if b.mode == 0 and b.net > 0 then charging = charging + b.net end
  end
  s.net = smooth("net", s.net)
  -- The gauge counts what all providers gave minus what buffer batteries took back; input-only
  -- batteries are ordinary consumers there. Valid when one gauge and all batteries share a network.
  if #gauges == 1 then
    s.use = math.max(0, gauges[1].flow - smooth("charging", charging))
    s.gen = math.max(0, s.use + s.net)
  end
  if not s.unlimited and s.max > 0 then
    s.frac = s.power / s.max
    if s.net >= 1 then s.eta = "full in " .. eta((s.max - s.power) / s.net / 20)
    elseif s.net <= -1 then s.eta = "EMPTY in " .. eta(s.power / -s.net / 20)
    else s.eta = "stable" end
  end
  return s
end

local function level(f) return f < 0.15 and C.red or f < 0.4 and C.orange or C.lime end

local function draw(t, s, bats, gauges)
  local w, h = t.getSize()
  local function put(x, y, text, fg, bg)
    if y < 1 or y > h then return end
    t.setCursorPos(x, y); t.setTextColor(fg or C.white); t.setBackgroundColor(bg or C.black); t.write(text)
  end
  local function row(y, label, value, fg)
    put(2, y, label, C.lightGray); put(math.max(2 + #label + 1, w - #value), y, value, fg)
  end
  local function bar(y, f)
    local n = math.floor(math.max(0, math.min(1, f)) * (w - 2) + 0.5)
    put(2, y, (" "):rep(w - 2), nil, C.gray); put(2, y, (" "):rep(n), nil, level(f))
  end
  t.setBackgroundColor(C.black); t.clear()
  put(1, 1, (" NTM POWER" .. (" "):rep(w)):sub(1, w), C.black, C.yellow)
  local y = 3
  if #bats == 0 and #gauges == 0 then
    put(2, y, "Nothing connected.", C.red)
    put(2, y + 1, "Attach a battery socket", C.lightGray); put(2, y + 2, "or a Power Gauge.", C.lightGray)
    return
  end
  if #bats > 0 then
    row(y, "Stored", fmt(s.power) .. (s.frac and (" / %s  %.1f%%"):format(fmt(s.max), s.frac * 100) or "") .. " HE",
      s.frac and level(s.frac) or C.lime)
    y = y + 1
    if s.frac then bar(y, s.frac); y = y + 1 end
    row(y, "Batteries", rate(s.net, signed), s.net < -1 and C.red or C.lime); y = y + 1
    if s.eta then row(y, "", s.eta, s.net < -1 and C.red or C.white); y = y + 1 end
  else
    put(2, y, "No battery connected", C.orange); y = y + 1
  end
  if s.use then
    if #bats > 0 then row(y, "Produced", rate(s.gen, fmt), C.lime); y = y + 1 end
    row(y, #bats > 0 and "Consumed" or "Grid flow", rate(s.use, fmt), C.orange); y = y + 1
  end
  if #gauges > 1 then
    for _, g in ipairs(gauges) do row(y, g.name:gsub("ntm_power_", ""), rate(g.flow, fmt), C.cyan); y = y + 1 end
  end
  if #bats > 1 and h - y >= #bats then
    for i, b in ipairs(bats) do
      row(y, "#" .. i .. (b.max and (" %.0f%%"):format(b.power / b.max * 100) or ""), signed(b.net) .. " HE/t",
        b.max and level(b.power / b.max) or C.white)
      y = y + 1
    end
  end
  -- stored energy graph: 3 vertical steps per character
  local top = y + 2
  if h - top < 2 or not s.frac then return end
  put(2, y + 1, ("Stored, last %d min"):format(math.ceil((w - 2) * GRAPH_STEP / 60)), C.gray)
  for x = 1, w - 2 do
    local f = history[#history - (w - 2) + x]
    if f then
      local units = math.floor(f * (h - top) * 3 + 0.5)
      for i = 0, h - top - 1 do
        local u = math.min(3, units - i * 3)
        if u > 0 then put(x + 1, h - 1 - i, u == 3 and " " or u == 2 and "\131" or "\143", C.black, level(f)) end
      end
    end
  end
end

local function frame()
  local bats, gauges = read()
  local s = summary(bats, gauges)
  if s.frac and (not lastGraph or os.clock() - lastGraph >= GRAPH_STEP) then
    lastGraph = os.clock()
    history[#history + 1] = s.frac
    if #history > 400 then table.remove(history, 1) end
  end
  local mon = peripheral.find("monitor")
  if mon then
    -- changing the scale clears the screen, so only when the monitor itself has changed
    local mw, mh = mon.getSize()
    if fitted ~= peripheral.getName(mon) .. mw .. "x" .. mh then
      mon.setTextScale(1)
      mw, mh = mon.getSize()
      if mw < 36 or mh < 19 then mon.setTextScale(0.5) end
      mw, mh = mon.getSize()
      fitted = peripheral.getName(mon) .. mw .. "x" .. mh
    end
  end
  local out = mon or term.current()
  local w, h = out.getSize()
  local win = window.create(out, 1, 1, w, h, false) -- drawn hidden, then shown at once: no flicker
  draw(win, s, bats, gauges)
  win.setVisible(true)
  return s
end

if ... == "test" then return { frame = frame, fmt = fmt, eta = eta, history = history } end
while true do
  -- a block broken in the middle of a frame must not stop the program
  local ok, err = pcall(frame)
  if not ok then
    if tostring(err):find("Terminated") then error(err, 0) end
    print(err)
  end
  sleep(INTERVAL)
end
