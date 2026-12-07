# Phase 3c-5: library content (design)

Status: draft 2, 2026-12-05; decisions D1–D3 made by the user. It applies the builder check (`.superpowers/sdd/phase3c5-library/builder-check.md`) and probes 10–14. Probe log: `.superpowers/sdd/phase3c5-library/progress.md` (probes 0–14). Throwaway probe file: `test/live/probe_library_test.exs` (not committed).
Builds on 3c-4 (`plans/phase3c4-documents-design.md`).

## Intent

| | |
|---|---|
| Why | The visual-novel pipeline ([[visual-novel-pipeline-goal]]) builds scenes from library content: a figure, a pose and hand poses, hair, props, a light set, camera set-ups and materials. It also saves results back as library files. The application needs to do this from Elixir, without handles and without guessing what Poser selected. |
| Success | Every PoserPython library load and save is reachable from Elixir. A call that acts on "the current figure" or "the current actor" takes that figure or actor as an argument. The docs say what each call acts on, which calls can block, and what a timeout means. |

## What the probes found

Only what was observed. Guesses are marked *(unverified)*.

### Loads

| Call | Acts on | Time | Blocks? | Effect |
|---|---|---|---|---|
| `LoadLibraryFigure(path)` | scene | 3.3 s | — | adds the figure plus CenterOfMass/GoalCenterOfMass helper actors; the new figure becomes the current figure |
| `LoadLibraryProp(path)` | scene | 0.2 s | — | adds the prop plus helpers; the new prop becomes the current actor. A file with several props: not probed |
| `LoadLibraryHair(path)` | current figure | 0.4–1 s | — | adds the hair as a scene-level prop with parent `Head` (the current figure's); it becomes the current actor. `IsHairProp()` 0, `IsProp()` 1 for this skull cap |
| `LoadLibraryPose(path)` | current figure | 0.6 s | — | sets that figure's dials only (Judy pose on V4) |
| `LoadLibraryHand(path, leftHand)` | current figure | — | dialog | Judy hand on V4: "pose not intended for a figure of this type". Default is the right hand. The pose was applied (dials matched the file) and kept, with the dialog never answered |
| `LoadLibraryFace(path)` | current figure | 0.1–0.5 s | — | Judy face on V4: nothing changed, no message |
| `LoadLibraryLight(path)` | scene | 0.5 s | — | replaces the light set: the lights the file names are kept and updated, all others removed |
| `LoadLibraryCamera(path)` | scene | 0.3 s | — | sets the cameras the file names; added the shadow cameras the file held |
| `material.LoadMaterialSet(path)` | that material | 0.6 s | — | changed 8 settings; visible at once |
| `actor.LoadMaterialCollection(path)` | that actor | 25 s | dialog | collection for another object: one dialog, "material does not exist, create it?". Yes added the 3 missing materials; existing ones untouched |
| `LoadLibraryFigure(missing path)` | — | minutes | **search** | see "A missing file" below |

Light, camera and material loads left the selection unchanged.

### Saves

All returned `None`, overwrote existing files without asking, and wrote a PNG thumbnail with the same base name beside the file (`x.pz2` → `x.png`). Most thumbnails were 300×300, matching `SaveLibraryPreview`; `SaveMaterialSet`'s was 91×91.

| Call | Writes | Time | Blocks? |
|---|---|---|---|
| `SaveLibraryPose(path)` | the current figure's pose, morph dials included (no `includeMorphTargets` given) | 1.3–1.8 s | — |
| `SaveLibraryHand(path)` | **the right hand**, with V4 selected and also with V4's `lHand` the current actor (byte-identical files). No way found to save a left hand | 1.3 s | — |
| `SaveLibraryFace(path)` | the current figure's head, eyes, jaw, tongue actors | 1.4 s | — |
| `SaveLibraryFigure(path)` | the current figure and the props attached to it | 2.4 s | — |
| `SaveLibraryHair(path)` | the current actor, parent written as `UNIVERSE` | 1.4 s | — |
| `SaveLibraryProp(path)` | the current actor; with a parent: dialog "save it as a smart prop?"; Yes wrote `smartparent head:1` | 77 s (dialog) | dialog |
| `SaveLibraryLight(path)` | the scene's lights and their shadow cameras | 1.5 s | — |
| `SaveLibraryCamera(path)` | all 13 standard cameras plus every shadow camera | 1.2 s | — |
| `SaveLibraryPreview(path)` | a 300×300 PNG of the scene | 1.3 s | — |
| `material.SaveMaterialSet(path)` | that material, under `actor $CURRENT`; a full path works for the `name` argument | 0.15 s | — |
| `actor.SaveMaterialCollection(path)` | **only the actor's materials flagged by `SetSelected(1)`**; none flagged → an empty collection. `SelectMaterial` doesn't count | 1.2–1.4 s | — |

### Selection

- `SelectFigure(f)` makes `f` current. The current actor stayed `SkullcapFem` (attached to `f`) in probes 8, 9 and 11; in probe 2 it became `f`'s body *(the rule behind this is unverified)*.
- `SelectActor(a)` makes `a` current; for a body part its figure becomes current too. Selecting a prop left the current figure alone.

### Blocking

- **Library dialogs** (hand, material collection, smart prop) hold the call until someone answers in Poser. During the hand dialog other requests were answered and no client dropped (probe 3b). For the other two dialogs this wasn't tested.
- **A missing file** (probe 10, `LoadLibraryFigure`): Poser searches its other runtimes (depth set in General Preferences). For about 10 minutes nothing was answered: the load and the next read both timed out at 120 s. Then a "locate the file" browser (Cancel), then "The file was not found. Continue to look for missing files?" (No), then "Warning: cannot open …" (OK). Then Poser answered again; the selection was unchanged and, by the user's view, nothing was added. A missing prop file: not probed.
- A `:timeout` doesn't mean the call failed: the hand pose was applied while its call timed out.
- 3c-4's "Save scene?" dialog was different: it stopped the bridge and every client dropped after 15 s.

## Goals

- `ExPoser.Library.Load` and `ExPoser.Library.Save`: one function per load and save, plus bang forms. `ExPoser.Library`: `folders/1` (`Libraries()`), `content_root/1` (`ContentRootLocation()`) and the moduledoc that introduces the three modules.
- `ExPoser.Selection.select/2`: `SelectFigure` for a `%Figure{}`, `SelectActor` for an `%Actor{}`.
- A call that acts on the current figure or actor takes it as an argument and sends the select and the call in one batch, so nothing else runs in between *when no dialog appears*.
- `load_figure`, `load_prop` and `load_hair` return the new item, read through `CurrentFigure`/`CurrentActor` (see "Reading the new item").
- Docs: what each call acts on, that it changes the selection, blocking, timeouts, overwriting and thumbnails.
- Fake Poser support, unit tests, live tests, guide, concepts and cheatsheet entries.

## Non-goals

- Reporting what light, camera, pose, face, hand and material loads changed; the caller can read the scene before and after. (Changed from the brainstorm: the selection gives the new item directly, and a before/after diff is noisy with helper actors and shadow cameras.)
- Public `current_figure`/`current_actor`. What `current_actor` should return for a light or camera is unsettled, and nothing in this phase needs it.
- Avoiding or answering dialogs, or stopping a runtime search: PoserPython has no call for it.
- Choosing file names or folders, protecting files from overwriting, reporting thumbnail paths: the application's job ([[mimic-python-api]]).
- Restoring the selection after a call.
- `auto_group:` for `load_figure` (`setupAutoGroup`): left out until probed.

## Anti-goals

- Docs that say a call never blocks when the probes showed it can.
- Treating a `:timeout` as "the call failed".

## Constraints

- As in 3b and 3c: ExPoser does only what PoserPython documents (`priv/poser_api.json`) and passes results through; conveniences are explicit.
- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form. Options are checked with `Keyword.validate!`; a bad option or argument raises `ArgumentError` before any request.
- Paths are on Poser's machine and passed through.
- Module layout, ~500-line limit, test order, one task per small PR, live tests tagged `:poser`: as in earlier phases. `scene.ex` (517 lines) doesn't grow.

## The API

All functions take `:server` and `:timeout` (default: the client's 120 s; D1).

### `ExPoser.Library.Load`

| Function | PoserPython | Returns |
|---|---|---|
| `figure(path, opts)` | before: `CurrentFigure`; then `LoadLibraryFigure`, `CurrentFigure` | `{:ok, %Figure{}}`, or `:not_loaded` (D2) |
| `prop(path, opts)` | before: `CurrentActor`; then `LoadLibraryProp`, `CurrentActor` | `{:ok, %Actor{}}`, or `:not_loaded` (D2) |
| `hair(figure, path, opts)` | before: `SelectFigure`, `CurrentActor`; then `SelectFigure`, `LoadLibraryHair`, `CurrentActor` | `{:ok, %Actor{}}`, or `:not_loaded` (D2) |
| `pose(figure, path, opts)` | `SelectFigure`, `LoadLibraryPose` | `{:ok, :ok}` |
| `hand(figure, path, opts)` (`left:` boolean) | `SelectFigure`, `LoadLibraryHand` | `{:ok, :ok}` |
| `face(figure, path, opts)` | `SelectFigure`, `LoadLibraryFace` | `{:ok, :ok}` |
| `light(path, opts)` | `LoadLibraryLight` | `{:ok, :ok}` |
| `camera(path, opts)` | `LoadLibraryCamera` | `{:ok, :ok}` |
| `material_set(material, path, opts)` | `material.LoadMaterialSet` | `{:ok, :ok}` |
| `material_collection(actor, path, opts)` | `actor.LoadMaterialCollection` | `{:ok, :ok}` |

### `ExPoser.Library.Save`

| Function | PoserPython | Returns |
|---|---|---|
| `figure(figure, path, opts)` | `SelectFigure`, `SaveLibraryFigure` | `{:ok, :ok}` |
| `pose(figure, path, opts)` (`include_morphs:`, `frames:`) | `SelectFigure`, `SaveLibraryPose` | `{:ok, :ok}` |
| `hand(figure, path, opts)` (`frames:`) | `SelectFigure`, `SaveLibraryHand` | `{:ok, :ok}`; right hand only (docs) |
| `face(figure, path, opts)` (`frames:`) | `SelectFigure`, `SaveLibraryFace` | `{:ok, :ok}` |
| `hair(actor, path, opts)` | `SelectActor`, `SaveLibraryHair` | `{:ok, :ok}` |
| `prop(actor, path, opts)` | `SelectActor`, `SaveLibraryProp` | `{:ok, :ok}` |
| `light(path, opts)` (`frames:`) | `SaveLibraryLight` | `{:ok, :ok}` |
| `camera(path, opts)` (`frames:`) | `SaveLibraryCamera` | `{:ok, :ok}` |
| `preview(path, opts)` | `SaveLibraryPreview` | `{:ok, :ok}` |
| `material_set(material, path, opts)` | `material.SaveMaterialSet` | `{:ok, :ok}` |
| `material_collection(actor, path, opts)` | `actor.SaveMaterialCollection` (flagged materials only; D3) | `{:ok, :ok}` |

### Options

Poser takes arguments by position only (`ExPoser.Call`).

- `frames: {start, end}` (non-negative integers) sends `multiFrame` 1, `start` and `end`. Without it, nothing after the path is sent, as in the probes.
- `include_morphs:` (boolean, sent as 1/0) is `SaveLibraryPose`'s first optional argument. `frames:` comes after it, so `frames:` without `include_morphs:` raises `ArgumentError`; ExPoser doesn't invent a default.
- `left:` (boolean, sent as 1/0) is `LoadLibraryHand`'s `leftHand`.

### Reading the new item

`figure/2`, `prop/2` and `hair/3` work in two steps (D2):

1. **Before.** One batch reads `CurrentFigure` or `CurrentActor`. For `hair/3`, the batch is `SelectFigure` followed by `CurrentActor`. If the result is a handle, `ExPoser.Ref.read_children/3` reads its `InternalName`, then the handle is released. If it's `nil`, there was no current item.
2. **The load.** One batch sends the load (for `hair/3`, `SelectFigure` again, then the load), then `CurrentFigure` or `CurrentActor`. `ExPoser.Ref.read_children/3` reads `InternalName` and `Name` from the returned handle, then the handle is released.

The load gives `{:error, %ExPoser.Error{kind: :not_loaded}}` in two cases: the current item after the load is `nil`, or its `InternalName` equals the one read before. The handle pins the object between requests, so the name read is the item's own.

The bridge gives every returned object a new handle id (`HandleTable._store`), so the handles themselves can't be compared, which is why the comparison uses internal names. Between the two steps another client could change the selection. The docs say so.

The structs come from shared builders (`@doc false`); where they live is the builder's call. `Batch` doesn't change.

### `ExPoser.Selection` and `ExPoser.Library`

- `Selection.select(figure_or_actor, opts)` → `{:ok, :ok}`. Anything other than a `%Figure{}` or `%Actor{}` raises `ArgumentError`. A struct that's no longer in the scene gives `:not_found`, as elsewhere.
- `Library.folders(opts)` → `{:ok, [String.t()]}` and `Library.content_root(opts)` → `{:ok, String.t()}`. Both are module-level calls, through `ExPoser.Client.call/3`. Probe 0 showed `Libraries()` returns a list of 6 paths.

## Decisions (user, 2026-12-05)

- **D1. Timeout.** Loads and saves use the client's default of 120 s, and the caller can override it with `:timeout`. The docs explain that a missing file can block Poser for minutes, and that a timeout doesn't cancel the call.
- **D2. A load that didn't happen.** `Load.figure/2`, `Load.prop/2` and `Load.hair/3` compare the current item's `InternalName` before and after the load. When there's no current item after the load, or the name is the same as before, they return an error of kind `:not_loaded` instead of the old item. The before read and the load go in separate requests (option b, user, 2026-12-05): handles can't be compared, and a single batch would fail when nothing was selected beforehand. See "Reading the new item".
- **D3. `Save.material_collection`.** It's a plain wrapper for `actor.SaveMaterialCollection`: Poser saves whatever materials are flagged. The caller flags them with `Material.set(m, :selected, 1)`, and the docs show that step.

## Docs to write

- For each function: what it acts on, and that it changes the selection.
- Blocking: the three library dialogs, the runtime search for a missing file (and its General Preferences setting), what a `:timeout` means, and that the one-batch guarantee holds only when no dialog appears.
- `Load.light` replaces the light set. `Load.camera` can add shadow cameras. `Load.face` for another figure changes nothing silently. `Load.prop` returns the current actor only.
- `Save.hand` writes the right hand. `Save.material_collection` writes only flagged materials. All saves overwrite without asking and write a thumbnail.
- Reconcile with 3c-4: update `documents.md`/`limitations.md` so the guides say what each kind of dialog does to the bridge.

## Fake Poser

No dialogs and no search. A new `fake_library.py` (`fake_poser.py` is 579 lines) adds a current figure and actor, `SelectFigure`, `SelectActor`, `CurrentFigure`, `CurrentActor`, the loads (figure, prop, hair attached to the current figure's head, each made current), the other loads recorded in order, and saves writing a small file plus its `.png`. Tests check "one request" with `ExPoser.Client.request_count/1`, as the document tests do.

## Testing

- Unit tests on the standalone bridge and Fake Poser: each function and bang form, bad arguments raising before any request, select and call in one request, the structs returned, the option encodings.
- Live tests (`@moduletag :poser`, the user runs them) on a scratch scene with content that raises no dialog and paths that exist: figure, prop, hair, pose, light, camera and material set loads; pose, light, preview, hair, figure and material collection (with a flagged material) saves to a scratch folder.

## Before this phase

- `Scene.actor!("figureHair:1")` returned `not_found` (probe 5) while `Scene.actors!` listed the actor. Later probes found the hair through `Scene.actors!`, never through `Scene.actor!`. Reproduce it first; if real, fix it in its own small PR.

## Left to the builder

- The task split and PR order.
- Where the shared struct builders live.
- The fake's internals and the exact error messages.

## Black-box probe list (later)

- What No/Cancel does in each library dialog. Whether the material collection and smart prop dialogs also let other requests through.
- The missing-prop load. Which other loads raise the figure-mismatch dialog.
- Whether a left hand can be saved at all.
- `auto_group:` / `setupAutoGroup`, and a `.pp2` holding several props.
- The `SelectFigure` current-actor rule.
- What the late reply of a timed-out call does when it finally arrives.
- Scenes as library items. PoserPython has no `SaveLibraryScene` or `LoadLibraryScene`; the closest calls are `SaveDocument(path)` and `OpenDocument(path)` (`Document.save/2`, `Document.open/2`). With a path in a library's Scenes folder:
  - Does the item show in the Scenes tab, and is a `.png` thumbnail written beside it, as the other library saves do?
  - Does the open document's path become the library copy, so that a later plain `Document.save/1` writes into the library?
  - Does loading from the Scenes tab replace the scene, as `OpenDocument` does, or merge into it?
  The answers decide whether a doc note ("scenes go through `Document`") is enough or a thin `Library.Save.scene` alias is worth adding.
