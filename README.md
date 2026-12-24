# Chams

A visual materials script for Audiosurf, built for
[Audiosurf Tweaker](https://github.com/Unchpokable/Audiosurf-Tweaker). Each group of objects in
the scene owns its material and appearance settings, so changing the track blocks does not touch
the player ship, scenery or anything else.

From the **Chams** tab in the Tweaker menu:

- **Track blocks and bonuses** can use Translucent glow, Solid glow, Caramel or Neon, the last
  with a depth-tested halo. Caramel and Neon read the live colour of each block.
- **Player ships** can use Translucent glow, Solid glow or Crystal glass. Crystal glass can add
  orbiting crystal shards, and the ship can leave fading holographic echoes of its earlier
  horizontal positions. Echo copies use a baked per-ship mesh with hardware instancing, including
  both independently steered Double Vision cars; count, interval and fade are adjustable.
- **Scenery** and the **giant squid** have their own tint, opacity and brightness.
- The **road surface** has the same controls as an experiment and is disabled by default.

Every category can be enabled or disabled independently, with its own tint, opacity and
brightness. Settings are saved in the script's own folder.

Chams is experimental: the project in `twproject.json` targets Lua API 11 of the Tweaker plugin,
available from the [official Nightly channel](https://github.com/Audiosurf-Tweaker/Audiosurf-Tweaker-Nightly).
It requires the Tweaker's `direct3d` module. The internal development notes are in
[CHAMS_TECHNICAL_NOTES.md](CHAMS_TECHNICAL_NOTES.md).

## Install

A release on this repository carries `chams.lua` **and** `chams.lua.map`. Copy both into
`Audiosurf\engine\TweakerStuff\Scripts\`, then enable the script from the Tweaker's Scripts tab.
The map is what makes a runtime error point at the line of `src/…` instead of the line of the
built file.

## Build

The script is a [twllink](https://github.com/Unchpokable/Audiosurf-Tweaker/blob/HEAD/Docs/scripting/authoring.md)
project. It needs a `twllink` that knows Lua API 11, as included with the Nightly build. With such
a `twllink` on `PATH`:

```
twllink --project . --out build
```

Or, from a checkout of the Tweaker:

```
dotnet run --project TweakerLuaLinker/TweakerLuaLinker.csproj -c Release -- --project <this repo> --out build
```

Both write `build/chams.lua` and `build/chams.lua.map`.

## Releases

Pushing a `v*` tag runs the [Release workflow](.github/workflows/release.yml). It checks out the
Tweaker's `Revive` branch, builds `twllink`, compiles the script into `build/`, checks that the
tag matches the version in `twproject.json`, and creates a GitHub release carrying
`chams.lua` and `chams.lua.map`.

## What is in here

| | |
|---|---|
| `twproject.json` | The project manifest: id, version, API version and requirements. |
| `src/` | The modules; `src/main.lua` is the entry point. |
| `CHAMS_TECHNICAL_NOTES.md` | Development notes on the materials, shaders, effects and diagnostics. |
| `.twllink/`, `.luarc.json` | Editor definitions for the Lua language server. |
| `.tweaker/`, `.agents/`, `AGENTS.md` | The author's agent setup, manuals and skills. |

## Licence

MIT, see [LICENSE](LICENSE).
