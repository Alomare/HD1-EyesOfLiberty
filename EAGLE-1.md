# Eagle-1 — Visual Extension for Eyes of Liberty

## Overview

An experimental visual extension for Helldivers 1,
developed on top of Eyes of Liberty 1.2.4.

This extension introduces an independent Eagle-1 aircraft
during Eagle air support attacks.

## Features

- Independent aircraft resource.
- Original extraction Pelican preserved.
- Custom aircraft geometry inspired by Helldivers 1 and 2.
- Reuses original game textures.
- Two visual engine exhaust effects.
- Dynamic flight orientation and climbing maneuvers.
- Multiple simultaneous aircraft.
- Configurable Eagle flybys in the Picture settings group.
- Aircraft and particle cleanup during mission transitions.

## Supported attacks

- Eagle Airstrike
- Eagle Napalm Strike
- Eagle Strafing Run
- Eagle Heavy Strafing Run
- Eagle Dive Bomb

## Technical implementation

The aircraft uses modified geometry derived from the
original Pelican resource.

Model statistics:

- 4,981 vertices
- 2,589 triangles
- 8 geometry sections
- Original texture resolution preserved

The implementation registers an independent unit under:

    eyesofliberty/eagle_01

Resources are registered in bundle:

    68e5a323f59aa64c

The Lua implementation is located at:

    src/eagle.lua

The extension observes existing air attack entities
without intentionally modifying damage, targeting,
cooldowns or other gameplay mechanics.

Strafing flybys are synchronized with the fire_end event.

## Integration

The eagle-1-contribution branch integrates the implementation,
configuration changes and required binary resources into the
upstream development branch.

The original tested implementation and development history
are preserved locally.

The extension uses the existing Eyes of Liberty view
module architecture and Obsidian Launcher resource system.

The official Eyes of Liberty version number is unchanged.

## Validation

The following in-game and resource validation results refer
to the original implementation based on version 1.2.4.

- Lua syntax validation: PASSED
- JSON manifest validation: PASSED
- Binary unit structural validation: GOOD
- Resource integrity verification: PASSED
- Single-player visual testing: PASSED
- All five attack types: visually tested
- Simultaneous aircraft: PASSED
- Settings toggle: PASSED
- Mission transition testing: PASSED
- Multiplayer compatibility: NOT TESTED

Final single-player logs recorded 12 aircraft creations,
11 completed flybys and no reported Eagle-1 errors.
One flyby was interrupted during mission testing.

### Development branch integration

- Existing upstream automated tests: 256 passed, 0 failed.
- JSON manifest validation: PASSED.
- Integrated version in-game testing: PASSED.
- Functional checklist: 12/12 checks passed.
- All five Eagle attack types: PASSED.
- Three simultaneous aircraft confirmed by runtime logs.
- Settings toggle and mission transitions: PASSED.
- Original extraction Pelican preserved: PASSED.
- Runtime verification: three aircraft created, two flybys
  completed naturally and one interrupted by mission abandonment.
- No Eagle-1 errors observed in the reviewed logs.
- Eagle-specific automated tests: NOT IMPLEMENTED.

## Known limitations

Multiplayer compatibility has not been verified.

The extension is intended to be client-side and visual,
but network behavior requires further validation.

Original engine particle effects are visually suppressed
using transparent resources.

Performance has not been formally benchmarked.

The model incorporates modified assets from HELLDIVERS.
All rights to the original game assets remain with their
respective rights holders. The contributor does not claim
ownership of these assets.

Redistribution remains subject to applicable rights
and permissions.

## Credits

Eyes of Liberty:
Alomare

Earlier third-person camera implementation and
aircraft flyby inspiration:
yukiorsrs

Original game, models and textures:
Arrowhead Game Studios

Eagle-1 visual extension:
carloscavalo
(https://github.com/carloscavalo)

## AI assistance disclosure

This contribution was developed with substantial assistance
from OpenAI ChatGPT, including Lua implementation, binary
resource analysis, reverse engineering, geometry adaptation,
debugging and technical documentation.

The contributor directed the visual design, selected the final
aircraft appearance, executed the development procedures,
performed in-game testing and reviewed the results.

This contribution is intended for review by the original
Eyes of Liberty developer. It is not an official release
or an independently authorized redistribution.

For Super Earth!
