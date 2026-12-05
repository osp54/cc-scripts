# cc-scripts

Scripts for CC: Tweaked (Minecraft 1.21), made for a pack with HBM's NTM and Advanced Peripherals.

| Script | Runs on | What it does |
|---|---|---|
| [`miner`](miner/README.md) | turtle | Ore mining with a Geo Scanner, auto-resume, returns home |
| [`remote`](miner/README.md#remote) | pocket computer, computer | Status and signed commands for the mining turtles |
| [`power`](power/README.md) | computer + monitor | HBM power grid: stored energy, production, consumption, graph |
| [`sorter`](sorter/README.md) | computer + wired modems | Routes ores to peroxide, sulfuric and nitric crystallizers |
| [`farm`](farm/README.md) | mining turtle + barrel | Harvests hemp and sugar cane into an ME Import Bus buffer |

## Install

```
wget run https://raw.githubusercontent.com/osp54/cc-scripts/main/install.lua
```

A turtle gets `miner`, a pocket computer gets `remote`, a computer asks. To choose, add the name: `... install.lua power`.

- `ntmupdate` updates everything installed on this device.
- `ntmupdate power` also installs one more script.

## Adding a script

Put it in its own folder and add it to `SCRIPTS` and `ORDER` in `install.lua` (and to `menu`, if a computer should offer it). Self-checks: `lua5.4 test.lua` in the root and in each folder.
