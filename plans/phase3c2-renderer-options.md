# Phase 3c-2: Renderer Options Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `ExPoser.FireFly` and `ExPoser.SuperFly`. Each reads and sets its renderer's options by atom key in one batch, and reads them all as a plain map that `set` takes back. FireFly also loads and saves `.prp` presets, and SuperFly lists its render devices.

**Architecture:** `Render`'s table-driven logic moves into a hidden core, `ExPoser.Settings`. The core takes a table (target ref, label and `key => {getter, setter, kind}`) and does the key lookup, value checks, encoding, batching and decoding. Two new refs, `:firefly` and `:superfly`, resolve in a batch through `CurrentFireFlyOptions()`/`CurrentSuperFlyOptions()` on the scene, so there are no new bridge ops and no handles are kept. `Render`, `FireFly` and `SuperFly` are thin modules: a table, docs, and calls into the core.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (the standalone bridge on `python/fake_poser.py`), Python 3 `unittest` for the Fake Poser, and jj for commits.

**Spec:** `plans/phase3c2-renderer-options-design.md`

## Global Constraints

- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` variant that raises (via `Ref.unwrap!/1`), except `props/0` and the `@doc false` `table/0`.
- Options are checked with `Keyword.validate!`: `:server` and `:timeout` only.
- No handle is returned or kept. Every test ends with `assert_no_handles(c)`.
- Values are checked before any request. An unknown key, `nil` or a value of the wrong kind raises `ArgumentError`, and `Client.request_count/1` is unchanged.
- `set` sends its keys in sorted order. A setter Poser rejects stops the batch, and `details.index` is that setter's position in sorted key order.
- No invented policy: no coercion between kinds (`1` is not a `:bool`, `true` is not an `:int`), and nothing is dropped except `nil` values in `settings`.
- Module layout (the user's rule): attributes, aliases and types first; then every `def` A–Z by name, then arity; then every `defp` A–Z. An anonymous function bound to a variable spans several lines. Hand-written modules stay under about 500 lines.
- Each public function gets `@doc group:` (`"Settings"`, or `"Presets"` / `"Devices"`) and an *Examples* section.
- Checks for each task: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo --strict` on the changed files, `mix test`, and `cd python && python3 -m unittest discover tests`.
- Commits use `jj commit -m "<message>" <files>` with no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, which stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Kinds (the core, `ExPoser.Settings`)

| Kind | Accepted value | Sent | Read back | Used by |
|---|---|---|---|---|
| `:int` | an integer | `[v]` | as given | all |
| `:float` | a number | `[v * 1.0]` | as given | FireFly, SuperFly |
| `:bool` | `true` or `false` | `[v]` | as given | SuperFly |
| `:string` | a binary | `[v]` | as given | Render, SuperFly |
| `:int_or_string` | an integer or a binary | `[v]` | as given | FireFly `:hider` |
| `:color` | `{r, g, b}` of numbers | floats | a list becomes a tuple | Render |
| `:pair` | `{x, y}` of integers | `[x, y]` | a list becomes a tuple | Render |
| `:resolution` | a number, `{n, :inches}` or `{n, :cm}` | as `Render` sends it today | as given | Render |
| `{:enum, group}` | an atom from `Const.<group>_keys()`, or an integer | `[code]` | a known code becomes its atom; others stay integers | Render `:engine` (`:render_engine_code`), FireFly (`:ray_accelerator_code`, `:texture_compressor_code`) |

## The option tables

Each key is the snake case of the Poser getter's name, and its setter is `Set<Getter>`. For example, `:gi_intensity` is `GIIntensity`/`SetGIIntensity` and `:use_sss` is `UseSSS`/`SetUseSSS`.

**FireFly (`TempestOptionsType`, 44 keys):**
- `:float`: `displacement_bounds`, `gamma`, `gi_intensity`, `gi_max_error`, `gi_pass_scale`, `max_error`, `max_sample_size`, `min_shading_rate`, `tone_exposure`, `tone_gain`.
- `{:enum, :ray_accelerator_code}`: `ray_accelerator`. `{:enum, :texture_compressor_code}`: `texture_cache_compression`.
- `:int_or_string`: `hider`.
- `:int`, the other 31: `auto_value`, `bucket_size`, `depth_of_field`, `displacement`, `draw_toon_outline`, `filter_size`, `filter_type`, `gi_num_bounces`, `gi_num_samples`, `gi_only_render`, `hdri_output`, `manual`, `max_ray_depth`, `max_texture_res`, `motion_blur`, `pixel_samples`, `ray_tracing`, `remove_backfacing`, `shadow_only_render`, `shadows`, `smooth_polys`, `texture_cache_size`, `texture_filtering`, `tone_mapper`, `toon_outline_style`, `use_gamma`, `use_gi`, `use_irradiance_cache`, `use_occlusion_culling`, `use_sss`, `use_texture_cache`.
- Not keys: `ExtraOutput` (indexed), `LoadPreset`, `SavePreset`.

