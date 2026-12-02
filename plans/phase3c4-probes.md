# Phase 3c-4 probes: documents (live, 2026-12-01)

Probe file: `test/live/probe_documents_test.exs`. The probes ran one at a time against a scratch scene, with the user watching Poser for dialogs. Each probe changes the scene by creating a light.

### Probe 1: `DocumentPath`, then `SaveDocument(path)`

- `DocumentPath()` on a scene that was never saved: `None` (`{:ok, [nil]}`), as documented.
- `SaveDocument("C:\\Users\\…\\Temp\\Poser\\14\\ex_poser_probe_doc.pz3")` returned `None` after 5.2 s. There was no dialog. It wrote an 84 MB `.pz3`.
- `DocumentPath()` then returned that path, so saving under a path makes it the document's path ("save as").
- There was no `generation_changed` event, so saving keeps the scene and its handles.

### Probe 2: `NewDocument()` with unsaved changes

- After creating a light ("Light 4"), `NewDocument()` returned `None` in 0.97 s. No dialog: the changes were dropped without asking. (Assumed from the 1 s return; the user reported no dialog.)
- Two `generation_changed` events arrived (generations 8 and 9): one for "scene deleting" and one for "scene created".
- A `SceneType` handle taken before the call came back as `:stale_handle`, as designed.
- `DocumentPath()` of the new document: `None`.

### Probe 3: `SaveDocument()` with no path on a never-saved document

- Raised `poser.error: Document has no associated file - try providing a file name.` in 3 ms. No dialog. It reaches Elixir as `%Error{kind: :python, class: "error"}`.
- `DocumentPath()` stayed `None`, and there was no event.

### Probe 4: `RevertDocument()` on a never-saved document with changes

- After `NewDocument()` and a new light ("Light 4"), `RevertDocument()` returned `None` in 4–11 ms (two runs). No dialog, and no error.
- It did nothing: "Light 4" was still there afterwards (lights before and after: Light 1–4). The scene wasn't replaced: the two `generation_changed` events came from the `NewDocument()` at the start.
- So on a never-saved document, revert is a silent no-op. It doesn't raise as `SaveDocument()` does.

### Probe 5: `OpenDocument(path)` with unsaved changes

Run 1: after a new light ("Light 5"), `OpenDocument(probe file)`:
- **Poser showed a modal "Save scene?" dialog.** Poser's main thread, and with it the bridge, waited until the user clicked. The user clicked **Cancel**.
- `OpenDocument` then returned `None` (after 6.1 s, the time the dialog was up). There was no error, even though nothing was opened.
- The scene stayed as it was (title "Untitled"), `DocumentPath()` stayed `None`, and there were no `generation_changed` events.
- So a cancelled open is silent: only `DocumentPath()` (or the missing events) shows it didn't happen.
- Unlike `NewDocument()` (probe 2), which dropped the changes without asking.

Run 2: after another new light ("Light 6"), the same dialog appeared, and the user clicked **No** (don't save):
- `OpenDocument` returned `None` after 17.8 s: the dialog time plus loading the 84 MB file.
- `DocumentPath()` was then the opened file, and two `generation_changed` events arrived (14 and 15), as with `NewDocument()`.

### Probe 6: `RevertDocument()` on a saved document with changes

- After a new light ("Light 4"; lights before: Light 1–4), `RevertDocument()` returned `None` after 12.7 s.
- It reloaded the file from disk: afterwards the lights were Light 1–3, the new light was gone.
- `DocumentPath()` stayed the file, and two `generation_changed` events arrived (16 and 17). So a revert replaces the scene, and old handles go stale.
- No dialog (the user confirmed): revert drops the changes without asking. The 12.7 s is the reload of the 84 MB file.

### Probe 7: `CloseDocument()` and `CloseDocument(1)` with unsaved changes

`CloseDocument()` (no flag), after a new light:
- **The client disconnected:** `{:error, %Error{kind: :disconnected, details: %{reason: :heartbeat_timeout}}}` after 19.6 s. The heartbeat is answered on the bridge's network thread, and it kept answering through renders (3c-3 probes). So whatever held Poser during this close also stopped the network thread for more than the client's 15 s limit. A modal dialog that holds Python's lock would do that. **Poser showed the modal "Save scene?" dialog** (the user confirmed) and the user clicked **No**. So the dialog stops the network thread too: while it is up, the bridge answers nothing, and after 15 s every client drops its connection. In probe 5 run 2 the same dialog didn't cause a drop, most likely because the user clicked within 15 s (the rest of the 17.8 s was loading the file, which doesn't hold the lock).
- No `generation_changed` events reached this client: it was disconnected when they would have come. After it reconnected, `Scene()` gave a handle of generation 18 (it was 17 after probe 6), so the scene did change once.
- `DocumentPath()` then failed with `poser.error: Invalid Scene object`. After a plain close there is no usable scene: `Scene()` returns an object, but it is dead.
- `NewDocument()` then worked (0.7 s).

`CloseDocument(1)` (discard changes), after a new light:
- Returned `None` in 50 ms, with no dialog.
- Two `generation_changed` events (19 and 20). `Scene()` afterwards gave a handle of generation 20.
- The final `NewDocument()` worked (0.8 s).

## Summary

| Call | Unsaved changes | Dialog? | Result |
|---|---|---|---|
| `SaveDocument(path)` | | no | saves; `DocumentPath()` becomes `path` ("save as"); no event |
| `SaveDocument()` | never saved | no | `poser.error: Document has no associated file` |
| `NewDocument()` | yes | no | changes dropped; new scene, path `None`; 2 events |
| `OpenDocument(path)` | yes | **"Save scene?"** | Yes/No: opens, path set, 2 events. Cancel: returns `None` silently, nothing opened |
| `RevertDocument()` | saved document | no | reloads the file; 2 events |
| `RevertDocument()` | never saved | no | silent no-op |
| `CloseDocument()` | yes | **"Save scene?"** | after No: the scene object is dead (`Invalid Scene object`) until `NewDocument()` |
| `CloseDocument(1)` | yes | no | 50 ms; 2 events; a usable scene afterwards |

- While a dialog is up, Poser's main thread **and** the bridge's network thread stop. After 15 s, every connected client drops with `:heartbeat_timeout`.
- Every call that replaces the scene sends `generation_changed`, and old handles go stale.
- `OpenDocument` and `SaveDocument` on an 84 MB scene take 5–6 s with no dialog; the client's default request timeout covers that.
