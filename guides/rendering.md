# Rendering

## Render settings

The scene's render settings are the renderer, the output size and frame
range, the resolution, the background and the render flags.
`ExPoser.Render` reads and sets them by atom key. There is no struct and
no handle: each key stands for a getter and setter pair on the scene, such
as `OutputRes`/`SetOutputRes`.

```elixir
ExPoser.Render.get(:engine)
#=> {:ok, :firefly}

ExPoser.Render.get([:output_res, :background_color])
#=> {:ok, %{output_res: {640, 480}, background_color: {0.5, 0.5, 0.5}}}

ExPoser.Render.set(%{engine: :superfly, output_res: {1920, 1080}})
#=> {:ok, :ok}
```

Several keys are read or set in one batch, so one request does the lot.
`ExPoser.Render.props/0` lists the keys.

## Keys and values

| Key | Value |
|---|---|
| `:engine` | `:preview`, `:firefly`, `:poser4`, `:sketch` or `:superfly` |
| `:output_res` | `{width, height}`, integers |
| `:output_range` | `{first, last}` frames, integers |
| `:resolution` | a number, or `{n, :inches}` / `{n, :cm}` (see below) |
| `:resolution_scale`, `:dim_autoscale`, `:over_type` | an integer |
| `:background_color`, `:foreground_color`, `:ground_color`, `:shadow_color` | `{r, g, b}`, numbers |
| `:background_image`, `:background_movie` | a file path string |
| `:anti_aliased`, `:bump_maps`, `:cast_shadows`, `:ground_shadows`, `:ignore_shader_trees`, `:on_bg_color`, `:on_bg_pict`, `:on_black`, `:texture_maps`, `:to_new_window` | `1` on, `0` off |

A colour reads back as floats, so `{0, 0, 1}` reads back as
`{0.0, 0.0, 1.0}`. A renderer code ExPoser doesn't know reads back as an
integer, and `set(:engine, 7)` passes an integer through.

Keys and values are checked before anything is sent. An unknown key, `nil`
or a value of the wrong shape raises `ArgumentError`, and nothing changes:

```elixir
ExPoser.Render.set(:output_res, {1920.0, 1080})
#=> ** (ArgumentError) :output_res takes a {x, y} tuple of integers, got {1920.0, 1080}
```

## Settings as a preset

`ExPoser.Render.settings/1` reads every key in one batch, as a plain map.
The map can be kept and set again later, so it works as a render preset:

```elixir
preset = ExPoser.Render.settings!()
#=> %{engine: :firefly, output_res: {640, 480}, resolution: 72.0, ...}

# ... change things, then put them back:
ExPoser.Render.set!(preset)
#=> :ok
```

A setting that Poser reads as `None` is left out of the map. Poser's
documentation says three of them may (`:cast_shadows`,
`:ignore_shader_trees` and `:ground_shadows`), though the live tests have
only seen integers from them.

A scene with no background movie reads `background_movie: ""`, and Poser
rejects `SetBackgroundMovie("")` with a `SystemError`. Drop that key before
setting such a map back:

```elixir
ExPoser.Render.set!(Map.delete(preset, :background_movie))
```

## When a setter fails

`set` sends its keys in sorted order, in one batch. If Poser rejects a
setter, the batch stops there: the keys before it are set, the rest are
not, and the error's `details.index` is that key's position in sorted key
order. A failed `set` can leave the settings part-changed. See
[Errors](errors.md).

## Resolution units

`:resolution` takes a plain number, which Poser takes in inches, or a
number with a unit: `{72, :inches}` or `{72, :cm}`. Poser converts a value
given in centimetres, so it doesn't read back as the number given:

```elixir
ExPoser.Render.set(:resolution, {72, :cm})
ExPoser.Render.get(:resolution)
#=> {:ok, 28.346456692913385}
```

That is 72 / 2.54. A value read with `get` or `settings` is a plain number,
and the live tests found that it sets back unchanged.

## Renderer options

