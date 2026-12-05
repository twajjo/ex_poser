# Phase 3c-4: documents (design)

Status: draft, 2026-12-01. Probe results: `plans/phase3c4-probes.md`.
Builds on 3c-1 to 3c-3 (`plans/phase3c3-rendering-design.md`).

## Intent

| | |
|---|---|
| Why | Phase 3c covers rendering and files, one sub-phase at a time (user, 2026-11-28). For the visual-novel pipeline ([[visual-novel-pipeline-goal]]), the application opens or builds a scene, renders its shots, then saves it or moves on to the next one. It needs to do that unattended. |
| Success | Every PoserPython document call is reachable from Elixir without handles. A pipeline can open one scene file after another without a dialog ever appearing. The docs say which calls can show a dialog and how to avoid it. |

## What the probes found (summary)

Full results in `plans/phase3c4-probes.md`.

| Call | Unsaved changes | Dialog? | Result |
|---|---|---|---|
| `SaveDocument(path)` | | no | saves; `DocumentPath()` becomes `path` ("save as"); no event |
| `SaveDocument()` | never saved | no | `poser.error: Document has no associated file …` |
| `NewDocument()` | yes | no | changes dropped; path `None`; scene replaced |
| `OpenDocument(path)` | yes | **"Save scene?"** | Yes/No: opens, path set, scene replaced. Cancel: returns `None` silently, nothing opened |
| `RevertDocument()` | saved document | no | reloads the file; scene replaced |
| `RevertDocument()` | never saved | no | silent no-op |
| `CloseDocument()` | yes | **"Save scene?"** | then the scene object is dead (`Invalid Scene object`) until `NewDocument()` |
| `CloseDocument(1)` | yes | no | scene replaced; a usable scene afterwards (the live run disagrees: no usable scene until `NewDocument()` or `OpenDocument()`; see `plans/phase3c4-findings.md`) |

While a dialog is up, Poser's main thread and the bridge's network thread both stop. After 15 s, every connected client drops with `:heartbeat_timeout`. Every call that replaces the scene sends `generation_changed`, and old handles go stale (this already works).

PoserPython has no "has unsaved changes?" call, so ExPoser can't know in advance whether a dialog will appear.

## Goals

- A new module `ExPoser.Document` with `new`, `open`, `save`, `close`, `revert` and `path`, each wrapping one PoserPython call, plus bang forms.
- One caller-chosen convenience: `open(path, discard: true)`, which drops unsaved changes and opens the file in one request, so no dialog can appear.
- Docs that say which calls can show a dialog, what a dialog does to the bridge, and what a scene change does to handles and structs.
- Fake Poser support, unit tests, live tests, and guide, concepts and cheatsheet entries.

## Non-goals

- Detecting unsaved changes. PoserPython can't.
- Detecting a cancelled open (approach C, below). The application can compare `path/1` itself if it wants to.
- Choosing, naming, moving or deleting scene files. That is the application's job ([[mimic-python-api]]).
- `Quit`. It closes Poser, and with it the bridge. Not wrapped; `ExPoser.Api` has it.
- Re-checking structs after a scene change. A `%Figure{internal: "Figure 1"}` from the old scene is looked up by name again on the next request, and will find the new scene's "Figure 1" if there is one. The docs say so. ExPoser adds no guard.

## Anti-goals

- A call whose docs say it never shows a dialog, but which can.
- Hidden policy: `open` without `discard: true` must stay exactly `OpenDocument(path)`.

## Constraints

- As in 3b and 3c: ExPoser does only what PoserPython documents (`priv/poser_api.json`) and passes results through. Conveniences are explicit options.
- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form. Options are checked with `Keyword.validate!`, and a bad option or argument raises `ArgumentError` before any request.
- Paths are on Poser's machine. PoserPython takes them absolute or relative to the Poser folder. ExPoser passes them through.
- Module layout, ~500-line limit, test order, one task per small PR, live tests tagged `:poser`: as in earlier phases.

## Approaches

- **A. Plain wrappers.** Each function is one PoserPython call. The docs say to call `close(discard: true)` or `new()` before `open`. A pure mirror, but the safe open is two requests, and something could change the scene between them.
- **B. A, plus `open(path, discard: true)`.** *(Chosen by the user, 2026-12-01.)* With the option, `open` sends `CloseDocument(1)` and `OpenDocument(path)` in one batch: one request, one turn of Poser's main thread, so nothing can change the scene in between and no dialog can appear. Without it, `open` is the plain wrapper. One small convenience, chosen explicitly by the caller.
- **C. A, plus detecting a cancelled open** by comparing `DocumentPath()` with the path asked for. Rejected: Poser takes paths relative to its own folder and may write them differently, so this would guess, and could report a false failure.

## The API

All functions take `:server` and `:timeout`. The default timeout is the client's (120 s). Opening, saving and reverting an 84 MB scene took 5–13 s in the probes.

