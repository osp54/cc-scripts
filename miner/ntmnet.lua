-- ntmnet: signed messages between ntmmine turtles and the ntmpocket remote.
-- HMAC-SHA256 with a shared key: nobody without the key can send commands or fake a status.
-- Messages carry no coordinates (only distance from home), and the modem has no distance (server mixin).
local band, bxor, bnot, rrot, rsh = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift
local M32 = 4294967296

local K = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function sha256(msg)
  local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
  local bits = #msg * 8
  local len = {}
  for i = 8, 1, -1 do len[i] = string.char(bits % 256); bits = math.floor(bits / 256) end
  msg = msg .. "\128" .. string.rep("\0", (55 - #msg) % 64) .. table.concat(len)
  local w = {}
  for c = 1, #msg, 64 do
    for i = 0, 15 do
      local a, b, d, e = msg:byte(c + i * 4, c + i * 4 + 3)
      w[i + 1] = ((a * 256 + b) * 256 + d) * 256 + e
    end
    for i = 17, 64 do
      local x, y = w[i - 15], w[i - 2]
      local s0 = bxor(rrot(x, 7), rrot(x, 18), rsh(x, 3))
      local s1 = bxor(rrot(y, 17), rrot(y, 19), rsh(y, 10))
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % M32
    end
    local a, b, cc, d, e, f, g, hh = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
    for i = 1, 64 do
      local S1 = bxor(rrot(e, 6), rrot(e, 11), rrot(e, 25))
      local ch = bxor(band(e, f), band(bnot(e), g))
      local t1 = (hh + S1 + ch + K[i] + w[i]) % M32
      local S0 = bxor(rrot(a, 2), rrot(a, 13), rrot(a, 22))
      local maj = bxor(band(a, b), band(a, cc), band(b, cc))
      local t2 = (S0 + maj) % M32
      hh, g, f, e, d, cc, b, a = g, f, e, (d + t1) % M32, cc, b, a, (t1 + t2) % M32
    end
    h[1], h[2], h[3], h[4] = (h[1] + a) % M32, (h[2] + b) % M32, (h[3] + cc) % M32, (h[4] + d) % M32
    h[5], h[6], h[7], h[8] = (h[5] + e) % M32, (h[6] + f) % M32, (h[7] + g) % M32, (h[8] + hh) % M32
  end
  local out = {}
  for i = 1, 8 do
    local v = h[i]
    out[i] = string.char(math.floor(v / 16777216) % 256, math.floor(v / 65536) % 256, math.floor(v / 256) % 256, v % 256)
  end
  return table.concat(out)
end

local function hmac(key, msg)
  if #key > 64 then key = sha256(key) end
  key = key .. string.rep("\0", 64 - #key)
  local ip, op = {}, {}
  for i = 1, 64 do
    local b = key:byte(i)
    ip[i], op[i] = string.char(bxor(b, 0x36)), string.char(bxor(b, 0x5c))
  end
  return sha256(table.concat(op) .. sha256(table.concat(ip) .. msg))
end

local function hex(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end

local M = { sha256 = sha256, hmac = hmac, hex = hex, KEYFILE = "/.ntmkey" }

function M.normKey(k) return (k or ""):upper():gsub("[^%w]", "") end

function M.loadKey()
  if not fs.exists(M.KEYFILE) then return nil end
  local h = fs.open(M.KEYFILE, "r"); local k = h.readAll(); h.close()
  k = M.normKey(k)
  return #k >= 8 and k or nil
end

function M.saveKey(k)
  local h = fs.open(M.KEYFILE, "w"); h.write(M.normKey(k)); h.close()
end

-- Blacklist word for a block/item name: ore_lignite_deepslate -> lignite, deepslate_iron_ore -> iron.
function M.oreWord(n)
  n = n:lower():gsub("^.-:", ""):gsub("[^%w_]", "")
  n = n:gsub("^deepslate_", ""):gsub("_deepslate$", ""):gsub("^ore_", ""):gsub("_ore$", "")
  return n
end

function M.newKey()
  local abc, k = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", {}
  math.randomseed(os.epoch("utc") + os.getComputerID() * 7919 + math.floor(os.clock() * 1000))
  for i = 1, 12 do
    local n = math.random(1, #abc)
    k[i] = abc:sub(n, n)
  end
  return table.concat(k)
end

function M.channel(key)
  local h = sha256("ch:" .. key)
  return 1000 + (h:byte(1) * 256 + h:byte(2)) % 60000
end

local function signed(key, m)
  return hex(hmac(key, table.concat({ m.p, tostring(m.from), tostring(m.to), m.kind, tostring(m.seq), m.body }, "|")))
end

function M.seal(key, kind, to, data)
  local m = { p = "ntm1", from = os.getComputerID(), to = to, kind = kind, seq = os.epoch("utc"),
    body = textutils.serialize(data) }
  m.mac = signed(key, m)
  return m
end

-- Returns kind, data, from for a valid fresh message addressed to `me` (or broadcast); nil otherwise.
-- `last` (sender -> last seq) rejects replays.
function M.open(key, m, me, last)
  if type(m) ~= "table" or m.p ~= "ntm1" or type(m.body) ~= "string" or type(m.mac) ~= "string"
      or type(m.seq) ~= "number" or type(m.kind) ~= "string" then return nil end
  if m.to ~= nil and m.to ~= me then return nil end
  if signed(key, m) ~= m.mac then return nil end
  if math.abs(os.epoch("utc") - m.seq) > 120000 then return nil end
  if last then
    if last[m.from] and m.seq <= last[m.from] then return nil end
    last[m.from] = m.seq
  end
  return m.kind, textutils.unserialize(m.body), m.from
end

return M
