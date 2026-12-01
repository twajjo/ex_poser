# Phase 3c-3 probes: rendering (live, before the design)

## Run (2026-11-30)

`mix test --only probe_render test/live/probe_render_test.exs` (FireFly, output 320×240 for the probe, restored to 640×480 after).

An earlier run happened by mistake: the probe was tagged only `:probe_render`, so a compile check ran it against live Poser. It did one 320×240 render and one `SaveImage`; its output was not captured. The probe is now also tagged `:poser`.

### Probe 1: the render folder

- `RenderCacheLocation()` returned `"F:\\ProgramData\\Poser14\\RenderCache"`: the folder set in Edit > Preferences > General. It is not on `C:`, so nothing can assume the Windows user folder.
- The folder holds only `.exr` files (95 after the run), named by the local time the render started: `2026-11-30_20h25m30s.exr`. Poser keeps every render; older full-size renders are 19–33 MB.

### Probe 2: `Render()`

- `Render()` returned `0` (an integer, though the docs say `NoneType`) after 56 385 ms, and only once the render was finished: the new file's write time is the end of the render.

### Probe 3: other requests during a render

- `Scene.frame` sent every 0.5 s during the render was answered every time, but with latencies from 61 ms up to 13 752 ms (the first, likely texture loading; others 2–8 s). So requests interleave with a render, slowly.
- Consequence: the application can change the scene while a render is running. Not doing that is the application's job.

### Probe 4: what one render writes

- Exactly one new file per render: `2026-11-30_20h25m30s.exr` (64 419 bytes at 320×240), and nothing else changed.

### Probe 5: `SaveImage("png", path, 0)`

- Returned `None`. It wrote a 320×240 RGBA PNG (8-bit, with alpha): the last render at the render size, not the preview window. So `SaveImage` writes the render under a name the application chooses, with transparency, in bmp/jpg/pct/png/tif.

### Bridge limits that bear on fetching files

- The transport's frame limit is 64 MB (`lib/ex_poser/transport/tcp.ex`). Full-size EXRs are up to ~33 MB, so a read can fit in one frame, but chunked reads keep frames and memory small.

## SuperFly run (2026-11-30)

`mix test --only probe_render_superfly test/live/probe_render_test.exs` (SuperFly, 320×240, renderer and size restored after). Asked for by the design's builder check.

- Probe 6: `Render()` with SuperFly returned `0` after 6 066 ms, once the render was finished, as FireFly's did.
- Probe 7: `Client.ping`, answered on the bridge's network thread like the heartbeat, replied in 0–2 ms throughout the render. The render doesn't hold the network thread, so the client's 15 s heartbeat is not at risk from a render (the slow replies seen in probe 3 were main-thread requests, which the heartbeat doesn't use).
- Probe 8: exactly one new file, `2026-11-30_20h37m22s.exr`, 3 085 499 bytes at 320×240: much larger than FireFly's 64 KB at the same size, so SuperFly's EXR likely carries more data (more channels or layers, or full float). Same folder, same naming.

So approach A (list, render, list, one new file) holds for both renderers.
