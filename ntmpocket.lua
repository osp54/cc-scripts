-- ntmpocket: remote for ntmmine turtles (pocket computer with a wireless or ender modem).
-- Shows status/fuel/tool/progress/ores and queues commands: home, pause, resume, start a new job.
-- Turtles check in every ~20 s, so a queued command is delivered at the next check-in.
local net = require("ntmnet")
local args = { ... }

local KEY = net.loadKey()
if not KEY then
  KEY = net.newKey(); net.saveKey(KEY)
  print("New remote key: " .. KEY)
  print("On the turtle: ntmmine key " .. KEY)
  print("(press any key)"); os.pullEvent("key")
end
if args[1] == "key" then
  print("Key: " .. KEY); print("On the turtle: ntmmine key " .. KEY); return
end
if args[1] == "newkey" then
  net.saveKey(net.newKey()); print("New key: " .. net.loadKey() .. " (re-key all turtles)"); return
end

local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
if not modem then error("Needs a wireless or ender modem pocket upgrade", 0) end
local CH, ME = net.channel(KEY), os.getComputerID()
modem.open(CH)

local bots, order, last = {}, {}, {}
local view, sel, buttons, note = "list", nil, {}, ""
local W, H = term.getSize()
local col = term.isColor()

local function c(fg, bg)
  if col then term.setTextColor(fg or colors.white); term.setBackgroundColor(bg or colors.black) end
end
local function at(x, y, text, fg, bg) term.setCursorPos(x, y); c(fg, bg); term.write(text) end
local function ago(t)
  local s = math.floor((os.epoch("utc") - t) / 1000)
  if s < 60 then return s .. "s" elseif s < 3600 then return math.floor(s / 60) .. "m" end
  return math.floor(s / 3600) .. "h"
end
local function pct(a, b) return (b and b > 0) and math.floor(a * 100 / b) or 0 end
local function progress(d)
  if not d.lanes then return "-" end
  return pct(d.lane * (d.len + 1) + d.prog, d.lanes * (d.len + 1)) .. "%"
