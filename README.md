# Eyes of Liberty

A third person camera for HELLDIVERS (2015), for the [Obsidian](https://github.com/Alomare/ObsidianLauncher) mod manager. Formerly Unleashed Camera, and before that Integrated Third Person: remove either one when installing this mod. Based on [Third Person Camera (HD2 Style)](https://github.com/yukiorsrs/third-person-camera-helldivers) by **yukiorsrs**, rebuilt with permission from the author so other mods keep working beside it.

The camera follows the Helldiver over the shoulder on foot, in vehicles and on the ship. Shots go where the weapon points, and the weapon swings onto the crosshair while aiming or firing. Until then, the crosshair shows where the weapon points. Grenades and stratagems go where the crosshair points.

The view reaches farther, and the sky over the level is filled in. The Super Destroyer hangs in the sky, and Eagle-1, made by [carloscavalo](https://github.com/carloscavalo), flies over airstrikes, napalm strikes, strafing runs and dive bombs. On screen:

- A ring around the crosshair warns of nearby enemies.
- A bar shows where hits come from, and the screen edges flash red when the Helldiver is hurt.
- A compass at the top shows the way to objectives found on the map.
- Off-screen stratagem beacons and allies show at the screen edge. Downed allies show in red.
- A dashed line shows where a held grenade or stratagem ball would fly.

The ping key marks enemies, objectives, dropped support weapons or a spot on the ground for the squad. After a death, the camera stays on the body, then follows a living ally until the Helldiver is back. After extraction, it rides the shuttle out.

Third Person Camera replaces 28 game scripts, so mods that change the same parts of the game stop working with it. Eyes of Liberty replaces none: every change is a hook through Obsidian.

## How to use

**F8** cycles through the top-down camera, third person and first person. **H** swaps shoulders. **F** pings what the crosshair is on. The keys can be changed in Obsidian.

On gamepads, the right stick turns the camera and holding the left trigger aims. While aiming, the reload button throws grenades. Tapping the left stick while aiming swaps shoulders; that click does not sprint. While the death cam follows allies, left and right click switch between them.

In a mech, a turret or a gunner seat, the guns follow the view. With a controller, the left stick drives the tank: up and down for forward and back, left and right to turn.

## First person

The view sits at the eyes of the Helldiver, with both arms and the weapon in hand. Every weapon of the game has a hold, an aimed pose, a reload that moves the magazine, bolt, cover or barrel of the model, and a strike. Rifles with a scope zoom in and show a reticle. The Saber, bayonets, rifle stocks and empty hands have strikes too.

The game rules stay the same: reload times, damage and accuracy are those of the game, and other players see the usual animations. In split screen and in vehicles, the third person camera takes over.

The options in Obsidian are field of view, arms and weapon, weapon size, aiming through the sights, scopes, head bob, weapon bob, weapon sway, recoil, camera shake and the position of the eyes.

## Split screen

With 2 to 4 players on one computer in third person, the screen splits in missions and on the ship, and each player gets a view, a HUD and menus. On the ship, players can use different terminals and menus at the same time. The galaxy map opens in the view of the player who opened it, for one player at a time. Mission briefings, loadouts and results take the whole screen. The options in Obsidian are:

- Split screen: on by default. When it is off, those players share the top-down camera.
- Layout for 2 players: side by side, or top and bottom.
- Layout for 3 players: a large view for the first player, on top or at the bottom.
- Layout for 4 players: a 2 x 2 grid or 4 columns.
- Gap between views: 0 to 40 pixels.

## Playing with others

The camera and everything on screen work in any lobby. 5 session features change the game for the whole lobby:

- Ballistics revamp: every weapon reaches far, with damage falling off past the normal range of the weapon.
- Far enemy detection.
- Free movement.
- Increased throw range.
- Patrols stay in view.

These run only when every player runs Obsidian with the same mods, and switch off when anyone else joins. With all 5 off, the mod counts as a client mod.

Pings show only for teammates with the mod. Nothing goes to the game chat.

## Known issues

- In split screen, text chat, hints and subtitles show in every view, and sound is heard from the position of the first player.
- The mod stays off while Third Person Camera, Unleashed Camera or Integrated Third Person is installed.

Mod authors can read the camera state through `obsidian.import("alomare.eyesofliberty")`: `active()`, `mode()`, `crosshair()` and `shoulder()`. `crosshairs()` answers one entry like that of `crosshair()` for each view on screen, with the Helldiver in `unit`; a mod that draws all of them calls `claim_crosshair(id, true)`. `hold_view(unit)` keeps the view of a Helldiver still while a menu of your mod takes the mouse or the right stick, and `hold_view()` lets it go. `view_of(unit)` answers where the view of a Helldiver is in split screen: x, y, width and height in pixels.

### First person for weapons of other mods

A weapon made with `api.weapons.define` of Obsidian API is held, aimed and reloaded like the weapon it is based on. When the model has another shape, the definition can say so in `first_person`. Every field is optional, and a mod that has it does not need Eyes of Liberty.

```lua
first_person = {
  hip = { 0.205, 0.43, -0.265, 3.5, 1.5 },   -- the grip from the eyes: right, ahead, up in metres, then yaw and pitch in degrees
  aim = { 0, 0.40, -0.196 },                 -- the same while aiming: the sights belong in the middle of the view
  reload = "mag", kick = "smg", hold = "short", length = 0.43,
  out = { 0, -0.1, -1 },                     -- the way the magazine leaves
  parts = {
    mag = { nodes = { 6 }, at = { 0, 0.007, -0.063 }, size = { 0.026, 0.058, 0.226 } },
    bolt = { nodes = { 4 }, at = { 0, 0.166, 0.173 }, size = { 0.026, 0.032, 0.014 } },
  },
}
```

| Field | What it is |
|---|---|
| `reload` | `mag`, `battery`, `shells`, `clip`, `revolver`, `break`, `belt`, `drum`, `coil`, `lid`, `rocket`, `shoulder`, or `rack` for a weapon where nothing comes off |
| `pull` | `true` when the hand pulls the magazine out, instead of letting it fall |
| `kick` | The recoil: `pistol`, `magnum`, `rifle`, `smg`, `heavy`, `marksman`, `sniper`, `shotgun`, `plasma`, `arc`, `rail`, `launcher`, `rocket`, `cannon`, `beam`, `flame` or `none` |
| `cycle` | Worked by hand after each shot: `pump`, `bolt` or `hammer` |
| `scope`, `zoom` | `tube` or `mil`, and how many times it zooms |
| `hold` | `long`, `short` for a sidearm in two hands, `shoulder` for a launcher |
| `blade` | `saber` or `knife`, for a melee weapon |
| `run`, `back` | Moves the weapon in a sprint (`{ x, y, z }`), and how many metres farther ahead a reload shows it |
| `parts` | The moving parts: the nodes of the model, the middle and the size of each, in metres and in the axes of the weapon (x right, y along the barrel, z up). Names: `mag`, `bolt`, `slide`, `pump`, `hammer`, `barrel`, `drum`, `ejector`, `cover`, `belt`, `coil`, `lid` |

Each moving part has to be a mesh of its own, on a node of its own. A magazine modelled together with the grip takes the grip along.