**SuperFly (`SuperFlyOptionsType`, 28 keys):**
- `:float`: `clamp_direct_samples`, `clamp_indirect_samples`, `filter_glossy`.
- `:bool`: `depth_of_field`, `motion_blur`, `progressive_refinement`, `reflective_caustics`, `refractive_caustics`, `sample_all_lights_direct`, `sample_all_lights_indirect`.
- `:string`: `device`.
- `:int`, the other 17: `ao_samples`, `bucket_size`, `diffuse_bounces`, `diffuse_samples`, `glossy_bounces`, `glossy_samples`, `max_bounces`, `max_transparent_bounces`, `mesh_light_samples`, `min_bounces`, `min_transparent_bounces`, `pixel_samples`, `subsurface_samples`, `transmission_bounces`, `transmission_samples`, `volume_bounces`, `volume_samples`.
- Not a key: `Devices` (no setter), read by `devices/1`.

## Review Focus

1. **A `:bool` option given `1` or `0`** raises `ArgumentError` with no request, since there is no coercion. The test goes in Task 5.
2. **A `:float` option given an integer** (`gamma: 2`) is sent as `2.0` and reads back as `2.0`. The test goes in Task 3.
3. **`:firefly`, `:superfly` and `:scene` ops in one batch:** each options object is looked up once per chunk, and no handle is left over. The test goes in Task 2b.
4. **`load_preset` of a path with no preset** returns `{:error, %ExPoser.Error{}}` and leaves no handles. The test goes in Task 4.
5. **`:hider` given an integer or a string** reads back as given, so `settings |> set` round-trips whichever one Poser returns. The test goes in Task 3.

## Tasks and PRs

| Task | Bookmark |
|---|---|
| 0 | `3c2-0-spec-plan` (this plan and the design) |
| 1 | `3c2-1-settings-core` |
| 2a | `3c2-2a-fake-options` |
| 2b | `3c2-2b-options-refs` |
| 3 | `3c2-3-firefly` |
| 4 | `3c2-4-firefly-presets` |
| 5 | `3c2-5-superfly` |
| 6 | `3c2-6-live-tests` |
| 7a | `3c2-7a-guide` |
| 7b | `3c2-7b-concepts-cheatsheet` |

The design's PR 2 is split into 2a (Fake Poser) and 2b (refs), so that each one can be reviewed on its own.

### Task 1: The shared core, with `Render` moved onto it

**Files:**
- Create: `lib/ex_poser/settings.ex` (`@moduledoc false`)
- Modify: `lib/ex_poser/render.ex`

**Interfaces:**
- Produces, in `ExPoser.Settings`:
  - `@type kind`, the kinds above that `Render` uses (`:int`, `:string`, `:color`, `:pair`, `:resolution`, `{:enum, atom()}`); Tasks 3 and 5 add the rest.
  - `@type table :: %{target: ExPoser.Ref.ref(), label: String.t(), props: %{atom() => {String.t(), String.t(), kind()}}}`.
  - `get(table, key | [key], opts) :: {:ok, term()} | {:error, Error.t()}`
  - `props(table) :: [atom()]` (sorted)
  - `set(table, map, opts) :: {:ok, :ok} | {:error, Error.t()}`
  - `settings(table, opts) :: {:ok, map()} | {:error, Error.t()}`, without `nil` values.
  - An unknown key raises `ArgumentError`, with the message "unknown #{label} key …". `Render`'s label is `"render"`.
- `Render` keeps every public function, doc and spec. Its `@props` `:engine` kind becomes `{:enum, :render_engine_code}`. `get`, `props`, `set/2` and `settings` delegate to the core with a module attribute `@table`. `table/0` still returns the props map.

