# Phase 3c-6 ImExporter probes

Probe file: `test/live/probe_imexport_test.exs` (not committed). Poser 14.

## Probe 0: OBJ options (reads only), 2026-12-11
- `Scene.ImExporter()` returns a handle of class `ImExporterType`.
- `ImportOptions("obj", None)` and `ExportOptions("obj", None)` both work with no plugin named (`nil` → None).
- Option dicts come back as maps with integer keys and int or float values. `*OptionString` decodes every key.
- The import and export key ranges are separate: import uses 0–11 and export uses 17–28 (20 and 22 are missing). So keys look like one global enum, not per-format numbering.
- OBJ import options include BVH-looking entries (2 "BVH Export/Import Options" = 100.0, 3 "Scale the motion capture data automatically?"). The dict seems to be a shared set of fields, not one trimmed to OBJ.
- Defaults: import 0 Centered = 1, 1 Place on floor = 0, 4–6 OffsetX/Y/Z = 0.0, 7 Weld = 0, 8 Consistent normals = 1, 9–11 flips = 0. Export 17 Multi frame = 0, 18/19 First/Last frame = 0/29, 21 Percent scale = 100.0, 23–28 group/weld/morph/name flags.
- Poser stayed quiet: no dialogs and no scene changes.

## Probe 1: export the scene to OBJ, default options, 2026-12-11
- `Export("obj", None, "P:\\ex_poser_probe\\probe_scene.obj")` returned `{:ok, nil}` (Python None) after 5359 ms. The call blocks until the file is written.
- It wrote `probe_scene.obj` (11,066 KB) and, without being asked, a `probe_scene.mtl` (4 KB) next to it, named after the .obj. No texture files were copied.
- Poser stayed quiet: no dialog or progress window, and no scene change.

## Probe 2: import probe 1's OBJ, default options, 2026-12-11
- `Import("obj", None, path)` returned `{:ok, nil}` (Python None) after 3625 ms, and it blocks.
- Exactly one new actor arrived, a prop named after the file (`probe_scene`). The whole scene, figure included, became one prop.
- The import selects it: `CurrentActor()` is the new prop, while `CurrentFigure()` stays the figure that was current (Victoria4). The user confirmed it shows as selected in Poser.
- Placement matches the defaults (0 Centered = 1, 1 Place on floor = 0): the prop's bounding-box centre sits at the origin in all three axes, so the duplicate figure's middle is at floor level.
- Poser stayed quiet: no dialog or progress window.

## Probe 3a: import an OBJ that doesn't exist, 2026-12-11
- Poser showed a modal dialog, "Error Importing Wavefront OBJ", with only an OK button. The call blocked until the user pressed OK.
- Then `Import` returned `{:error, %ExPoser.Error{kind: :python, class: "error", message: "Error importing file"}}` (a `poser.error`), 57402 ms after the call. That time was mostly the dialog waiting for the user.
- The connection survived: no drop or reconnect, unlike 3c-4's "Save scene?" dialog. No runtime search like 3c-5 probe 10 either; the dialog came at once.
- The scene didn't change: nothing was added and nothing moved.

## Probe 3b: export and import with an unknown suffix "zzz", 2026-12-11
- Both `Export("zzz", …)` and `Import("zzz", …)` returned `{:error, %ExPoser.Error{kind: :python, class: "error", message: "File suffix string is unrecognized"}}` at once (7 ms and 1 ms).
- Poser showed no dialog, the scene didn't change, and no `.zzz` file was written.

## Probe 4: import probe 1's OBJ with Place on floor (key 1) = 1, 2026-12-11
- The options were fetched with `ImportOptions`, key 1 was set to 1, and they were passed back as `options:` (an Elixir map with integer keys). `Import` returned `{:ok, nil}` after 1110 ms; one new prop, `probe_scene`, arrived.
- **The options map reaches Poser and is applied:** by the user's view, the copy now sits on the floor rather than straddling it (probe 2). The integer-keyed map needs no conversion.
- **The defaults changed between calls:** key 3 ("Scale the motion capture data automatically?") was 1 in probe 0 and 0 here. `ImportOptions` may return the last-used or current state rather than fixed defaults. Not checked.
- **The copy is smaller and offset:** by eye it is about 95% of the original's size. Scaled to 110% and dropped to the floor (Ctrl-D), it matched the original's size, but sat about 10 cm left and 10 cm nearer the camera. Possible causes, untested:
  - The offset fits Centered = 1 centring the whole exported scene's bounding box at the origin (not the figure's).
  - The size change could come from the export (key 21 Percent scale) or from the import's scaling (keys 2 and 3).
  These are engine behaviour, not wrapper concerns, so they go to the later black-box probes.
- No dialog.
