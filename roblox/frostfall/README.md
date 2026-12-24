# Frostfall

You are winter. Click blooming meadows to freeze them, spend snowflakes in an upgrade tree, and later
freeze whatever you walk over.
Six meadows, two helpers, about 30 to 45 minutes solo (simulated, not playtested).

## Play it
1. Open `Frostfall.rbxlx` in Roblox Studio.
2. Press Play (F5). Walk with WASD, click to freeze, Tab for upgrades, Q for Cold Snap (once bought).

Saving needs a published game with Studio API access enabled; without it the game still runs.

## Optional: models and sound
- Models: Studio, Import 3D, `assets/models/Fox.fbx` and `Owl.fbx`. Put each result as a Model named
  `Fox` or `Owl` inside a Folder `ReplicatedStorage.Models`. Without them, simple built-in shapes are used.
  Keep the part names (Body, Head, Tail, WingL, FootFL and so on): `src/world/CritterAnim.luau` animates them by name.
- Sound: upload the files in `assets/audio` and paste the ids into `src/world/AssetIds.luau`
  (or the AssetIds script in Studio). Without them there is no music.

## Build from source
`rojo build default.project.json -o Frostfall.rbxlx`
`tools/make_models.py` (Blender) and `tools/make_audio.py` (numpy, ffmpeg) rebuild the assets.
