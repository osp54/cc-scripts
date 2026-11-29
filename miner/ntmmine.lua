-- ntmmine v2: hybrid mining turtle (Geo Scanner + vein mining + branch fallback) with a pocket remote.
-- Ideas taken from: Fatboychummy "Dog" (scanner + pickaxe), Opus Scanning Miner (scan -> dig only ores),
-- civilwargeeky Quarry (auto-resume, fuel margin, unload trips), classic branch mining (fallback mode).
-- Setup: pickaxe on one side, AP Chunk Controller on the other, Geo Scanner + (ender) modem in slots 15/16,
-- output chest BEHIND the turtle, optional fuel chest ABOVE it.
-- No GPS: position is relative to the start point; the radio sends only distance from home, signed with the key.

local STATE, START = "/.ntmmine", "/startup/ntmmine.lua"
local RADIO_EVERY = 20 -- seconds between check-ins with the pocket
local okNet, net = pcall(require, "ntmnet")
local KEY = okNet and net.loadKey() or nil
local GAP, STEP, RADIUS = 16, 16, 8 -- lane spacing, scan spacing along the lane, scanner radius (8 = free)
local FUEL_MARGIN, TOOL_MIN, VEIN_MAX = 150, 64, 64

local EXCLUDE = { -- not dug as ore (oil and gas pockets, bedrock deposits, fire); asbestos is hazardous to carry
  ["hbm:ore_oil"] = true, ["hbm:ore_oil_empty"] = true, ["hbm:ore_oil_sand"] = true,
  ["hbm:ore_bedrock_block"] = true, ["hbm:ore_bedrock_oil"] = true, ["hbm:ore_volcano"] = true,
  ["hbm:ore_gneiss_gas"] = true, ["hbm:ore_nether_fire"] = true,
  ["hbm:ore_asbestos"] = true, ["hbm:ore_asbestos_deepslate"] = true, ["hbm:ore_basalt_asbestos"] = true,
  ["hbm:ore_gneiss_asbestos"] = true, ["hbm:stone_resource_asbestos"] = true,
}
local EXTRA = { ["minecraft:ancient_debris"] = true, ["minecraft:amethyst_cluster"] = true }
local PROTECT = { "chest", "barrel", "shulker", "computer", "turtle", "drawer", "crate", "storage",
  "spawner", "bedrock", "portal", "command_block", "reinforced" }
local JUNK = {}
for _, n in ipairs({ "stone", "cobblestone", "deepslate", "cobbled_deepslate", "dirt", "gravel", "sand",
  "tuff", "granite", "diorite", "andesite", "calcite", "netherrack", "basalt", "smooth_basalt",
  "blackstone", "flint", "dripstone_block", "pointed_dripstone", "clay_ball", "mud", "soul_sand", "soul_soil" }) do
  JUNK["minecraft:" .. n] = true
end
JUNK["hbm:stone_gneiss"], JUNK["create:limestone"], JUNK["create:scoria"] = true, true, true

local BANFILE, BAN = "/.ntmban", { lignite = true } -- unwanted ores: not searched for, dropped when the inventory is full

local DX, DZ = { [0] = 0, 1, 0, -1 }, { [0] = 1, 0, -1, 0 } -- h0 = forward(+z) at start, h1 = right(+x)
local S                                                     -- persisted state
local gear = {}                                             -- pickSide, swapSide, base, scanSlot, modemSlot
local visited, busy, moves = {}, false, 0
local SEQFILE = "/.ntmseq" -- last accepted command per sender, so a captured command cannot be replayed after a reboot
local status, lastRadio, lastSeq = "starting", -1e9, {}
local radio                                                 -- forward declaration

local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function round(v) return math.floor(v + 0.5) end

local function save()
  local h = fs.open(STATE .. ".tmp", "w"); h.write(textutils.serialize(S)); h.close()
  if fs.exists(STATE) then fs.delete(STATE) end
  fs.move(STATE .. ".tmp", STATE)
