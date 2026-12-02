# Phase 3c-3 findings: rendering (live run)

## Run 1 (2026-12-01)

The add-on was redeployed with `scripts/deploy_addon.sh` and Poser restarted with a scene loaded. Then `mix test --only poser test/live/live_rendering_test.exs`: 4 of 4 passed in 120.8 s.

- **Path outside the folder:** `read_file("..\\x")` was refused with `%Error{kind: :python, class: "PermissionError"}`. The bridge's path check works on Windows paths.
- **FireFly, 320×240:** `render` returned `%{name: "2026-12-01_20h02m38s.exr", size: 64429, path: "F:\\ProgramData\\Poser14\\RenderCache\\2026-12-01_20h02m38s.exr"}`. `files` listed it with the same size, and `read_file` by name returned 64429 bytes starting with the EXR signature.
- **SuperFly, 320×240:** `render` returned `2026-12-01_20h03m34s.exr`, 3085499 bytes. `read_file` by full path and by name in 1 MiB chunks (four requests) returned the same bytes, with the EXR signature. The SuperFly test took most of the run time.
- **`save_image`:** `save_image("png", "F:\\ProgramData\\Poser14\\RenderCache\\ex_poser_live.png")` after a FireFly render, then `read_file("ex_poser_live.png")`: 17185 bytes with the PNG signature. The size matches the probe's 320×240 RGBA PNG (17188 bytes).
- **Separators:** the path `render` builds uses the folder's own `\` separator, and `read_file` accepts it.
- **Left in the render folder:** three EXRs per run (two FireFly, one SuperFly) and `ex_poser_live.png`, which is overwritten each run.

Still on the probe list (not run here): what `RenderToQueue` and `RenderInBackground` do.
