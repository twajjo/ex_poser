# Phase 3c-1: Render Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add `ExPoser.Render`, which reads and sets the scene's 23 render settings by atom key in one batch, and reads them all as a plain map that `set` takes back.

**Architecture:** `ExPoser.Render` is a plain module with no struct. A property table maps each key to `{getter, setter, kind}` on `SceneType`. `get` and `set` build one `ExPoser.Batch` of `Batch.call(b, :scene, method, args)` ops, so there are no new bridge ops and no handles. Values are checked and encoded per kind before anything is sent.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (the standalone Python bridge on `python/fake_poser.py`), Python 3 `unittest` for the Fake Poser, and jj for commits.

**Spec:** `plans/phase3c1-render-settings-design.md`

## Global Constraints

- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` variant that raises (via `Ref.unwrap!/1`), except `props/0`.
- Options are checked with `Keyword.validate!`: `:server` and `:timeout` only. Render settings take no `:frame`.
- No handle is returned or kept. Every test ends with `assert_no_handles(c)`.
- Renderer atoms: `:preview` 0, `:firefly` 1, `:poser4` 2, `:sketch` 3, `:superfly` 4, through `ExPoser.Const.render_engine_code/1`. An unknown code read from Poser stays an integer. An integer passes through on the way in. Any other value raises `ArgumentError`.
- Values are checked before any request: an unknown key, `nil`, a bad renderer, a colour that isn't three numbers, a pair that isn't two integers, or a path that isn't a binary raises `ArgumentError`, and `Client.request_count/1` is unchanged.
- `set` sends its keys in sorted order. A setter Poser rejects stops the batch, and `details.index` is that setter's position in sorted key order.
- Module layout (the user's rule): attributes, aliases and types first; then every `def` A–Z by name, then arity; then every `defp` A–Z. An anonymous function bound to a variable spans several lines.
- Each public function gets `@doc group: "Settings"` and an *Examples* section.
- Checks for each task: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo --strict` on the changed files, `mix test`, and `python3 -m unittest discover python/tests`.
- Commits use `jj commit -m "<message>" <files>` with no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, which must stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## The property table (Tasks 1 and 2)

| Key | Getter | Setter | Kind |
|---|---|---|---|
| `:anti_aliased` | `RenderAntiAliased` | `SetRenderAntiAliased` | `:int` |
| `:background_color` | `BackgroundColor` | `SetBackgroundColor` | `:color` |
| `:background_image` | `BackgroundImage` | `SetBackgroundImage` | `:string` |
| `:background_movie` | `BackgroundMovie` | `SetBackgroundMovie` | `:string` |
| `:bump_maps` | `RenderBumpMaps` | `SetRenderBumpMaps` | `:int` |
| `:cast_shadows` | `RenderCastShadows` | `SetRenderCastShadows` | `:int` |
| `:dim_autoscale` | `RenderDimAutoscale` | `SetRenderDimAutoscale` | `:int` |
| `:engine` | `CurrentRenderEngine` | `SetCurrentRenderEngine` | `:engine` |
| `:foreground_color` | `ForegroundColor` | `SetForegroundColor` | `:color` |
| `:ground_color` | `GroundColor` | `SetGroundColor` | `:color` |
| `:ground_shadows` | `GroundShadows` | `SetGroundShadows` | `:int` |
| `:ignore_shader_trees` | `RenderIgnoreShaderTrees` | `SetRenderIgnoreShaderTrees` | `:int` |
| `:on_bg_color` | `RenderOnBGColor` | `SetRenderOnBGColor` | `:int` |
| `:on_bg_pict` | `RenderOnBGPict` | `SetRenderOnBGPict` | `:int` |
| `:on_black` | `RenderOnBlack` | `SetRenderOnBlack` | `:int` |
| `:output_range` | `OutputRange` | `SetOutputRange` | `:pair` |
| `:output_res` | `OutputRes` | `SetOutputRes` | `:pair` |
| `:over_type` | `RenderOverType` | `SetRenderOverType` | `:int` |
| `:resolution` | `Resolution` | `SetResolution` | `:resolution` |
| `:resolution_scale` | `ResolutionScale` | `SetResolutionScale` | `:int` |
| `:shadow_color` | `ShadowColor` | `SetShadowColor` | `:color` |
| `:texture_maps` | `RenderTextureMaps` | `SetRenderTextureMaps` | `:int` |
| `:to_new_window` | `RenderToNewWindow` | `SetRenderToNewWindow` | `:int` |

