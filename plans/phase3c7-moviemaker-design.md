# Phase 3c-7: MovieMaker (design)

Status: approved by the user, 2026-12-15. Probe results: `plans/phase3c7-probes.md`. Ledger: `.superpowers/sdd/phase3c7-moviemaker/progress.md`.

## Intent

A thin `ExPoser.MovieMaker`: the movie settings, and `render_images`, which writes a frame range as numbered stills. The main use is stills for the pipeline. Naming, folders and settings policy stay in the application.

## Decisions (user, 2026-12-15)

- **No `make_movie`.** Every scripted route tried ended in Poser's "That does not appear to be a valid movie frame" dialog with no movie, though the GUI's Encode Existing Images button made one. `ExPoser.Api.MovieMakerType.make_movie` stays.

## The API

No struct and no handle, like `ExPoser.Render`. It adds a `:movie_maker` ref (`Scene.MovieMaker()`) beside `:firefly`, and uses `ExPoser.Settings` for the settings.

Functions: `get`, `set`, `settings`, `props`, `output_formats/1`, `render_images/2`, with bang forms as in `ExPoser.Render`.

| Key | Kind | Notes |
|---|---|---|
| `:antialias` | int | |
| `:auto_delete_frames`, `:auto_make_movie`, `:auto_open_folder`, `:auto_play_movie` | int | 0 or 1, as Poser reads them |
| `:frame_options` | pair | `{rate, increment}` |
| `:motion_blur` | new kind | `{on, amount}`, integer and number. Setting `{0, amount}` doesn't change the amount |
| `:movie_format` | int | index into `output_formats/1` |
| `:movie_renderer` | int | the codes' meanings are unknown |
| `:output_start_frame`, `:output_end_frame` | int | from 0; one less than the GUI's number |
| `:output_res_scale` | float, set-only | Poser has no getter; not probed |

Left out: `OutputRes` (it follows the scene's size, so use `ExPoser.Render`) and `SetOutputRes` (deprecated; it had no visible effect).

`render_images(path, opts)` calls `RenderImages(path[, compression])`:
- Options: `:compression` (integer, for jpg), `:server`, `:timeout` (default 30 minutes, as `Render.render/1`).
- Returns `{:ok, :ok}`. Poser's return value isn't passed on: it was 1 even when the movie step failed.
- It doesn't list the files it wrote: they are on Poser's machine, outside the render folder.
- It changes no settings itself, including auto make movie.

## Docs must say

- Turn `:auto_make_movie` off before an unattended `render_images`. With it on, a modal dialog held the call until someone pressed OK. It was on in the probed scene from the start.
- `..._0000.png` gives files `_0001`, `_0002`, …: the GUI's numbering.
- Movies: use the GUI's Encode Existing Images, or an outside tool such as ffmpeg.
- The current frame may move (seen once).

## Closed point: the sideways stills

The stills are correct. The scene's current camera is the Aux camera, which the user has rotated +90 degrees on Z, so a standing figure fills the landscape frame, and turns the image afterwards (user, 2026-12-15).

Decision (user, 2026-12-15): rendering stills and making a movie are always separate steps, never one step in the API, so that any image transformation can go in between. ExPoser doesn't rotate stills or report the camera's roll. The guide tells the reader to inspect the camera over the whole range first, since it may be rolled or move, and shows how to rotate the stills with ffmpeg.

A recipe that set the camera's roll to 0 was tried (probe 6) and rejected: it lost the framing the camera was rolled for, and the figure was clipped.

## PR order

1. The `:movie_maker` ref, and Fake Poser's `MovieMaker()` with its settings.
2. `ExPoser.MovieMaker` settings and `output_formats`.
3. `render_images`.
4. Guide, cheatsheet and limitations.

Each has unit tests on Fake Poser. The live test covers settings round-trips, plus `render_images` with the auto flags off; it never calls `MakeMovie`.