end
local function button(x, y, label, key, fn)
  at(x, y, label, colors.black, colors.lightGray)
  buttons[#buttons + 1] = { x = x, y = y, w = #label, key = key, fn = fn }
  return x + #label + 1
end

local function queue(id, cmd)
  local q = bots[id].q or {}
  if cmd.ban then -- merged into whatever is already queued
    q.ban = q.ban or {}
    for w, on in pairs(cmd.ban) do q.ban[w] = on end
  else cmd.ban = q.ban; q = cmd end
  bots[id].q = q
  note = "queued: " .. (q.c or "ban") .. " (<20s)"
end
local function isBanned(b, w)
  local p = b.q and b.q.ban and b.q.ban[w]
  if p ~= nil then return p end
  return (b.d.ban or {})[w] == true
end
local function toggleBan(id, name)
  local w = net.oreWord(name)
  if #w >= 3 and w ~= "ore" then queue(id, { ban = { [w] = not isBanned(bots[id], w) } }) end
end

local function ask(prompt, def)
  term.setCursorPos(1, H); c(colors.yellow); term.clearLine(); term.write(prompt .. " [" .. def .. "]: ")
  c(); local v = read()
  return tonumber(v ~= "" and v or def)
end

local function askBan(id)
  term.setCursorPos(1, H); c(colors.yellow); term.clearLine(); term.write("Ban/unban ore: ")
  c(); toggleBan(id, read())
end

local draw
local function startJob(id)
  local d = ask("Depth down", "40"); if not d then return end
  local l = ask("Lane length", "64"); if not l then return end
  local n = ask("Lanes", "3"); if not n then return end
  queue(id, { c = "start", depth = d, len = l, lanes = n })
end

draw = function()
  buttons = {}
  c(); term.clear()
  at(1, 1, (" NTM miners" .. string.rep(" ", W)):sub(1, W), colors.black, colors.orange)
  at(W - 5, 1, textutils.formatTime(os.time(), true), colors.black, colors.orange)
  if view == "list" then
    if #order == 0 then
      at(1, 3, "No turtles yet.", colors.lightGray)
      at(1, 5, "On the turtle:", colors.lightGray)
      at(1, 6, "ntmmine key <key>", colors.white)
      at(1, 7, "key: ntmpocket key", colors.lightGray)
    end
    local y = 3
    for i, id in ipairs(order) do
      if y > H - 3 then break end
      local b, d = bots[id], bots[id].d
      local old = os.epoch("utc") - b.seen > 60000
      local stc = old and colors.gray or (d.st:find("error") or d.st:find("no fuel")) and colors.red
          or d.st == "mining" and colors.lime or colors.yellow
      at(1, y, ("%d %s"):format(i, d.label):sub(1, 14), colors.white)
      at(15, y, progress(d), colors.lightBlue)
      at(W - #ago(b.seen) + 1, y, ago(b.seen), colors.gray)
      at(3, y + 1, d.st:sub(1, W - 3), stc)
      buttons[#buttons + 1] = { x = 1, y = y, w = W, h = 2, key = tostring(i), fn = function() sel = id; view = "bot" end }
      y = y + 2
    end
    at(1, H - 1, note:sub(1, W), colors.yellow)
    at(1, H, "1-9 select  Q quit", colors.gray)
  else
    local b = bots[sel]; local d = b.d
    at(1, 2, ("%s  #%d"):format(d.label, sel):sub(1, W), colors.white)
    at(1, 3, d.st:sub(1, W), (d.st:find("error") or d.st:find("no fuel")) and colors.red or colors.yellow)
    at(1, 4, "seen " .. ago(b.seen) .. " ago", colors.gray)
    at(1, 5, ("fuel %d/%s"):format(d.fuel, tostring(d.lim)), colors.white)
    at(1, 6, ("pick %s  free slots %d"):format(d.tool and (d.tool .. "%") or "inf", d.free), colors.white)
    at(1, 7, ("mode %s  chunkload %s"):format(d.mode or "?", d.chunk and "on" or "OFF"), colors.white)
    local y = 8
    if d.lanes then
      at(1, 8, ("lane %d/%d  %d/%d  %s"):format(math.min(d.lane + 1, d.lanes), d.lanes, d.prog, d.len, progress(d)), colors.lightBlue)
      at(1, 9, ("depth %d  from home %d"):format(d.depth, d.dist), colors.lightBlue)
      at(1, 10, ("ores: %d"):format(d.total or 0), colors.white)
      local list = {}
      for n, k in pairs(d.ores or {}) do list[#list + 1] = { n, k } end
      table.sort(list, function(a, z) return a[2] > z[2] end)
      y = 11
      for _, o in ipairs(list) do
        if y > H - 4 then break end
        local bad = isBanned(b, net.oreWord(o[1]))
        at(1, y, ((bad and "x" or " ") .. o[1]):sub(1, W - 6), bad and colors.red or colors.lightGray)
        at(W - 4, y, ("%5d"):format(o[2]), colors.white)
        buttons[#buttons + 1] = { x = 1, y = y, w = W, fn = function() toggleBan(sel, o[1]) end }
        y = y + 1
      end
    else
      at(1, 9, "no job, waiting at home", colors.lightGray)
    end
    local bl, all = {}, {}
    for w in pairs(d.ban or {}) do all[w] = true end
    for w in pairs(b.q and b.q.ban or {}) do all[w] = true end
    for w in pairs(all) do if isBanned(b, w) then bl[#bl + 1] = w end end
    table.sort(bl)
    at(1, H - 3, ("ban: " .. (#bl > 0 and table.concat(bl, ", ") or "-")):sub(1, W), colors.red)
    local x = button(1, H - 2, "H Home", "h", function() queue(sel, { c = "home" }) end)
    x = button(x, H - 2, "P Pause", "p", function() queue(sel, { c = "pause" }) end)
    button(x, H - 2, "R Go on", "r", function() queue(sel, { c = "resume" }) end)
    x = button(1, H - 1, "S Start", "s", function() startJob(sel) end)
    x = button(x, H - 1, "B Back", "b", function() view = "list" end)
    button(x, H - 1, "X Ban", "x", function() askBan(sel) end)
    at(1, H, ((b.q and ("queued: " .. (b.q.c or "ban"))) or note):sub(1, W), colors.yellow)
  end
  c()
end

local function onMessage(msg)
  local kind, data, from = net.open(KEY, msg, ME, last)
  if kind ~= "st" or type(data) ~= "table" or type(data.st) ~= "string" then return end
  if not bots[from] then bots[from] = {}; order[#order + 1] = from end
  local b = bots[from]
  b.d, b.seen = data, os.epoch("utc")
  if b.q then
    modem.transmit(CH, CH, net.seal(KEY, "cmd", from, b.q))
    note = "sent: " .. (b.q.c or "ban")
    b.q = nil
  end
end

local tick = os.startTimer(1)
draw()
while true do
  local ev = { os.pullEvent() }
  if ev[1] == "modem_message" and ev[3] == CH then
    onMessage(ev[5]); draw()
  elseif ev[1] == "timer" and ev[2] == tick then
    tick = os.startTimer(1); draw()
  elseif ev[1] == "mouse_click" then
    for _, bt in ipairs(buttons) do
      if ev[4] >= bt.y and ev[4] < bt.y + (bt.h or 1) and ev[3] >= bt.x and ev[3] < bt.x + bt.w then bt.fn(); break end
    end
    draw()
  elseif ev[1] == "char" then
    if ev[2] == "q" and view == "list" then break end
    for _, bt in ipairs(buttons) do if bt.key == ev[2] then bt.fn(); break end end
    draw()
  end
end
modem.close(CH)
c(); term.clear(); term.setCursorPos(1, 1)
