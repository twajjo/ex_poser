# Phase 3c-3: Rendering (design)

## Intent

The user wants to mass-produce still images for visual novels and comics: series of stills that follow a subject, different viewpoints, close-ups on hands and faces, and film-style coverage of each actor. The application will own that pipeline: shot lists, naming, mass runs, the Postgres catalogue, and conversion of Poser's EXR output with the user's third-party converter. The library's job in 3c-3 is the render step the pipeline is built from: render, wait, say exactly which file the render produced, and make that file retrievable. The library is not concerned with what the image is for.

3c-3 is the third of seven 3c parts: 3c-1 render settings (done), 3c-2 renderer options (done), **3c-3 rendering**, 3c-4 documents, 3c-5 library content, 3c-6 import and export, and 3c-7 MovieMaker. A small visibility phase (show and hide actors and figures) follows 3c-3, by the user's choice.

## What the probes found

From `plans/phase3c3-probes.md` (live run, 2026-11-30):

- Poser writes one EXR per render into its render folder, the folder set in Edit > Preferences > General. `RenderCacheLocation()` returns it (here `F:\ProgramData\Poser14\RenderCache`). Files are named by the local time the render started (`2026-11-30_20h25m30s.exr`), and Poser keeps every one (full-size renders are 19–33 MB).
- `Render()` returns only when the render is finished (56 s for the probe), and returns `0`.
- One render adds exactly one file to the folder and changes nothing else.
- Requests are still answered during a render, but slowly (up to 14 s each).
- `SaveImage(format, path, compression)` writes the last render, at the render size, with alpha for PNG, under the name given.
- SuperFly behaves the same (second run, asked for by the builder check): `Render()` waits and returns `0`, one new EXR in the same folder with the same naming (larger: 3 MB at 320×240). The bridge's network thread answered pings in 0–2 ms throughout, so a render doesn't put the client's heartbeat at risk.

## Goals

- `ExPoser.Render.render/1`: render, wait, and return the file the render added to the render folder.
- `ExPoser.Render.save_image/3`: Poser's `SaveImage`, for named bmp/jpg/pct/png/tif copies of the last render.
- `ExPoser.Render.cache_location/1`: the render folder.
- `ExPoser.Render.files/1`: the files in the render folder (name, size, time), so the application can find a render's file after a dropped connection.
- `ExPoser.Render.read_file/2`: the bytes of a file in the render folder, so the file is retrievable when Elixir does not share a disk with Poser.

## Non-goals

