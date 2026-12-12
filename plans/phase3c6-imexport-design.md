# Phase 3c-6: import and export (design)

Status: draft 3, 2026-12-11. Decisions D1–D4 made by the user (2026-12-11). It applies the builder check (`.superpowers/sdd/phase3c6-imexport/builder-check.md`, items 1–7). The probe results are in `plans/phase3c6-probes.md` (probes 0–4). Ledger: `.superpowers/sdd/phase3c6-imexport/progress.md`. Throwaway probe file: `test/live/probe_imexport_test.exs` (not committed).
It builds on 3c-5 (`plans/phase3c5-library-design.md`). 3c-7 (MovieMaker) comes next.

## Intent

| | |
|---|---|
| Why | The pipeline ([[visual-novel-pipeline-goal]]) imports props and sets made in other tools, and exports posed figures to them. The user asked for a thin wrapper (2026-12-11): it mimics PoserPython's `ImExporter`, and pipeline policy stays in the application ([[mimic-python-api]]). |
| Success | Every `ImExporterType` method can be called from Elixir without handles. Options go to Poser as given. The docs say what blocks, what raises a dialog, and what an import does to the selection. |

## What the probes found

Only what was observed; guesses are marked *(unverified)*. Format: OBJ, no plugin named (`None`).

| Call | Time | Dialog? | Effect |
|---|---|---|---|
| `ImportOptions` / `ExportOptions` | ms | — | a dict with integer keys and int or float values. The import keys were 0–11 and the export keys 17–28, which looks like one shared enum *(unverified)*. The OBJ import dict includes BVH entries |
| `*OptionString(key)` | ms | — | the readable name of every key |
| `Export(path)` | 5.4 s | — | blocks and returns `None`. Writes the `.obj` and, unasked, a `.mtl` named after it. All visible objects are exported (there is no callback, see below) |
| `Import(path)` | 1.1–3.6 s | — | blocks and returns `None`. Adds **one prop named after the file** (the whole exported scene became one prop), makes it the current actor, and leaves the current figure alone. The default Centered = 1 puts the prop's bounding-box centre at the origin |
| `Import(path, options)` | 1.1 s | — | an Elixir map with integer keys reaches Poser and is applied: Place on floor = 1 put the prop on the floor |
| `Import(missing path)` | until OK | **yes** | modal "Error Importing Wavefront OBJ" (OK only). After OK, `poser.error "Error importing file"`. The connection survived and the scene was unchanged. No runtime search, unlike 3c-5's missing library file |
| `Export` / `Import` with suffix `"zzz"` | 1–7 ms | — | `poser.error "File suffix string is unrecognized"`. No file, no change |

Not probed: other formats (FBX, DAE, …), named plugins, an OBJ with several objects, an export to a folder that doesn't exist. Engine questions for later (a ~95% size change on re-import, and whether the options dicts are fixed defaults or the last-used state) are on the black-box list.

## Goals

- `ExPoser.ImExporter`: one function per `ImExporterType` method, each with a bang form.
- Docs: blocking, the missing-file dialog, the unasked `.mtl`, that export takes all visible objects, what an import does to the selection, and that options pass through untouched.
- Fake Poser support, unit tests, live tests, and guide and cheatsheet entries.

## Non-goals

- The export selection callback ("export just this figure"). The generated layer dropped callback parameters (Phase 4). Until then the caller hides what it doesn't want exported.
- Named option keys (atoms). The keys are Poser's integers, decoded on request with `option_name`; ExPoser doesn't invent a mapping.
- Checking that a file exists before importing it, choosing names and folders, cleaning up `.mtl` files: the application's job.
- Answering or avoiding the error dialog: PoserPython has no call for it.

## Constraints

