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
  horizontal positions. Echo count, interval, fade and draw batching are adjustable.
- **Scenery** and the **giant squid** have their own tint, opacity and brightness.
- The **road surface** has the same controls as an experiment and is disabled by default.

Every category can be enabled or disabled independently, with its own tint, opacity and
brightness. Settings are saved in the script's own folder.

Chams is experimental: the project in `twproject.json` targets Lua API 11 of the Tweaker plugin,
which is not part of a public Tweaker release yet. It requires the Tweaker's `direct3d` module.
The internal development notes are in
[CHAMS_TECHNICAL_NOTES.md](CHAMS_TECHNICAL_NOTES.md).

## Install

Copy the built `chams.lua` **and** `chams.lua.map` into
`Audiosurf\engine\TweakerStuff\Scripts\`, then enable the script from the Tweaker's Scripts tab.
The map is what makes a runtime error point at the line of `src/…` instead of the line of the
built file.

## Build

The script is a [twllink](https://github.com/Unchpokable/Audiosurf-Tweaker/blob/HEAD/Docs/scripting/authoring.md)
project. It needs a `twllink` that knows Lua API 11. With such a `twllink` on `PATH`:

```
twllink --project . --out build
```

Or, from the matching checkout of the Tweaker:

```
dotnet run --project TweakerLuaLinker/TweakerLuaLinker.csproj -c Release -- --project <this repo> --out build
```

Both write `build/chams.lua` and `build/chams.lua.map`.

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
