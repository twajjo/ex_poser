# Phase 3c-4 findings: documents (live run)

Run on 2026-12-03, Poser 14, `mix test --only poser test/live/live_documents_test.exs`: **1 of 1 passed** (6.4 s).

File: `C:\Users\Jeff\AppData\Local\Temp\Poser\14\ex_poser_live_doc.pz3` (Poser's `TempLocation()`).

| Call | Time |
|---|---|
| `new!` (first) | 1763 ms |
| `save!(file)` | 1115 ms |
| `path!` | 53 ms |
| `open!(file, discard: true)` after adding a light | 891 ms |
| `revert!` after adding a light | 823 ms |
| `close!(discard: true)` | 54 ms |
| `new!` (after close) | 837 ms |

- `open(path, discard: true)` showed no dialog with unsaved changes, and the added light was gone.
- `revert` dropped the added light. `path` was the file after `open`.
- **New: after `close(discard: true)` there is no usable scene.** `path/1` then gives `{:error, %ExPoser.Error{kind: :python, class: "error", message: "Invalid Scene object"}}` (from `Scene()` in the batch, `details.index` 0). `new/1` brings a scene back. The design expected this only for a plain `CloseDocument()` after the dialog; it holds for `CloseDocument(1)` too. The Fake Poser replaces the scene with a fresh one instead (the spec's controller's call).
- **Doc follow-up:** `close/1`'s doc and the guide should say that after `close` there is no scene until `new/1` or `open/2`; scene calls give `"Invalid Scene object"`.
