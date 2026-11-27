-- Installer: wget run https://raw.githubusercontent.com/osp54/cc-hybrid-miner/main/install.lua
-- Turtle gets ntmmine, pocket/computer gets ntmpocket. Run again to update.
local BASE = "https://raw.githubusercontent.com/osp54/cc-hybrid-miner/main/"
local files = turtle and { "ntmnet.lua", "ntmmine.lua" } or { "ntmnet.lua", "ntmpocket.lua" }

for _, f in ipairs(files) do
  local r, err = http.get(BASE .. f .. "?t=" .. os.epoch("utc"))
  if not r then error("Download failed: " .. f .. ": " .. tostring(err), 0) end
  local body = r.readAll(); r.close()
  local h = fs.open("/" .. f, "w"); h.write(body); h.close()
  print("ok  " .. f)
end
local h = fs.open("/ntmupdate.lua", "w")
h.write(('shell.run("wget", "run", %q)'):format(BASE .. "install.lua")); h.close()

if turtle then
  -- a label keeps the program, fuel and key when the turtle is broken and picked up
  if not os.getComputerLabel() then os.setComputerLabel("Miner-" .. os.getComputerID()) end
  if not fs.exists("/.ntmkey") then
    write("Remote key from the pocket (Enter = none): ")
    local k = read()
    if k ~= "" then shell.run("/ntmmine.lua", "key", k) end
  end
  print("Start: ntmmine <depth> <length> [lanes]")
  print("   or: ntmmine   (wait for the remote)")
else
  if pocket and not os.getComputerLabel() then os.setComputerLabel("Remote-" .. os.getComputerID()) end
  shell.run("/ntmpocket.lua", "key")
  print("Start the remote: ntmpocket")
end
print("Update later: ntmupdate")
