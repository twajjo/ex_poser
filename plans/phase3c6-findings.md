# Phase 3c-6 findings: import and export (live run)

Run on 2026-12-14, Poser 14, `mix test --only poser test/live/live_imexport_test.exs`: **3 of 3 passed** (8.0 s).

The first attempt failed 0 of 3 with `:econnrefused`. Poser had been started before WSL, so the add-on found no `vEthernet (WSL)` adapter and listened on loopback only. After a Poser restart it passed. Start WSL before Poser.

## Export and import

| Call | Time |
|---|---|
| `ImExporter.export("obj", ...)` (whole scene) | 5067 ms |
| `ImExporter.import("obj", ..., options: %{1 => 1})` (Place on floor) | 2223 ms |

- The export wrote `P:\ex_poser_probe\ex_poser_live_imexport.obj` (11.3 MB), with a `.mtl` (3.7 KB) beside it.
- The import returned `{:ok, %Actor{}}` for a prop named `ex_poser_live_imexport`, the file's base name.
- Seen in Poser: no dialogs appeared. The imported prop landed on the floor and centred.

## OBJ options

The default import options and their names:

| Key | Default | Name |
|---|---|---|
| 0 | 1 | Centered |
| 1 | 0 | Place on floor |
| 2 | 100.0 | BVH Export/Import Options |
| 3 | 1 | Scale the motion capture data automatically? |
| 4 | 0.0 | OffsetX |
| 5 | 0.0 | OffsetY |
| 6 | 0.0 | OffsetZ |
| 7 | 0 | Weld identical vertices |
| 8 | 1 | Make polygon normals consistent |
| 9 | 0 | Flip normals |
| 10 | 0 | Flip U Texture Coordinates |
| 11 | 0 | Flip V Texture Coordinates |

The names of keys 2 and 3 belong to BVH, but Poser reports them for OBJ. Key 2's value (100.0) looks like a percent scale.

The default export options and their names:

| Key | Default | Name |
|---|---|---|
| 17 | 0 | Multi frame export |
| 18 | 0 | First frame |
| 19 | 29 | Last frame |
| 21 | 100.0 | Percent scale |
| 23 | 0 | Include figure names in polygon groups |
| 24 | 1 | Include body names in polygon groups |
| 25 | 0 | Include existing groups in polygon groups |
| 26 | 1 | Weld body part seams |
| 27 | 0 | As Morph Target (no world transformations) |
| 28 | 0 | Use exact internal names except spaces |

The export keys are not numbered from 0, and 20 and 22 are missing.

## Errors

An unknown suffix (`"zzz"`) returns `{:error, %Error{kind: :python}}` from both `import_options/2` and `export/3`.

## All tests

No handles were left over after any test.
