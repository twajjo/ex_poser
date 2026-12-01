# Phase 3c-3: Rendering Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render from Elixir and get the result: `ExPoser.Render.render/1` runs `Render()`, waits, and returns the one file it added to Poser's render folder. `files/1`, `read_file/2`, `cache_location/1` and `save_image/3` make that file (and named copies) retrievable.

**Architecture:** Two new read-only bridge operations, `L` (list the render folder) and `F` (read part of a file in it), run on Poser's main thread and refuse any path outside `RenderCacheLocation()`. On the Elixir side, `ExPoser.Client` gains two requests for them, and `ExPoser.Render` builds `cache_location`, `files`, `read_file` (chunked), `render` (list, `Render()`, list, one new file) and `save_image` (Poser's `SaveImage`) on top.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (the standalone bridge on the Fake Poser), Python 3 `unittest`, and jj for commits.

**Spec:** `plans/phase3c3-rendering-design.md` (probe results: `plans/phase3c3-probes.md`)

## Global Constraints

- Every new public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` variant (via `Ref.unwrap!/1`). Options are checked with `Keyword.validate!`: `:server` and `:timeout`, plus `:chunk` (`read_file`) and `:compression` (`save_image`).
- Reads are limited to the render folder: a direct child file of the real path of `RenderCacheLocation()`. `..`, links out of the folder, subfolders and other drives are refused with Python's `PermissionError`, which reaches Elixir as `%Error{kind: :python, class: "PermissionError"}`.
- Protocol version stays 1. A bridge that doesn't know `L` or `F` answers `bad_request`. `ExPoser.Render` turns that into `%Error{kind: :bad_request, message: "the Poser add-on is too old for this call: redeploy it (scripts/deploy_addon.sh) and restart Poser"}`.
- No new `ExPoser.Error` kinds: `render` uses `:not_found` (no new file) and `:ambiguous` (several new files, `details.files` lists them).
- No invented policy: nothing renames, moves, converts or deletes files.
- Module layout (the user's rule): attributes, aliases and types first; then every `def` A–Z by name, then arity; then every `defp` A–Z. Tests in A–Z order (ignoring case), helpers at the bottom. An anonymous function bound to a variable spans several lines. Hand-written modules stay under about 500 lines.
- Every live test or probe module carries `@moduletag :poser`.
- Checks for each task: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo --strict` on the changed files, `mix test` with no warnings in its output, and `cd python && python3 -m unittest discover tests`.
- Commits use `jj commit -m "<message>" <files>` with no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, which stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Wire format (Tasks 1 and 3)

| Request | Reply |
|---|---|
| `{:L, id}` | `{:r, id, [{name, size, mtime}]}`: regular files directly in the render folder, sorted by name; `mtime` in whole Unix seconds |
| `{:F, id, name, offset, length}` | `{:r, id, {bytes, total}}`: up to `length` bytes from `offset` (fewer at the end, empty past it), and the file's size |

`name` is a file name or a full path. `offset >= 0` and `0 < length <= 16 MiB`, else `bad_request`.

## Review Focus

1. **A name with a path in it:** `"..\\..\\Windows\\win.ini"`, `"sub/x.exr"` or an absolute path to another folder is refused, and nothing is opened. Test in Task 1.
2. **A file larger than one chunk:** `read_file` with `chunk: 3` returns exactly the file's bytes, including when the size is an exact multiple of the chunk. Test in Task 3.
3. **Two renders in the same second:** Poser names files by the second. The Fake Poser waits for the next second when the name is taken, so each render still adds a new file. Test in Task 2.
4. **`render` when no file or several files appear:** `:not_found` or `:ambiguous`, never a guess. Test in Task 4.
5. **A client talking to an old add-on:** `files` and `read_file` give the "redeploy" error, not a raw `bad_request`. Test in Task 3 (a stub reply).

## Tasks and PRs

