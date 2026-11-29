# Phase 3c-2: Renderer options (design)

## Intent

The user wants to change FireFly's and SuperFly's render options from Elixir and keep them as presets for different use cases (for example a quick draft and a final render). The application stores the presets, for example in the Postgres catalogue (see the catalogue use case). The library's job is to read and set the options, and to read them all as a plain map that can be set back. Storing, naming and choosing presets is the application's job.

3c-2 is the second of seven 3c parts: 3c-1 render settings (done), **3c-2 renderer options**, 3c-3 rendering, 3c-4 documents, 3c-5 library content, 3c-6 import and export, and 3c-7 MovieMaker.

## Goals

- `ExPoser.FireFly` and `ExPoser.SuperFly`: read and set each option by atom key, in one batch, as `ExPoser.Render` does for render settings.
- `settings/1` on each: every option as a plain map that `set/1` takes back. That map is the preset.
- `ExPoser.FireFly.load_preset/2` and `save_preset/2`: thin wrappers on Poser's `.prp` calls.
- `ExPoser.SuperFly.devices/1`: the read-only list of render devices.
- One shared, table-driven core, so `Render`, `FireFly` and `SuperFly` don't each copy the key lookup, value checks, batching and decoding.

## Non-goals

- A combined preset (render settings plus renderer options). The application composes the maps.
- Storing, naming or choosing presets.
- FireFly's named option sets, `FireFlyOptions(index)` and `FireFlyOptionsByName(name)`. Their docs don't say what they are. They go on the black-box probe list.
- `ExtraOutput(output)` / `SetExtraOutput(output, enabled)`. It is indexed by an output code the docs don't list, so it isn't a plain key. It goes on the probe list.
- Rendering itself (3c-3).

## Anti-goals

