# Eagle-1

The aircraft over Eagle attacks in third person. Contributed by [carloscavalo](https://github.com/carloscavalo) in pull request 10: the model, the engine flames and the flight. Earlier inspiration for flybys: yukiorsrs. The contribution was made with assistance from OpenAI ChatGPT.

## Model

`res/eagle_01.unit` is geometry adapted from the Pelican of the game: 4,981 vertices, 2,589 triangles, 8 sections, with the original textures. The unit has a name of its own, `eyesofliberty/eagle_01` in bundle `68e5a323f59aa64c`, so the Pelican of the extraction is unchanged. All rights to the original game assets remain with the respective rights holders.

The particles inside the unit point at `engine_silent`, which draws `engine_transparent`: nothing. The visible flames are `engine_fx`, one linked to each nozzle by `src/eagle.lua`.

## Code

`src/eagle.lua` listens to `setup_slave` of `AirstrikeComponent`, `NapalmstrikeComponent` and `StrafingrunComponent`, which every machine of a lobby runs for each attack. The option is `eagle_flybys` in the Picture group.
