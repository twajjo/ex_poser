# Phase 3c-5 findings: library content (live run)

Run on 2026-12-10, Poser 14, `mix test --only poser test/live/live_library_test.exs`: **2 of 2 passed** (28.2 s). The scene had V4 as its first figure, and the loads test ran first.

## Loads

| Call | Time |
|---|---|
| `Load.figure!` (Angelfish) | 1058 ms |
| `Load.prop!` (Pyramid) | 449 ms |
| `Load.hair!` (Female Skull Cap, on V4) | 1612 ms |
| `Load.pose!` (Hero Action 09, on V4) | 583 ms |
| `Load.light!` (Moonlight) | 288 ms |
| `Load.camera!` (Cam Scene 01) | 239 ms |
| `Load.material_set!` (Gold, on the hair's `SkinHead`) | 331 ms |
| `Load.hair!` (the same skull cap again, in the saves test) | 480 ms |

- The hair's parent was `Head`.
- Seen in Poser: the angelfish, pyramid and skull cap appeared, with the skull cap on V4's head. V4 took the pose, the lights and camera changed, and the skull cap turned gold.

## Saves

Files are `P:\ex_poser_probe\ex_poser_live_<kind>.<ext>`.

| Call | Time | File size |
|---|---|---|
| `Save.pose!` (V4, `.pz2`) | 1329 ms | 803 KB |
| `Save.light!` (`.lt2`) | 1100 ms | 16 KB |
| `Save.preview!` (`.png`) | 1108 ms | 10 KB |
| `Save.hair!` (`.hr2`) | 1175 ms | 134 KB |
| `Save.figure!` (V4, `.cr2`) | 13914 ms | 191 MB |
| `Save.material_collection!` (the hair, one material flagged, `.mc6`) | 1340 ms | 10 KB |

- Every save wrote its file, and every save but the preview also wrote a `.png` thumbnail beside it. The preview's `.png` is the file itself.
- The test checks that the files exist. It doesn't load them back.

## Both

- No dialogs appeared, and nothing else looked wrong.
- No handles were left over after either test.

**Doc follow-up (Task 9a):** the library guide's timeouts section should use the V4 save as its example of a slow call (14 s for a 191 MB file).
