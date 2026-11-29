# Phase 3c-1: render settings (design)

Status: approved by the user on 2026-11-28.
Builds on Phase 3a (`plans/phase3a-idiomatic-core-design.md`) and follows the patterns of 3b-1 and 3b-2 (`plans/phase3b1-lights-cameras-design.md`, `plans/phase3b2-materials-design.md`).

## Where this sits

Phase 3c covers rendering and files. The user asked for every part, one at a time, in this order:

1. **3c-1, render settings** (this design);
2. 3c-2, renderer options (FireFly and SuperFly, and their presets);
3. 3c-3, rendering (`Render`, `SaveImage`, long renders);
4. 3c-4, documents (new, open, save, close, revert);
5. 3c-5, library content (load and save cameras, lights, figures, poses, props, hair, faces, hands);
6. 3c-6, import and export through the ImExporter;
7. 3c-7, MovieMaker.

Each sub-phase gets its own design, plan and small PRs.

## Intent

| | |
|---|---|
| Why | To finish the idiomatic API for the scene's render settings, so they can be read and changed through ExPoser without handles. *(user: "implement all the features … one at a time")* |
| Downstream | Render presets for the Postgres catalogue, in a later phase. 3c-1 gives them the data: one call reads every setting as a plain map that `set` takes back. |
| Success | Any number of settings is read or set in one batch and one round trip. Every documented getter/setter pair below is reachable by an atom key. No handle is ever returned. |

## The rule for this phase

As in 3b-2, ExPoser does only what PoserPython documents (`priv/poser_api.json`). The API is "dumb": it passes values through and returns what Poser reports. Questions only a live Poser can answer go on the black-box probe list (see the end), not into the design.

## Goals

1. **One module, `ExPoser.Render`,** with no struct, since there is one scene. (3c-3 will add rendering itself to the same module.)
2. **A property table** of the scene's documented render getter/setter pairs on `SceneType`, keyed by atom:

   | Key | Getter / setter | Value |
   |---|---|---|
   | `:engine` | `CurrentRenderEngine` / `SetCurrentRenderEngine` | renderer atom (`:preview`, `:firefly`, `:poser4`, `:sketch`, `:superfly`) or integer code |
   | `:output_res` | `OutputRes` / `SetOutputRes` | `{x, y}` integers |
   | `:output_range` | `OutputRange` / `SetOutputRange` | `{x, y}` integers |
   | `:resolution` | `Resolution` / `SetResolution` | number (see Settled 3) |
   | `:resolution_scale` | `ResolutionScale` / `SetResolutionScale` | integer |
   | `:dim_autoscale` | `RenderDimAutoscale` / `SetRenderDimAutoscale` | integer |
   | `:over_type` | `RenderOverType` / `SetRenderOverType` | integer |
   | `:anti_aliased` | `RenderAntiAliased` / `SetRenderAntiAliased` | integer (0 or 1) |
   | `:bump_maps` | `RenderBumpMaps` / `SetRenderBumpMaps` | integer |
   | `:cast_shadows` | `RenderCastShadows` / `SetRenderCastShadows` | integer |
   | `:ignore_shader_trees` | `RenderIgnoreShaderTrees` / `SetRenderIgnoreShaderTrees` | integer |
   | `:on_bg_color` | `RenderOnBGColor` / `SetRenderOnBGColor` | integer |
   | `:on_bg_pict` | `RenderOnBGPict` / `SetRenderOnBGPict` | integer |
   | `:on_black` | `RenderOnBlack` / `SetRenderOnBlack` | integer |
   | `:texture_maps` | `RenderTextureMaps` / `SetRenderTextureMaps` | integer |
   | `:to_new_window` | `RenderToNewWindow` / `SetRenderToNewWindow` | integer |
   | `:ground_shadows` | `GroundShadows` / `SetGroundShadows` | integer |
   | `:background_color` | `BackgroundColor` / `SetBackgroundColor` | `{r, g, b}` |
   | `:foreground_color` | `ForegroundColor` / `SetForegroundColor` | `{r, g, b}` |
   | `:ground_color` | `GroundColor` / `SetGroundColor` | `{r, g, b}` |
   | `:shadow_color` | `ShadowColor` / `SetShadowColor` | `{r, g, b}` |
   | `:background_image` | `BackgroundImage` / `SetBackgroundImage` | string (file path) |
   | `:background_movie` | `BackgroundMovie` / `SetBackgroundMovie` | string (file path) |

3. **Functions,** following `ExPoser.Material`'s flat settings:
   - `get(key_or_keys, opts)` and `get!`: one key gives its value; a list gives a map from each key to its value. One batch.
   - `set(map, opts)`, `set(key, value)`, `set(key, value, opts)`, and the `!` forms. One batch.
   - `props/0`: the sorted keys.
   - `settings(opts)` and `settings!`: every key, read in one batch, as a plain map that `set/2` accepts back unchanged.
   - Options: `:server` and `:timeout`. An unknown option raises `ArgumentError` before any request.
4. **Values are checked before anything is sent.** An unknown key, `nil`, an unknown renderer atom, a colour that isn't three numbers, a pair that isn't two integers, or a path that isn't a string raises `ArgumentError`, and nothing changes. Other values go to Poser as they are.

## Non-goals