end
local function load()
  for _, p in ipairs({ STATE, STATE .. ".tmp" }) do
    if fs.exists(p) then
      local h = fs.open(p, "r"); local t = textutils.unserialize(h.readAll()); h.close()
      if type(t) == "table" then return t end
    end
  end
end

local function loadBan()
  if not fs.exists(BANFILE) then return end
  local h = fs.open(BANFILE, "r"); local t = textutils.unserialize(h.readAll()); h.close()
  if type(t) == "table" then BAN = t end
end
local function setBan(word, on)
  if type(word) ~= "string" or #word > 40 then return end
  word = net.oreWord(word)
  if #word < 3 or word == "ore" then return end
  BAN[word] = on and true or nil
  local h = fs.open(BANFILE, "w"); h.write(textutils.serialize(BAN)); h.close()
end
-- Whole words only: "coal" bans coal_ore and coal, but not charcoal.
local function banned(name)
  local path = "_" .. name:gsub("^.-:", "") .. "_"
  for w in pairs(BAN) do if path:find("_" .. w .. "_", 1, true) then return true end end
  return false
end

local function isOre(name, tags)
  if not name or EXCLUDE[name] or banned(name) then return false end
  if EXTRA[name] or (tags and (tags["c:ores"] or tags["forge:ores"])) then return true end
  return name:find("^hbm:ore_") or name:find("^hbm:cluster_") or name:find("^hbm:stone_resource_")
      or name:find("_ore$") ~= nil
end
local function isProtected(name) -- never dug, even when in the way (excluded ores too: oil, gas, asbestos)
  if EXCLUDE[name] then return true end
  for _, p in ipairs(PROTECT) do if name:find(p, 1, true) then return true end end
  return false
end

---------------------------------------------------------------- movement
local function turnTo(h)
  local d = (h - S.h) % 4
  if d == 3 then turtle.turnLeft(); S.h = (S.h + 3) % 4; save(); return end
  for _ = 1, d do turtle.turnRight(); S.h = (S.h + 1) % 4; save() end
end

local api = {
  f = { turtle.inspect, turtle.dig, turtle.forward, turtle.attack },
  u = { turtle.inspectUp, turtle.digUp, turtle.up, turtle.attackUp },
  d = { turtle.inspectDown, turtle.digDown, turtle.down, turtle.attackDown },
}
local function delta(dir)
  if dir == "u" then return 0, 1, 0 elseif dir == "d" then return 0, -1, 0 end
  return DX[S.h], 0, DZ[S.h]
end

-- Digs (if allowed) and moves one block; returns false if the way is protected or stuck.
local function step(dir)
  local a = api[dir]
  for _ = 1, 40 do
    local has, b = a[1]()
    if has and b.name ~= "minecraft:water" and b.name ~= "minecraft:lava" then
      if isProtected(b.name) then return false end
      turtle.select(1)
      local ok, why = a[2]()
      if not ok then -- HBM ability pickaxes break the block themselves and report failure
        local still, nb = a[1]()
        if not still or nb.name ~= b.name then ok = true end
      end
      if not ok and why and why:find("^No tool") then error("No pickaxe: " .. why, 0) end
      if not ok and why ~= "Nothing to dig here" then return false end -- unbreakable / claimed
      if ok and isOre(b.name, b.tags) then
        local n = b.name:gsub("^.-:", "")
        S.ores[n], S.total = (S.ores[n] or 0) + 1, S.total + 1
      end
    end
    local dx, dy, dz = delta(dir)
    S.pend = { dx, dy, dz, turtle.getFuelLevel() }; save()
    if a[3]() then
      S.x, S.y, S.z, S.pend = S.x + dx, S.y + dy, S.z + dz, nil; save()
      visited[key(S.x, S.y, S.z)] = true
      moves = moves + 1
      return true
    end
    S.pend = nil; save()
    a[4](); sleep(0.2) -- mob or falling gravel
  end
  return false
end

local function stepAxis(c, s)
  if c == "y" then return step(s > 0 and "u" or "d") end
  if c == "x" then turnTo(s > 0 and 1 or 3) else turnTo(s > 0 and 0 or 2) end
  return step("f")
end

local checkpoint -- forward declaration (service trips)

