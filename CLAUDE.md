# Rules for this repository

**Name and id.** The mod is Eyes of Liberty, id `alomare.eyesofliberty` since 1.0.0 (repo `Alomare/HD1-EyesOfLiberty`, renamed from `HD1-UnleashedCamera`; the folder is `Modding/Mods/Session/EyesOfLiberty`). From 0.8.0 to 0.9.1 it was Unleashed Camera, id `alomare.unleashedcamera`, and until 0.7.0 Integrated Third Person, id `alomare.integratedthirdperson`. Obsidian refuses an update whose id differs from the installed one (`core/src/updates.rs` stage), so old installs stay on their last version until the player removes them; while an old id is loaded, this mod stays off (`env.off`). Custom Crosshair and Better HUD import the newest id first and the older ones after; Enhanced Visuals loads after `alomare.eyesofliberty` only.

**Branches.** `dev` and `main` carry the third person camera only. First person (`src/viewmodel.lua`, `src/fpanim.lua`, `src/pose.lua`, the First person options) lives on `firstperson`, which merges `dev` and is released only as betas (`v<next minor>-beta.N`, tagged on `firstperson`). The commit on `dev` that took first person out is merged into `firstperson` with `-s ours`, so merging `dev` there brings later changes without deleting it.

**Every release has a changelog.** Before tagging, add a section for the version to `CHANGELOG.md`, headed `## <version>`. Each change is one list item, starting `- New:`, `- Changed:`, `- Fixed:` or `- Removed:`, and describes the change briefly and directly. The shared Release workflow publishes that section as the release notes on GitHub, and stops if the section is missing or breaks the rules for public text.

**Split screen** (`src/split.lua` and `src/split_*.lua`, missions only). View 1 is the game's viewport with the modules as main.lua loads them; each other view is a viewport of the same world (template `eol_split`) with a copy of the modules in `slot.PER_PLAYER` (`src/slot.lua`). What to keep in mind:

- A module that holds what one player sees starts with `local slot = obsidian.module("src/slot")` and `local obsidian, g = slot.obsidian, slot.g`, is listed in `slot.PER_PLAYER`, and reads the camera with `g("CameraManager")`, this player with `env.api.game.my_unit()`. Never read `rawget(_G, "CameraManager")` there.
- Asking the engine for a viewport template it doesn't have ends the game. The render configs carry the marker `eol_split = true` in `settings`, and `split.has_template()` asks for it first. `tools/build_render.py` builds the two render configs here; the template itself is in `tools/split_view.py` of Enhanced Visuals, which carries it too, as does Photo Mode: with either installed, its render config stands in the place of this one.
- A frame needs one view on the `default` template (view 1), which clears the depth.
- The engine counts a viewport's rows from the top, the game and this mod from the bottom (`set_rect` in `src/split.lua`).
- HUD, menus and art of a view draw in an overlay world. The game's Hud keeps its place for the components, and draws nothing while the screen is split.
- `Hud.update` is hooked through `obsidian.on_require("lua/hud/hud")`: another script defines an early Hud whose `update` is written over, and a hook made on it goes with it.
- `slot.shared.slots` lists the slots in use. The loader's `obsidian.keybind` says only "key" or "pad", so `slot.pad_slot()` finds the player of a pad press by whose pad has a button down.
- Sound: `src/split_sound.lua` gives the sound world one listener per view (`TimpaniWorld.set_listeners` takes the listener numbers one after the other) and gives back one at the end. Measured in the game by loopback: two listeners at one place are no louder than one.
- Effects on the camera (weather, alarm): the game hangs them on its camera, `src/split_fx.lua` puts a copy on each other view's.
- Menus: `split_menu.fit` sets the scale and the left edge of the open page each frame (`split_layout.menu`); narrow pages are in `NARROW`.
- Tests: `tests/test_splitscreen.lua`. In the game: `internal/testing/probes/sp.lua` adds players without controllers.
