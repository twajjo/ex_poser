# Phase 3c-5: Library Content Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every PoserPython library load and save is reachable from Elixir without handles. A call that acts on the current figure or actor takes that figure or actor as an argument. `Load.figure`, `Load.prop` and `Load.hair` return the new item, or `:not_loaded`.

**Architecture:** Three new modules: `ExPoser.Library.Load`, `ExPoser.Library.Save` and `ExPoser.Selection`. `ExPoser.Library` holds `folders` and `content_root`. Scene calls go through `ExPoser.Batch` (a select and the call in one batch), module-level calls through `ExPoser.Client.call/3`, and the reads of a new item through `ExPoser.Ref.read_children/3`. No bridge changes. The Fake Poser gains the library calls in a new `python/fake_library.py`.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (standalone bridge on the Fake Poser), Python 3 `unittest`, jj for commits.

**Spec:** `plans/phase3c5-library-design.md` (draft 2, with decisions D1–D3). Probe log: `.superpowers/sdd/phase3c5-library/progress.md`.

## Global Constraints

- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form (via `Ref.unwrap!/1`). Options are checked with `Keyword.validate!`: always `:server`, `:timeout`, plus the per-function options below.
- The timeout default is the client's 120 s; the caller overrides it with `:timeout` (D1).
- A bad argument raises `ArgumentError` before any request. Bad arguments are: a path that isn't a UTF-8 string, a struct of the wrong kind (a `%Figure{}` where an `%Actor{}` is wanted, and so on), and a bad option value.
- Option encodings (Poser takes arguments by position only):
  - `left:` is a boolean, sent as 1/0.
  - `include_morphs:` is a boolean, sent as 1/0.
  - `frames: {start, end}` takes non-negative integers and sends `1, start, end`.
  - `frames:` without `include_morphs:` on `Save.pose` raises `ArgumentError`.
  - An option that isn't given sends nothing after the arguments before it.
