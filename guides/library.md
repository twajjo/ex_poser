# Library content

`ExPoser.Library.Load` brings library files into the scene: figures, props,
hair, poses, lights, cameras and materials. `ExPoser.Library.Save` writes
them back out. Each function wraps one PoserPython load or save.

```elixir
alias ExPoser.Library.{Load, Save}

figure = Load.figure!("C:\\Library\\Character\\andy.cr2")
hair = Load.hair!(figure, "C:\\Library\\Hair\\wig.hr2")
:ok = Load.pose!(figure, "C:\\Library\\Pose\\walk.pz2")
:ok = Load.light!("C:\\Library\\Light\\three_point.lt2")

:ok = Save.pose!(figure, "C:\\Library\\Pose\\walk_2.pz2")
```

Paths are on Poser's machine, and are passed to Poser as they are.
`ExPoser.Library.folders/1` lists Poser's library folders, and
`ExPoser.Library.content_root/1` gives the content root.

PoserPython has no call for the library's scene files. They are ordinary
`.pz3` files, so open and save them with `ExPoser.Document` (see
[Documents](documents.md)).

## Loads

| Function | Acts on | Notes |
|---|---|---|
| `figure/2` | the scene | Returns the new figure. |
| `prop/2` | the scene | Returns the new prop: one actor, even if the file holds several. |
| `hair/3` | the figure | Returns the new hair, a scene-level actor whose parent in Poser is the figure's head. |
| `pose/3` | the figure | Sets that figure's dials only. |
| `hand/3` | the figure | Loads the right hand. `left: true` asks Poser for the left; that wasn't tried on Poser 14. Can show a dialog. |
| `face/3` | the figure | A face made for another figure type can change nothing, without an error. |
| `light/2` | the scene | Replaces the light set: lights the file doesn't name are removed. |
| `camera/2` | the scene | Sets the cameras the file names, and can add shadow cameras. |
| `material_set/3` | the material | Changes that one material. |
| `material_collection/3` | the actor | Can show a dialog. |

`figure/2`, `prop/2` and `hair/3` return `{:ok, item}`. The others return
`{:ok, :ok}`, which says that Poser ran the load, not what it changed. Read
the scene to find that out.

## Saves

| Function | Saves | Notes |
|---|---|---|
| `figure/3` | the figure and the props attached to it | |
| `pose/3` | the figure's pose | Takes `:include_morphs` and `:frames`. |
| `hand/3` | the figure's right hand | No way to save a left hand was found. Takes `:frames`. |
| `face/3` | the figure's face | Takes `:frames`. |
| `hair/3` | the hair actor | The file doesn't keep the hair's parent. |
| `prop/3` | the prop actor | Shows a dialog if the prop has a parent. |
| `light/2` | the scene's lights | Takes `:frames`. |
| `camera/2` | the scene's cameras | Takes `:frames`. |
| `preview/2` | a PNG image of the scene | |
| `material_set/3` | one material | |
| `material_collection/3` | the actor's flagged materials | See below. |

Every save returns `{:ok, :ok}`. **It overwrites an existing file without
asking**. Every save but `preview/2` also writes a `.png` thumbnail with the
same base name beside it: saving `walk.pz2` also writes `walk.png`, replacing
any file of that name. The preview's `.png` is the file itself.

`frames: {start, end}` saves a range of frames. For `pose/3` it needs
`:include_morphs` as well, because Poser takes that argument first:

```elixir
Save.pose(figure, "C:\\Library\\Pose\\walk_cycle.pz2", include_morphs: true, frames: {0, 29})
#=> {:ok, :ok}
```

### Material collections

`material_collection/3` saves only the materials whose `:selected` setting
is 1. With none flagged, it writes an empty collection. Flag the ones you
want first:

```elixir
for material <- ExPoser.Actor.materials!(hair) do
  ExPoser.Material.set!(material, :selected, 1)
end

Save.material_collection(hair, "C:\\Library\\Materials\\wig.mc6")
#=> {:ok, :ok}
```

ExPoser doesn't clear the flags afterwards.

## Selection

Many of Poser's library calls work on the current figure or the current
actor. ExPoser's functions take that figure or actor as an argument, and
send the select and the call in one request. The selection is left
changed:

| Functions | Selection afterwards |
|---|---|
| `Load.pose/3`, `hand/3`, `face/3`; `Save.figure/3`, `pose/3`, `hand/3`, `face/3` | the figure you passed |
| `Save.hair/3`, `prop/3` | the actor you passed |
| `Load.figure/2`, `prop/2`, `hair/3` | the new item |
| lights, cameras, materials, `Save.preview/2` | unchanged |

`ExPoser.Selection.select/2` selects a figure or an actor yourself:

```elixir
ExPoser.Selection.select(figure)
#=> {:ok, :ok}
```

## When nothing was loaded

Poser's figure, prop and hair loads don't return the new item, so ExPoser
reads the current figure or actor before and after the load. If there is
none afterwards, or it's the same one as before, the result is an error:

```elixir
case Load.figure(path) do
  {:ok, figure} -> figure
  {:error, %ExPoser.Error{kind: :not_loaded}} -> nil
end
```

The read before and the load are separate requests. If another client
changes the selection between them, the result can be wrong.

## Calls that block

Some calls wait for a person at Poser. PoserPython has no way to answer or
prevent these dialogs. Unlike the "Save scene?" dialog in
[Documents](documents.md#the-save-scene-dialog), the hand dialog didn't
stop the bridge: other requests were answered and no client dropped. The
other two dialogs weren't tested.

| Call | When | What Poser shows |
|---|---|---|
| `Load.hand/3` | the hand was made for another figure type | "pose not intended for a figure of this type" |
| `Load.material_collection/3` | the file has materials the actor lacks | "material does not exist, create it?"; Yes adds them |
| `Save.prop/3` | the prop has a parent | asks whether to save it as a smart prop |
| `Load.figure/2` | the file doesn't exist | nothing at first, then a file browser |

**A missing file is the worst case.** Poser searches its other runtimes for
it. In our test with `Load.figure/2` the search took about 10 minutes, and
Poser answered no requests during it. Then it showed dialogs that someone
had to dismiss. How far Poser searches is set in its
General Preferences. For unattended use, check that a file exists before
you load it. ExPoser has no call for that, so the application has to do it,
for example through a share of Poser's folders.

## Timeouts

A `:timeout` error means that ExPoser stopped waiting. It doesn't cancel
the call, and it doesn't mean that the call failed: in one test a hand pose
was applied although its call timed out. After a timeout, look at the scene
or the file before you try again. Loading a figure twice gives you two
figures.

The default is the client's 120 s. On Poser 14, with no dialog, loads took
between about 0.1 and 3.5 s and most saves under 2 s. Saving Victoria 4 as
a figure took 14 s and wrote a 191 MB file. Pass `:timeout` for larger
figures:

```elixir
Save.figure(figure, "C:\\Library\\Character\\andy_2.cr2", timeout: 300_000)
#=> {:ok, :ok}
```
