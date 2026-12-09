# StoryData.lua generator

`../../StoryData.lua` is generated from AllTheThings' database so storyline
achievements route without AllTheThings loaded. To regenerate (new patch):

    npm install fengari
    node --max-old-space-size=6000 run.js extract.lua <ATT>/db/Standard/Categories/Zones.lua <ATT>/db/Standard/Categories/ExpansionFeatures.lua
    copy out.lua ..\..\StoryData.lua

Run it from this folder. `extract.lua` keeps criteria of achievements with
awp >= 120000 (Midnight) and the quest chains behind them.

Storylines whose achievement criterion is the final quest itself (no criteria
data in ATT) are seeded by quest ID in `SEED_QUESTS` in extract.lua.
