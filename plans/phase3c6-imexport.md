# Phase 3c-6: Import and Export Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every PoserPython `ImExporterType` method can be called from Elixir without handles. `ImExporter.import/3` returns the new prop, or `:not_loaded`.

**Architecture:** One new public module, `ExPoser.ImExporter`, sends each call as one hand-made `Client.batch` (`Scene` → `ImExporter` → method), releases every handle, and unwraps a failed batch to its cause (D4). `Library.Load`'s before/after read moves first into an internal `ExPoser.Scene.NewItem`, generalised so that both modules use it (D3). The Fake Poser gains `python/fake_imexport.py`. No bridge changes.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (a standalone bridge on the Fake Poser in dev mode), Python 3 `unittest`, jj for commits.

**Spec:** `plans/phase3c6-imexport-design.md` (draft 3, decisions D1–D4). Probes: `plans/phase3c6-probes.md`. Builder check: `.superpowers/sdd/phase3c6-imexport/builder-check.md`.

## Global Constraints

- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form (via `Ref.unwrap!/1`). Options are checked with `Keyword.validate!`: `:server`, `:timeout`, `:plugin`, plus `:options` on `import`/`export`.
- The timeout default is the client's 120 s, which the caller can override with `:timeout`.
- **Argument checks** (each raises `ArgumentError` before any request):
  - `format`: a UTF-8 string;
  - `path`: `NewItem.check_path!/1`;
  - `plugin:`: a string or nil (the default nil goes out as Python `None`);
  - `key`: an integer;
  - `options:`: a map with integer keys. Its values are not checked.