| Function | PoserPython | Returns | Notes |
|---|---|---|---|
| `new(opts)` | `NewDocument()` | `{:ok, :ok}` | Drops unsaved changes without asking. |
| `open(path, opts)` | `OpenDocument(path)` | `{:ok, :ok}` | Shows "Save scene?" if there are unsaved changes. Cancel returns `{:ok, :ok}` and opens nothing. |
| `open(path, discard: true)` | `CloseDocument(1)`, `OpenDocument(path)` in one batch | `{:ok, :ok}` | Drops unsaved changes first; never shows a dialog. |
| `save(opts)` | `SaveDocument()` | `{:ok, :ok}` | Saves to the document's own file. A never-saved document gives Poser's error (`kind: :python`). |
| `save(path, opts)` | `SaveDocument(path)` | `{:ok, :ok}` | Saves to `path`, which becomes the document's path ("save as"). |
| `close(opts)` | `CloseDocument(0)` | `{:ok, :ok}` | Shows "Save scene?" if there are unsaved changes. Afterwards there is no usable scene until `new/1` or `open/2`. |
| `close(discard: true)` | `CloseDocument(1)` | `{:ok, :ok}` | Drops unsaved changes without asking. |
| `revert(opts)` | `RevertDocument()` | `{:ok, :ok}` | Reloads the saved file, without asking. Does nothing on a never-saved document. |
| `path(opts)` | `scene.DocumentPath()` | `{:ok, String.t() \| nil}` | `nil` before the first save. |

`save/1` with a string is a path, and with a keyword list is options (guards, as `ExPoser.Render.set/2` does). `path` must be a string (UTF-8), and `:discard` a boolean; anything else raises `ArgumentError`.

The module-level calls go through `ExPoser.Client.call/3`, and `open(path, discard: true)` through one `ExPoser.Client.batch/2` with two `{:call, name, args}` ops. `path/1` reads `DocumentPath` on the scene, as `ExPoser.Render` reads scene getters.

*(Controller's call, from the builder read.)* If `CloseDocument(1)` succeeds and `OpenDocument(path)` then fails (for example a missing file), `open` returns that error (`:batch_failed`, `details.index` 1, the Python error as its cause). The changes are already dropped by then, and the doc says so.

### Docs to write

In the moduledoc and a new guide section:

- Which calls can show the dialog (`open` and `close` without `discard`), and that a dialog stops the bridge entirely. After 15 s every client drops and reconnects.
- For unattended use: `open(path, discard: true)`, and `close(discard: true)`.
- A cancelled open returns `{:ok, :ok}`. `path/1` shows what is open.
- After anything that replaces the scene (`new`, `open`, `revert`, `close`): old handles are stale, and structs are looked up by name again in the new scene.

## Fake Poser

The Fake Poser has no dialogs. It mirrors the table above otherwise:

- It keeps a document path (`None` at start). `SaveDocument(path)` sets it and writes a small file. `SaveDocument()` raises `poser.error` with Poser's message when there is no path.
- `NewDocument()`, `OpenDocument(path)`, `RevertDocument()` with a path, and `CloseDocument(...)` replace the scene, as the fake's existing `NewScene()` does (so `generation_changed` and stale handles work in tests). `RevertDocument()` with no path does nothing.
- A fake-only record of the document calls in order, so a test can check that `open(path, discard: true)` sent `CloseDocument(1)` then `OpenDocument(path)` in one request.
- *(Controller's call.)* The fake can't model the dead scene that a plain `CloseDocument()` leaves after the dialog. It replaces the scene with a fresh one, as `CloseDocument(1)` does. The live tests and the docs carry the real behaviour.

## Testing

- Unit tests on the standalone bridge and Fake Poser: each function, the bang forms, bad arguments raising before any request, `open(..., discard: true)` being one request with the two calls in order, a scene change making old handles stale.
- Live tests (`@moduletag :poser`, the user runs them). They replace the open scene, so the moduledoc says to run them on a scratch scene. A save to Poser's temp folder, `path`, `new`, `open(path, discard: true)` after a change (no dialog), `revert`, `close(discard: true)`, then `new`.

## Docs

A "Documents" guide section (in a new `guides/documents.md`, or in `rendering.md` if it reads better there; builder's call), a concepts row and a cheatsheet entry.

## Left to the builder

- The task split and the order of PRs.
- The fake's internals.
- The exact error messages for bad arguments.

## Black-box probe list (later)

- Does the "Save scene?" dialog really hold Python's lock (a ping test while the dialog is up would show it)? The probes are consistent with it.
- What `OpenDocument` does with a missing or unreadable file.
- What `CloseDocument(1)` and `open(path, discard: true)` do when there is no usable scene (after a plain `CloseDocument()`).

## Calls made in the builder read

1. `open(path, discard: true)` uses `ExPoser.Client.batch/2` with two module-level calls.
2. If the open fails after the close succeeded, `open` returns the batch error; the changes are already gone, and the doc says so.
3. The fake replaces the scene on a plain `CloseDocument()` too.
4. Two new questions go on the probe list instead of into the design (above).
