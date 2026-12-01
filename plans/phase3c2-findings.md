# Phase 3c-2 findings: renderer options (live run)

## Run 1 (2026-11-30)

`mix test --only poser test/live/live_renderer_options_test.exs`: 2 of 5 passed.

Passed:
- FireFly: `:pixel_samples` and `:gamma` set, read back and restored.
- FireFly preset: `save_preset` to `poser.TempLocation()` (`C:\Users\…\AppData\Local\Temp\Poser\14/ex_poser_live.prp`), change `:pixel_samples`, `load_preset`, and the saved value read back.

### Finding 1: `TempestOptionsType.TextureCacheSize()` fails in Poser

```
** (ExPoser.Error) python: SystemError: <built-in method TextureCacheSize of
poser.TempestOptionsType object at 0x...> returned NULL without setting an error
```

- `FireFly.settings` reads every key in one batch, so one failing getter makes the whole read fail. `settings` and `settings |> set` don't work on real Poser while this getter fails.
- This is the same Poser failure as 3c-1's `SetBackgroundMovie("")`, on a getter this time.
- Not yet known: whether it fails always, or only in some state (for example with the texture cache off), and whether any other FireFly getter fails.

### Finding 2: SuperFly's "BoolType" getters return integers

`SuperFly.get!(:depth_of_field)` returned `0`, not `false`, although Poser's API docs say `<BoolType> DepthOfField()`. The test's `not 0` raised.

- `:depth_of_field` and the other six are `:bool` keys, which take only `true` or `false`. So the `settings` map, holding `0`, can't be set back: the round trip would raise `ArgumentError` before any request.
- Not yet known: whether all seven return integers, and whether the setters take integers, booleans or both.

### Probes

- Probe 1: `Hider()` returned `0` and `FilterType()` returned `0`, both integers.
- Probe 2 (manual): not reached, because `settings` failed first.
- Probe 3: `Devices()` returned 7 strings: `"NVIDIA GeForce GTX 1050 Ti"`, `"NVIDIA GeForce GTX 980 Ti (Display)"`, the two `OptiX:` forms of those, `"Intel Core i7-6900K CPU @ 3.20GHz"`, `"Multi Device"` and `"OptiX:Multi Device"`.

### Scene state

The failing tests stopped before changing anything, so nothing was left changed.

## Probe run 2 (2026-11-30)

`mix test --only probe_run_2 test/live/live_renderer_options_test.exs`: passed (it only prints).

- Probe 4: reading each key on its own, `:texture_cache_size` is the only FireFly getter that fails. No SuperFly getter fails.
- Probe 5: `TextureCacheSize()` fails with `UseTextureCache` at 0 and at 1, so it fails always, not only with the cache off. `UseTextureCache` was restored.
- Probe 6: all seven SuperFly "BoolType" getters return integers: `depth_of_field` 0, `motion_blur` 0, `progressive_refinement` 0, `reflective_caustics` 0, `refractive_caustics` 0, `sample_all_lights_direct` 1, `sample_all_lights_indirect` 1.
- Probe 6: `SetDepthOfField` takes `1`, `0`, `true` and `false`, and reads back `1` or `0` every time. `DepthOfField` was restored to 0.

## What changed after runs 1 and 2

The user chose (2026-11-30):
- `:texture_cache_size` stays a FireFly key, but set-only: `set` sends `SetTextureCacheSize` as before, `get` raises `ArgumentError` before any request, and `settings` leaves it out (PR #117).
- SuperFly's seven "BoolType" options became `:int` flags, taking and reading back `1` or `0`, and the `:bool` kind was removed (PR #116).

The probe test from run 2 was removed from the live file; its results are above.

## Run 3 (2026-11-30)

`mix test --only poser test/live/live_renderer_options_test.exs`: 5 of 5 passed.

- `settings |> set` round-trips with no drift on both renderers: FireFly's 43 readable keys and SuperFly's 28.
- FireFly's fractional options read back as single-precision values widened to doubles (for example `gamma: 2.200000047683716`, `tone_exposure: 1.600000023841858`). Setting such a value back reads back the same value, so presets don't drift.
- SuperFly's `:device` reads back as one of the `Devices()` names (`"Intel Core i7-6900K CPU @ 3.20GHz"` here) and sets back unchanged.
- Probe 1: `Hider()` and `FilterType()` still return `0`. `:hider` stays `:int_or_string`, since Poser's docs say string; it reads back what Poser gives.
- Probe 2 (manual): flipping `Manual` from 1 to 0 changed no other option read back, and restoring left no drift. So the auto/manual switch doesn't rewrite the stored values when it is flipped; whether it changes what FireFly renders with is a question for 3c-3 (rendering).
- Probe 3: `Devices()` returned the same 7 names as run 1.
- Preset save and load round-tripped again.

Open items for the black-box probes: `FireFlyOptions(index)` / `FireFlyOptionsByName(name)`, and `ExtraOutput(output)` (from the design's non-goals); whether `TextureCacheSize()` works in any Poser state.
