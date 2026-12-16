# Concepts

## Poser and Elixir, side by side

| Poser | Elixir | Notes |
|---|---|---|
| The open scene, with its single global current frame | `ExPoser.Scene` functions (no struct; there is one scene) | Poser has one current frame per scene. The `frame:` option sets it, does the work, then restores it. Only `ExPoser.Scene.set_frame/2` leaves it moved. |
| Figure (in the GUI's figure menu, e.g. "Figure 1") | `%ExPoser.Figure{internal, name}` | `internal` is the key. `name` is the GUI label and can be renamed or repeated. |
| Actor: a body part, prop, camera or light | `%ExPoser.Actor{figure, internal, name}` | Body parts have `figure` set. Props, cameras and lights have `figure: nil` and are found with `ExPoser.Scene.actor/2`. |
| Showing and hiding: an actor's or a figure's visibility flags | Atom keys in `ExPoser.Actor.get/3` and `ExPoser.Actor.set/3`, `ExPoser.Figure.get/3` and `ExPoser.Figure.set/3`, `true` or `false` | An actor has five (`ExPoser.Actor.props/0`), a figure one, `:visible`. Hiding a figure takes all of it off the screen at once, but its parts' own flags stay `true`. See [Rendering](rendering.md#show-and-hide-for-a-shot). |
| Light (an actor with no figure) | `%ExPoser.Light{actor: %ExPoser.Actor{}}` | `ExPoser.Light.get/3` and `ExPoser.Light.set/3` reach its dials (strings) and its method-only properties (atoms) together. |
| Camera (an actor with no figure) | `%ExPoser.Camera{actor: %ExPoser.Actor{}}` | Its settings (focal length, position, …) are all dials. PoserPython has no method that creates a camera. |
| The scene's current camera | `ExPoser.Scene.current_camera/1`, `ExPoser.Scene.set_current_camera/2` | |
| A light rig or the cameras at one frame | `%ExPoser.Light.Snapshot{}`, `%ExPoser.Camera.Snapshot{}` | Plain data with no handles. Keyframes aren't captured. See [Lights and cameras](lights-and-cameras.md). |
| Material (owned by a figure or an actor) | `%ExPoser.Material{owner, name}` | The display name is the key. A material has no internal name. |
| Material layer | `%ExPoser.MaterialLayer{material, name}` | The name is the key. Poser names a new layer `Layer_<n>`. |
| Shader tree (a material's, a layer's, the atmosphere's, the background's) | `%ExPoser.ShaderTree{owner}` | Building one sends nothing. `owner` is a material, a layer, `:atmosphere` or `:background`. |
| Shader node | `%ExPoser.ShaderNode{tree, internal, name}` | The internal name is the key. |
| Node input and node output | `%ExPoser.ShaderInput{node, internal, name}`, `%ExPoser.ShaderOutput{node, internal, name}` | The internal name is the key. |
| A shader tree's nodes, inputs, links and roots | `%ExPoser.ShaderTree.Snapshot{tree, nodes, roots}` | Plain data with no handles. See [Materials](materials.md). |
| The scene's render settings (renderer, output size, resolution, background, render flags) | `ExPoser.Render` functions (no struct) | Atom keys from `ExPoser.Render.props/0`. `ExPoser.Render.settings/1` reads them all as a plain map, which `ExPoser.Render.set/1` can set back. [Rendering](rendering.md) gives the one exception. |
| FireFly's render options (pixel samples, ray depth, global illumination, tone mapping, texture cache) | `ExPoser.FireFly` functions (no struct) | Atom keys from `ExPoser.FireFly.props/0`, read and set like render settings; `ExPoser.FireFly.settings/1` gives a preset map. Poser's own `.prp` presets load and save with `ExPoser.FireFly.load_preset/2` and `ExPoser.FireFly.save_preset/2`. `:texture_cache_size` is set-only ([Rendering](rendering.md#renderer-options)). |
| SuperFly's render options (samples, bounces, caustics, render device) | `ExPoser.SuperFly` functions (no struct) | Atom keys from `ExPoser.SuperFly.props/0`; `ExPoser.SuperFly.settings/1` gives a preset map. Its flags are `1` and `0`. `ExPoser.SuperFly.devices/1` lists the render devices. |
| Movie settings, and rendering frames to numbered stills | `ExPoser.MovieMaker` functions (no struct) | Atom keys from `ExPoser.MovieMaker.props/0`. `ExPoser.MovieMaker.render_images/2` writes the stills; ExPoser can't join them into a movie. See [Rendering](rendering.md#numbered-stills). |
| A render's output: the OpenEXR file Poser writes to its render folder | `ExPoser.Render.render/1` gives `%{path, name, size}` (a plain map) | The file is on Poser's machine. `ExPoser.Render.read_file/2` fetches its bytes, `ExPoser.Render.files/1` lists the folder, and `ExPoser.Render.save_image/3` saves a named copy. See [Rendering](rendering.md#render-and-fetch-the-image). |
| The open document: the scene file Poser has open | `ExPoser.Document` functions (no struct) | `ExPoser.Document.path/1` gives the file's path, or `nil` before the first save or open. Opening or closing with unsaved changes can show a "Save scene?" dialog that stops the bridge; `discard: true` avoids it. See [Documents](documents.md). |
| Library content: the figures, poses, hair, props, lights, cameras and materials in Poser's library | `ExPoser.Library.Load` and `ExPoser.Library.Save` functions (no struct) | Poser's own calls often act on the current figure or actor. These take it as an argument, select it and leave it selected; `ExPoser.Selection.select/2` selects on its own. Loading a figure, prop or hair returns the new `%ExPoser.Figure{}` or `%ExPoser.Actor{}`. Some calls can wait on a dialog in Poser. See [Library content](library.md). |
| Geometry files from other programs, such as OBJ | `ExPoser.ImExporter` functions (no struct) | Options are Poser's integer keys; `ExPoser.ImExporter.import_option_name/3` names one. Importing returns the new prop, an `%ExPoser.Actor{}`. Exporting writes every visible object. See [Import and export](import-export.md). |
| Dial, or "parm" in PoserPython | `%ExPoser.Parameter{actor, internal, name}` | The internal name (`InternalParameter`) is the key, e.g. `"yrot"` for the dial labelled "yRotate". |
| Internal name | A step in the struct's path | `ExPoser.Ref.path/1` shows it: `[figure: "Figure 1", actor: "BODY:1", parm: "yrot"]`. |
| Frame number | An integer from 0, as in PoserPython | GUI frame 1 is `frame: 0`. The docs give both numbers wherever a frame appears. |
| Keyframe on a dial | A frame number in `ExPoser.Parameter.keyframes/2` | Every dial has a key at frame 0 (GUI frame 1). Setting a value keys it at that frame. |
| PoserPython object (`ActorType`, `ParmType`, …) | `%ExPoser.Handle{}`, from `handle/2` | A live, server-side reference that goes stale on reconnect. The idiomatic structs never hold one. |
| One Python main-thread turn | One batch chunk | Poser's UI is busy while a chunk runs, which is why chunks are capped at 2000 wire ops. |
| Python exception | `{:error, %ExPoser.Error{kind: :python}}` | With the Python `class`, `message` and `traceback`. |

## The five ideas

### 1. You name things; you don't hold them

A `%ExPoser.Parameter{}` is a path of internal names from the scene down to
one dial. Every call resolves the path inside Poser, in the same request as
the work, and releases what it looked up. Nothing goes stale, so a struct
from yesterday's session works after Poser restarts, as long as the figure
is still in the scene.

```elixir
bend = ExPoser.Figure.parameter!(fig, "Left Forearm", "Bend")
# ... Poser restarts, the client reconnects ...
ExPoser.Parameter.value!(bend)
#=> 45.0
```

### 2. Every call is a batch

Each function is a one-op `ExPoser.Batch`, so single calls and batches behave
the same: same lookups, same frame handling, same errors. Batching by hand is
more of the same, in one round trip.

```elixir
ExPoser.batch!(fn b ->
  b
  |> ExPoser.Batch.set(bend, 30.0)
  |> ExPoser.Batch.set(twist, -10.0)
  |> ExPoser.Batch.get(bend)
end)
#=> [:ok, :ok, 30.0]
```

### 3. Time is an option

Poser has one global current frame, and PoserPython reads and writes dials at
it. Here a frame is an option instead: `frame: 11` (GUI frame 12) moves
Poser there, does the work and moves it back.

```elixir
ExPoser.Parameter.set_value(bend, 30.0, frame: 11)
#=> {:ok, :ok}
ExPoser.Scene.frame()
#=> {:ok, 0}
```

### 4. Failures are values, and there is no rollback

Every function returns `{:ok, value}` or `{:error, %ExPoser.Error{}}`, and a
`!` variant raises. Poser has no transactions: when the second op of a batch
fails, the first stays applied.

```elixir
ExPoser.batch(fn b ->
  b
  |> ExPoser.Batch.set(bend, 30.0)
  |> ExPoser.Batch.set(missing, 1.0)
end)
#=> {:error, %ExPoser.Error{kind: :not_found, details: %{index: 1, ...}}}
# bend is now 30.0
```

### 5. There's always a way down

`handle/2` on a figure, actor or dial gives a live `%ExPoser.Handle{}` for the
generated `ExPoser.Api` modules, which cover every PoserPython method. The
handle is yours to release.

```elixir
{:ok, h} = ExPoser.Parameter.handle(bend)
ExPoser.Api.ParmType.min_value(h)
#=> {:ok, -180.0}
ExPoser.Client.release([h])
```

See [Generated API](generated-api.md) for working with handles directly.
