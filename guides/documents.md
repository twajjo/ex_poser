# Documents

`ExPoser.Document` opens, saves, closes and reverts Poser's scene file,
starts a new scene, and reads the open file's path. Each function wraps
one PoserPython call. There is no struct and no handle.

```elixir
ExPoser.Document.new()
#=> {:ok, :ok}

ExPoser.Document.save("C:\\scenes\\shot_01.pz3")
#=> {:ok, :ok}

ExPoser.Document.path()
#=> {:ok, "C:\\scenes\\shot_01.pz3"}

ExPoser.Document.open("C:\\scenes\\shot_02.pz3", discard: true)
#=> {:ok, :ok}
```

Paths are on Poser's machine, and are passed to Poser as they are.

## The calls

| Function | PoserPython | Notes |
|---|---|---|
| `new/1` | `NewDocument()` | Drops unsaved changes without asking. |
| `open/2` | `OpenDocument(path)` | Shows "Save scene?" if there are unsaved changes. |
| `open(path, discard: true)` | `CloseDocument(1)`, then `OpenDocument(path)`, in one request | Drops unsaved changes first; never shows a dialog. |
| `save/1` | `SaveDocument()` | Saves to the document's own file. A document that was never saved gives Poser's error. |
| `save/2` | `SaveDocument(path)` | Saves as `path`, which becomes the document's path. |
| `close/1` | `CloseDocument(0)` | Shows "Save scene?" if there are unsaved changes. |
| `close(discard: true)` | `CloseDocument(1)` | Drops unsaved changes without asking. |
| `revert/1` | `RevertDocument()` | Reloads the saved file without asking. Does nothing on a document that was never saved. |
| `path/1` | the scene's `DocumentPath()` | `nil` before the first save or open. |

`save/1` takes either a path (a string) or options (a keyword list), so
`save(path)` saves as and `save(timeout: 60_000)` saves in place.

## The "Save scene?" dialog

`open/2` and `close/1` without `discard: true` make Poser ask "Save
scene?" when the scene has unsaved changes. While the dialog is up,
Poser's main thread and the bridge both stop: no request is answered,
and after 15 seconds every client drops and reconnects. PoserPython has
no call that says whether a scene has unsaved changes, so ExPoser can't
know in advance whether a dialog will appear.

Not every dialog stops the bridge. During a library dialog, such as the
one `ExPoser.Library.Load.hand/3` can show, other requests were answered.
[Limitations](limitations.md) compares the kinds.

If someone at Poser cancels the dialog, `open/2` still returns
`{:ok, :ok}` and the old scene stays open. `path/1` shows which file is
actually open.

## Unattended use

For a pipeline that runs with no one at Poser, use `discard: true`:

```elixir
for file <- scene_files do
  :ok = ExPoser.Document.open!(file, discard: true)
  # set up and render the shots for this scene
end
```

`open(path, discard: true)` sends the close and the open in one request,
so nothing can change the scene between them and no dialog can appear.
The unsaved changes are dropped before the open runs: if the open then
fails (a missing file, say), the error is
`%ExPoser.Error{kind: :batch_failed}` with `details.index` 1, and the old
scene is already gone.

`new/1` and `revert/1` never show a dialog either.

## After a close

`close/1`, with or without `discard: true`, leaves Poser with no usable
scene. Every scene call, `path/1` included, gives
`%ExPoser.Error{kind: :python, message: "Invalid Scene object"}` until
`new/1` or `open/2` brings one back.

```elixir
:ok = ExPoser.Document.close!(discard: true)
ExPoser.Document.path()
#=> {:error, %ExPoser.Error{kind: :python, message: "Invalid Scene object", ...}}
:ok = ExPoser.Document.new!()
```

## Handles and structs after a scene change

`new/1`, `open/2`, `revert/1` of a saved document, and `close/1` replace
the scene. Every handle taken before is stale afterwards, and using one
gives `%ExPoser.Error{kind: :stale_handle}`.

Structs such as `%ExPoser.Figure{}` or `%ExPoser.Light{}` hold names, not
handles, so ExPoser looks them up by name again in the new scene on their
next request. A struct from the old scene finds the new scene's actor of
the same name if there is one, and gives an error if there isn't. Look
structs up again after a scene change rather than reusing old ones.

## Timing

On Poser 14 with a small scene, each call took between about 50 ms and
2 s. Opening, saving and reverting an 84 MB scene took 5–13 s, within the
client's default timeout of 120 s. Pass `:timeout` for larger scenes.
