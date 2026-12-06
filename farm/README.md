# Hemp and sugar-cane farm

A mining turtle with a pickaxe flies a rectangular zigzag. Its dock is immediately before the first tile, on the same flight level. The field extends forward and to the turtle's left. The first rows are HBM hemp, the rest are sugar cane. The flight level must be exactly two blocks above the planted bases. Keep that layer clear of torches and blocks; grown cane in it is cut on the way.

Put a vanilla barrel directly below the dock and attach a powered AE2 ME Import Bus to a free side of the barrel. Keep spare coal or charcoal inside the turtle. The turtle unloads hemp and sugar cane into the barrel and waits at the dock if the barrel or ME system backs up.

```
wget run https://raw.githubusercontent.com/osp54/cc-scripts/main/install.lua farm
ntmfarm setup 9 11 13
ntmfarm once
ntmfarm
```

Setup takes width, hemp rows, cane rows, and an optional pause in seconds (default 120). Use zero rows for a crop you do not grow. The turtle harvests the upper half of tall hemp, leaving HBM's regrowing base. Sugar cane is cut above its base block. Neither crop requires replanting. Use `ntmupdate farm` for updates.

The turtle saves its position after every move. When its chunk unloads mid-pass, the reboot flies it back to the dock and the farm goes on. Without a saved position (first start, or after `ntmfarm setup`) it must start above its barrel facing into the field. If you carry it back by hand, place it above the barrel facing the field. Label the turtle before picking it up to keep its files. The farm must be in ticking chunks for plants to grow.