- No invented policy (the user's rule: mimic the Python API). The API doesn't drop, reorder or "fix" values to work around Poser, apart from leaving out `nil`, as `Render.settings` does.
- No handles kept or returned, as in 3c-1.

## Approaches

- **A. Two self-contained modules,** each copying `Render`'s table, checks and `get`/`set`/`settings`. Each PR reads on its own, but about 100 lines of check and encode code would exist three times.
- **B. Extract the shared core first, then two small modules.** The user chose this. One copy of the logic, smaller modules (well under the 500-line guideline), at the cost of one refactor PR first.
- **C. One module for both renderers** (`RenderOptions.get(:firefly, key)`). Dropped: the keys differ entirely between the two renderers, only FireFly has `.prp` presets, and the docs would be muddier.

## Design

### Reaching the options objects

The options are on objects the scene hands back (`CurrentFireFlyOptions()`, `CurrentSuperFlyOptions()`), not on the scene. Two new refs, `:firefly` and `:superfly`, work like `:scene`. `ExPoser.Ref.path(:firefly)` is `[{:options, :firefly}]`, and the lookup step invokes `CurrentFireFlyOptions` (or `CurrentSuperFlyOptions`) on the scene. So `Batch.call(b, :firefly, "SetPixelSamples", [4])` works, and no handle is kept. There are no new bridge ops.

### The shared core

A hidden module (`@moduledoc false`), for example `ExPoser.Settings`, takes a property table (`key => {getter, setter, kind}`) and a target ref (`:scene`, `:firefly` or `:superfly`), and provides what `Render` has today:

- `get(table, target, key | [key], opts)`;
- `set(table, target, map, opts)`, with keys sent in sorted order and every key and value checked before any request;
- `settings(table, target, opts)`, leaving out `nil` values;
- the per-kind checks, encoding and decoding.

`Render`, `FireFly` and `SuperFly` keep their own public functions, docs and tables, and call the core. The first code PR moves `Render` onto the core with no change in behaviour. `Render`'s existing tests are the proof.

Kinds: those `Render` has (`:int`, `:color`, `:pair`, `:string`, `:resolution`), plus `:float` (a number, sent as a float), `:bool` (`true` or `false`), and one enum kind backed by a `Const` group (an atom in, the code out; a known code reads back as its atom; an unknown code stays an integer; an integer passes through). `Render`'s `:engine` becomes this enum kind over `Const.render_engine_code`, which already behaves this way.

### `ExPoser.FireFly`

44 keys from `TempestOptionsType`, named in snake case (`:pixel_samples`, `:gi_intensity`, `:use_sss`, …). Getters return `IntType`, `FloatType` or `StringType`:

- `:int`: the on/off flags and the counts (`:pixel_samples`, `:bucket_size`, `:max_ray_depth`, `:gi_num_bounces`, `:texture_cache_size`, `:tone_mapper`, `:toon_outline_style`, `:auto_value`, `:manual`, …);
- `:float`: `:displacement_bounds`, `:gi_intensity`, `:gi_max_error`, `:gi_pass_scale`, `:gamma`, `:max_error`, `:max_sample_size`, `:min_shading_rate`, `:tone_exposure`, `:tone_gain`;
- enum: `:ray_accelerator` (`Const.ray_accelerator_code`), `:texture_cache_compression` (`Const.texture_compressor_code`);
- `:filter_type` and `:hider` stay plain (int and as-given) until the live test shows what Poser returns. `:filter_type` may be the pixel filter (`Const.pixel_filter_code`: box, gauss, sinc), but the docs don't say. `:hider` is documented as a string, while `kHiderREYES`/`kHiderRayTrace` are integers in the dump.

`load_preset(path, opts)` and `save_preset(path, opts)` call `LoadPreset` and `SavePreset` and return `{:ok, :ok}`. The path is a string, checked before any request.

`:manual` and `:auto_value` are ordinary keys. Whether the auto slider overrides manual values is for the live test to show.

### `ExPoser.SuperFly`

28 keys from `SuperFlyOptionsType`: `:int` counts (samples, bounces, `:bucket_size`), `:float` (`:clamp_direct_samples`, `:clamp_indirect_samples`, `:filter_glossy`), `:bool` (`:depth_of_field`, `:motion_blur`, `:progressive_refinement`, the caustics, the sample-all-lights pair), and `:string` (`:device`). `devices(opts)` returns `Devices()` as a list. It isn't a key, because it has no setter.

### Public functions

Like `Render`'s: `props/0`, `get/2`, `get!/2`, `set/1..3`, `set!/1..3`, `settings/1` and `settings!/1`. Every one returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` variant, apart from `props/0`. Options are `:server` and `:timeout`. Each module also has a `@doc false` `table/0`, as `Render` does, so a test can check its method names against Poser's API. The batch-failure contract is `Render`'s: keys in sorted order, the batch stops at the first setter Poser rejects, and `details.index` is that key's position in sorted order.

### Fake Poser

`TempestOptionsType` and `SuperFlyOptionsType` classes (class names as Poser's, for the handle table and strict policy) with stored values and defaults, `TypeError` on a wrong-typed argument, and `CurrentFireFlyOptions()`/`CurrentSuperFlyOptions()` on `SceneType` returning one long-lived instance each. FireFly's `LoadPreset`/`SavePreset` keep presets in a dict by path, so a save then load round-trips without touching disk.

### Live tests

Set and restore a few keys on each renderer; `settings |> set` round trip with no drift; `save_preset` then `load_preset` to a temporary path. Probes: what `Hider()` and `FilterType()` return; whether `SetManual(0)` changes the manual values read back; what `Devices()` returns.

### Docs

A "Renderer options" section in `guides/rendering.md`, a concepts row for each module, and a cheatsheet section. Both modules go in the "Idiomatic API" group after `ExPoser.Render`.

## PRs (in order, each small)

0. This design and the plan.
1. The shared core, with `Render` moved onto it (no change in behaviour).
2. The `:firefly` and `:superfly` refs, and the Fake Poser options classes.
3. `ExPoser.FireFly`: keys, `get`, `set`, `settings`.
4. `ExPoser.FireFly.load_preset/2` and `save_preset/2`.
5. `ExPoser.SuperFly`, with `devices/1`.
6. Live tests and `plans/phase3c2-findings.md` (the user runs them).
7. Docs, split in two as in 3c-1 if that keeps each small.

## Left to the builder

- The core module's exact name and function signatures.
- The snake-case name of each key, as long as it follows the Poser method name.
- The Fake Poser's defaults.
- Whether the Fake Poser options classes go in a new Python file (to keep `fake_poser.py` and `fake_render.py` small).