Encoding per kind (the setter's argument list), and decoding of the getter's result:

| Kind | Accepted value | Sent | Read back |
|---|---|---|---|
| `:int` | an integer | `[v]` | as Poser gives it |
| `:color` | `{r, g, b}` of numbers | `[r * 1.0, g * 1.0, b * 1.0]` | a list becomes `{r, g, b}` |
| `:pair` | `{x, y}` of integers | `[x, y]` | a list becomes `{x, y}` |
| `:string` | a binary | `[v]` | as Poser gives it |
| `:engine` | a renderer atom or an integer | `[code]` | a known code becomes its atom; others stay integers |
| `:resolution` | a number, or `{n, :inches}` / `{n, :cm}` | `[n * 1.0]`, or `[n * 1.0, 0]` / `[n * 1.0, 1]` | as Poser gives it |

## Review Focus

1. **`settings |> set` when a getter returns `nil`.** `settings` leaves the key out, so the map sets back cleanly and changes nothing. The test goes in Task 3.
2. **A `:resolution` tuple with an unknown unit** (`{72, :mm}`) or a non-number (`{"72", :cm}`) raises `ArgumentError` with no request. The test goes in Task 2.
3. **An engine code Poser knows but ExPoser doesn't** (for example `7`) is set as an integer and reads back as `7`, not an error. The test goes in Task 2.
4. **An empty map or empty key list.** `set(%{})` returns `{:ok, :ok}` and `get([])` returns `{:ok, %{}}`, both with no request. The test goes in Task 2.
5. **A pair given floats** (`{1920.0, 1080}`) raises `ArgumentError` with no request, since the setters take integers. The test goes in Task 2.

## Tasks and PRs

| Task | Bookmark |
|---|---|
| 0 | `3c1-0-spec-plan` (this plan and the design) |
| 1 | `3c1-1-fake-render` |
| 2 | `3c1-2-get-set` |
| 3 | `3c1-3-settings` |
| 4 | `3c1-4-live-tests` |
| 5a | `3c1-5a-guide` |
| 5b | `3c1-5b-concepts-cheatsheet` |

### Task 1: Fake Poser render settings

**Files:**
- Create: `python/fake_render.py` (a `RenderSettings` mixin class, to keep `fake_poser.py` small)
- Modify: `python/fake_poser.py` (`class SceneType(fake_render.RenderSettings)`, and call the mixin's initialiser from `SceneType.__init__`)
- Test: `python/tests/test_fake_render.py`

**Interfaces:**
- Produces: every getter and setter in the property table on `SceneType`, with stored values. Setters with `{<IntType> on = 1}` default `on` to 1, and `SetResolution(scale, unit=0)` stores both. Colour and pair getters return tuples.
- Defaults: `engine` 1, `output_res` (640, 480), `output_range` (0, 29), `resolution` 72.0 with unit 0, `resolution_scale` 0, `dim_autoscale` 0, `over_type` 0, `anti_aliased` 1, `bump_maps` 1, `cast_shadows` 1, `ignore_shader_trees` 0, `on_bg_color` 1, `on_bg_pict` 0, `on_black` 0, `texture_maps` 1, `to_new_window` 0, `ground_shadows` 1, the four colours (0.5, 0.5, 0.5), and the two paths `""`.
- Setters raise `TypeError` for an argument of the wrong type (an `int` setter given `None` or a string, a colour given a non-number).
- Fake only: `SetFakeNoneGetters(on)`. While it is on, `RenderCastShadows`, `RenderIgnoreShaderTrees` and `GroundShadows` return `None`, as their docs say. Task 3 uses it.

- [ ] **Step 1: Write the failing Python tests:** `test_defaults` (each default above), `test_round_trip` (each setter then its getter), `test_on_defaults_to_1` (`SetRenderOnBlack()` gives 1), `test_resolution_unit` (`SetResolution(2.0, 1)` stores 2.0 and unit 1), `test_type_errors` (`SetRenderOnBlack(None)` and `SetBackgroundColor("a", 0, 0)` raise `TypeError`), and `test_fake_none_getters`.
- [ ] **Step 2: Run** `python3 -m unittest python.tests.test_fake_render -v`. Expected: FAIL with `ImportError`.
- [ ] **Step 3: Implement `RenderSettings`** in `python/fake_render.py`, as the interfaces say.
- [ ] **Step 4: Run** `python3 -m unittest discover python/tests` and `mix test`. Expected: all pass, 440 Elixir tests unchanged.
- [ ] **Step 5: Commit** with `jj commit -m "Fake Poser: scene render settings" python/fake_render.py python/fake_poser.py python/tests/test_fake_render.py`.

### Task 2: `Render.get`, `set` and `props`

**Files:**
- Create: `lib/ex_poser/render.ex`
- Test: `test/ex_poser/render_test.exs`

**Interfaces:**
- Consumes: the Task 1 fake; `Batch.call(b, :scene, method, args)`, `Batch.run/2`, `Ref.unwrap!/1`, `ExPoser.Const.render_engine_code/1`.
- Produces:
  - `Render.props() :: [atom()]`, the 23 keys sorted.
  - `Render.get(key | [key], opts) :: {:ok, term() | %{atom() => term()}} | {:error, Error.t()}` and `get!/2`.
  - `Render.set(map, opts \\ [])`, `set(key, value)`, `set(key, value, opts) :: {:ok, :ok} | {:error, Error.t()}`, and `set!/1..3`. `set/2` takes `(map, opts)` when the first argument is a map, otherwise `(key, value)`.
  - Private (Task 3 uses them): the table `@props`, `check!/2` (raises on a bad key or value) and `decode/2`.

- [ ] **Step 1: Write the failing tests** in `test/ex_poser/render_test.exs`:
  - `"props table names exist in priv/poser_api.json"`: every getter and setter is a `SceneType` method, and `length(Render.props()) == 23`.
  - `"get reads one key and a list"`: `get(:engine)` is `{:ok, :firefly}`; `get([:output_res, :background_color])` is `{:ok, %{output_res: {640, 480}, background_color: {0.5, 0.5, 0.5}}}`.
  - `"set round-trips each kind"`: `set(%{engine: :superfly, output_res: {1920, 1080}, shadow_color: {0, 0, 1}, background_image: "C:/bg.png", on_black: 1})`, then `get` gives those values, with the colour as `{0.0, 0.0, 1.0}`.
  - `"set takes a resolution with or without a unit"`: `set(:resolution, 150)` reads back `150.0`; `set(:resolution, {2, :cm})` reads back `2.0`.
  - `"an unknown engine code passes through"`: `set(:engine, 7)` then `get(:engine)` is `{:ok, 7}`.
  - `"empty map and empty list send nothing"`: `set(%{})` is `{:ok, :ok}` and `get([])` is `{:ok, %{}}`, with `request_count` unchanged.
  - `"invalid values raise before any request"`: each of `set(:nope, 1)`, `set(:on_black, nil)`, `set(:engine, :bogus)`, `set(:shadow_color, {1, 2})`, `set(:output_res, {1920.0, 1080})`, `set(:background_image, 5)`, `set(:resolution, {72, :mm})`, `set(:resolution, {"72", :cm})` and `get(:nope)` raises `ArgumentError`, with `request_count` unchanged.
  - `"bang forms"`: `get!(:engine)` is `:firefly` and `set!(:on_black, 1)` is `:ok`.
  - Each test ends with `assert_no_handles(c)`.
- [ ] **Step 2: Run** `mix test test/ex_poser/render_test.exs`. Expected: FAIL, `ExPoser.Render` is undefined.
- [ ] **Step 3: Implement** `lib/ex_poser/render.ex` from the table and the encoding table above, following `ExPoser.Material`'s `get`/`set`. The moduledoc says what the module is and gives the batch-failure contract from the Global Constraints.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Render settings: get, set and props" lib/ex_poser/render.ex test/ex_poser/render_test.exs`.

### Task 3: `Render.settings`

**Files:**
- Modify: `lib/ex_poser/render.ex`
- Test: `test/ex_poser/render_test.exs`

**Interfaces:**
- Consumes: Task 2's table, `decode/2` and `get/2`.
- Produces: `Render.settings(opts \\ []) :: {:ok, %{atom() => term()}} | {:error, Error.t()}` and `settings!/1`. Every key is read in one batch, and keys whose value is `nil` are left out.

- [ ] **Step 1: Write the failing tests:**
  - `"settings reads every key in one request"`: the map has all 23 keys, and `request_count` rises by the same amount as for one `get` (one batch).
  - `"settings then set changes nothing"`: `settings!() |> set!()` then `settings!()` equals the first read.
  - `"settings leaves out nil values"`: after `Batch.call(:scene, "SetFakeNoneGetters", [1])` has run, `settings!()` has no `:cast_shadows`, `:ignore_shader_trees` or `:ground_shadows`, and `set!(settings!())` succeeds. Reset with `SetFakeNoneGetters(0)` at the end.
- [ ] **Step 2: Run** `mix test test/ex_poser/render_test.exs`. Expected: FAIL, `settings/1` is undefined.
- [ ] **Step 3: Implement `settings/1` and `settings!/1`.**
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Render settings: read them all as a map" lib/ex_poser/render.ex test/ex_poser/render_test.exs`.

### Task 4: Live tests (the user runs them)

**Files:**
- Modify: `test/live/live_poser_test.exs`
- Create: `plans/phase3c1-findings.md`

- [ ] **Step 1: Write `@tag :poser` tests** in a `describe "render settings"` block. Each reads `Render.settings!()` first and sets it back in an `after`:
  - set `:output_res` and `:engine` to other values, read them back and restore them;
  - set every key to the value just read (`settings |> set`) and compare a fresh `settings`;
  - print what `RenderCastShadows`, `RenderIgnoreShaderTrees` and `GroundShadows` return (probe 1), and what `Resolution()` gives after `set(:resolution, {72, :inches})` and after `{72, :cm}` (probe 2).
- [ ] **Step 2: Give the user the one-line command** `mix test --only poser test/live/live_poser_test.exs`, one command per message. Record the output and the probe answers in `plans/phase3c1-findings.md`. If the round-trip test shows `:resolution` drifting, record it (design call 10) and stop for the user.
- [ ] **Step 3: Commit** with `jj commit -m "Live tests for render settings; 3c-1 findings" test/live/live_poser_test.exs plans/phase3c1-findings.md`.

### Task 5: Docs (two PRs)

- **5a:** `guides/rendering.md` with a "Render settings" section (keys and kinds, `settings` as a preset, the batch-failure contract, units for `:resolution`), in `mix.exs` `extras` and the Guides group after `"guides/materials.md"`. `ExPoser.Render` goes in the "Idiomatic API" group after `ExPoser.ShaderOutput`, and its moduledoc links `[Rendering](rendering.md)`. Commit: `jj commit -m "Rendering guide: render settings" guides/rendering.md mix.exs lib/ex_poser/render.ex`.
- **5b:** a concepts row (the scene's render settings → `ExPoser.Render` functions, no struct) and a cheatsheet section "Change the render size" (Idiomatic `Render.set(%{output_res: {1920, 1080}})` next to `ExPoser.Api.SceneType.set_output_res`). Commit: `jj commit -m "Render settings in concepts and cheatsheet" guides/concepts.md guides/idiomatic-api.cheatmd`.
- [ ] Each one: check every example against the code, run `mix docs` (no warnings) and `mix test`, then commit.
