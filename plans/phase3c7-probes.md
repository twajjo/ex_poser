# Phase 3c-7 MovieMaker probes

Probe file: `test/live/probe_moviemaker_test.exs` (not committed). Poser 14.

## Probe 0: every getter (reads only), 2026-12-15

### Run 1: Poser hung (the single-figure V4 scene)
- The scene had finished loading and Poser responded to clicks before the run (user).
- The setup's `Scene.MovieMaker()` call, the only Poser call made, timed out at 120 s. No getter ran.
- Poser stayed "Not Responding" for over 25 minutes with one thread using a full CPU core, until the user killed it. The cause is not known.

### Run 2: passed in 0.5 s (after a Poser restart; single-figure V4 scene)
- Nothing apparent happened in Poser (user).
A control call, `Scene.Frame()`, now runs first and returned 0.

| Getter | Result |
|---|---|
| `OutputFormats` | 0 MP4 (H.264-AAC), 1 iPhone Movie (480x320), 2 iPhone 4 Movie (960x640), 3 iPhone 5 Movie (1136x640), 4 iPad Movie (1024x768), 5 iPad HD Movie (1280x1024), 6 Android Movie (480x360), 7 Android HD Movie (1280x1024), 8 AVI (MJPEG), 9 AVI (DV), 10 AVI (Uncompressed), 11 WMV/ASF (Medium Quality), 12 WMV/ASF (High Quality), 13 WMV/ASF (uncompressed) |
| `MovieFormat` | 0 |
| `MovieRenderer` | 0 |
| `OutputStartFrame`, `OutputEndFrame` | 0, 29 |
| `FrameOptions` | {30, 1} |
| `OutputRes` | {640, 480} |
| `Antialias` | 1 |
| `MotionBlur` | {0, 0.5} |
| `GetAutoDeleteFrames`, `GetAutoMakeMovie`, `GetAutoOpenFolder`, `GetAutoPlayMovie` | 1, 1, 0, 1 (integers, though documented as BoolType) |

The 2026-11-02 smoke run (`tmp/poser_smoke.json`) gave the same values, except `MovieFormat` was 1.

### Run 3: passed in 0.4 s (same scene, no apparent change in Poser)
- Every value was the same as in run 2.
- Runs 2 and 3 were consecutive in one Poser session (started 17:49:43) with the same scene loaded: the handle generation stayed at 3 and the ids ran on directly.
- Afterwards Poser's window title named run 1's scene, so that appears to be the V4 scene in all three runs.

### The run 1 hang: unexplained
- The scene doesn't explain it: the same one passed twice. A fresh Poser doesn't either: it had been up about 5 minutes in run 1 and 2 to 7 minutes in runs 2 and 3.
- One known difference: in run 1 `MovieMaker()` was the probe's first Poser call; in runs 2 and 3 `Scene.Frame()` ran first. Untested, and not shown to matter.

## Probe 1: each setter, read back, then restored, 2026-12-15
Passed in 0.6 s, same V4 scene. Nothing apparent changed in Poser (user). Every setter returned `{:ok, nil}`.

| Setting | Was | Set | Read back | After restore |
|---|---|---|---|---|
| `OutputStartFrame` | 0 | 5 | 5 | 0 |
| `OutputEndFrame` | 29 | 10 | 10 | 29 |
| `OutputRes` (setter deprecated) | {640, 480} | {320, 240} | **{640, 480}** | {640, 480} |
| `MovieFormat` | 0 | 8 | 8 | 0 |
| `MovieRenderer` | 0 | 1 | 1 | 0 |
| `Antialias` | 1 | 0 | 0 | 1 |
| `FrameOptions` | {30, 1} | {24, 2} | {24, 2} | {30, 1} |
| `MotionBlur` | {0, 0.5} | {1, 0.25} | {1, 0.25} | **{0, 0.25}** |
| `AutoDeleteFrames` | 1 | false | 0 | 1 |
| `AutoMakeMovie` | 1 | false | 0 | 1 |
| `AutoOpenFolder` | 0 | true | 1 | 0 |
| `AutoPlayMovie` | 1 | false | 0 | 1 |

- `SetOutputRes` returned without an error but the reading didn't change.
- `SetMotionBlur(0, 0.5)` turned blur off but left the amount at 0.25. The probe therefore left the amount at 0.25 (blur is off).
- The auto flags accept booleans (set) and integers (restore).
- The scene's render settings read the same before and after: engine superfly, output_res {640, 480}, output_range {0, 0}. The last is not MovieMaker's 0-29 range.
- `SetOutputResScale` not probed (no getter).