- Arguments go out by position: `[format, plugin, path]`, plus `options` only when given; `[format, plugin]` for `*_options`; `[format, plugin, key]` for `*_option_name`.
- **Errors:** a `:batch_failed` error is unwrapped to `details.cause` (for example `%Error{kind: :python, message: "File suffix string is unrecognized"}`), after its `details.partial` handles are released (D4). Any other error passes through.
- **No handles left:** after any call, success or failure, `Client.stats` reports `"handles" => 0`.
- **No policy:** no file-exists check, no named option keys, no export callback, no `.mtl` handling.
- **Names (D1):** `import/3`, `export/3`, `import_options/2`, `export_options/2`, `import_option_name/3`, `export_option_name/3`. Inside the module, `import` is always called with three arguments.
- **Module layout (the user's rule):**
  - attributes, aliases and types first;
  - every `def` A–Z by name, then arity; every `defp` A–Z;
  - tests A–Z (ignoring case), with helpers at the bottom;
  - an anonymous function bound to a variable spans several lines;
  - hand-written modules stay under ~500 lines.
- Live test modules carry `@moduletag :poser`.
- **Checks for each task:**
  - `mix format --check-formatted`
  - `mix compile --warnings-as-errors`
  - `mix credo --strict` on the changed files
  - `mix test`, with no warnings
  - `cd python && python3 -m unittest discover tests`
- **Commits:** `jj commit -m "<message>" <files>`, with no Claude credit. The working copy holds unrelated `plans/`, `.expert/` and `test/live/probe_*` files, which stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Review Focus

1. **A failed import leaves no handles.** On an unknown suffix, the Scene and ImExporter handles from the partial batch are released. Test in Task 4 (`import with an unknown suffix ...` asserts `handles == 0`).
2. **An import that adds nothing.** A missing file in the fake raises `Error importing file`, so the result is that `:python` error, not `:not_loaded` and not the old current actor. Test in Task 4.
3. **Nothing selected before an import.** After `FakeClearSelection`, `import` still returns the new prop. Test in Task 4.
4. **Load is unchanged by the move.** `test/ex_poser/library/load_test.exs` passes unedited, request counts included (`before + 8`). Task 1.
5. **The name `import`.** `import/2` and `import/3` exist and are called remotely; the module never calls a 2-arity `import` locally. Test in Task 4.

## Tasks and PRs

| Task | Bookmark | PR contents |
|---|---|---|
| 0 | `3c6-0-spec-plan` | design, probes, this plan |
| 1 | `3c6-1-new-item` | `Scene.NewItem` (D3) |
| 2 | `3c6-2-fake-imexport` | Fake Poser ImExporter |
| 3 | `3c6-3-options` | `ImExporter` options and option names |
| 4 | `3c6-4-import-export` | `import`, `export` |
| 5 | `3c6-5-live-tests` | live tests (the user runs them) |
| 6 | `3c6-6-docs` | guide, cheatsheet, limitations |

### Task 0: Docs PR

- [ ] Commit `plans/phase3c6-imexport-design.md`, `plans/phase3c6-probes.md` and `plans/phase3c6-imexport.md` as `3c-6: import/export design, probes and plan`. Bookmark it, push it, and open a PR to `main`.

### Task 1: `ExPoser.Scene.NewItem` (D3)

**Files:**
- Create: `lib/ex_poser/scene/new_item.ex`
- Modify: `lib/ex_poser/library/load.ex` (remove `new_item/6`, `read_current/3`, `read_handle/3` and `check_path!/1`; call `NewItem`)
- Test: `test/ex_poser/library/load_test.exs` (unchanged; it is the test)

**Interfaces:**
- Produces:
  - `ExPoser.Scene.NewItem.check_path!(term()) :: :ok`: raises `ArgumentError` with `"path must be a UTF-8 string, got ..."`, as now.
  - `ExPoser.Scene.NewItem.read(before :: step, load :: step, path :: String.t(), build :: (map() -> struct()), opts :: keyword()) :: {:ok, struct()} | {:error, Error.t()}`, where `step :: (keyword() -> {:ok, list()} | {:error, Error.t()})`.

- [ ] **Step 1:** Run `mix test test/ex_poser/library/load_test.exs`. Expected: PASS (baseline).
- [ ] **Step 2: Write `NewItem`** (`@moduledoc false`).
  - `read/5` runs `before.(opts)` and takes `List.last(results)` as the current handle, or `nil`. It reads `["InternalName"]` from that handle with `Ref.read_children/3`.
  - It then runs `load.(opts)`, takes `List.last` again, and reads `["InternalName", "Name"]`.
  - After each step it calls `Ref.release_in(results, opts)` on the whole result list, on success and when the read fails.
  - The `:not_loaded` rule and message stay exactly as in `Load.new_item/6`: `"nothing new was loaded from #{path}"`.
- [ ] **Step 3: Switch `Load` to `NewItem`.** `Load.figure/prop/hair` pass steps built from their current call lists, each a multi-line `fn opts -> run_batch(calls, opts) end` bound to a variable. `check_path!` calls become `NewItem.check_path!`.
- [ ] **Step 4:** Run `mix test test/ex_poser/library/load_test.exs`. Expected: PASS with no edits to the test (request counts included), then run all the checks.
- [ ] **Step 5:** `jj commit -m "Scene: move Load's new-item read into internal Scene.NewItem" lib/ex_poser/scene/new_item.ex lib/ex_poser/library/load.ex`

### Task 2: Fake Poser ImExporter

**Files:**
- Create: `python/fake_imexport.py`, `python/tests/test_fake_imexport.py`
- Modify: `python/fake_poser.py` (add `fake_imexport.SceneImExport` to `SceneType`'s bases at :408; call `fake_imexport.install(mod)` next to `fake_library.install(mod)` at :575)

**Interfaces:**
- Produces, inside Poser's `poser` module:
  - `scene.ImExporter()` returns an `ImExporterType` (the class must have that name).
  - `ImExporterType` has `ImportOptions(suffix, plugin)`, `ExportOptions(suffix, plugin)`, `ImportOptionString(suffix, plugin, key)`, `ExportOptionString(suffix, plugin, key)`, `Import(suffix, plugin, path, options=_UNSET)` and `Export(suffix, plugin, path, options=_UNSET)`.
  - Fake only: `poser.FakeImExportCalls()` lists `(name, args)` tuples, in order. `args` holds only the arguments given; options appear as a plain `dict`.
- Fixed data (from probe 0):
  - import options `{0: 1, 1: 0, 4: 0.0, 5: 0.0, 6: 0.0}`, named `0 "Centered"`, `1 "Place on floor"`, `4 "OffsetX"`, `5 "OffsetY"`, `6 "OffsetZ"`;
  - export options `{21: 100.0, 24: 1}`, named `21 "Percent scale"`, `24 "Include body names in polygon groups"`.

- [ ] **Step 1: Write the failing tests** in `test_fake_imexport.py`:
  - the options dicts and names above;
  - `Import` of an existing file adds the actor `"<base>:1"` and makes it current (via `SceneLibrary._add_loaded_actor`), and records `("Import", ("obj", None, path))`;
  - `Import` with options records them;
  - `Import` of a missing file raises `poser.error("Error importing file")` and adds nothing;
  - a suffix other than `"obj"` raises `poser.error("File suffix string is unrecognized")` on all six methods;
  - an unknown key in `*OptionString` raises `poser.error`;
  - a plugin that isn't `None` or a string, or options that aren't a dict (check with `isinstance(o, dict)`: the bridge passes an `erlterms.Map`), raise `TypeError`;
  - `Export` writes a file at `path` and records the call.
- [ ] **Step 2:** `cd python && python3 -m unittest tests.test_fake_imexport`. Expected: FAIL (no module).
- [ ] **Step 3:** Implement `fake_imexport.py` and wire it into `fake_poser.py` as above. Keep the new code out of `fake_poser.py` (582 lines).
- [ ] **Step 4:** Run the same command, then all the checks. Expected: PASS.
- [ ] **Step 5:** `jj commit -m "Fake Poser: ImExporter" python/fake_imexport.py python/tests/test_fake_imexport.py python/fake_poser.py`

### Task 3: `ExPoser.ImExporter`: options and option names

**Files:**
- Create: `lib/ex_poser/im_exporter.ex`, `test/ex_poser/im_exporter_test.exs`
- Modify: `mix.exs` (add `ExPoser.ImExporter` after `ExPoser.Library.Save` in `groups_for_modules`, :89-91)

**Interfaces:**
- Consumes: Task 2's fake.
- Produces:
  - `import_options(format, opts) :: {:ok, %{integer() => number()}}` and `export_options(format, opts)`;
  - `import_option_name(format, key, opts) :: {:ok, String.t()}` and `export_option_name(format, key, opts)`;
  - the bang forms of all four;
  - a private `run(method, args, opts)` that sends `[{:call, "Scene", []}, {:invoke, {:result, 0}, "ImExporter", []}, {:invoke, {:result, 1}, method, args}]`, releases all handles, unwraps `:batch_failed` (D4) and returns `{:ok, last_result}`. Task 4 reuses it.

- [ ] **Step 1: Write the failing tests**, A–Z:
  - `"bad arguments raise before any request"`: a `<<255>>` format, a non-string plugin (`plugin: 1`), a non-integer key (`"0"`) and an unknown option each raise `ArgumentError`, and `Client.request_count` is unchanged;
  - `"bang forms"`;
  - `"export_options and export_option_name"`: `{:ok, %{21 => 100.0, 24 => 1}}` and `{:ok, "Percent scale"}`;
  - `"import_options and import_option_name"`: `{:ok, %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}}` and `{:ok, "Place on floor"}`;
  - `"plugin: is passed through"`: `plugin: "Wavefront OBJ"` still works in the fake;
  - `"unknown suffix unwraps to the Poser error and leaves no handles"`: `{:error, %Error{kind: :python, message: "File suffix string is unrecognized"}}`, then `handles == 0`.
- [ ] **Step 2:** `mix test test/ex_poser/im_exporter_test.exs`. Expected: FAIL (module undefined).
- [ ] **Step 3:** Implement the four functions, their bangs and `run/3`. The moduledoc is a short placeholder; Task 6 writes the full text. Each `@doc` gives the Python method name.
- [ ] **Step 4:** Run the same test, then all the checks. Expected: PASS.
- [ ] **Step 5:** `jj commit -m "ImExporter: options and option names" lib/ex_poser/im_exporter.ex test/ex_poser/im_exporter_test.exs mix.exs`

### Task 4: `ImExporter.import` and `export`

**Files:**
- Modify: `lib/ex_poser/im_exporter.ex`, `test/ex_poser/im_exporter_test.exs`, `lib/ex_poser/error.ex:11` (add `ExPoser.ImExporter.import/3` to the `:not_loaded` row), `lib/ex_poser/selection.ex` (add Import to the moduledoc's calls that change the selection)

**Interfaces:**
- Consumes: `NewItem.read/5` and `NewItem.check_path!/1` (Task 1), `run/3` (Task 3), `Scene.Build.actor/1`.
- Produces:
  - `import(format, path, opts) :: {:ok, Actor.t()} | {:error, Error.t()}`. Options: `plugin:`, `options:`, `:server`, `:timeout`.
  - `export(format, path, opts) :: {:ok, :ok} | {:error, Error.t()}`.
  - `import!/3` and `export!/3`.

- [ ] **Step 1: Write the failing tests**, merged A–Z with Task 3's:
  - bad `path` and bad `options:` (`%{"1" => 1}`, `[{1, 1}]`) raise before any request;
  - `"export records the call and writes the file"`: `{:ok, :ok}`; the fake records `("Export", {"obj", nil, path})`;
  - `"export with options: sends them"`;
  - `"import from a missing file is the Poser error"`: `{:error, %Error{kind: :python, message: "Error importing file"}}`, then `handles == 0`;
  - `"import returns the new prop"`: a `tmp_dir` file `scene.obj` gives `{:ok, %Actor{figure: nil, internal: "scene:1", name: "scene"}}`, then `handles == 0`;
  - `"import with nothing selected before returns the new prop"`: after `FakeClearSelection`;
  - `"import with options: sends them"`: the fake records `%{1 => 1}`;
  - `"import with an unknown suffix leaves no handles"`;
  - `"import/2 is exported"`: `Code.ensure_loaded!(ExPoser.ImExporter)` and `function_exported?(ExPoser.ImExporter, :import, 2)`. The test module's remote call `ImExporter.import("obj", path, server: c)` in the other tests already shows the name compiles as a remote call.
- [ ] **Step 2:** `mix test test/ex_poser/im_exporter_test.exs`. Expected: the new tests FAIL.
- [ ] **Step 3: Implement.**
  - `export` is `run("Export", args, opts)`, mapped to `{:ok, :ok}`.
  - `import` calls `NewItem.read(before, load, path, &Build.actor/1, opts)`.
    - `before` sends `[Scene, CurrentActor]`.
    - `load` sends `[Scene, ImExporter, Import(args), {:invoke, {:result, 0}, "CurrentActor", []}]`.
    - Both go through `Client.batch`, with the same `:batch_failed` unwrapping as `run/3`.
- [ ] **Step 4:** Run the same test, then all the checks. Expected: PASS.
- [ ] **Step 5:** `jj commit -m "ImExporter: import and export" lib/ex_poser/im_exporter.ex test/ex_poser/im_exporter_test.exs lib/ex_poser/error.ex lib/ex_poser/selection.ex`

### Task 5: Live tests (the user runs them)

**Files:**
- Create: `test/live/live_imexport_test.exs` (`@moduletag :poser`, `@moduletag timeout: 900_000`)
- Create: `plans/phase3c6-findings.md`

- [ ] **Step 1: Write the tests**, A–Z, using an `@out` scratch folder like `P:\ex_poser_probe\` that the user confirms exists before the run:
  - `"export to OBJ, then import it back with Place on floor"`: `export("obj", out <> "live.obj")` is `{:ok, :ok}`; `import("obj", same, options: %{1 => 1})` is `{:ok, %Actor{name: "live"}}`;
  - `"options and names"`: both dicts are non-empty maps with integer keys; `import_option_name("obj", 1)` is `{:ok, "Place on floor"}`;
  - `"unknown suffix"`: `{:error, %Error{kind: :python}}`.
  - Leave out a missing-file test, because it raises a dialog.
- [ ] **Step 2:** `mix test test/live/live_imexport_test.exs`. Expected: all excluded.
- [ ] **Step 3: The user's live run.** Give the user `mix test --only poser test/live/live_imexport_test.exs`. Wait for the full output and their description of Poser's behaviour, then write the findings.
- [ ] **Step 4:** `jj commit -m "ImExporter: live tests and findings" test/live/live_imexport_test.exs plans/phase3c6-findings.md`

### Task 6: Docs

**Files:**
- Modify: `lib/ex_poser/im_exporter.ex` (moduledoc and function docs), `guides/library.md` (a new "Import and export" section) or a new `guides/import-export.md` added to `mix.exs` extras (the builder chooses; say which in the PR), `guides/idiomatic-api.cheatmd`, `guides/limitations.md` (dialog table :160-166)

- [ ] **Step 1: Write the docs** with the spec's "Docs to write" section as the checklist:
  - moduledoc: formats by suffix, plugins, integer option keys with `*_option_name`, an example that changes Place on floor, and to call `import` qualified;
  - `import`: it blocks; one prop named after the file; one actor only; it changes the selection; the missing-file modal dialog holds the call until OK, and a `:timeout` doesn't cancel it; placement follows Centered and Place on floor;
  - `export`: it blocks; all visible objects; a `.mtl` beside an `.obj`; overwriting and a missing folder are unverified (the latter may raise a dialog); a big scene may need more than the 120 s `:timeout`;
  - limitations: the import error dialog with only what probe 3a saw: the call waited and the connection didn't drop. Whether other requests were answered wasn't tested.
- [ ] **Step 2:** `mix docs` builds with no warnings; run all the checks.
- [ ] **Step 3:** `jj commit -m "ImExporter: guide, cheatsheet and limitations" <changed files>`