- [ ] **Step 1: Run** `mix test test/ex_poser/render_test.exs`. Expected: 13 tests pass (the baseline).
- [ ] **Step 2: Create `ExPoser.Settings`** by moving `Render`'s private logic into it, generalised over `table.target` and `table.label`. The enum kind uses `apply(Const, group, [atom])` and `apply(Const, :"#{group}_keys", [])`.
- [ ] **Step 3: Slim `Render`** down to its table, docs and one-line delegations.
- [ ] **Step 4: Run** the checks. Expected: `render_test.exs` passes unchanged, and `mix test` still shows 453 passed.
- [ ] **Step 5: Commit** with `jj commit -m "Render: move the settings logic into a shared core" lib/ex_poser/settings.ex lib/ex_poser/render.ex`.

### Task 2a: Fake Poser options classes

**Files:**
- Create: `python/fake_options.py` (classes `TempestOptionsType` and `SuperFlyOptionsType`, named as Poser's for the handle table and the strict policy)
- Modify: `python/fake_render.py` (`CurrentFireFlyOptions()` and `CurrentSuperFlyOptions()` on the mixin, each returning one long-lived instance created in `_init_render_settings`), and `python/fake_poser.py` (expose both classes on the fake `poser` module, as for `MaterialType`)
- Test: `python/tests/test_fake_options.py`

**Interfaces:**
- Every getter/setter pair in the option tables, with stored values. The getters and setters can be generated from one table per class (with `setattr` on the class) to keep the file small.
- Setter checks raise `TypeError`: an int setter takes an `int` that isn't a `bool`; a float setter takes an `int` or `float` and stores a float; a bool setter takes a `bool`; a string setter takes a `str`; `SetHider` takes an `int` or a `str`.
- Pinned defaults (the rest are the builder's choice, of the right type): FireFly `pixel_samples` 3, `gamma` 2.2, `ray_accelerator` 0, `texture_cache_compression` 0, `hider` 0. SuperFly `pixel_samples` 10, `device` `"CPU"`, `depth_of_field` `False`, `clamp_direct_samples` 0.0.
- `SuperFlyOptionsType.Devices()` returns `["CPU"]`.
- `TempestOptionsType.SavePreset(path)` stores a copy of the current values under `path`. `LoadPreset(path)` restores them, and raises `IOError` for a path with no preset. Neither touches the disk.

- [ ] **Step 1: Write the failing Python tests:** `test_defaults` (the pinned defaults), `test_round_trip` (each setter, then its getter, for both classes), `test_type_errors` (`SetPixelSamples(True)`, `SetPixelSamples(1.5)`, `SetGamma("2")`, SuperFly `SetDepthOfField(1)` and `SetDevice(3)` raise `TypeError`), `test_float_setter_takes_int` (`SetGamma(2)` reads back `2.0`), `test_hider_int_or_str`, `test_devices`, `test_preset_round_trip` (save, change, load, read back), `test_load_unknown_preset_raises`, and `test_scene_returns_same_instance` (`CurrentFireFlyOptions()` returns the same object twice, and the same for SuperFly).
- [ ] **Step 2: Run** `cd python && python3 -m unittest tests.test_fake_options -v`. Expected: FAIL with `ImportError`.
- [ ] **Step 3: Implement** `python/fake_options.py` and the two scene methods.
- [ ] **Step 4: Run** the Python tests and `mix test`. Expected: all pass, and the Elixir count is unchanged.
- [ ] **Step 5: Commit** with `jj commit -m "Fake Poser: FireFly and SuperFly options" python/fake_options.py python/fake_render.py python/fake_poser.py python/tests/test_fake_options.py`.

### Task 2b: The `:firefly` and `:superfly` refs

**Files:**
- Modify: `lib/ex_poser/ref.ex`
- Test: `test/ex_poser/ref_test.exs`, `test/ex_poser/batch_test.exs`

**Interfaces:**
- `@type ref` gains `:firefly | :superfly`, and `@type step` gains `{:options, :firefly | :superfly}`.
- `Ref.path(:firefly) == [{:options, :firefly}]` and `Ref.path(:superfly) == [{:options, :superfly}]`.
- `Ref.lookup_op({:options, :firefly}, parent, _scope) == {:invoke, parent, "CurrentFireFlyOptions", []}`, and likewise `"CurrentSuperFlyOptions"`.
- `Batch.call(b, :firefly, method, args)` and `Batch.call(b, :superfly, …)` work with no change to `Batch`.

- [ ] **Step 1: Write the failing tests.** In `ref_test.exs`, add the two paths to `"path/1"` and the two ops to `"lookup_op/3"`. In `batch_test.exs`, add `"options refs resolve through the scene"`: one batch of `call(:firefly, "PixelSamples")`, `call(:superfly, "Device")`, `call(:firefly, "SetPixelSamples", [4])`, `call(:firefly, "PixelSamples")` and `call(:scene, "NumFrames")` runs to `{:ok, [3, "CPU", nil, 4, 30]}` in one request. The compiled wire ops (`Batch.compile/2`) hold exactly one `"CurrentFireFlyOptions"` invoke and one `"CurrentSuperFlyOptions"` invoke. End with `assert_no_handles(c)`.
- [ ] **Step 2: Run** `mix test test/ex_poser/ref_test.exs test/ex_poser/batch_test.exs`. Expected: FAIL (no `path/1` clause for `:firefly`).
- [ ] **Step 3: Implement** the clauses and types in `ref.ex`, keeping its function order.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Refs for the FireFly and SuperFly options" lib/ex_poser/ref.ex test/ex_poser/ref_test.exs test/ex_poser/batch_test.exs`.

### Task 3: `ExPoser.FireFly` get, set and settings

**Files:**
- Create: `lib/ex_poser/firefly.ex`
- Modify: `lib/ex_poser/settings.ex` (add the `:float` and `:int_or_string` kinds)
- Test: `test/ex_poser/firefly_test.exs`

**Interfaces:**
- Consumes: `ExPoser.Settings` (Task 1), the `:firefly` ref (2b), and the fake (2a).
- Produces: `FireFly.props/0`, `get/2`, `get!/2`, `set/1..3`, `set!/1..3`, `settings/1`, `settings!/1` and `table/0`, with the same signatures and argument rules as `Render`'s. The table target is `:firefly` and the label is `"FireFly"`.

- [ ] **Step 1: Write the failing tests:**
  - `"props table names exist in priv/poser_api.json"`: every getter and setter is a `TempestOptionsType` method, and `length(FireFly.props()) == 44`.
  - `"get reads one key and a list"`: `get(:pixel_samples)` is `{:ok, 3}`, and `get([:gamma, :ray_accelerator])` is `{:ok, %{gamma: 2.2, ray_accelerator: :default}}`.
  - `"set round-trips each kind"`: `set(%{pixel_samples: 6, gamma: 2, ray_accelerator: :embree, texture_cache_compression: :zip, hider: 1})`, then `get` gives `6`, `2.0`, `:embree`, `:zip` and `1`.
  - `"hider takes a string too"`: `set(:hider, "raytrace")`, then `get(:hider)` is `{:ok, "raytrace"}`.
  - `"an unknown enum code passes through"`: `set(:ray_accelerator, 9)`, then `get` gives `9`.
  - `"invalid values raise before any request"`: `set(:nope, 1)`, `set(:pixel_samples, 1.5)`, `set(:pixel_samples, true)`, `set(:gamma, "2")`, `set(:ray_accelerator, :bogus)`, `set(:hider, nil)` and `get(:nope)` each raise `ArgumentError`, with `request_count` unchanged.
  - `"settings reads all 44 keys in one request"` and `"settings then set changes nothing"`.
  - `"bang forms"`.
- [ ] **Step 2: Run** `mix test test/ex_poser/firefly_test.exs`. Expected: FAIL, `ExPoser.FireFly` is undefined.
- [ ] **Step 3: Implement** the two kinds and `lib/ex_poser/firefly.ex`. The moduledoc says what the options are and gives the batch-failure contract.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "FireFly options: get, set and settings" lib/ex_poser/firefly.ex lib/ex_poser/settings.ex test/ex_poser/firefly_test.exs`.

### Task 4: `FireFly.load_preset/2` and `save_preset/2`

**Files:** Modify `lib/ex_poser/firefly.ex`. Test: `test/ex_poser/firefly_test.exs`.

**Interfaces:** `load_preset(path, opts \\ [])` and `save_preset(path, opts \\ []) :: {:ok, :ok} | {:error, Error.t()}`, plus `!` variants returning `:ok`, all in `@doc group: "Presets"`. Each is one `Batch.call(:firefly, "LoadPreset" | "SavePreset", [path])`. A non-binary path raises `ArgumentError` before any request.

- [ ] **Step 1: Write the failing tests:** `"save then load restores the options"` (set `pixel_samples` 6, save `"C:/presets/final.prp"`, set 2, load, read 6); `"load_preset of an unknown path is an error"` (`{:error, %ExPoser.Error{}}`, then `assert_no_handles(c)`); `"a non-binary path raises before any request"` (both functions, given `:final`); and the bang forms.
- [ ] **Step 2: Run** the test file. Expected: FAIL, the functions are undefined.
- [ ] **Step 3: Implement** the four functions.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "FireFly options: load and save .prp presets" lib/ex_poser/firefly.ex test/ex_poser/firefly_test.exs`.

### Task 5: `ExPoser.SuperFly`, with `devices/1`

**Files:**
- Create: `lib/ex_poser/superfly.ex`
- Modify: `lib/ex_poser/settings.ex` (add the `:bool` kind)
- Test: `test/ex_poser/superfly_test.exs`

**Interfaces:** the same public functions as `FireFly`'s Task 3 set, with target `:superfly` and label `"SuperFly"`, plus `devices(opts \\ []) :: {:ok, [String.t()]} | {:error, Error.t()}` and `devices!/1` in `@doc group: "Devices"`.

- [ ] **Step 1: Write the failing tests:**
  - the names check (`SuperFlyOptionsType`, `length(props()) == 28`);
  - `"set round-trips each kind"`: `set(%{pixel_samples: 20, clamp_direct_samples: 3, depth_of_field: true, device: "CUDA"})`, then `get` gives `20`, `3.0`, `true` and `"CUDA"`;
  - `"a bool takes only true or false"`: `set(:depth_of_field, 1)` and `set(:depth_of_field, 0)` raise `ArgumentError`, with `request_count` unchanged;
  - `"invalid values raise before any request"`: `set(:nope, 1)`, `set(:device, :cuda)`, `set(:pixel_samples, nil)`;
  - `"devices lists the render devices"`: `devices()` is `{:ok, ["CPU"]}` and `devices!()` is `["CPU"]`;
  - `"settings then set changes nothing"`, and the bang forms.
- [ ] **Step 2: Run** `mix test test/ex_poser/superfly_test.exs`. Expected: FAIL, `ExPoser.SuperFly` is undefined.
- [ ] **Step 3: Implement** the `:bool` kind and `lib/ex_poser/superfly.ex`.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "SuperFly options, and the render device list" lib/ex_poser/superfly.ex lib/ex_poser/settings.ex test/ex_poser/superfly_test.exs`.

### Task 6: Live tests (the user runs them)

**Files:** Modify `test/live/live_poser_test.exs`. Create `plans/phase3c2-findings.md`.

- [ ] **Step 1: Write `@tag :poser` tests** in `describe "renderer options"`. Each test restores only the keys it changes, in an `after`, as 3c-1's do:
  - set and restore `:pixel_samples` and `:gamma` on FireFly, and `:pixel_samples` and `:depth_of_field` on SuperFly;
  - `settings |> set` on each renderer, then a fresh `settings` that equals the first read (any drift is recorded, not fixed);
  - `save_preset` to a temporary `.prp` path, change `:pixel_samples`, `load_preset`, read the value back;
  - probes, printed: what `Hider()` and `FilterType()` return; whether `SetManual(0)` changes the values read back; what `Devices()` returns.
- [ ] **Step 2: Give the user the one-line command** `mix test --only poser test/live/live_poser_test.exs`, one command per message. Record the results and the probe answers in `plans/phase3c2-findings.md`. If a test fails, record it and stop for the user's decision.
- [ ] **Step 3: Commit** with `jj commit -m "Live tests for renderer options; 3c-2 findings" test/live/live_poser_test.exs plans/phase3c2-findings.md`.

### Task 7: Docs (two PRs)

- **7a:** a "Renderer options" section in `guides/rendering.md`: the two modules, the kinds, `settings` as a preset kept by the application, `.prp` presets, `devices`, the batch-failure contract, and what the Task 6 findings settle. `ExPoser.FireFly` and `ExPoser.SuperFly` go in the "Idiomatic API" group in `mix.exs` after `ExPoser.Render`, and each moduledoc links `[Rendering](rendering.md)`. Commit: `jj commit -m "Rendering guide: renderer options" guides/rendering.md mix.exs lib/ex_poser/firefly.ex lib/ex_poser/superfly.ex`.
- **7b:** a concepts row for each module (renderer options → `ExPoser.FireFly` / `ExPoser.SuperFly` functions, no struct) and a cheatsheet section "Change render quality" (Idiomatic `FireFly.set(%{pixel_samples: 6})` next to `ExPoser.Api.TempestOptionsType.set_pixel_samples`). Commit: `jj commit -m "Renderer options in concepts and cheatsheet" guides/concepts.md guides/idiomatic-api.cheatmd`.
- [ ] For each one: check every example against the code, run `mix docs` (no warnings) and `mix test`, then commit.