- Results pass through: a call that returns `None` gives `{:ok, :ok}`. Poser's errors come back as `%Error{kind: :python}`.
- No policy: no file checks, no overwrite protection, no restoring the selection, no reporting what a light, camera, pose, face, hand or material load changed.
- Module layout (the user's rule): attributes, aliases and types first; every `def` A–Z by name then arity; every `defp` A–Z. Tests A–Z (ignoring case), helpers at the bottom. An anonymous function bound to a variable spans several lines. Hand-written modules stay under about 500 lines, and `lib/ex_poser/scene.ex` (517) doesn't grow.
- Every live test or probe module carries `@moduletag :poser`.
- Checks for each task:
  - `mix format --check-formatted`
  - `mix compile --warnings-as-errors`
  - `mix credo --strict` on the changed files
  - `mix test`, with no warnings in its output
  - `cd python && python3 -m unittest discover tests`
- Commits use `jj commit -m "<message>" <files>`, with no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, and they stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Review Focus

1. **A load that didn't happen.** When the fake's load file doesn't exist, the current item is unchanged, and `Load.figure/2` gives `{:error, %Error{kind: :not_loaded}}`, not the old figure. Test in Task 5.
2. **Nothing selected before a load.** When there's no current item, the before step must allow `nil`, and the load still returns the new item. Test in Task 5 (`FakeClearSelection`).
3. **The select and the call go in one request.** `Load.pose` and `Save.hand` send `SelectFigure` and the call in one batch, so `Client.request_count/1` goes up by exactly 1, and the fake records the call made with that figure current. Tests in Tasks 4 and 6.
4. **The option encodings.** `Save.pose(f, p, frames: {0, 10})` without `include_morphs:` raises `ArgumentError` before any request. `Load.hand(f, p, left: true)` sends `1`. Tests in Tasks 4 and 6.
5. **No handles left behind.** After every function, including after `:not_loaded` and after errors, `assert_no_handles(c)` holds. Tests in Tasks 3–7.

## Tasks and PRs

| Task | Bookmark |
|---|---|
| 0 | `3c5-0-spec-plan` (design and plan) |
| 1 | `3c5-1-actor-lookup` (only if the bug reproduces) |
| 2 | `3c5-2-fake-library` |
| 3 | `3c5-3-selection-library` |
| 4 | `3c5-4-load-plain` |
| 5 | `3c5-5-load-new-items` |
| 6 | `3c5-6-save-scene` |
| 7 | `3c5-7-save-items` |
| 8 | `3c5-8-live-tests` |
| 9a, 9b, 9c | `3c5-9a-guide`, `3c5-9b-concepts-cheatsheet`, `3c5-9c-dialog-docs` |

### Task 0: Docs PR

- [ ] Commit with `jj commit -m "Phase 3c-5 design and plan: library content" plans/phase3c5-library-design.md plans/phase3c5-library.md`. Bookmark `3c5-0-spec-plan`. Open the PR after the user's OK.

### Task 1: `Scene.actor` lookup (before the phase)

In probe 5, `Scene.actor!("figureHair:1")` returned `not_found`, while `Scene.actors!` listed that actor.

- [ ] **Step 1:** Add a read-only probe to `test/live/probe_library_test.exs` that calls `Scene.actor("figureHair:1")` and `Scene.actor("SkullcapFem")`, and prints both results. Give the user one command and wait for the output and their account.
- [ ] **Step 2:** If both are found, record that in the ledger, drop this task and go to Task 2. If not, find the cause in `ExPoser.Ref.lookup` / `ExPoser.Scene.actor/2`, show it to the user, and agree the fix before writing it. The fix gets a failing test on the Fake Poser (an actor whose internal name contains `:`), then the fix, then the checks, then a commit, `jj commit -m "Scene.actor: find <cause>" <files>`.

### Task 2: Fake Poser library

**Files:**
- Create: `python/fake_library.py`
- Modify: `python/fake_poser.py`. `SceneType` mixes in `fake_library.SceneLibrary`, and `ActorType` mixes in `fake_library.ActorLibrary`. `SceneType.__init__` sets the current figure to `figures[0]` and the current actor to that figure's first actor. `install()` calls `fake_library.install(mod)`.
- Modify: `python/fake_materials.py`. `MaterialType` mixes in `fake_library.MaterialLibrary`.
- Test: `python/tests/test_fake_library.py`

**Interfaces (Produces):**
- Scene methods:
  - `CurrentFigure()` and `CurrentActor()` return the current item, or `None`.
  - `SelectFigure(f)` makes `f` current. The current actor becomes `f`'s first actor unless it's already one of `f`'s actors.
  - `SelectActor(a)` makes `a` current. For a body part of a figure, that figure becomes current too.
- Scene loads (each takes a path string):
  - `LoadLibraryFigure(path)` adds a `FigureType` named `"Figure N"`, internal `"figure N"`, with the first free `N`, and one body-part actor. The figure and its actor become current.
  - `LoadLibraryProp(path)` adds a non-body-part `ActorType`. Its name is the file's base name without the extension, and its internal name is unique (`"<name>:N"`). It becomes the current actor.
  - `LoadLibraryHair(path)` does the same as a prop load. It also sets the hair's parent to the current figure's first actor; `ActorLibrary` gives every actor a `Parent()` method, which returns `None` unless a parent was set.
  - Fake only: if no file is at `path`, these three loads record the call and change nothing. That stands in for Poser's search, so `:not_loaded` can be tested.
  - `LoadLibraryPose(path)`, `LoadLibraryHand(path, leftHand=0)`, `LoadLibraryFace(path)`, `LoadLibraryLight(path)` and `LoadLibraryCamera(path)` only record the call.
- Scene saves:
  - `SaveLibraryFigure`, `SaveLibraryHair`, `SaveLibraryProp` and `SaveLibraryPreview` take `(path)`.
  - `SaveLibraryHand`, `SaveLibraryFace`, `SaveLibraryLight` and `SaveLibraryCamera` take `(path, multiFrame=0, startFrame=0, endFrame=0)`.
  - `SaveLibraryPose` takes `(path, includeMorphTargets=0, multiFrame=0, startFrame=0, endFrame=0)`.
  - Every save writes a small file at `path`, and a file at the same base name with `.png`.
- Actor methods: `LoadMaterialCollection(path)` records the call. `SaveMaterialCollection(path)` writes the file plus its `.png`, and records the names of the materials with `Selected` 1.
- Material methods: `LoadMaterialSet(path)` records the call. `SaveMaterialSet(path)` writes the file plus its `.png`.
- Module functions:
  - `Libraries()` returns a fixed list of two folder strings.
  - `ContentRootLocation()` returns the first of them.
  - Fake only: `FakeLibraryCalls()` returns every library call so far, in order, as `(name, args, current_figure_internal, current_actor_internal)` tuples. The current names are taken at the time of the call (or `None`).
  - Fake only: `FakeClearSelection()` sets both current items to `None`.
- Type checks match Poser's: a non-string path, or a non-int flag or frame, raises `TypeError`.

- [ ] **Step 1: Write the failing tests** in `test_fake_library.py`, with paths in a `tempfile` folder:
  - `test_current_set_at_start`
  - `test_fake_clear_selection`
  - `test_fake_library_calls_record_current`
  - `test_libraries_and_content_root`
  - `test_load_figure_adds_and_selects`
  - `test_load_hair_parent_is_current_figure`
  - `test_load_missing_file_changes_nothing` (all three adding loads)
  - `test_load_prop_adds_and_selects`
  - `test_material_collection_saves_selected_only`
  - `test_other_loads_record_only`
  - `test_saves_write_file_and_png`
  - `test_select_actor_body_part_selects_figure`
  - `test_select_figure_keeps_own_actor`
  - `test_type_errors`
- [ ] **Step 2: Run** `cd python && python3 -m unittest tests.test_fake_library -v`. Expected: FAIL (`ImportError`).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass, and the Elixir test count is unchanged.
- [ ] **Step 5: Commit** with `jj commit -m "Fake Poser: library loads, saves and selection" python/fake_library.py python/fake_poser.py python/fake_materials.py python/tests/test_fake_library.py`.

### Task 3: `ExPoser.Selection` and `ExPoser.Library`

**Files:** Create `lib/ex_poser/selection.ex`, `lib/ex_poser/library.ex`, `test/ex_poser/selection_test.exs`, `test/ex_poser/library_test.exs`.

**Interfaces (Produces):**
- `ExPoser.Selection.select(Figure.t() | Actor.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}` sends `SelectFigure` or `SelectActor` through `Batch.call(:scene, …, [struct])`. Any other argument raises `ArgumentError`. Also `select!/2`.
- `ExPoser.Library.content_root(keyword()) :: {:ok, String.t()}` and `folders(keyword()) :: {:ok, [String.t()]}` go through `Client.call("ContentRootLocation" | "Libraries", [], opts)`. Also `content_root!/1` and `folders!/1`.
- The `ExPoser.Library` moduledoc introduces `Library.Load`, `Library.Save` and `Selection`, and says that the target-taking functions change the selection.

- [ ] **Step 1: Write the failing tests** (A–Z):
  - `"bad arguments raise before any request"`: `select(%Light{…})`, `select("x")`
  - `"folders and content_root"`
  - `"select a body part also selects its figure"`
  - `"select a figure"` (checked through `FakeLibraryCalls`/`CurrentFigure`)
  - `"select a struct no longer in the scene is :not_found"`

  Each test ends with `assert_no_handles(c)`.
- [ ] **Step 2: Run** `mix test test/ex_poser/selection_test.exs test/ex_poser/library_test.exs`. Expected: FAIL (undefined module).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Selection.select; Library.folders and content_root" <the four files>`.

### Task 4: `ExPoser.Library.Load`: loads that return `:ok`

**Files:** Create `lib/ex_poser/library/load.ex` and `test/ex_poser/library/load_test.exs`.

**Interfaces (Produces), each with a bang form:**
- `camera(path, opts)` → `LoadLibraryCamera(path)`.
- `face(%Figure{}, path, opts)` → `SelectFigure`, `LoadLibraryFace(path)`.
- `hand(%Figure{}, path, opts)` → `SelectFigure`, `LoadLibraryHand(path[, left])`. The `left:` option is a boolean.
- `light(path, opts)` → `LoadLibraryLight(path)`.
- `material_collection(%Actor{}, path, opts)` → `actor.LoadMaterialCollection(path)`.
- `material_set(%Material{}, path, opts)` → `material.LoadMaterialSet(path)`.
- `pose(%Figure{}, path, opts)` → `SelectFigure`, `LoadLibraryPose(path)`.

Each is one batch, and each returns `{:ok, :ok}`. Each function's doc gives its PoserPython calls and what the call acts on. It says the select changes the selection. It covers the spec's "Docs to write" notes that apply: the light set is replaced, shadow cameras can be added, a face for another figure changes nothing, the hand and material collection dialogs, and that a `:timeout` doesn't mean the load failed.

- [ ] **Step 1: Write the failing tests** (A–Z):
  - `"bad arguments raise before any request"`: a non-UTF-8 path, an `%Actor{}` given to `pose`, `left: 1`
  - `"bang forms"`
  - `"camera and light are one call each"`
  - `"face, hand and pose select the figure and load in one request"`: request count +1; the fake records the call with that figure current
  - `"hand left: true sends 1, and no option sends only the path"`
  - `"material_collection and material_set call the actor and the material"`
- [ ] **Step 2: Run** `mix test test/ex_poser/library/load_test.exs`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks.
- [ ] **Step 5: Commit** with `jj commit -m "Library.Load: pose, hand, face, light, camera and material loads" <files>`.

### Task 5: `Load.figure`, `Load.prop`, `Load.hair` and `:not_loaded`

**Files:** Modify `lib/ex_poser/library/load.ex`, `test/ex_poser/library/load_test.exs`, `lib/ex_poser/error.ex` (add `:not_loaded` to `@type kind` and its docs), `lib/ex_poser/scene.ex` (`build_actor/1` and `build_figure/1` become `@doc false` `def`s, moved into the public part in A–Z order; no other change), and `guides/errors.md` if it lists the kinds.

**Interfaces:**
- Consumes: Task 2's fake (including `FakeClearSelection`), `Ref.read_children/3`, `Scene.build_actor/1` and `Scene.build_figure/1`.
- Produces:
  - `figure(path, opts) :: {:ok, Figure.t()} | {:error, Error.t()}`
  - `prop(path, opts) :: {:ok, Actor.t()} | {:error, Error.t()}`
  - `hair(%Figure{}, path, opts) :: {:ok, Actor.t()} | {:error, Error.t()}`
  - The bang forms.

  Each follows the spec's "Reading the new item":
  1. The before batch reads `CurrentFigure` or `CurrentActor`; for `hair`, it's `SelectFigure` and then `CurrentActor`. A handle's `InternalName` is read with `read_children`, then the handle is released. `nil` means nothing was current.
  2. The load batch sends the load, then the same `Current*`. For `hair`, it's `SelectFigure`, `LoadLibraryHair`, `CurrentActor`. `read_children` reads `InternalName` and `Name`, then the handle is released.

  The result is `%Error{kind: :not_loaded}` when the item after the load is `nil` or its `InternalName` equals the before name. Otherwise the struct is built with `Scene.build_figure/1` or `build_actor/1`. A hair or prop is a scene-level actor, so `figure: nil`.

  The docs cover:
  - the runtime search for a missing file
  - `:timeout`
  - that another client could change the selection between the two steps
  - that `prop` returns the current actor only (one actor, even from a file holding several props)

- [ ] **Step 1: Write the failing tests:**
  - `"figure returns the new figure"`
  - `"figure from a missing file is :not_loaded"`
  - `"figure with nothing selected before returns the new figure"` (`FakeClearSelection` first)
  - `"hair returns the new hair, parented to the figure"`
  - `"hair from a missing file is :not_loaded"`
  - `"prop returns the new prop"`
  - `"prop from a missing file is :not_loaded"`

  Each test ends with `assert_no_handles(c)`.
- [ ] **Step 2: Run** `mix test test/ex_poser/library/load_test.exs`. Expected: the new tests fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. `scene.ex` is no longer than before.
- [ ] **Step 5: Commit** with `jj commit -m "Library.Load: figure, prop and hair return the new item, or :not_loaded" <files>`.

### Task 6: `ExPoser.Library.Save`: scene and figure saves

**Files:** Create `lib/ex_poser/library/save.ex` and `test/ex_poser/library/save_test.exs`.

**Interfaces (Produces), each returning `{:ok, :ok}`, with bang forms:**
- `camera(path, opts)` (`frames:`)
- `face(%Figure{}, path, opts)` (`frames:`)
- `figure(%Figure{}, path, opts)`
- `hand(%Figure{}, path, opts)` (`frames:`). The doc says it writes the right hand.
- `light(path, opts)` (`frames:`)
- `pose(%Figure{}, path, opts)` (`include_morphs:`, `frames:`)
- `preview(path, opts)`

The figure-taking functions send `SelectFigure` and the save in one batch. Every doc says the save overwrites without asking and writes a same-name `.png` thumbnail.

- [ ] **Step 1: Write the failing tests** (A–Z):
  - `"bad arguments raise before any request"`: `frames: {-1, 2}`, `frames: {0, 10}` on `pose` without `include_morphs:`, `include_morphs: 1`
  - `"bang forms"`
  - `"camera, light and preview save the scene"`
  - `"face, figure, hand and pose select the figure and save in one request"`
  - `"frames sends 1, start and end"`
  - `"pose include_morphs and frames send in Poser's order"` (`[path, 1, 1, 0, 10]`)
  - `"saves write the file and its png"`
- [ ] **Step 2: Run** `mix test test/ex_poser/library/save_test.exs`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks.
- [ ] **Step 5: Commit** with `jj commit -m "Library.Save: pose, hand, face, figure, light, camera and preview" <files>`.

### Task 7: `Save.hair`, `Save.prop` and the material saves

**Files:** Modify `lib/ex_poser/library/save.ex` and `test/ex_poser/library/save_test.exs`.

**Interfaces (Produces), with bang forms:**
- `hair(%Actor{}, path, opts)` → `SelectActor`, `SaveLibraryHair(path)`.
- `prop(%Actor{}, path, opts)` → `SelectActor`, `SaveLibraryProp(path)`. The doc covers the smart-prop dialog for a prop with a parent.
- `material_collection(%Actor{}, path, opts)` → `actor.SaveMaterialCollection(path)`. The doc shows flagging materials with `Material.set(m, :selected, 1)` first, and says unflagged materials aren't saved (D3).
- `material_set(%Material{}, path, opts)` → `material.SaveMaterialSet(path)`.

- [ ] **Step 1: Write the failing tests:**
  - `"hair and prop select the actor and save in one request"`
  - `"material_collection saves only flagged materials"` (the fake's record)
  - `"material_set saves the material"`
  - the bad-argument cases for these four
- [ ] **Step 2–4:** Run, implement, and run the checks, as in Task 6.
- [ ] **Step 5: Commit** with `jj commit -m "Library.Save: hair, prop and material saves" <files>`.

### Task 8: Live tests (the user runs them)

**Files:** Create `test/live/live_library_test.exs` (`@moduletag :poser`; the moduledoc says to use a scratch scene with V4 loaded and a scratch folder) and `plans/phase3c5-findings.md`.

- [ ] **Step 1: Write the tests.** Use only content the probes loaded without a dialog, and the scratch folder `P:\ex_poser_probe\` (the user approved it):
  - `Load.figure!` (Angelfish) returns a figure.
  - `Load.prop!` (Pyramid) returns an actor.
  - `Load.hair!(v4, …)` (Female Skull Cap) returns an actor whose parent is `Head`.
  - `Load.pose!`, `Load.light!`, `Load.camera!` and `Load.material_set!` (Gold.mt5 on the hair) succeed.
  - The saves `Save.pose!`, `light!`, `preview!`, `hair!`, `figure!`, and `material_collection!` (after flagging one material) succeed, and each writes its file and `.png`. Check the files from the test machine only if a path is reachable; otherwise print the paths for the controller to check.
  - `Load.figure` of a missing file is not in the live tests (Poser's search).
- [ ] **Step 2: Give the user one command:** `mix test --only poser test/live/live_library_test.exs`. Wait for the output and their full account of what Poser did before recording anything in `plans/phase3c5-findings.md`. If a test fails, record it and stop for the user.
- [ ] **Step 3: Commit** with `jj commit -m "Live tests for library content; 3c-5 findings" test/live/live_library_test.exs plans/phase3c5-findings.md`.

### Task 9: Docs (three PRs)

- **9a:** A new `guides/library.md`, listed in `mix.exs` extras after `guides/documents.md`, in the same group. It covers:
  - loads and saves, and what each acts on
  - selection
  - reading the new item and `:not_loaded`
  - the blocking table from the spec, and the runtime search
  - timeouts
  - overwriting and thumbnails
  - the live findings

  Commit: `jj commit -m "Library guide" guides/library.md mix.exs`.
- **9b:** A concepts row for library content (`ExPoser.Library.Load` / `Save` / `Selection`, linking the guide). A cheatsheet section, "Load a pose onto a figure": Idiomatic `ExPoser.Library.Load.pose!(figure, path)`, next to `ExPoser.Api` with `SelectFigure` then `LoadLibraryPose` (two requests). Commit: `jj commit -m "Library content in concepts and cheatsheet" guides/concepts.md guides/idiomatic-api.cheatmd`.
- **9c:** Reconcile the dialog docs. `guides/documents.md`, `guides/limitations.md` and the `ExPoser.Document` moduledoc say what each kind of dialog does to the bridge. "Save scene?" stops it, and clients drop after 15 s. The library hand dialog let other requests through. The runtime search blocks everything. Commit: `jj commit -m "Dialogs: what each kind does to the bridge" <files>`.
- [ ] For each: check every example against the code, run `mix docs` (no warnings) and `mix test`, then commit.
