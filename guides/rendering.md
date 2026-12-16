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

## Show and hide for a shot

Poser's visibility flags are atom keys on `ExPoser.Actor` and
`ExPoser.Figure`, read and set with `get` and `set`, `true` or `false`.
An actor (a body part, prop, camera or light) has five,
`ExPoser.Actor.props/0`, described here in PoserPython's own words:

| Key | PoserPython | Whether the actor… |
|---|---|---|
| `:visible` | `Visible` | is displayed in the scene |
| `:visible_in_render` | `VisibleInRender` | is visible in renders |
| `:visible_in_camera` | `VisibleInCamera` | is visible for the camera |
| `:visible_in_reflections` | `VisibleInReflections` | is visible in reflections |
| `:visible_in_idl` | `VisibleInIDL` | casts indirect light |

A figure has one, `:visible`, for the whole figure.

```elixir
{:ok, andy} = ExPoser.Scene.figure("Andy")
ExPoser.Figure.set(andy, :visible, false)
#=> {:ok, :ok}

{:ok, ball} = ExPoser.Scene.actor("Ball")
ExPoser.Actor.set(ball, %{visible_in_camera: false, visible_in_reflections: true})
#=> {:ok, :ok}
ExPoser.Actor.get(ball, :visible_in_camera)
#=> {:ok, false}
```

A map sets several flags in one request, and on an actor it can mix
flags with dials (`%{"xtran" => 1.0, visible: false}`). An unknown key or
a value other than `true` or `false` raises `ArgumentError` before any
request.

Hiding a figure takes the whole figure off the screen at once, with no
redraw. Its body parts keep their own flags: each part's `:visible` still
reads `true` while the figure is hidden, and the figure comes back as it
was when it is shown again. These are Poser's flags, and what each one
does in a render is Poser's behaviour; the live tests check what they
read, not how a render looks.

Nothing puts the flags back for you. Read what you change first, and set
it back after the shot:

```elixir
before = ExPoser.Figure.get!(andy, :visible)
ExPoser.Figure.set!(andy, :visible, false)
file = ExPoser.Render.render!()
ExPoser.Figure.set!(andy, :visible, before)
```

## Render and fetch the image

`ExPoser.Render.render/1` runs Poser's `Render()` with the current
settings, waits for it to finish, and returns the file Poser wrote. Poser
writes each render as an OpenEXR file in its render folder, named by the
second the render started:

```elixir
ExPoser.Render.render()
#=> {:ok, %{name: "2026-12-01_20h02m38s.exr", size: 64429,
#=>         path: "F:\\ProgramData\\Poser14\\RenderCache\\2026-12-01_20h02m38s.exr"}}
```

`render` lists the render folder, renders, and lists it again. The file
that is new, or whose size or time changed, is the render's. If there is
none, the error is `:not_found`; if there are several, it is `:ambiguous`
with them in `details.files`. It never guesses.

### Fetching the file

The path is on the machine Poser runs on. `ExPoser.Render.read_file/2`
fetches the bytes over the connection, by file name or by full path:

```elixir
{:ok, file} = ExPoser.Render.render()
{:ok, exr} = ExPoser.Render.read_file(file.name)
File.write!("shot_01.exr", exr)
```

The file comes over in pieces of 4 MiB, one request each (`:chunk` sets
the size, up to 16 MiB). At 320×240 the live tests saw a 64 KB FireFly
EXR and a 3 MB SuperFly one. `ExPoser.Render.files/1` lists the render
folder (name, size and time of each file), and
`ExPoser.Render.cache_location/1` gives its path.

Only files directly in the render folder can be read. Anything else is
refused before it is opened:

```elixir
ExPoser.Render.read_file("..\\x")
#=> {:error, %ExPoser.Error{kind: :python, class: "PermissionError", ...}}
```

ExPoser doesn't rename, move, convert or delete files. Naming shots,
converting EXR to another format and clearing out old renders are up to
the application. Old renders stay in Poser's render folder until something
removes them.

### Named copies with `save_image`

`ExPoser.Render.save_image/3` is Poser's `SaveImage`. It writes the last
render, at the render size, as a `"bmp"`, `"jpg"`, `"pct"`, `"png"` or
`"tif"` file under the name given, and a PNG keeps the alpha channel. To
fetch the copy, save it into the render folder:

```elixir
{:ok, folder} = ExPoser.Render.cache_location()
ExPoser.Render.save_image("png", folder <> "\\shot_01.png")
#=> {:ok, :ok}
ExPoser.Render.read_file("shot_01.png")
#=> {:ok, <<137, 80, 78, 71, 13, 10, 26, 10, ...>>}
```

