# Visibility: show and hide actors and figures (design)

Short design, approved by the user on 2026-12-04. A small phase between 3c-4 (documents) and 3c-5 (library content), by the user's choice.

## Why

The render pipeline the library exists for (mass-produced stills for visual novels and comics, see the 3c-3 design) shows and hides things between shots: hide the other characters for a close-up, keep an off-screen character's shadow, hide a prop. PoserPython has the calls and the generated `ExPoser.Api` wraps them, but the idiomatic layer doesn't reach them yet.

## Goals

- Read and set the five actor visibility flags through `ExPoser.Actor`: `Visible`, `VisibleInRender`, `VisibleInCamera`, `VisibleInReflections`, `VisibleInIDL`.
- Read and set a figure's `Visible` through `ExPoser.Figure`.
- True/false in Elixir, whatever Poser returns.

## Non-goals and anti-goals

- No policy: no "hide everything but X", no shot setups, no restore stacks. That belongs to the application ([[mimic-python-api]]).
- No `show/hide` helper functions and no separate visibility module: a second way of doing what atom-key properties already do.
- `%Light{}` and `%Camera{}` get no visibility keys in this phase (they are actors; `Actor` reaches them).

## Approaches

- **A. Atom-key properties on `Actor` and `Figure` (chosen).** The convention `Light` already uses: a string key is a dial, an atom key is a property. Consistent with the rest of the library.
- B. `show/1`, `hide/1`, `visible?/1` functions. Reads well, but it is a second convention, and five flags would need fifteen functions.
- C. An `ExPoser.Visibility` module. Same objection as B, and the calls live away from the structs they act on.

## Design

- `ExPoser.Actor.get(a, key)` and `set(a, key, value)` / `set(a, map)` accept atom keys `:visible`, `:visible_in_render`, `:visible_in_camera`, `:visible_in_reflections`, `:visible_in_idl`, with boolean values. String keys stay dial internal names, as today. A map passed to `set` may mix both. `Actor.props/0` lists the atom keys.
- `ExPoser.Figure.get(f, :visible)` and `Figure.set(f, :visible, bool)` (and the map form), with `Figure.props/0`.
- A bad key or a non-boolean value raises `ArgumentError` before any request, like the rest of the idiomatic layer.
- Fake Poser models the flags (default visible) so the tests run without Poser.

## Open, for the live probe first

- What `Visible()` and friends return: `0`/`1` or a Python bool (SuperFly's flags came back as ints in 3c-2).
- Whether `Figure.SetVisible(0)` also changes its actors' `Visible()`.
- Whether the flags survive in a batch with other ops (expected yes).

## Left to the builder

- Where the property table lives (a small `Actor.Props` like `Light.Props`, or in `Actor` itself; `actor.ex` is 355 lines).
- The PR split; expected: probe + fake Poser, Actor, Figure, docs (guide section, concepts, cheatsheet).
