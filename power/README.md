# HBM power grid monitor

Shows stored energy, charge and discharge, production and consumption, time to full or empty, and a graph. No coordinates are read or shown, nothing is sent over the network.

Connect to the computer, directly or through wired modems (right-click each modem on a device to enable it):

- a **monitor**, 3x2 or larger to see the graph (an advanced one for colour);
- one **Power Gauge** placed in the grid instead of a cable;
- the **battery sockets** (bottom layer) or FEnSUs, one connection each.

Production and consumption need exactly one gauge, with all connected batteries in the same network. With several gauges each one's flow is shown instead. A battery whose mode is switched by redstone can make the numbers wrong: computers see only the no-signal mode. Legacy batteries are assumed to be in input mode.

`ntmpower` starts by itself after a reboot; hold Ctrl+T to stop it.