`:compression` is an integer (default 0; the quality from 10 to 100 for
`"jpg"`), or for `"tif"` an atom from `ExPoser.Const.tiff_keys/0`:

```elixir
ExPoser.Render.save_image("tif", folder <> "\\shot_01.tif", compression: :lzw)
#=> {:ok, :ok}
```

### Long renders

`render` waits up to its `:timeout`: 30 minutes by default, and
`:infinity` is allowed. Poser's main thread is busy while it renders, so
other requests wait their turn. The connection's heartbeat is answered on
another thread and kept answering in 0–2 ms through a SuperFly render in
the probes, so a long render doesn't drop the connection.

If the wait times out or the connection drops anyway, `render` returns
that error, but Poser goes on rendering and the file still lands in the
render folder. `ExPoser.Render.files/1` finds it: the names sort by time.

Keep a render pipeline sequential: one render at a time, and nothing else
changing the scene (another process, or someone in Poser's window) until
`render` returns. A second render in the same window would add a second
file, and `render` would return `:ambiguous`.

### An older add-on

`render`, `files` and `read_file` use two operations that older add-ons
don't have. An add-on deployed before them answers with an error that
says so:

```elixir
ExPoser.Render.files()
#=> {:error, %ExPoser.Error{kind: :bad_request,
#=>   message: "the Poser add-on is too old for this call: redeploy it (scripts/deploy_addon.sh) and restart Poser"}}
```

## Numbered stills

`ExPoser.MovieMaker.render_images/2` renders a range of frames and writes
each one as an image file. The range and the other movie settings are atom
keys, read and set as in `ExPoser.Render`:

```elixir
before = ExPoser.MovieMaker.get!([:output_start_frame, :output_end_frame, :auto_make_movie])

ExPoser.MovieMaker.set!(%{output_start_frame: 0, output_end_frame: 9, auto_make_movie: 0})
ExPoser.MovieMaker.render_images("C:\\renders\\shot_0000.png")
#=> {:ok, :ok}

ExPoser.MovieMaker.set!(before)
```

This writes `shot_0001.png` to `shot_0010.png`. Frames count from 0 in
ExPoser and from 1 in the file names, as in Poser's window. The stills have
the scene's size, `:output_res` in `ExPoser.Render`. In the live tests a PNG
had a transparent background.

The path is on Poser's machine. To fetch the stills with
`ExPoser.Render.read_file/2`, write them into the render folder
(`ExPoser.Render.cache_location/1`).

> #### Turn `:auto_make_movie` off first {: .warning}
>
> It was on in the scene we tested. With it on, Poser wrote the stills and
> then opened the dialog "That does not appear to be a valid movie frame",
> and the call waited until someone pressed OK.

## From stills to a movie

Rendering the stills and making the movie are separate steps, and ExPoser
only does the first. Between them, the stills are yours to change: rotate,
crop, retouch or drop them.

### Look at the camera first

The stills show what the scene's current camera sees. A camera that is
rolled 90 degrees, for example to fit a standing figure into a wide frame,
gives stills that lie on their side. The camera can also move during the
range. ExPoser doesn't check for either, so read the camera's dials at each
frame before you render:

```elixir
camera = ExPoser.Scene.current_camera!()
dials = ["roll", "pitch", "yaw", "dollyX", "dollyY", "dollyZ"]
views = for frame <- 0..9, do: ExPoser.Camera.get!(camera, dials, frame: frame)

hd(views)["roll"]
#=> 90.0
length(Enum.uniq(views))
#=> 1
```

One distinct view means that none of these dials changes in the range. With
more than one, a single rotation may not suit every still. The dial names
are the Aux Camera's; `ExPoser.Actor.parameters!(camera.actor)` lists any
camera's dials.

### Change the stills

Any image tool will do. With ffmpeg, a separate program, this turns every
still 90 degrees counter-clockwise, which puts stills from a camera rolled
+90 degrees upright:

```text
ffmpeg -start_number 1 -i shot_%04d.png -vf transpose=2 upright_%04d.png
```

Leave this out if you want the movie as the camera sees it.

### Make the movie

In Poser 14, PoserPython's `MakeMovie` and the `:auto_make_movie` setting
only opened the dialog above when they were tried. Two ways that worked:

- **In Poser:** choose Animation > Make Movie, set Image Path to the stills
  without their number (`upright.png`), and click Encode Existing Images.
- **With ffmpeg:**

  ```text
  ffmpeg -framerate 30 -start_number 1 -i upright_%04d.png -c:v libx264 -pix_fmt yuv420p movie.mp4
  ```

  Transparent areas came out black in our test.