Each renderer has its own options, apart from the scene's render settings:
FireFly's pixel samples, ray depth, global illumination and tone mapping,
and SuperFly's samples, bounces, caustics and render device.
`ExPoser.FireFly` and `ExPoser.SuperFly` work like `ExPoser.Render`: atom
keys, `get`, `set` and `settings`, one batch per call, and values checked
before anything is sent. The options belong to the scene's current options
object for that renderer, which each request looks up afresh, so there is
still no struct and no handle.

```elixir
ExPoser.FireFly.get([:pixel_samples, :gamma])
#=> {:ok, %{pixel_samples: 3, gamma: 2.200000047683716}}

ExPoser.FireFly.set(%{pixel_samples: 6, ray_accelerator: :embree})
#=> {:ok, :ok}

ExPoser.SuperFly.set(%{pixel_samples: 20, depth_of_field: 1})
#=> {:ok, :ok}
```

What each kind of key takes:

| Kind | Keys (examples) | Value |
|---|---|---|
| Counts and flags | FireFly `:pixel_samples`, `:use_gi`; SuperFly `:max_bounces` | an integer |
| SuperFly flags | `:depth_of_field`, `:motion_blur`, `:progressive_refinement`, the caustics and the sample-all-lights pair | an integer, `1` on and `0` off |
| Fractions | FireFly `:gamma`, `:gi_intensity`; SuperFly `:filter_glossy` | a number, sent as a float |
| Constants | FireFly `:ray_accelerator`, `:texture_cache_compression` | an atom (`:embree`, `:zip`, …) or an integer code |
| `:hider` (FireFly) | | an integer or a string, as Poser gives it |
| `:device` (SuperFly) | | a string, one of `ExPoser.SuperFly.devices/1` |

Poser's documentation calls the SuperFly flags booleans, but Poser reads
them as `1` and `0`, so ExPoser does too: `true` raises `ArgumentError`.
FireFly's fractions are single precision inside Poser, so `2.2` reads back
as `2.200000047683716`. A value read back sets back unchanged.

`:texture_cache_size` is set-only. Poser's `TextureCacheSize()` getter
fails every time, so `ExPoser.FireFly.get/2` raises `ArgumentError` for it
before any request, and `settings` leaves it out. `set` sends it as usual:

```elixir
ExPoser.FireFly.set(:texture_cache_size, 1024)
#=> {:ok, :ok}
```

### Options as presets

`settings/1` on each module reads every option as a plain map that `set/1`
takes back, as `ExPoser.Render.settings/1` does. Keeping and choosing the
maps (a quick draft, a final render) is up to the application. A full
preset is the scene's render settings plus the options of the renderer it
uses:

```elixir
draft = %{
  render: ExPoser.Render.settings!(),
  firefly: ExPoser.FireFly.settings!()
}

# later:
ExPoser.Render.set!(Map.delete(draft.render, :background_movie))
ExPoser.FireFly.set!(draft.firefly)
```

FireFly also has Poser's own `.prp` preset files, the ones the Render
Settings dialog saves. The path is on the machine Poser runs on:

```elixir
ExPoser.FireFly.save_preset("C:/Presets/final.prp")
#=> {:ok, :ok}
ExPoser.FireFly.load_preset("C:/Presets/final.prp")
#=> {:ok, :ok}
```

### Render devices

`ExPoser.SuperFly.devices/1` lists the devices SuperFly can render on, as
Poser names them. Choose one by setting `:device` to one of the names:

```elixir
ExPoser.SuperFly.devices()
#=> {:ok, ["NVIDIA GeForce GTX 1050 Ti", "OptiX:NVIDIA GeForce GTX 1050 Ti",
#=>        "Intel Core i7-6900K CPU @ 3.20GHz", "Multi Device", ...]}

ExPoser.SuperFly.set(:device, "OptiX:NVIDIA GeForce GTX 1050 Ti")
#=> {:ok, :ok}
```

A `set` that Poser rejects part-way stops the batch, as for render
settings: see [When a setter fails](#when-a-setter-fails).
