# Phase 3c-1 findings: render settings (live run)

## Run 1 (2026-11-29)

`mix test --only poser test/live/live_poser_test.exs`: 23 of 26 passed. The 3 render-settings tests failed, all in the same place.

### Finding 1: `SetBackgroundMovie("")` fails in Poser

Every failure is the restore in `restoring_render/3`, which sets the whole `settings` map back:

```
** (ExPoser.Error) python: SystemError: <built-in method SetBackgroundMovie of
poser.SceneType object at 0x...> returned NULL without setting an error
```

- The scene had no background movie, so `BackgroundMovie()` read `""`, and setting `""` back fails.
- `set` sends keys in sorted order and stops at the first failure, so only `anti_aliased`, `background_color` and `background_image` were set back. Every key after `background_movie` was not restored.
- So `settings |> set` does not round-trip against real Poser when there is no background movie. The fake accepts `""`, so the standalone tests did not catch it.
- Not yet known: whether `SetBackgroundMovie` fails for any path, or only for `""` (or for a file that doesn't exist).

The changes inside each test passed before the restore: `output_res` and `engine` were set and read back as given.

### Probe 1: the "NoneType" getters

`RenderCastShadows`, `RenderIgnoreShaderTrees` and `GroundShadows` returned integers (`1`, `0`, `0`), not `None`. `settings` left nothing out.

### Probe 2: resolution units

- `set(:resolution, {72, :inches})` reads back `72.0`.
- `set(:resolution, {72, :cm})` reads back `28.346456692913385` (72 / 2.54).

So `Resolution()` does not report the number given with the cm unit: it reads back divided by 2.54. A `{n, :cm}` value does not read back as `n`. This is design call 10's case for a unit-dependent read. `settings` reads a plain number and sets it back as a plain number (inches, unit 0), so a scene read as `72.0` sets back as `72.0`, but this was not confirmed because the round-trip test failed first.

### Scene left changed by the failed restores

The original values (from the test's choices) were `engine: :firefly`, `output_res: {640, 480}` and `resolution: 72.0`. After the run, the scene had `engine: :superfly`, `output_res: {800, 600}`, and the resolution last set by probe 2 (72 with the cm unit).

### Settings read from the scene (after the first failed restore)

```
%{engine: :superfly, output_res: {800, 600}, cast_shadows: 1, ignore_shader_trees: 0,
  ground_shadows: 0, resolution: 72.0, anti_aliased: 1,
  background_color: {0.00781261920928955, 0.00781261920928955, 0.00781261920928955},
  background_image: "", background_movie: "", bump_maps: 1, dim_autoscale: 0,
  foreground_color: {0.11328125, 0.11328125, 0.11328125},
  ground_color: {0.0, 0.399993896484375, 0.0}, on_bg_color: 0, on_bg_pict: 1,
  on_black: 0, output_range: {0, 0}, over_type: 2, resolution_scale: 0,
  shadow_color: {0.296875, 0.2656097412109375, 0.25}, texture_maps: 1, to_new_window: 0}
```

`SetBackgroundImage("")` did not fail (it ran before `SetBackgroundMovie` in the same batch).

### Decision

`ExPoser.Render` stays as it is: it mimics the Python API, so working around `SetBackgroundMovie("")` belongs to the application layer. Only the live tests changed. Each test restores only the keys it changes, and the round-trip test leaves out `:background_movie`. Open question for the black-box probes: does `SetBackgroundMovie` work with a real movie path, or fail for every value?

## Run 2 (2026-11-29, after the live-test fix)

`mix test --only poser test/live/live_poser_test.exs`: 26 of 26 passed. The scene had been reset to `engine: :firefly`, `output_res: {640, 480}` and `resolution: 72.0`.

- The round trip (every key but `:background_movie`) set back with no drift: `drift after set back: []`. That includes `resolution: 72.0` and the colours, which read back exactly as read.
- Probe 1 and probe 2 gave the same answers as run 1.
- The restores worked: the scene ended as it started.

### For follow-ups

- **`:resolution` with `:cm`:** `{n, :cm}` reads back as `n / 2.54`. `settings |> set` is unaffected, since a read value is a plain number and is set back as inches. The docs (Task 5) should say that `Resolution()` reads per inch.
- **`SetBackgroundMovie("")`:** the docs (Task 5) should say that a scene with no background movie can't have `background_movie: ""` set back, so the full `settings` map can't be passed to `set` unchanged.
