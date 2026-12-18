# game-new

The new game, restarted from scratch on 2026-12-13 (omivie). Synced by Rojo into the place **Gameeee** (placeId 92802777016008, universe 10786522329). The old game in `src/` at the repo root is untouched.

So far it holds one feature: the fireball (Ember Bolt), ported from the old game as a standalone system.
- Press 1 to equip the Ember Bolt tool (hotbar slot 1). Click to charge (quick click latches, hold to grow); release or click again: far throw. Right click while charging: lob into a burning crater. Unequipping cancels the charge.
- Server owns the charge clock, cooldown, flight, hits and damage; every remote argument is validated.
- `src/server/TestDummies.server.luau` spawns 3 dummies, only when running in Studio.

## Commands (run inside this folder; tools come from the repo's rokit.toml)
```sh
rojo serve                     # then Connect in Studio's Rojo plugin, with Gameeee open
stylua --check src && selene src
rojo sourcemap -o sourcemap.json && luau-lsp analyze --platform roblox --sourcemap sourcemap.json --defs @roblox=globalTypes.d.luau src
```