- `DisplayStyle` and `SetDisplayStyle`: they set the preview's display style, not a render setting.
- Rendering (`Render`, `RenderInBackground`, `RenderToQueue`, `SaveImage`): 3c-3.
- Renderer options (`CurrentFireFlyOptions`, `FireFlyOptions`, `CurrentSuperFlyOptions`, the options classes): 3c-2.
- MovieMaker settings: 3c-7.
- A `Batch` function for render settings. `Render.set` already sends any number of settings in one batch. Mixing render settings with other ops in one batch can come later; `batch.ex` stays under 500 lines.
- Storing settings as presets: the catalogue phase.
- Names or atoms for the integer codes of `:dim_autoscale`, `:over_type` and `:resolution_scale`. The docs give no constants for them, so they stay integers.

## Settled (Claude's calls, for the user to check)

1. **No struct.** Render settings belong to the one scene, as `ExPoser.Scene`'s functions do. `ExPoser.Render` is a plain module.
2. **Renderer atoms are the ones `ExPoser.ShaderTree` already uses,** through `ExPoser.Const.render_engine_code/1`. A code Poser reports that isn't in the list stays an integer, as `Light`'s `:type` does.
3. **`:resolution` takes a number,** sent as `SetResolution(value)`, so Poser applies its own default unit (the docs give `unit = 0`, inches). A tuple `{value, :inches}` or `{value, :cm}` sends the unit too (`0` or `1`). `get` returns what `Resolution()` gives, a float. Which unit that float is in is a probe question, not a design question.
4. **The on/off switches are integers,** as the docs give them (`{<IntType> on = 1}`). There's no `true`/`false`, as in 3b-2.
5. **Three getters are documented as returning `NoneType`:** `RenderCastShadows`, `RenderIgnoreShaderTrees` and `GroundShadows`. ExPoser returns what Poser actually returns, and the live test records it.
   - `get` returns the value Poser gave, `nil` included.
   - `settings` leaves out any key whose value is `nil`, because there is nothing to set back. So `settings |> set` always round-trips.
   - `set` rejects `nil` for every key with `ArgumentError`, before any request: no setter takes `None`.
6. **`set` sends the keys in sorted order.** The docs don't say that any setting depends on another. Sorting makes each request the same for the same map, which makes tests and live runs repeatable.
7. **Colours are `{r, g, b}`** and pairs are `{x, y}`, decoded from the lists the wire gives, as `Material` does for colours. A colour is checked only for being three numbers, with no range check, as in `Material`. Numbers are sent as floats.
8. **`:engine` takes a renderer atom or an integer code,** nothing else.
9. **A setter Poser rejects stops the batch,** as every `ExPoser.Batch` does. The settings before it in sorted key order stay applied, the ones after it aren't sent, and the error's `details.index` is that setter's position in sorted key order. This is the same contract as `Material.set`, and the moduledoc says so.
10. **`:resolution` stays in `settings`.** If the live test finds that a value read back and set again changes the resolution (because of the unit), the finding goes in `plans/phase3c1-findings.md` and `settings` is fixed in a follow-up, not guessed at now.
11. **The Fake Poser stores what it's given.** It has no range checks and no unit model: `SetResolution(value, unit)` stores the value and the unit, and `Resolution()` returns the stored value. Like Python, it raises `TypeError` for an argument of the wrong type, for example `None`. Errors Poser raises for out-of-range values are left to the live tests.

## Left to the builder

- Where the property table and its encoding live: in `ExPoser.Render`, or in an internal module if `render.ex` grows towards 500 lines (3c-3 adds to it).
- The exact error messages.
- The PR split. Expect: Fake Poser; `get`/`set`/`props`; `settings`; live tests; docs.

## Testing

- **Fake Poser** (`python/fake_poser.py`): `SceneType` gains every getter/setter pair in the table, with stored values and sensible defaults. Python tests cover the additions.
- **Elixir unit tests** against the standalone server (`ClientCase`):
  - every public function and its `!` form;
  - the property table matches `priv/poser_api.json` (each getter and setter exists on `SceneType`);
  - each kind round-trips: renderer atom, pair, colour, string, integer, and `:resolution` with and without a unit;
  - every invalid value raises `ArgumentError` with no request sent (checked with `Client.request_count/1`);
  - `settings |> set` changes nothing and takes one request;
  - `handles == 0` after every call.
- **Live tests** (`@tag :poser`) read `settings` at the start and set it back at the end, then:
  - set `:output_res` and `:engine` to new values, read them back, and restore them;
  - round-trip every key by setting it to the value just read;
  - record in `plans/phase3c1-findings.md` what the three `NoneType` getters return, and what `Resolution()` gives after setting a value in inches and in cm.

## Documentation

- A new guide, `guides/rendering.md`, started here with a "Render settings" section. 3c-2 and 3c-3 extend it.
- Concepts rows and a cheatsheet section, as 3b-2's 12b did.
- `ExPoser.Render`'s moduledoc links the guide; its functions are grouped (`Settings`).
- `mix.exs`: the guide in `extras`, and `ExPoser.Render` in the "Idiomatic API" group.

## Verification

- `mix test`, the Python tests and `mix test --only poser` pass.
- `mix compile --warnings-as-errors`, `mix format --check-formatted` and Credo are clean.
- `mix docs` builds with no warnings.

## Black-box probes (deferred; not part of this design)

Add these to the probe list:

1. What do `RenderCastShadows`, `RenderIgnoreShaderTrees` and `GroundShadows` return? The docs say `NoneType`.
2. Which unit is `Resolution()` reported in, and does it follow the unit last passed to `SetResolution`?
3. What do the `RenderDimAutoscale`, `RenderOverType` and `ResolutionScale` codes mean?

The design doesn't depend on the answers. ExPoser passes through whatever Poser reports.