- As before: ExPoser does only what `priv/poser_api.json` documents, and passes results through.
- Every function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form. Options are checked with `Keyword.validate!`; a bad argument raises `ArgumentError` before any request (see "Argument checks").
- Paths are on Poser's machine and are passed through.
- Each call is one hand-made `Client.batch`, as `Scene.current_camera/1` does (`Batch` can't call a method on an earlier op's result): `{:call, "Scene", []}`, `{:invoke, {:result, 0}, "ImExporter", []}`, then `{:invoke, {:result, 1}, method, args}`. Every handle in the results, or in `details.partial` on failure, is released. The caller never sees a handle.
- A failed batch is unwrapped to its cause (D4).
- Module layout, the ~500-line limit, test order, one task per small PR, live tests tagged `:poser`: as in earlier phases.

## The API

Every function takes `plugin:` (string; default nil → `None`), `:server` and `:timeout` (default: the client's 120 s, as in 3c-5 D1). `format` is the file suffix (`"obj"`), passed through.

| Function | PoserPython | Returns |
|---|---|---|
| `import(format, path, opts)` (`options:` map) | before: `CurrentActor`; then `Import(suffix, plugin, path[, options])`, `CurrentActor` | `{:ok, %Actor{}}`, or `:not_loaded` (D2) |
| `export(format, path, opts)` (`options:` map) | `Export(suffix, plugin, path[, options])` | `{:ok, :ok}` |
| `import_options(format, opts)` | `ImportOptions(suffix, plugin)` | `{:ok, %{integer => number}}` |
| `export_options(format, opts)` | `ExportOptions(suffix, plugin)` | `{:ok, %{integer => number}}` |
| `import_option_name(format, key, opts)` | `ImportOptionString(suffix, plugin, key)` | `{:ok, String.t()}` |
| `export_option_name(format, key, opts)` | `ExportOptionString(suffix, plugin, key)` | `{:ok, String.t()}` |

Without `options:`, nothing after the path is sent, and Poser uses its defaults.

`import` returns the current actor only: one actor, even if the file could hold several objects (not probed), as with `Load.prop/2`.

### Argument checks

Each raises `ArgumentError` before any request:
- `format`: a UTF-8 string.
- `path`: through `check_path!` (moved to the shared module, see D3).
- `plugin:`: a string or nil.
- `key` (for `*_option_name`): an integer.
- `options:`: a map with integer keys. Its values pass through unchecked; a value Codec can't send gives `{:error, %Error{kind: :bad_request}}`, and the doc says so.

## Decisions (user, 2026-12-11)

- **D1. Function names.** `import/3` and `export/3`, matching Python. `import` compiles and works as a remote call (`import/2`, `import/3`, `&ExPoser.ImExporter.import/2`; checked). Inside the module, a local `import` with three arguments works, so `import!` can call `import(f, p, opts)`. A local call with two arguments resolves to Elixir's `import` special form and doesn't compile, so the module always calls it with three. The moduledoc says to call it qualified (a caller who `import`s the module can't call the 2-arity form unqualified). A unit test covers the remote `import/2`. No Credo or ExDoc rule trips on the name. The generated layer uses `import_`. The option-name functions are called `*_option_name` rather than `*_option_string`, because they return a name; the doc gives the Python name.
- **D2. What `import` returns.** The new prop, `{:ok, %Actor{}}`, read as `Library.Load.prop/2` does (`CurrentActor` before and after, `:not_loaded` when it doesn't change), so it reuses that mechanism. Probe 2 showed the import makes its prop the current actor, and there's no public `current_actor`, so with `{:ok, :ok}` the caller would have to diff `Scene.actors` to find it.
- **D3. Where the before/after read lives.** `Load`'s private `new_item` (`lib/ex_poser/library/load.ex`) moves to a new `@moduledoc false` module (for example `ExPoser.Scene.NewItem`; not `Scene.Build`, which only builds structs), together with `check_path!`. The move also generalises it, because as it stands it hard-codes the load as a scene method run through `Batch` and releases only the last handle (builder check item 1):
  - it takes the before step and the load step as functions (`opts -> {:ok, results} | {:error, e}`);
  - it uses `List.last(results)` as the `Current*` handle;
  - it releases every handle in the results (`Ref.release_in`), on success and on partial failure.
  `Load` passes `Batch`-based steps (`hair/3` needs `Batch` to resolve its `%Figure{}` argument) and behaves as before. `ImExporter` passes `Client.batch` steps, with the load step `Scene`, `ImExporter`, `Import`, then `{:invoke, {:result, 0}, "CurrentActor", []}`. This is its own PR, before the ImExporter task.
- **D4. Error shape.** A failed batch is unwrapped to its cause, so a bad suffix gives `{:error, %Error{kind: :python, class: "error", message: "File suffix string is unrecognized"}}`, as the probes saw. `Library.Load` already returns errors this way through `Batch.Runner`, so ImExporter and Library errors look alike. (The other precedent, keeping `:batch_failed`, is `Document.open`.)

## Docs to write

- Moduledoc: what the module is, formats chosen by suffix, plugins, options as Poser's integer keys with `*_option_name` to read them, and an example that changes Place on floor.
- `import`: it blocks; one prop named after the file; it changes the selection; a missing file raises a modal dialog that holds the call until someone presses OK (a `:timeout` doesn't cancel it); the prop's placement follows the Centered and Place on floor options.
- `import` also: it returns the current actor only (one actor); the moduledoc says to call it qualified (D1).
- `export`: it blocks; it exports all visible objects; it writes a `.mtl` beside an `.obj`; overwriting and exporting into a missing folder are *(unverified)*, and the latter may raise a dialog like the missing-file import. A big scene may need a larger `:timeout` than the 120 s default (one figure took 5.4 s).
- Limitations guide (`limitations.md`, the dialog table): add the import error dialog with only what probe 3a saw: the call waited and the connection didn't drop. Whether other requests were answered during the dialog wasn't tested.
- Also touch: `mix.exs` `groups_for_modules` (next to the Library entries); the `:not_loaded` row in `error.ex`; the `ExPoser.Selection` moduledoc's list of calls that change the selection (add Import).

## Fake Poser

A new `fake_imexport.py`: `ImExporter()` returns an object whose `ImportOptions`/`ExportOptions` return small fixed dicts (keys as in probe 0), whose `*OptionString` returns their names, and whose `Export` records its arguments and writes a small file. `Import` adds a prop named after the file, makes it current, and records the options it was given. An unknown suffix raises `poser.error "File suffix string is unrecognized"`. A missing file raises `poser.error "Error importing file"` (no dialog).

Details from the builder check:
- **Class name:** the class must be named `ImExporterType`, because the handle table and strict policy key on `type(obj).__name__`.
- **Wiring:** a mixin joins SceneType's bases in `fake_poser.py`, with an `install(mod)` call next to fake_library's, and a module-level call log like `FakeLibraryCalls`.
- **Options check:** check options with `isinstance(o, dict)`, because the bridge passes an `erlterms.Map`.
- **The new prop:** reuse `fake_library.SceneLibrary._add_loaded_actor`. It returns None for a missing file, so `Import` checks the file first and raises the error itself.
- **Strict mode:** strict-mode tests would need `ImExporterType` in `python/tests/fixtures/mini_api.json`; dev mode is enough otherwise.
- **File size:** `fake_poser.py` is already 582 lines, so the new code stays in the new file.

## Testing

- Unit tests on the standalone bridge with Fake Poser: each function and its bang form; the remote `import/2`; bad arguments raising before any request; `plugin:` and `options:` encoding (including leaving them out); the returned prop or `:not_loaded`; the unknown-suffix error unwrapped to `:python` (D4); no handles left held after success or failure.
- The D3 PR: `Library.Load`'s existing tests pass unchanged.
- Live tests (`@moduletag :poser`, the user runs them) on a scratch scene: read both option dicts and a name; export to OBJ in a scratch folder (the folder must exist before the export, since exporting into a missing folder is unverified; how the test makes sure of that is left to the builder); import it back with Place on floor = 1; an unknown suffix. No missing-file test (it raises the dialog).

## Left to the builder

- The task split and PR order (D3's move first).
- The fake's internals and the exact error messages.

## Black-box probe list (later)

- Re-import scale (~95%) and offset; which option or export setting causes it.
- Whether the options dicts are fixed defaults or the last-used state.
- Other formats and plugins; an OBJ holding several objects; exporting over an existing file or into a missing folder.