| Task | Bookmark |
|---|---|
| 0 | `3c3-0-spec-plan` (design, plan, probe results, probe test) |
| 1 | `3c3-1-bridge-files` |
| 2 | `3c3-2-fake-render` |
| 3 | `3c3-3-render-files` |
| 4 | `3c3-4-render` |
| 5 | `3c3-5-save-image` |
| 6 | `3c3-6-live-tests` |
| 7a | `3c3-7a-guide` |
| 7b | `3c3-7b-concepts-cheatsheet` |

### Task 1: Bridge file operations

**Files:**
- Create: `python/ex_poser_bridge/files.py` (never imports poser or wx)
- Modify: `python/ex_poser_bridge/dispatch.py` (`L` and `F` in `run`), `python/ex_poser_bridge/server.py` (`MAIN_THREAD_OPS` gains `L` and `F`)
- Test: `python/tests/test_files.py`, `python/tests/test_dispatch.py`

**Interfaces:**
- `files.list_folder(folder) -> [(name, size, mtime)]` and `files.read_part(folder, name, offset, length) -> (bytes, total)`. `resolve(folder, name)` raises `PermissionError` unless the real path of the file's parent is the real path of `folder` and the file is a regular file.
- Dispatcher: `L` and `F` call `self.poser.RenderCacheLocation()` for the folder. No policy check (they are not Poser API calls); allowed in dev and strict.

- [ ] **Step 1: Write the failing tests.** `test_files.py` with a temporary folder: `test_list_sorted_regular_files_only` (a subfolder is left out), `test_read_part` (middle, end, past the end gives `b""`, `total` always the size), `test_refuses_outside` (`"../x"`, `"sub/x.exr"`, an absolute path elsewhere, a symlink pointing out: all `PermissionError`), `test_accepts_full_path_inside`. `test_dispatch.py`: `test_list_and_read_ops` against a fake module whose `RenderCacheLocation` is the temp folder, and `test_read_op_bad_args` (negative offset, zero and 16 MiB + 1 lengths give `bad_request`).
- [ ] **Step 2: Run** `cd python && python3 -m unittest tests.test_files tests.test_dispatch -v`. Expected: FAIL (`ImportError` for `files`).
- [ ] **Step 3: Implement** `files.py` and the dispatcher and server changes.
- [ ] **Step 4: Run** the checks. Expected: all pass, Elixir count unchanged.
- [ ] **Step 5: Commit** with `jj commit -m "Bridge: list and read files in Poser's render folder" python/ex_poser_bridge/files.py python/ex_poser_bridge/dispatch.py python/ex_poser_bridge/server.py python/tests/test_files.py python/tests/test_dispatch.py`.

### Task 2: Fake Poser render folder, `Render()` and `SaveImage()`

**Files:**
- Modify: `python/fake_render.py` (scene `Render`, `SaveImage`, fake-only `SetFakeRenderFiles`, `FakeLastSaveImage`), `python/fake_poser.py` (module function `RenderCacheLocation`)
- Test: `python/tests/test_fake_render.py`

**Interfaces:**
- `RenderCacheLocation()` returns one temporary folder created when `fake_render` is imported.
- `Render()` writes `n` files (default 1, set by `SetFakeRenderFiles(n)`) named `time.strftime("%Y-%m-%d_%Hh%Mm%Ss.exr")` with small content that includes the output size. If the name is taken, it waits for the next second. For `n > 1`, the extra files get the next names. Returns `0`, as Poser's does.
- `SaveImage(format, path, compression=0)` checks `format in ("bmp", "jpg", "pct", "png", "tif")` and the types (`TypeError` otherwise), writes small content to `path`, and returns `None`. `FakeLastSaveImage()` returns the last `(format, path, compression)`.

- [ ] **Step 1: Write the failing tests:** `test_render_writes_one_exr` (one new file, name matches `\d{4}-\d\d-\d\d_\d\dh\d\dm\d\ds\.exr`, returns 0), `test_two_renders_two_files` (back to back), `test_fake_render_files` (`SetFakeRenderFiles(0)` writes none, `(2)` writes two), `test_save_image` (writes the file, records the args), `test_save_image_type_errors` (`SaveImage("gif", …)`, `SaveImage("png", 5)`).
- [ ] **Step 2: Run** `cd python && python3 -m unittest tests.test_fake_render -v`. Expected: FAIL (`AttributeError`).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Fake Poser: render folder, Render() and SaveImage()" python/fake_render.py python/fake_poser.py python/tests/test_fake_render.py`.

