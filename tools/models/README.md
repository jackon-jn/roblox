# Affinity character models

**Stopped 2026-12-08:** the user did not want realistic ("humanised") AI avatars. Affinities now get toon looks on the blocky Roblox body (`src/shared/Affinity/ToonLooks.luau`, art from `tools/looks/`). These tools and the 36 recipes stay for reference.

AI-generated character models for every affinity (65 affinities, a boy and a girl each = 130), plus accessory meshes (wings, halos, tails...). Nothing in this folder is synced into the game; these are the tools that made the models and that copy them between places.

The models live in the local place `AbilityTest.rbxl`:

- `ServerStorage.AffinityModels.<AffinityId>_<Boy|Girl>`: one R15 Model per affinity and gender (ids from `src/shared/Affinity/Affinities.luau`, e.g. `CelestialStar_Girl`).
- `ServerStorage.AffinityExtras.<Family>.<Piece>`: accessory MeshParts. Attributes: `Attach` (body part name), `Offset` (CFrame relative to that part; front is -Z), `Default` (true = every affinity of the family wears it).
- A model whose extras differ from its family defaults has a string attribute `Extras`: a comma list of `<Family>.<Piece>` that replaces the defaults (empty string = none). `extras.json` is the readable copy.

A place cannot be copied into another place, and the assets are owned by the Roblox account that generated them. So each model is saved as a recipe (asset ids and sizes) in `recipes/`, and rebuilt from that.

## Files

| File | What it does |
|---|---|
| `make_prompts.py` → `prompts.json` | One generator prompt per model. After the first run, edit `prompts.json` by hand for retries. |
| `mcp.py` | Small client for Studio's MCP server, so the scripts below can run for hours without Claude. |
| `batch.py` | Generates avatars from `prompts.json`, 2 at a time (the service refuses a third job), and stores them in `ServerStorage.AffinityModels`. |
| `make_extras.py` → `extras.json` | Which extras each affinity wears (family defaults and overrides). |
| `review.py` | `show` lines up models wearing their extras in `Workspace.Review` for a screenshot; `attrs` writes the `Extras` attributes. |
| `export.luau`, `export.py` → `recipes/<Name>.json` | Recipe of one model: its 15 MeshParts (MeshId, Size, SurfaceAppearance maps, attachments) and its extras. |
| `build.luau`, `build.py` | Rebuilds models from recipes in any open place (Edit mode). |

All scripts need Roblox Studio open with the place loaded. They pick the Studio window by its name and refuse to run if it is not found exactly once.

## Regenerate a model

1. Edit its prompt in `prompts.json`.
2. Delete the old model from `ServerStorage.AffinityModels` in `AbilityTest.rbxl`.
3. `python3 batch.py Valkyrie_Boy` (several names are fine; `all` makes every missing model).
4. Look at it: `python3 review.py show Valkyrie_Boy`, then take a screenshot from about `(0, 5.5, -57)` looking at `(0, 4.8, -40)`.
5. `python3 review.py attrs`, then `python3 export.py Valkyrie_Boy`.

One avatar takes 5 to 10 minutes. The generator answers "Request timeout" after a few minutes but keeps working; `batch.py` waits for the model to appear in Workspace. A prompt refused by moderation is logged and skipped: reword it. Each generation uploads assets to the Roblox account logged in to Studio.

## Export

`python3 export.py all` rewrites every recipe. To export one by hand, paste `export.luau` into Studio MCP `execute_luau` (Edit) with `NAME` and `EXTRAS` set; it returns the JSON.

## Rebuild in another place (Test, a dev place)

Open the place in Studio (Edit mode, not playing), then:

```sh
python3 build.py "omivie dev" AffinityModels all        # every recipe
python3 build.py "Test (placeId: 119765752663302)" AffinityModels Angel_Boy Angel_Girl
```

The first argument is the Studio window name as `list_roblox_studios` shows it. This makes `ServerStorage.AffinityModels.<Name>` as a Folder of the 15 MeshParts (anchored, T-pose around the origin, each with its attachments and a `SurfaceAppearance`), and creates any missing `ServerStorage.AffinityExtras` piece with its attributes. An existing model of the same name is replaced; existing extras are kept. The rebuilt copy is a Folder of parts, not a rigged Model (no Humanoid, joints or bones): the Avatar system puts the meshes on a character.

In `Test`, follow the team rules first (it is the shared place). To build by hand, paste `build.luau` into `execute_luau` with the recipe JSON between `[==[[` and `]]==]`.

`build.luau` uses `AssetService:CreateMeshPartAsync`, which works in Edit mode only from the command bar, a plugin or MCP. The place's owner must be allowed to use the assets (same account or group).