- The pipeline: shot lists, naming, ordering, mass runs (the application).
- Converting EXR, or any image processing (the application, with the user's converter).
- Deleting or pruning old renders in the render folder (the application's policy).
- `RenderToQueue` and `RenderInBackground`: not probed, and the pipeline doesn't need them yet. They go on the probe list.
- Reading files outside the render folder.
- Movies and image sequences (3c-7 MovieMaker).

## Anti-goals

- No invented policy (the user's rule: mimic the Python API). `render` doesn't rename, move, convert or delete files.
- The bridge must not become a general file server: reads are limited to the render folder Poser reports.
- No handle kept or returned, as in 3c-1 and 3c-2.

## Approaches

- **A. `Render()`, then find the EXR Poser wrote (chosen by the user).** List the render folder, render, list it again; the new file is the result. Keeps full-quality EXR with alpha, matches how the user works, and one render at a time means each call knows its file. Poser picks the names, so the application labels them.
- **B. `RenderToQueue(path, …)`.** Named files, but no EXR in the documented formats, it likely returns before the render ends (so the library would have to watch for the file), and it needs the Queue Manager. Dropped for now.
- **C. `Render()` then `SaveImage`.** Named files with alpha, but limited formats. Kept as a plain wrapper (`save_image/3`) the application can use where it fits, not as the core.

## Design

### Bridge: two new read-only operations

The bridge today only calls Poser's API. Two new operations, both on Poser's main thread (they call `RenderCacheLocation()` to check the path), both refusing any path outside the render folder:

- **List the render folder:** returns each regular file's name, size and modification time.
- **Read part of a file:** given a file name in the render folder, an offset and a length, returns those bytes (as `{:bytes, bin}`) and the file's total size. Chunked, so a 33 MB EXR is read in several requests of a few MB each and no frame comes near the 64 MB limit.

The path check resolves the real path of both the folder and the file (so `..`, links and other drives are refused) before opening anything. A refused path is an `{:error, %ExPoser.Error{}}` with a clear kind.

The protocol version stays 1: the operations are additive. A client talking to an older bridge gets an error from the bridge for the unknown operation, which the library reports as "bridge too old: redeploy the add-on".

The Fake Poser gets a render folder (a temporary directory) and a `Render()` that writes a small EXR-named file into it, so the standalone tests cover the whole path.

### `ExPoser.Render.render(opts)`

1. List the render folder.
2. Call the scene's `Render()` with a long timeout: default 30 minutes, overridable with `:timeout` (`:infinity` allowed).
3. List the render folder again.
4. Return `{:ok, %{path: windows_path, name: name, size: bytes}}` for the one file that is new (or changed).

If no file is new, or more than one is, `render` returns an error that says so and lists what it saw. It does not guess. Options: `:server`, `:timeout`.

If the connection drops during a render (unlikely: the probes show the heartbeat unaffected by rendering, but networks fail), `render` returns that error; Poser keeps rendering and the file still lands in the render folder. The library does not try to recover it: the application can find it with `files/1`. (Call made in the design, after the builder check.)

### `ExPoser.Render.save_image(format, path, opts)`

A thin wrapper on `SaveImage(format, path, compression)`. `format` is one of `"bmp"`, `"jpg"`, `"pct"`, `"png"`, `"tif"`, and `:compression` is an option (default 0; jpg quality 10–100; for tif one of the `kTIFF_*` constants by atom). Returns `{:ok, :ok}`. The path is on Poser's machine. To fetch the copy with `read_file`, save it into the render folder.

### `ExPoser.Render.cache_location(opts)`, `files(opts)` and `read_file(name, opts)`

- `cache_location` returns `{:ok, windows_path}` from `RenderCacheLocation()`.
- `files` returns `{:ok, [%{name: name, size: bytes, mtime: time}]}` for the render folder, from the bridge's list operation.
- `read_file(name_or_path, opts)` returns `{:ok, binary}` with the whole file, read in chunks. It takes a file name from `render`'s result (or a full path inside the render folder). Option `:chunk` sets the chunk size.

Each public function has a `!` variant, as elsewhere.

### Long renders

Requests interleave with a render, slowly. The docs say: don't change the scene while `render` is running, and expect other calls to wait up to many seconds meanwhile. The library doesn't block them; keeping a pipeline sequential is the application's job.

### Live tests and probes

The user runs them, after redeploying the add-on: one small render returns exactly one new EXR whose bytes `read_file` fetches with the size `render` reported; `save_image` into the render folder, then `read_file`; a path outside the folder is refused. Probe: what `RenderToQueue` and `RenderInBackground` do.

### Docs

A "Rendering" section in `guides/rendering.md` (render, the result, fetching files, `save_image`, long renders), a concepts row, and a cheatsheet entry.

## PRs (in order, each small)

0. This design, the plan and the probe results.
1. Bridge: the list and read operations, with Python tests (path checks first).
2. Fake Poser: render folder and `Render()`.
3. Elixir: `cache_location`, `files` and `read_file`.
4. Elixir: `render`.
5. Elixir: `save_image`.
6. Live tests and findings (the user redeploys and runs them).
7. Docs, split in two if that keeps each small.

## Left to the builder

- The wire names of the two bridge operations, and the shape of their replies.
- The default chunk size (a few MB).
- Exact error kinds and messages, within "say what happened".
- Whether `render`'s file comparison uses names alone or names with size and time.
- Whether `render.ex` stays one module or the file functions move to a small module of their own, if it nears 500 lines.
