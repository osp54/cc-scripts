-- Run from this folder: lua5.4 test.lua
local model, chosen, moved = {}, {}, {}
local config
local answers = { "0", "1", "1", "1", "1" }
local env = setmetatable({
  peripheral = {
    getNames = function() return { "input", "nitric", "peroxide", "sulfuric", "monitor" } end,
    hasType = function(name) return name ~= "monitor" end,
    wrap = function(name)
      assert(name == "input")
      return {
        list = function() return model end,
        getItemDetail = function(slot) return model[slot] end,
        pushItems = function(target, slot)
          chosen[slot] = target
          if slot == 1 then return 0 end -- full peroxide buffer
          if slot == 5 then error("Detached") end
          moved[slot] = true
          return 1
        end,
      }
    end,
  },
  fs = { open = function(_, mode)
    if mode == "r" and not config then return nil end
    return { write = function(v) config = v end, readAll = function() return config end, close = function() end }
  end },
  textutils = { serializeJSON = function(v) return v end, unserializeJSON = function(v) return v end },
  print = function() end, write = function() end,
  read = function() return assert(table.remove(answers, 1)) end,
  sleep = function() error("one cycle", 0) end,
}, { __index = _G })

local run = assert(loadfile("ntmsort.lua", "t", env))
run()
run("setup")
assert(config.input == "input" and config.nitric == "sulfuric") -- selected names are bound in role order
config = { input = "input", peroxide = "peroxide", sulfuric = "sulfuric", nitric = "nitric" }
local function tagged(tag) return { tags = { [tag] = true } } end
model = {
  tagged("c:ores/iron"), tagged("c:raw_materials/uranium"), tagged("c:ores/zinc"),
  tagged("c:raw_materials/coal"), { name = "ntmspace:nickel_salts" },
  tagged("c:ores/lithium"), { name = "ntmspace:mineral_dust" },
  { tags = { ["c:ores/iron"] = true, ["c:ores/zinc"] = true } },
  tagged("ntmspace:ores/ore_mineral"),
}
local ok, err = pcall(run)
assert(not ok and err == "one cycle")
assert(chosen[1] == "peroxide" and not moved[1])
assert(chosen[2] == "sulfuric" and moved[2])
assert(chosen[3] == "nitric" and moved[3])
assert(not chosen[4] and chosen[5] == "nitric" and not moved[5])
assert(chosen[6] == "sulfuric" and moved[6])
assert(not chosen[7] and not chosen[8])
assert(chosen[9] == "peroxide" and moved[9])
print("sorter ok")