-- Way blocked (protected block, bedrock, stuck): pass over/under it, otherwise sidestep.
local function detour(t)
  local c = (t.x ~= S.x and "x") or (t.z ~= S.z and "z") or nil
  if c then
    for _, v in ipairs({ "u", "d" }) do
      if step(v) and stepAxis(c, t[c] - S[c]) then return true end
    end
  end
  local p = c == "x" and "z" or "x"
  return stepAxis(p, 1) or stepAxis(p, -1)
end

-- Moves to a point relative to home; axes in `order` first. Detours over obstacles a limited number of times.
local function goTo(tx, ty, tz, order)
  local t, detours = { x = tx, y = ty, z = tz }, 0
  while S.x ~= tx or S.y ~= ty or S.z ~= tz do
    checkpoint()
    local moved = false
    for c in ((order or "") .. "xyz"):gmatch(".") do
      local d = t[c] - S[c]
      if d ~= 0 and stepAxis(c, d) then moved = true; break end
    end
    if not moved then
      detours = detours + 1
      if detours > 12 or not detour(t) then return false end
    end
  end
  return true
end

---------------------------------------------------------------- inventory, fuel, tool
local function fuel() local f = turtle.getFuelLevel(); return f == "unlimited" and math.huge or f end
local function homeDist() return math.abs(S.x) + math.abs(S.z) + math.abs(S.y + S.depth) + S.depth end
local function slots() -- inventory slots except the ones holding spare upgrades (scanner, modem)
  local t = {}
  for i = 1, 16 do if i ~= gear.scanSlot and i ~= gear.modemSlot then t[#t + 1] = i end end
  return t
end
local function freeSlots()
  local n = 0
  for _, i in ipairs(slots()) do if turtle.getItemCount(i) == 0 then n = n + 1 end end
  return n
end
local function dropJunk()
  for _, i in ipairs(slots()) do
    local d = turtle.getItemDetail(i)
    if d and (JUNK[d.name] or banned(d.name)) then turtle.select(i); turtle.dropDown() end
  end
  turtle.select(1)
end
local function refuelFromInventory(need)
  for _, i in ipairs(slots()) do
    if fuel() >= need then break end
    turtle.select(i)
    if turtle.refuel(0) then turtle.refuel() end
  end
  turtle.select(1)
end
local function toolLeft()
  local d = gear.pickSide and turtle["getEquipped" .. gear.pickSide]()
  if not d then error("Pickaxe is gone (broken?)", 0) end
  return (d.maxDamage and d.damage) and (d.maxDamage - d.damage) or math.huge, d.maxDamage
end

local function unloadAtHome(want)
  turnTo(2)
  for _, i in ipairs(slots()) do
    turtle.select(i)
    while turtle.getItemCount(i) > 0 and not turtle.drop() do
      status = "chest full, waiting"; print("Chest behind is full, waiting..."); radio(); sleep(10)
    end
  end
  turtle.select(1)
  local limit = turtle.getFuelLimit()
  want = math.min(limit == "unlimited" and 0 or limit, math.max(want, 5000))
  while fuel() < want and turtle.suckUp() do
    if not turtle.refuel() then break end -- not fuel: give it back below
  end
  if turtle.getItemCount(1) > 0 then turtle.dropUp() end
end

local function goHome()
  if not goTo(0, -S.depth, 0, "yxz") or not goTo(0, 0, 0, "y") then
    error("Cannot get home (stuck)", 0)
  end
end

-- Goes home to unload/refuel and comes back to where it was. Re-entrant after reboot via S.ret.
local function service(reason)
  busy = true
  if not S.ret then dropJunk() end -- leave stone and banned ores in the tunnel, not in the chest
  S.ret = S.ret or { S.x, S.y, S.z, S.h }; save()
  status = "going home: " .. reason
  print("Going home: " .. reason)
  goHome()
  local need = 2 * (math.abs(S.ret[1]) + math.abs(S.ret[3]) + math.abs(S.ret[2] + S.depth) + S.depth) + FUEL_MARGIN
  unloadAtHome(need)
  while fuel() < need do
    status = ("no fuel: %d/%d"):format(fuel(), need)
    print(("Low fuel: %d / %d. Put fuel in the chest above or into the turtle"):format(fuel(), need))
    radio(); sleep(15); refuelFromInventory(need); unloadAtHome(need)
  end
  if S.stop then busy = false; return end
  local r = S.ret
  if not goTo(0, -S.depth, 0, "y") or not goTo(r[1], r[2], r[3], "zxy") then error("Cannot get back to work", 0) end
  turnTo(r[4]); S.ret = nil; save()
  status = "mining"
  busy = false
end

checkpoint = function()
  if busy then return end
  if os.clock() - lastRadio >= RADIO_EVERY then radio() end
  while S.paused and not S.stop do radio(5) end
  if S.stop then service("remote: home"); error("__STOP__", 0) end
  if freeSlots() == 0 then dropJunk() end
  if freeSlots() == 0 then return service("inventory full") end
  if fuel() < homeDist() + FUEL_MARGIN then
    refuelFromInventory(homeDist() + FUEL_MARGIN * 4)
    if fuel() < homeDist() + FUEL_MARGIN then return service("fuel") end
  end
  if moves % 32 == 0 and toolLeft() < TOOL_MIN then
    S.stop = true; save(); service("pickaxe almost broken"); error("Pickaxe almost broken, repair or replace it", 0)
  end
end

---------------------------------------------------------------- scanner + equipment
local function sideName() return gear.swapSide:lower() end
local function is(d, pat) return d ~= nil and d.name:find(pat) ~= nil end
local BASES = { { "chunk_controller", "chunky" }, { "geo_scanner", "geo_scanner" } } -- best first

local function waitType(side, t)
  for _ = 1, 20 do
    if peripheral.getType(side) == t then return peripheral.wrap(side) end
    sleep(0.05)
  end
end

local function detectGear()
  local l, r = turtle.getEquippedLeft(), turtle.getEquippedRight()
  gear.pickSide = is(l, "pickaxe") and "Left" or (is(r, "pickaxe") and "Right") or nil
  if not gear.pickSide then error("The turtle needs a pickaxe", 0) end
  gear.swapSide = gear.pickSide == "Left" and "Right" or "Left"
  local function side() return turtle["getEquipped" .. gear.swapSide]() end
  local function swapWith(slot) turtle.select(slot); turtle["equip" .. gear.swapSide](); turtle.select(1) end
  -- The best base upgrade (chunk controller > scanner) belongs on the side; this also undoes a swap
  -- interrupted by a reboot.
  for _, b in ipairs(BASES) do
    if is(side(), b[1]) then break end
    local found
    for s = 15, 16 do if is(turtle.getItemDetail(s), b[1]) then found = s end end
    if found then swapWith(found); break end
  end
  local base = side()
  gear.base = is(base, "chunk_controller") and "chunky" or (is(base, "geo_scanner") and "geo_scanner") or nil
  if base and not gear.base then error("Unknown upgrade on the other side: " .. base.name, 0) end
  gear.scanSlot, gear.modemSlot = nil, nil
  for s = 15, 16 do
    local d = turtle.getItemDetail(s)
    if is(d, "geo_scanner") then gear.scanSlot = s end
    if is(d, "wireless_modem") then gear.modemSlot = s end
  end
  gear.mode = (gear.base == "geo_scanner" or gear.scanSlot) and "scan" or "branch"
  if gear.base ~= "chunky" then print("! No Chunk Controller: chunks are not loaded") end
  if gear.mode == "branch" then print("! No Geo Scanner (slot 15/16): branch mode, slower") end
  if not gear.modemSlot then print("! No modem in slot 15/16: no remote")
  elseif not KEY then print("! No remote key: ntmmine key <KEY>") end
  local pick = turtle["getEquipped" .. gear.pickSide]()
  local silk = false
  for _, e in ipairs(pick.enchantments or {}) do if e.name == "minecraft:silk_touch" then silk = true end end
  -- HBM abilities (silk, luck, vein) live in the tool's preset, which CC does not show
  local silkTxt = silk and "yes" or (pick.name:find("^hbm:") and "HBM preset" or "no")
  print(("Pickaxe: %s, silk: %s, mode: %s"):format(pick.name, silkTxt, gear.mode))
end

-- Temporarily puts the upgrade from `slot` on the swap side, runs fn(peripheral), puts the base back.
local function withUpgrade(slot, ptype, fn)
  turtle.select(slot); turtle["equip" .. gear.swapSide]()
  local r = table.pack(pcall(fn, waitType(sideName(), ptype)))
  turtle.select(slot); turtle["equip" .. gear.swapSide]()
  if gear.base then waitType(sideName(), gear.base) end
  turtle.select(1)
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, r.n)
end

