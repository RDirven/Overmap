# Overmap

A fully customizable, click-through map overlay in the style of Diablo 2, for **WoW Forever** and **Retail**.
Press a key and your zone is drawn over the world. Press it again (or let go of a hold key) and it is gone.

Unlike other overlay addons, it does **not** borrow the game's world map: it draws the map art itself.
So it never taints the UI, it works in combat, and your normal map (M) is not changed.

## Features

- **Toggle or hold**: one key to switch it on and off, or a key that shows it only while held.
- **Opacity**: separate sliders for the map, the markers and a dark background, plus a lower opacity while you move.
  Keys for more or less opacity on the fly.
- **Diablo look**: "Glow" drawing (additive), black-and-white with any colour tint, and **fog of war**
  (only the parts of the zone you have explored are drawn).
- **Shape**: square, oval or diamond, with hard, soft or very soft edges. Markers fade out along the edge too.
- **Size, scale, position and layer**: hold Shift over the map to drag it, resize it from the corner,
  zoom with the mouse wheel or pan with the right button. Middle-click puts the view back.
- **Zoom and follow me**: keeps you in the middle, like a minimap, with smooth zoom (keys for zoom in and out).
- **Markers**: quests, rares and treasures, points of interest, flight masters, party and raid (class colours),
  your corpse and your map pin. Names show on hover without catching your clicks.
- **GatherMate2**: if you have it, your saved herb, ore, fishing and treasure spots show on the overlay.
  Turn on "Node names as labels" to see each node's name under it without hovering.
- **Waypoints**: `/way 45.2 67.8 ore spot` puts a waypoint on the overlay. It clears itself when you get there.
- **Farming**:
  - **Node memory**: every herb and ore you gather is saved and shown, no GatherMate2 needed
    (`/om clearnodes` removes them on this map).
  - **Dim after gathering**: a node you just gathered is drawn faint for a few minutes, so you see which spots
    cannot be back yet.
  - **Farm counter**: a small window with the nodes of this session, per name and per hour
    (drag it, right-click or `/om farm reset` to reset).
  - **Route**: your farm marks (raid icons with a label, saved per zone) joined in the order you placed them,
    as a dotted loop with numbers. The next mark on your route is bigger.
  - **Walked trail**: shows which part of your route you have done, kept over reloads.
  - All of this also shows in minimap mode.
- **Minimap mode**: shows the game's own minimap big instead of the world map. It works where the world map
  hides your position. Its opacity works through the shape mask
  (in steps of 10%), since the game draws no minimap terrain when the minimap itself is see-through. Switch with `/om mode` or the "Show" option; the wheel and zoom keys zoom the minimap.
- **Presets**: Minimap, Diablo, See-through, Farming and Corner, plus your own (`/om save <name>`, `/om load <name>`).
- **Button bag**: while the minimap is in the overlay (or hidden), your addons' minimap buttons sit in a bag.
  Click it to show them; they go back to the minimap when the overlay closes. Drag the bag anywhere; size,
  opacity when the mouse is not on it (full on hover) and a lock are in the options.
- Hide the minimap while it is open, hide it in combat, zone name and coordinates.

## Getting started

1. Copy the `Overmap` folder to `World of Warcraft\_<flavor>_\Interface\AddOns\`.
2. Bind a key in the options (`/om` > Keys): click "Overlay key", press a key or controller button, and choose
   "Tap" (on / off) or "Hold" (shown while held). "Switch look key" goes through the looks you tick next to it.
   `/om bind TAB` (tap) and `/om hold <key>` work too.
3. `/om` opens the options. The map stays visible while you change them.

## Commands

| Command | |
| --- | --- |
| `/om` | options |
| `/om toggle`, `show`, `hide` | the overlay |
| `/om mode map \| minimap` | world map or minimap |
| `/om preset minimap \| diablo \| overlay \| farming \| corner` | load a preset |
| `/om save <name>`, `/om load <name>` | your own presets |
| `/om bind <key>`, `/om hold <key>` | bind a key |
| `/om mark [1-8] [label]` | farm mark at your position |
| `/om unmark`, `/om clearmarks` | remove the nearest / all marks on this map |
| `/om cleartrail` | clear the walked trail |
| `/way x y [label]`, `/way clear` | waypoint on your current map (`/om way` if another addon such as TomTom owns `/way`) |
| `/om center`, `/om reset` | back to the middle / default settings |

## Good to know

- In dungeons and raids the game hides your position, so the arrow, follow me and the trail stop there.
  The map itself is still drawn.
- Markers of other addons (Questie, HandyNotes) are not drawn (GatherMate2 is), since this overlay is not the game's world map.
- If the addon shows as "out of date", check your game's number with `/dump select(4, GetBuildInfo())`
  and add it to the `## Interface:` line in `Overmap.toc`.
