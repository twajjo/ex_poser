# Visibility: live findings (2026-12-04)

Run: `mix test --only poser test/live/live_visibility_test.exs`, 1 passed in 0.9 s, on the scene's first figure (`Figure 1`) and its hip.

## What Poser returns

- Every getter answers an integer, `1` or `0`: the figure's `Visible` and the actor's `Visible`, `VisibleInCamera`, `VisibleInIDL`, `VisibleInReflections` and `VisibleInRender`. None answered a Python bool.
- Setting each flag with `0` reads back `0`, and `1` reads back `1`. ExPoser's 1/0 encoding and its truthiness decoding both hold.
- The fake Poser's `VisibleInIDL` returns `True`, which real Poser doesn't. It stays, as a test that the decoder also takes bools.

## Hiding a figure doesn't touch its parts' flags

With `Figure.SetVisible(0)`, the figure reads `0` but the hip's own `Visible()` still reads `1`, before and after the figure is shown again. The figure flag and each actor's flag are separate: hiding a figure doesn't change the flags on its body parts, and showing it doesn't reset them.

## On screen

The live test hid the figure for only milliseconds, and the user saw nothing change. A throwaway probe (hide, wait 15 s, `Scene.DrawAll()`, wait 15 s, show) settled it: the whole figure, hip included, disappeared from the viewport as soon as `SetVisible(0)` ran, with no redraw, stayed hidden through both waits (about 30 s, before and after `DrawAll()`), and came back when it was shown. So a hidden figure hides its parts on screen even though their own `Visible()` still reads `1`, and no `DrawAll()` is needed. Whether a render honours the flags wasn't checked.

## Other

- The hip's internal name in this scene is `hip:1` (the figure is `Figure 1`); `Figure.actor(fig, "hip")` found it by display name.
- Everything was put back, and the final asserts matched the values found at the start.