## Probe 2: RenderImages, frames 0 and 1, 2026-12-15
Same V4 scene. Auto delete frames, make movie and play movie were off.
- A dialog with a progress bar showed for no more than 2 seconds (user). The scene itself didn't change.
- The current frame moved: the marker was on frame 1 before and on frame 30 after (user, GUI numbering), although only API frames 0 and 1 were rendered. Cause not known.
- Setting the scene's `OutputRes` to {320, 240} made MovieMaker's `OutputRes` read {320, 240} too.
- `RenderImages("P:\\ex_poser_probe\\probe_movie_0000.png")` returned `{:ok, 1}` after 3312 ms. `MovieRenderer` was 0.
- It wrote two files, 1.4 s apart: `probe_movie_0001.png` and `probe_movie_0002.png`. There is no `_0000`: API frames 0 and 1 became 0001 and 0002 (the GUI's numbering).
- Both are 320x240 8-bit RGBA PNGs with a real alpha channel: transparent background (60577 of 76800 pixels fully transparent), opaque figure.
- The two files are byte-identical. No new file appeared in Poser's render folder.
- **The image is turned 90 degrees from Poser's view:** in both PNGs the figure lies on its side, head to the right, but in Poser it stood upright before and after the run (user). The PNG has no orientation tag, so the pixels themselves are sideways. Cause not known.
- Both files had been written by the time the call returned; no movie file appeared in the folder.

## Probe 3: MakeMovie from `probe_movie_0001.png`, no codec options, 2026-12-15
Format 0 (MP4), auto delete frames and auto play movie off, frames 0-29 in the settings, current frame 0.
- Poser showed a modal dialog with an OK button: "That does not appear to be a valid movie frame.  Did you render the frames first?" It appeared before the script failed; the user pressed OK after that.
- While it was up the client lost the connection: `MakeMovie` returned `{:error, kind: :disconnected, details: %{reason: :heartbeat_timeout}}` after 19980 ms. So the bridge's network thread got no time either (as with 3c-4's CloseDocument dialog; unlike 3c-6's import-error dialog).
- The restore calls then failed too, so **auto delete frames and auto play movie were left off** (both were 1).
- Why Poser rejected the frame is not known.
- Strings next to the dialog text in `Poser.exe` (read only): patterns `(.+)(_[0-9]+)\.(png|tif|bmp|tga|jpg|psd)$`, `%s_%04d.%s`, `Incompatible frame size, frame #%d, skipping`, and a file-chooser title "Choose any frame from the movie to make". Our path matches the pattern, so the file name itself looks acceptable. No Poser-shipped script calls `MakeMovie`.
- Untested idea: Poser may look for a frame by its 0-based number (`_0000`), which `RenderImages` never wrote.
- Both stills were still there afterwards. Their times are 18:10:13-14, before probe 3 ended (18:15:45) and with the same contents as probe 2's; probably a second run of probe 2 (to confirm).

## GUI control for probe 3: Encode Existing Images, 2026-12-15
- Animation > Make Movie > Encode Existing Images made a movie from the same two stills (user): `probe_movie.mp4`, 5288 bytes, next to them.
- The Image Path given in the instructions was the un-numbered `probe_movie.png`; probe 3 passed `probe_movie_0001.png`.
- So Poser can join existing stills, and probe 3's failure comes from how `MakeMovie` was called. Probe 4 tries the un-numbered name.

## Probe 4: MakeMovie with the un-numbered name `probe_encode.png`, 2026-12-15
Otherwise as probe 3; the stills were `probe_encode_0001.png` and `_0002.png`.
- The same "valid movie frame" dialog appeared; the user pressed OK before the connection was lost.
- `MakeMovie` then returned `{:ok, 0}` after 13336 ms: Poser reports this failure as 0, not as an exception.
- The un-numbered name is therefore not the answer. Probe 5 tries frames numbered from `_0000`.

## Probe 5: MakeMovie from frames numbered from `_0000`, 2026-12-15
Path `probe_zero_0000.png`, with `_0000` and `_0001` on disk; otherwise as probe 4.
- The same dialog appeared; after OK, `MakeMovie` returned `{:ok, 0}` (7642 ms). The numbering is not the cause.

## MakeMovie in Poser's own Python Shell (no bridge), 2026-12-15
`poser.Scene().MovieMaker().MakeMovie(r"P:\ex_poser_probe\probe_encode_0001.png")`
- The same dialog appeared; after OK it printed 0 (user). So the bridge is not the cause: Poser's Python `MakeMovie` refuses stills like those its own Encode Existing Images button accepted.
- Still untested: rendering and joining on the same MovieMaker object; `codecOptions`; `RenderImages` with auto make movie on.

## RenderImages then MakeMovie on one MovieMaker object (Python Shell), 2026-12-15
Auto make movie and auto delete frames off, frames 0-1, 640x480.
- `RenderImages` returned 1 and wrote `probe_same_0001.png` and `_0002.png`.
- `MakeMovie(...probe_same_0001.png)` showed the same dialog, yet returned **1** after OK. No movie file was written in the folder, and none was found in Poser's Documents, Temp or AppData folders.
- So `MakeMovie`'s return value can't be trusted: 0 in the earlier failures, 1 in this one. A possible reason (not tested) is that it is left over from `RenderImages`. Check for the file instead.
- Rendering on the same object first doesn't help.

## RenderImages with auto make movie on (Python Shell), 2026-12-15
Auto delete frames and auto play movie off, frames 0-1.
- Progress bar, then the same "valid movie frame" dialog; after OK, `RenderImages` returned 1.
- `probe_auto_0001.png` and `_0002.png` were written; no movie file.
- So in this setup no scripted route tried makes a movie (`MakeMovie` with three names, without the bridge, after rendering on the same object; auto make movie), while the GUI's Encode Existing Images did. The cause inside Poser is not known. `codecOptions` was not tested; its format is undocumented.
- **Matters for render_images:** auto make movie was on (1) in this scene from the start. With it on, `RenderImages` ends in a modal dialog that blocks the script until someone presses OK. With it off (probe 2) there was no such dialog.

## The sideways stills: explained, 2026-12-15
The scene's current camera is the Aux camera, rotated +90 degrees on Z by the user on purpose, to fit a standing figure's full height in a landscape frame. `RenderImages` output is correct.

## Probe 6: an upright still by setting the camera's roll to 0, 2026-12-15
Current camera: Aux, its `roll` dial (labelled zOrbit) at 90.0. Roll set to 0 at frame 0, size 240x320, one frame.
- The render worked and everything was restored, but most of the figure was out of frame. Rejected by the user: the roll is the intended framing.

## Rotating stills with ffmpeg (no Poser), 2026-12-15
On copies of two 640x480 stills, ffmpeg 6.1.1.
- `transpose=2` gave upright 480x640 PNGs with the whole figure in frame, alpha kept.
- Joined to an MP4 (libx264, yuv420p), the transparent background came out black.