### Task 3: `cache_location`, `files` and `read_file`

**Files:**
- Modify: `lib/ex_poser/client.ex` (`list_render_files/1`, `read_render_file/4`), `lib/ex_poser/client/wire.ex` (frames for both), `lib/ex_poser/render.ex`
- Test: `test/ex_poser/render_test.exs` (the client requests are covered end to end through the standalone bridge; no test file covers wire frames directly)

**Interfaces:**
- `Client.list_render_files(opts) :: {:ok, [{String.t(), integer(), integer()}]} | {:error, Error.t()}` and `Client.read_render_file(name, offset, length, opts) :: {:ok, {binary(), integer()}} | {:error, Error.t()}`.
- `Render.cache_location(opts) :: {:ok, String.t()}`, from the module function `RenderCacheLocation`.
- `Render.files(opts) :: {:ok, [%{name: String.t(), size: integer(), mtime: DateTime.t()}]}` (mtime from Unix seconds).
- `Render.read_file(name_or_path, opts) :: {:ok, binary()}`, reading `:chunk` bytes per request (default 4 MiB) until `total`.
- Bang forms of all three. All in `@doc group: "Files"`.
- The "redeploy" mapping lives in `Render` as `@doc false def old_bridge_error(result)`: `{:error, %Error{kind: :bad_request}}` becomes the redeploy error; anything else passes through. It is public only so a test can reach it, as `table/0` is.

