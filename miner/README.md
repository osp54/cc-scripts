# Mining turtle and remote

A mining turtle for CC: Tweaked + Advanced Peripherals (Minecraft 1.21), with a pocket-computer remote.

- The Geo Scanner finds ores within a radius of 8; the turtle digs only the ores and mines each vein completely. Without a scanner it falls back to plain branch mining.
- The Chunk Controller keeps the turtle's chunk loaded. The turtle swaps the scanner and the modem in temporarily.
- After a reboot or server restart, it resumes from where it stopped. It also corrects its heading using the scanner.
- It returns home when the inventory is full, fuel is low, or the pickaxe is nearly broken.
- It never digs chests, barrels, computers, turtles, oil or asbestos; it goes around them.
- The remote shows status, fuel, pickaxe, progress and ores, and sends Home / Pause / Resume / Start commands.
- Messages are signed with HMAC-SHA256 using a shared key, so other players cannot control your turtle. Coordinates are never sent, only the distance from home.

## Install

```
wget run https://raw.githubusercontent.com/osp54/cc-scripts/main/install.lua
```

The same command works on a turtle and on a pocket computer. To update later, run `ntmupdate`.

## Turtle

- **Equipment:** a pickaxe on one side and a Chunk Controller on the other. Put the Geo Scanner and an ender (or wireless) modem in slots 15 and 16.
- **HBM ability pickaxes** (desh, schrabidium, ...) work when the server has a `computercraft:tool` turtle upgrade for them. The active preset is used: silk touch or luck alone is the safe choice (the program follows veins itself). Avoid hammer, explosion and vein miner presets: they break extra blocks, and vein miner skips only plain stone, so it also spreads through deepslate, dirt and tuff, including walls nearby.
- **Placement:** the turtle faces the mining direction. The output chest sits directly behind it; a fuel chest above it is optional. Any block with an item inventory works as the output: Sophisticated Storage chests and barrels, a storage controller, AE2 or Refined Storage interfaces. Stone and banned items are left in the tunnel before each trip home.
- **Commands:**
  - `ntmmine 40 64 3`: dig down 40 blocks, then mine 3 lanes of 64 blocks each, 16 blocks apart, to the right.
  - `ntmmine`: wait for a job from the remote.
  - `ntmmine key <KEY>` sets the remote key; `ntmmine home` sends the turtle home; `ntmmine reset` clears the current job.
  - `ntmmine ban lignite` / `ntmmine unban lignite`: ore blacklist (`ntmmine ban` shows it; lignite is banned by default). Banned ores are not searched for; pieces dug on the way are thrown out when the inventory is full.

## Remote

Use a pocket computer with an ender modem (or a wireless one, which has a range of about 64 blocks).

- `ntmpocket key` shows the key to enter on the turtles.
- `ntmpocket` opens the screen. Keys `1`–`9` pick a turtle; then `H` / `P` / `R` / `S` / `B`. Tapping works too. Tap an ore (or press `X`) to ban or unban it.

Turtles check in about every 20 seconds, so a command is delivered at the next check-in.
