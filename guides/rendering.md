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