- [ ] **Step 1: Write the failing tests** in `render_test.exs`: `"cache_location is Poser's render folder"`; `"files lists the render folder"` (after a raw `Batch.call(:scene, "Render")`, the new `.exr` is listed with its size); `"read_file returns the whole file"` (equals `File.read!/1` of the local path, since the Fake Poser runs on this machine); `"read_file reads in chunks"` (`chunk: 3`, a file whose size is a multiple of 3 and one that isn't, written into the folder with `File.write!/2`); `"read_file refuses a path outside the render folder"` (`"../x"` gives `%Error{kind: :python, class: "PermissionError"}`); `"an old add-on gives the redeploy error"` (`Render.old_bridge_error({:error, %Error{kind: :bad_request, message: "x"}})` gives the redeploy message; `{:ok, 1}` and a `:python` error pass through unchanged); and the bang forms.
- [ ] **Step 2: Run** `mix test test/ex_poser/render_test.exs`. Expected: FAIL (undefined functions).
- [ ] **Step 3: Implement.** If `client.ex` (510 lines) would pass about 530, ledger a ruling and keep the two requests there anyway (they are client requests); split later if the user asks.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Render: the render folder, its files, and reading them" lib/ex_poser/client.ex lib/ex_poser/client/wire.ex lib/ex_poser/render.ex test/ex_poser/render_test.exs`.

### Task 4: `Render.render/1`

**Files:** Modify `lib/ex_poser/render.ex`. Test: `test/ex_poser/render_test.exs`.

**Interfaces:**
- `Render.render(opts) :: {:ok, %{path: String.t(), name: String.t(), size: integer()}} | {:error, Error.t()}` and `render!/1`, `@doc group: "Rendering"`. Default `:timeout` 1_800_000 ms; `:infinity` allowed.
- Steps: `files`, `Batch.call(:scene, "Render")` with the timeout, `files`; the new or changed entries (name, size and mtime compared). One → `path` is `cache_location` joined with `name` using the folder's own separator (`\` if the folder contains one, else `/`). None → `:not_found` ("the render added no file to <folder>"). Several → `:ambiguous` with `details.files`.

- [ ] **Step 1: Write the failing tests:** `"render returns the file it added"` (`File.read!(result.path)` has `result.size` bytes, and `result.name` is in `files`); `"two renders give two files"`; `"render with no new file is not_found"` and `"render with two new files is ambiguous"` (fake `SetFakeRenderFiles` 0 and 2, reset to 1 after); `"render takes a timeout"` (`timeout: :infinity` works; `timeout: :soon` raises `ArgumentError`); bang form. Each ends with `assert_no_handles(c)`.
- [ ] **Step 2: Run** `mix test test/ex_poser/render_test.exs`. Expected: FAIL.
- [ ] **Step 3: Implement.** The moduledoc gains a paragraph on rendering and on not changing the scene while a render runs.
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Render: render and return the file Poser wrote" lib/ex_poser/render.ex test/ex_poser/render_test.exs`.

### Task 5: `Render.save_image/3`

**Files:** Modify `lib/ex_poser/render.ex`. Test: `test/ex_poser/render_test.exs`.

**Interfaces:** `Render.save_image(format, path, opts) :: {:ok, :ok}` and `save_image!/3`, `@doc group: "Rendering"`. `format` is one of `"bmp"`, `"jpg"`, `"pct"`, `"png"`, `"tif"`; `path` a binary; `:compression` an integer (default 0) or, for `"tif"`, an atom from `Const.tiff_keys/0`. Anything else raises `ArgumentError` before any request.

- [ ] **Step 1: Write the failing tests:** `"save_image writes a named copy"` (into the render folder, then `read_file` by name gets the bytes; `FakeLastSaveImage` shows the args); `"save_image takes a TIFF compression atom"` (`compression: :lzw` sends 16384); `"save_image checks its arguments before any request"` (`"gif"`, a non-binary path, `compression: :lzw` with `"png"`, `compression: "high"`).
- [ ] **Step 2: Run** `mix test test/ex_poser/render_test.exs`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the checks. Expected: all pass.
- [ ] **Step 5: Commit** with `jj commit -m "Render: save_image, Poser's SaveImage" lib/ex_poser/render.ex test/ex_poser/render_test.exs`.

### Task 6: Live tests (the user redeploys and runs them)

**Files:** Create `test/live/live_rendering_test.exs` (`@moduletag :poser`) and `plans/phase3c3-findings.md`.

- [ ] **Step 1: Write the tests** (output size set to 320×240 and restored in an `after`): `render` returns a file that `files` lists with the same size, and `read_file` returns that many bytes; `save_image("png", <render folder>\\ex_poser_live.png)` then `read_file` starts with the PNG signature; `read_file("..\\x")` is a `PermissionError`; `render` on SuperFly as well, with the renderer restored. `RenderToQueue` and `RenderInBackground` are not probed here; they stay on the probe list.
- [ ] **Step 2: Give the user one command at a time:** first `scripts/deploy_addon.sh` (then restart Poser), then `mix test --only poser test/live/live_rendering_test.exs`. Record results in `plans/phase3c3-findings.md`. If a test fails, record it and stop for the user.
- [ ] **Step 3: Commit** with `jj commit -m "Live tests for rendering; 3c-3 findings" test/live/live_rendering_test.exs plans/phase3c3-findings.md`.

### Task 7: Docs (two PRs)

- **7a:** a "Rendering" section in `guides/rendering.md` (render and its result, `files` and `read_file`, `save_image` for named copies with transparency, keeping a pipeline sequential and not changing the scene during a render, the redeploy error), with the live findings. Commit: `jj commit -m "Rendering guide: rendering and render files" guides/rendering.md`.
- **7b:** a concepts row (render output → `ExPoser.Render.render/1`, files in Poser's render folder) and a cheatsheet section "Render and fetch the image" (Idiomatic `Render.render!()` then `Render.read_file!(name)` next to `ExPoser.Api.SceneType.render`). Commit: `jj commit -m "Rendering in concepts and cheatsheet" guides/concepts.md guides/idiomatic-api.cheatmd`.
- [ ] For each one: check every example against the code, run `mix docs` (no warnings) and `mix test`, then commit.
