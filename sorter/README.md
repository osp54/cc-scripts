# HBM ore sorter

Use one CC computer and four wired inventories. The input chest receives mixed ores. Each of the other three chests feeds a crystallizer through a hopper. Set the machines to peroxide, sulfuric acid and nitric acid respectively. Connect the computer and all chests with wired modems and activate each chest modem. The modem shows the inventory name when enabled.

```
wget run https://raw.githubusercontent.com/osp54/cc-scripts/main/install.lua sorter
ntmsort setup
ntmsort
```

Choose the input, peroxide, sulfuric and nitric chests in order. The program starts on reboot after setup. Use Ctrl+T to stop it before rerunning setup. Update with `ntmupdate sorter`.

The sorter uses the ore and raw-material tags from HBM Continuum 1.0.7 and NTM Space 1.0.4. Items with no route and items waiting for a full or disconnected buffer stay in the input chest. The other lines keep working. Route items with multiple possible liquids, such as Space mineral dust, by hand.

An optional monitor directly touching the computer shows the queue (`Q`), items transferred since launch (`>`), and items with no route (`OTHER`). `JAM` means the buffer could not accept all items during the last pass. `OFF` means the buffer disconnected. A single normal monitor at half scale fits the display.