local function doScan(geo)
  if not geo then return nil, "no scanner" end
  local res, err
  for _ = 1, 3 do
    res, err = geo.scanBlocks(RADIUS)
    if res then return res end
    sleep(2) -- cooldown
  end
  return nil, err
end

local function scan()
  if gear.mode == "branch" then return nil end
  local res, err
  if gear.base == "geo_scanner" then res, err = doScan(peripheral.wrap(sideName()))
  else res, err = withUpgrade(gear.scanSlot, "geo_scanner", doScan) end
  if not res then print("Scan failed: " .. tostring(err)); return nil end
  -- World facing from x/z vs f (N,E,S,W): fixes the heading if a reboot hit right after a turn.
  local NX, NZ = { [0] = 0, 1, 0, -1 }, { [0] = -1, 0, 1, 0 }
  for w = 0, 3 do
    local ok, n = true, 0
    for _, b in ipairs(res) do
      if b.x ~= 0 or b.z ~= 0 then
        n = n + 1
        if round(b.f) ~= round(b.x) * NX[w] + round(b.z) * NZ[w] then ok = false; break end
        if n >= 30 then break end
      end
    end
    if ok and n > 0 then
      if not S.w0 then S.w0 = (w - S.h) % 4; save()
      elseif (w - S.w0) % 4 ~= S.h then print("Heading corrected"); S.h = (w - S.w0) % 4; save() end
      break
    end
  end
  local out, fx, fz, rx, rz = {}, DX[S.h], DZ[S.h], DX[(S.h + 1) % 4], DZ[(S.h + 1) % 4]
  for _, b in ipairs(res) do
    if isOre(b.name, b.tags) then
      local f, r, u = round(b.f), round(b.r), round(b.u) -- f/r/u = forward/right/up of the turtle
      out[#out + 1] = { S.x + f * fx + r * rx, S.y + u, S.z + f * fz + r * rz }
    end
  end
  return out
end

---------------------------------------------------------------- pocket remote
local function report()
  local d = { label = os.getComputerLabel() or ("#" .. os.getComputerID()), st = status, fuel = fuel(),
    lim = turtle.getFuelLimit(), free = freeSlots(), mode = gear.mode, chunk = gear.base == "chunky", ban = BAN }
  local left, max = toolLeft()
  if max then d.tool = math.floor(left * 100 / max) end
  if S then
    d.lane, d.lanes, d.prog, d.len, d.depth = S.lane, S.lanes, S.prog, S.length, S.depth
    d.dist, d.total, d.ores, d.paused = homeDist(), S.total, S.ores, S.paused
  end
  return d
end

local function command(c)
  if type(c) ~= "table" then return end
  if type(c.ban) == "table" then for w, on in pairs(c.ban) do setBan(w, on) end end
  if c.c == "home" and S then S.stop = true; S.paused = nil; save(); status = "going home: remote"
  elseif c.c == "pause" and S then S.paused = true; save(); status = "paused"
  elseif c.c == "resume" and S then S.paused = nil; save(); status = "mining"
  elseif c.c == "start" and not S then
    local d, l, n = tonumber(c.depth), tonumber(c.len), tonumber(c.lanes)
    if d and l and n and d >= 0 and l >= 1 and n >= 1 then gear.job = { d, l, n } end
  end
end

-- Puts the modem on for a moment: sends the status, takes a command if the pocket has one queued.
radio = function(listen)
  lastRadio = os.clock()
  if not gear.modemSlot or not KEY then if listen then sleep(listen) end; return end
  local ch, me = net.channel(KEY), os.getComputerID()
  withUpgrade(gear.modemSlot, "modem", function(m)
    if not m then return end
    m.open(ch)
    m.transmit(ch, ch, net.seal(KEY, "st", nil, report()))
    local timer = os.startTimer(listen or 1)
    while true do
      local ev = { os.pullEvent() }
      if ev[1] == "timer" and ev[2] == timer then break end
      if ev[1] == "modem_message" and ev[3] == ch then
        local kind, data = net.open(KEY, ev[5], me, lastSeq)
        if kind == "cmd" then
          local h = fs.open(SEQFILE, "w"); h.write(textutils.serialize(lastSeq)); h.close()
          command(data)
          m.transmit(ch, ch, net.seal(KEY, "st", nil, report()))
        end
      end
    end
    m.close(ch)
  end)
end

---------------------------------------------------------------- mining
local function inspectDir(dir)
  if dir == "u" then return turtle.inspectUp() elseif dir == "d" then return turtle.inspectDown() end
  turnTo(dir); return turtle.inspect()
end

-- Mines the whole connected ore vein around the current position (DFS, 6 neighbours).
local function vein(n)
  if n > VEIN_MAX then return end
  for _, dir in ipairs({ "u", "d", 0, 1, 2, 3 }) do
    local dx, dy, dz = 0, (dir == "u" and 1) or (dir == "d" and -1) or 0, 0
    if type(dir) == "number" then dx, dz = DX[dir], DZ[dir] end
    local k = key(S.x + dx, S.y + dy, S.z + dz)
    if not visited[k] then
      local has, b = inspectDir(dir)
      if has and isOre(b.name, b.tags) then
        local bx, by, bz = S.x, S.y, S.z
        if step(type(dir) == "number" and "f" or dir) then vein(n + 1); goTo(bx, by, bz) end
      else
        visited[k] = true
      end
    end
  end
end

local function mineTargets(list, cx, cy, cz)
  while #list > 0 do
    local bi, bd = 1, math.huge
    for i, p in ipairs(list) do -- nearest first
      local d = math.abs(p[1] - S.x) + math.abs(p[2] - S.y) + math.abs(p[3] - S.z)
      if d < bd then bi, bd = i, d end
    end
    local p = table.remove(list, bi)
    if not visited[key(p[1], p[2], p[3])] then
      if goTo(p[1], p[2], p[3], "xzy") then vein(0) end
    end
  end
  if not goTo(cx, cy, cz, "yzx") then error("Cannot get back to the tunnel", 0) end
end

local function work()
  status = "mining"
  while S.lane < S.lanes do
    local lx, even = S.lane * GAP, S.lane % 2 == 0
    while S.prog <= S.length do
      local cz = even and S.prog or (S.length - S.prog)
      local due = S.due or S.prog % STEP == 0 or S.prog == S.length
      if not goTo(lx, -S.depth, cz, "yzx") then
        S.due = due -- cell is blocked (someone's chest, bedrock): scan at the next one
      else
        S.due = nil
        if due then
          local t = scan()
          if t then mineTargets(t, lx, -S.depth, cz) end
        end
        if gear.mode == "branch" then vein(0); goTo(lx, -S.depth, cz) end
      end
      S.prog = S.prog + 1; save()
    end
    S.lane, S.prog = S.lane + 1, 0; save()
  end
end

---------------------------------------------------------------- entry point
local function newJob(depth, length, lanes)
  S = { x = 0, y = 0, z = 0, h = 0, depth = depth, length = length, lanes = lanes, lane = 0, prog = 0,
    ores = {}, total = 0 }
  save()
end

local function writeStartup()
  local h = fs.open(START, "w")
  h.write(('shell.run(%q, "resume")'):format("/" .. shell.getRunningProgram())); h.close()
end

local function clearJob()
  if fs.exists(STATE) then fs.delete(STATE) end
  S = nil
end

-- Runs (or resumes) the job in S; returns when the turtle is back home with everything unloaded.
local function runJob(resumed)
  if resumed then scan() end -- re-check heading before the first move
  if S.ret or S.stop then
    busy = false
    local ok, err = pcall(service, S.stop and "stop" or "resume trip")
    if not ok and err ~= "__STOP__" then error(err, 0) end
  end
  if not S.stop then
    local ok, err = pcall(work)
    if not ok and err ~= "__STOP__" then error(err, 0) end
    if ok then S.stop = true; save(); service("done") end
  end
  turnTo(0) -- face the original direction again, so a new job from the remote starts the same way
  status = ("home, ores this job: %d"):format(S.total)
  print(status)
  clearJob()
end

-- Waits at home for a "start" command from the pocket.
local function idle()
  if not gear.modemSlot or not KEY then
    if fs.exists(START) then fs.delete(START) end
    return false
  end
  print("Waiting for the remote (Ctrl+T to exit)")
  if status == "starting" then status = "waiting" end
  while not gear.job do radio(8); sleep(1) end
  local j = gear.job; gear.job = nil
  newJob(j[1], j[2], j[3])
  return true
end

local function usage()
  print("ntmmine <depth> <length> [lanes]")
  print("  e.g. ntmmine 40 64 3")
  print("ntmmine            - wait for remote")
  print("ntmmine key <KEY> - key from pocket")
  print("ntmmine ban|unban <ore> ...")
  print("ntmmine home | reset")
end

local function main(args)
  local cmd = args[1]
  if cmd == "reset" then clearJob(); if fs.exists(START) then fs.delete(START) end; return print("Reset") end
  if cmd == "key" then
    if not okNet then return print("ntmnet.lua missing, reinstall") end
    if not args[2] or #net.normKey(args[2]) < 8 then return print("ntmmine key <KEY from the pocket>") end
    net.saveKey(args[2]); return print("Key saved")
  end
  loadBan()
  if cmd == "ban" or cmd == "unban" then
    if not okNet then return print("ntmnet.lua missing, reinstall") end
    for i = 2, #args do setBan(args[i], cmd == "ban") end
    local t = {}
    for w in pairs(BAN) do t[#t + 1] = w end
    table.sort(t)
    return print("Banned: " .. (#t > 0 and table.concat(t, ", ") or "none"))
  end
  if cmd == "help" or cmd == "?" then return usage() end
  if fs.exists(SEQFILE) then
    local h = fs.open(SEQFILE, "r"); lastSeq = textutils.unserialize(h.readAll()) or {}; h.close()
  end
  S = load()
  if S and S.pend and fuel() < S.pend[4] then -- the last move happened before the reboot: fuel was spent
    S.x, S.y, S.z = S.x + S.pend[1], S.y + S.pend[2], S.z + S.pend[3]
  end
  if S then S.pend = nil; S.ores = S.ores or {}; S.total = S.total or 0 end
  local resumed = S ~= nil
  if not S and tonumber(cmd) then
    local depth, length, lanes = tonumber(args[1]), tonumber(args[2]), tonumber(args[3] or 1)
    if not length or depth < 0 or length < 1 or not lanes or lanes < 1 then return usage() end
    newJob(depth, length, lanes)
  elseif S and cmd == "home" then
    S.stop = true; S.ret = nil; S.paused = nil
  elseif S and cmd ~= "resume" then
    print("A job exists (ntmmine reset to drop it). Resuming..."); sleep(1)
  end
  if S then save() end
  detectGear()
  if not S and not (gear.modemSlot and KEY) then
    if fs.exists(START) then fs.delete(START) end
    if cmd ~= "resume" then usage() end
    return
  end
  writeStartup()
  local ok, err = pcall(function()
    if S then runJob(resumed) end
    while idle() do runJob(false) end
  end)
  if not ok then
    status = "error: " .. tostring(err)
    pcall(radio)
    error(err, 0)
  end
  print("Done")
end

if ... == "__test__" then return { isOre = isOre, banned = banned, command = command, report = report, loadBan = loadBan, setS = function(s) S = s end } end
main({ ... })
