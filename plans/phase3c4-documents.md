# Phase 3c-4: Documents Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `ExPoser.Document` wraps PoserPython's document calls (`new`, `open`, `save`, `close`, `revert`, `path`), plus one opt-in convenience, `open(path, discard: true)`, which opens without any chance of a "Save scene?" dialog.

**Architecture:** No bridge changes: the five module functions go through `ExPoser.Client.call/3`, `open(…, discard: true)` through one `ExPoser.Client.batch/2`, and `path` reads the scene's `DocumentPath` through `ExPoser.Batch`. The Fake Poser gains the document calls in a new `python/fake_documents.py`, so the standalone bridge can test them.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (standalone bridge on the Fake Poser), Python 3 `unittest`, jj for commits.

**Spec:** `plans/phase3c4-documents-design.md` (probe results: `plans/phase3c4-probes.md`)

## Global Constraints

- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form (via `Ref.unwrap!/1`). Options are checked with `Keyword.validate!`: `:server`, `:timeout`, plus `:discard` (`open`, `close`; a boolean, default `false`).
- A bad argument (a path that isn't a UTF-8 string, a non-boolean `:discard`) raises `ArgumentError` before any request.
- `open` without `discard: true` is exactly `OpenDocument(path)`; `close` without it is exactly `CloseDocument(0)`. No hidden policy.
- Results pass through: a document call that returns `None` gives `{:ok, :ok}`; `path/1` gives `{:ok, String.t() | nil}`; Poser's errors come back as `%Error{kind: :python}`.
- No guard on old structs, no dirty or cancel detection, no file management, no `Quit`.
- Module layout (the user's rule): attributes, aliases and types first; every `def` A–Z by name then arity; every `defp` A–Z. Tests A–Z (ignoring case), helpers at the bottom. An anonymous function bound to a variable spans several lines. Hand-written modules stay under about 500 lines.
- Every live test or probe module carries `@moduletag :poser`.
- Checks for each task: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo --strict` on the changed files, `mix test` with no warnings in its output, `cd python && python3 -m unittest discover tests`.
- Commits use `jj commit -m "<message>" <files>` with no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, which stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Review Focus

1. **`open(path, discard: true)` is one request:** the close and the open go in one batch, in that order, so nothing runs between them. `Client.request_count/1` goes up by exactly 1. Test in Task 2.
2. **The open fails after the discard:** `{:error, %Error{kind: :batch_failed, details: %{index: 1}}}`, and the scene has already been replaced. Test in Task 2 (the fake raises for a missing file).
3. **A scene change makes old handles stale:** after `new`, `open`, a `revert` of a saved document, or `close`, a handle taken before gives `:stale_handle`. Test in Task 2 for `new` and `open`, in Task 1 (fake) for each call.
4. **`save/1` with a string versus options:** `save("x.pz3")` saves as, `save(server: c)` saves in place. Test in Task 2.
5. **A path that isn't UTF-8** raises `ArgumentError` with no request (the bridge couldn't decode it). Test in Task 2.

## Tasks and PRs

| Task | Bookmark |
|---|---|
| 0 | `3c4-0-spec-plan` (design, plan, probe results, probe test) |
| 1 | `3c4-1-fake-documents` |
| 2 | `3c4-2-document` |
| 3 | `3c4-3-live-tests` |
| 4a | `3c4-4a-guide` |
| 4b | `3c4-4b-concepts-cheatsheet` |

### Task 0: Docs PR

- [ ] Commit with `jj commit -m "Phase 3c-4 design and plan: documents; probe results" plans/phase3c4-documents-design.md plans/phase3c4-documents.md plans/phase3c4-probes.md test/live/probe_documents_test.exs`, bookmark `3c4-0-spec-plan`, PR after the user's OK.

### Task 1: Fake Poser documents

**Files:**
- Create: `python/fake_documents.py` (the document calls and the scene's `DocumentPath`)
- Modify: `python/fake_poser.py` (`SceneType` mixes in `fake_documents.Document`; `install()` calls `fake_documents.install(mod, replace_scene)`, where `replace_scene(path)` makes a new `SceneType` with that document path and calls `mod.on_new_scene()`, as `NewScene()` does)
- Test: `python/tests/test_fake_documents.py`

**Interfaces (Produces):**
- Module functions: `NewDocument()`, `OpenDocument(path)`, `SaveDocument(path=None)`, `CloseDocument(discard=0)`, `RevertDocument()`, all returning `None`; scene method `DocumentPath()` (`None` until saved or opened).
- `SaveDocument(path)` writes a small file at `path` and sets the path. `SaveDocument()` with no path raises `poser.error("Document has no associated file - try providing a file name.")`.
- `OpenDocument(path)` raises `IOError` if no file is at `path` (fake only; the real behaviour is on the probe list), else replaces the scene with path `path`.
- `NewDocument()` and `CloseDocument(...)` replace the scene with path `None`. `RevertDocument()` replaces it with the same path if there is one, and does nothing otherwise.
- Fake only: `FakeDocumentCalls()` returns every document call so far as `(name, args)` tuples, in order, e.g. `("CloseDocument", (1,))`.
- Type checks as Poser's: a non-string path or non-int `discard` raises `TypeError`.

- [ ] **Step 1: Write the failing tests** in `test_fake_documents.py`, with a `tempfile` folder for paths: `test_close_replaces_scene`, `test_document_path_none_at_start`, `test_fake_document_calls_in_order`, `test_new_replaces_scene` (the old `Scene()` object is not the new one; `on_new_scene` called), `test_open_missing_file_raises`, `test_open_sets_path`, `test_revert_never_saved_does_nothing` (same scene object), `test_revert_saved_reloads` (new scene, same path), `test_save_as_sets_path_and_writes`, `test_save_never_saved_raises` (`poser.error`, message as above), `test_type_errors`.
- [ ] **Step 2: Run** `cd python && python3 -m unittest tests.test_fake_documents -v`. Expected: FAIL (`ImportError`).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass, Elixir count unchanged, no folders left in `/tmp`.
- [ ] **Step 5: Commit** with `jj commit -m "Fake Poser: document calls" python/fake_documents.py python/fake_poser.py python/tests/test_fake_documents.py`.

### Task 2: `ExPoser.Document`

**Files:**
- Create: `lib/ex_poser/document.ex`
- Test: `test/ex_poser/document_test.exs`

**Interfaces:**
- Consumes: Task 1's fake calls; `ExPoser.Client.call/3`, `ExPoser.Client.batch/2`, `ExPoser.Batch` (`call(:scene, "DocumentPath")`), `ExPoser.Ref.unwrap!/1`.
- Produces, all in `ExPoser.Document`:
  - `close(opts \\ []) :: {:ok, :ok} | {:error, Error.t()}`: `CloseDocument(1)` if `discard: true`, else `CloseDocument(0)`.
  - `new(opts \\ [])`: `NewDocument()`.
  - `open(path, opts \\ [])`: `OpenDocument(path)`; with `discard: true`, `Client.batch([{:call, "CloseDocument", [1]}, {:call, "OpenDocument", [path]}])`, and the batch's error passes through unchanged.
  - `path(opts \\ []) :: {:ok, String.t() | nil}`.
  - `revert(opts \\ [])`: `RevertDocument()`.
  - `save(opts)` when a list: `SaveDocument()`; `save(path)` when a binary: `save(path, [])`; `save(path, opts)`: `SaveDocument(path)`.
  - `close!/1`, `new!/1`, `open!/2`, `path!/1`, `revert!/1`, `save!/1`, `save!/2`.
- The moduledoc says (spec, "Docs to write"): which calls can show "Save scene?" (`open` and `close` without `discard`); that a dialog stops the bridge, and after 15 s every client drops; `open(path, discard: true)` and `close(discard: true)` for unattended use; a cancelled open returns `{:ok, :ok}` and `path/1` shows what is open; after `new`, `open`, `revert` or `close`, old handles are stale and structs are looked up by name in the new scene. Each function's doc gives its PoserPython call and, for `open` with `discard: true`, that the changes are gone even if the open then fails.

- [ ] **Step 1: Write the failing tests** (A–Z):
  - `"bad arguments raise before any request"`: `open(<<0xFF>>)`, `save(<<0xFF>>)`, `open("x.pz3", discard: 1)`, `close(discard: "yes")`, `close(nope: 1)` all raise `ArgumentError`; `Client.request_count/1` unchanged.
  - `"bang forms"`: `save!(path)`, `path!()`, `open!(path, discard: true)`, `revert!()`, `close!(discard: true)`, `new!()`; `save!()` on a never-saved document raises `ExPoser.Error`.
  - `"close sends CloseDocument(0), or (1) with discard: true"` (via `FakeDocumentCalls`).
  - `"new replaces the scene and old handles go stale"`.
  - `"open with discard: true is one request: CloseDocument(1) then OpenDocument"` (request count +1; the last two fake calls).
  - `"open with discard: true that fails after the close is a batch error"`: missing file gives `{:error, %Error{kind: :batch_failed, details: %{index: 1}}}`.
  - `"open without discard sends only OpenDocument"`; the path is then the file.
  - `"path is nil before the first save"`.
  - `"revert reloads a saved document and does nothing on a never-saved one"`.
  - `"save in place on a never-saved document is Poser's error"`: `%Error{kind: :python, class: "error"}`.
  - `"save(path) saves as"`: `path/1` then gives `path`; `save(server: c)` then succeeds.
  - Paths: files in a `System.tmp_dir!/0` folder made by the test (the fake runs on this machine). Each test ends with `assert_no_handles(c)` where it holds none.
- [ ] **Step 2: Run** `mix test test/ex_poser/document_test.exs`. Expected: FAIL (undefined module).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Document: new, open, save, close, revert and path" lib/ex_poser/document.ex test/ex_poser/document_test.exs`.

### Task 3: Live tests (the user runs them)

**Files:** Create `test/live/live_documents_test.exs` (`@moduletag :poser`; the moduledoc says it replaces the open scene, so run it on a scratch scene) and `plans/phase3c4-findings.md`.

- [ ] **Step 1: Write the tests**, with a file in Poser's temp folder (`TempLocation()` joined with `\\ex_poser_live_doc.pz3`): `"save as, path, open with discard after a change, revert, close with discard"` in one ordered test: `Document.new!`, `save!(file)`, `path!` is `file`; create a light; `open!(file, discard: true)` returns with no dialog, and the light is gone; create a light; `revert!` and the light is gone; `close!(discard: true)`; `new!`. Print each call's time. `RenderToQueue`-style probes are not part of this phase.
- [ ] **Step 2: Give the user one command at a time:** `mix test --only poser test/live/live_documents_test.exs`. Record results in `plans/phase3c4-findings.md`. If it fails, record it and stop for the user.
- [ ] **Step 3: Commit** with `jj commit -m "Live tests for documents; 3c-4 findings" test/live/live_documents_test.exs plans/phase3c4-findings.md`.

### Task 4: Docs (two PRs)

- **4a:** a new `guides/documents.md` (open, save, new, close, revert, path; the dialog table from the spec; unattended use with `discard: true`; a cancelled open; handles and structs after a scene change; the live findings), listed in `mix.exs` extras after `guides/rendering.md` and in the same group. Commit: `jj commit -m "Documents guide" guides/documents.md mix.exs`.
- **4b:** a concepts row (the open document → `ExPoser.Document`, path via `ExPoser.Document.path/1`, link to the guide) and a cheatsheet section "Open a scene file" (Idiomatic `ExPoser.Document.open!(path, discard: true)` next to `ExPoser.Api.close_document(discard_changes: 1)` then `ExPoser.Api.open_document(path)`, two requests). Commit: `jj commit -m "Documents in concepts and cheatsheet" guides/concepts.md guides/idiomatic-api.cheatmd`.
- [ ] For each: check every example against the code, run `mix docs` (no warnings) and `mix test`, then commit.
