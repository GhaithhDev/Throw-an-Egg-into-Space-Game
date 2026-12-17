# Throw an Egg into Space

A Roblox simulator forked from Steal an Egg (Rojo syncs `src/`, UI and models
live in the place file). The stealing loop is gone; the core loop is throwing.
The throw, Power and reveal code comes from `Throw Food for Animals`, where the
throw is horizontal. Here it goes **up**.

## Core loop

1. **Train.** The player does bicep curls with a barbell at the curl station on
   their plot. Curling earns **Power**, the throwing stat. Better barbells earn
   it faster.
2. **Throw.** Standing **anywhere in the hub**, the player presses the **Throw
   Egg** HUD button. A timing bar starts sweeping; a second press stops it and
   throws the egg.
3. **Rise.** The egg goes up through the areas, which are **stacked vertically**
   above the hub. Power and the timing bar decide how high it gets.
4. **Transform.** There is exactly **one egg per area**. Every throw starts with
   the **first area's egg** (GreenFields), whatever the player's Power. Each time
   the egg crosses into the next area it transforms into that area's egg.
5. **Land.** The egg peaks, then falls back to the hub next to the player. It
   stays the egg of the **furthest area it reached**; falling back down through
   lower areas never changes it.
6. **Hatch.** It hatches **on the spot** and reveals an animal rolled from that
   furthest area. The animal goes to the inventory, the player places it in
   their pen, and it earns Cash.
7. Cash buys better barbells, base upgrades, trails and auras; rebirth
   multiplies. Then train and throw higher.

## Requirements to keep true

- **Nothing stops the egg.** The throw can start from any spot in the hub, so the
  flight is scripted (CFrame-driven, anchored, no collision, no raycasts along
  the path). Floors, walls and decorations of any area are passed through.
  Never make the flight physical.
- **The area reached decides the prize**: both which egg lands and which animals
  it can hatch. Nothing else picks the area.
- **The server decides, the client presents.** The client sends only the timing
  section. The server works out the height, area, animal, size and mutation.
- **The first area is the ground.** GreenFields runs from the hub floor up to the
  second area, so a Power-0 throw still lands a GreenFields egg.
- **Areas are data.** Order, height, Power needed, egg and animals all sit in
  `AreasConfig`. Adding an area means adding an entry, an egg model and its map
  folder; no throw code changes.
- **One throw at a time** per player, and not while training, riding or dead.

## Removed on purpose (don't bring back)

Egg nests, egg guards, carrying and stealing eggs, the night reset, freeze
guards, eggs in the inventory, growing eggs in the base, bats, Eternal egg
spawns, and the Speed stat (Power replaces it; everyone walks at one speed).

## UI and models: prebuilt, not runtime-built

Templates are built in Studio under `ReplicatedStorage.Shared.Assets` and
cloned by scripts, which only fill in text, size and position. They exist only
in the place file, so say so when a change needs the place saved.

Animals and eggs are the exception: their ~580 models (with Gold, Diamond and
Rainbow versions) stay in `ServerStorage.ServerAssets` and reach a client one at
a time through `TemplateLoans`, so joining doesn't download them all.

The areas are stacked by `tools/StackAreas.luau` and the player's throw and curl
animations are built by `tools/EggAnimations.luau`; both can be rerun in Edit mode.

## Code structure

- `init.server.luau` / `init.client.luau` require every ModuleScript under their
  folder and register it by Name, so module names must be unique.
- A system is a folder: one controller running phases in order, plus a module
  per phase (`src/client/Throw` is the pattern).
