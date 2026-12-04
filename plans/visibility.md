# Visibility Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Read and set the actor visibility flags through `ExPoser.Actor` and a figure's visibility through `ExPoser.Figure`, as atom-key properties with true/false values.

**Architecture:** The convention `ExPoser.Light` already uses: a string key is a dial, an atom key is a property backed by a `{getter, setter}` pair of PoserPython method names, run with `ExPoser.Batch.call/5` on the struct. No bridge changes. The Fake Poser gains the calls so the standalone bridge can test them; a live test at the end answers the design's open questions.

**Tech Stack:** Elixir 1.18+, ExUnit with `PoserTest.ClientCase` (standalone bridge on the Fake Poser), Python 3 `unittest`, jj.

**Spec:** `plans/visibility-design.md`

## Global Constraints

- Actor property table, in `lib/ex_poser/actor.ex` as `@props` (no separate module; `actor.ex` is 355 lines):
  `visible: {"Visible", "SetVisible"}`, `visible_in_render: {"VisibleInRender", "SetVisibleInRender"}`, `visible_in_camera: {"VisibleInCamera", "SetVisibleInCamera"}`, `visible_in_reflections: {"VisibleInReflections", "SetVisibleInReflections"}`, `visible_in_idl: {"VisibleInIDL", "SetVisibleInIDL"}`.
- Figure property table, in `lib/ex_poser/figure.ex` as `@props`: `visible: {"Visible", "SetVisible"}`.
- Values: Elixir sends `1` for `true` and `0` for `false`. A result of `1` or `true` reads as `true`; `0` or `false` as `false`. This works whichever Poser returns, so the probe questions don't block the code.
- An unknown atom key raises `ArgumentError, "unknown actor property :foo"` (`"unknown figure property :foo"` for figures); a non-boolean value for a property raises `ArgumentError, "visible must be true or false, got \"yes\""` (key name, then the inspected value). Both before any request, also inside a map.
- String keys on `Actor` keep today's behaviour exactly (dials, numbers, keyed at the current frame). A map passed to `Actor.set` may mix dials and properties; all of it goes in one request, in the map's order.
- Every public function returns `{:ok, _} | {:error, %ExPoser.Error{}}` and has a `!` form (via `Ref.unwrap!/1`). Options: `:server`, `:timeout`, checked with `Keyword.validate!`.
- No policy: no show/hide helpers, nothing that hides "everything but X", no keys on `%Light{}`/`%Camera{}` (design non-goals).
- Module layout (the user's rule): attributes, aliases and types first; every `def` A–Z by name then arity; every `defp` A–Z. Tests A–Z (ignoring case), helpers at the bottom. An anonymous function bound to a variable spans several lines.
- Every live test module carries `@moduletag :poser`.
- Checks for each task: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo --strict` on the changed files, `mix test` with no warnings, `cd python && python3 -m unittest discover tests`; `mix docs` with no warnings when docs change.
- Commits: `jj commit -m "<message>" <files>`, no Claude credit. The working copy holds unrelated `plans/` and `.expert/` files, which stay out of every commit. Each task is one bookmark and one PR to `main`, opened after the PR before it has merged and the user says OK.

## Review Focus

1. **A mixed map is one request:** `Actor.set(a, %{"xtran" => 1.0, visible: false})` sets both with `Client.request_count/1` up by exactly 1. Test in Task 2.
2. **A bad entry anywhere in a map sends nothing:** `%{"xtran" => 1.0, visible: "no"}` raises and the request count doesn't move. Test in Task 2.
3. **Dial behaviour is unchanged:** existing `actor_test.exs` tests pass untouched. Checked in Task 2.
4. **Props on a scene-level actor (prop, light, camera) work, not only body parts:** test with `@ball` in Task 2.
5. **Python bools from Poser:** a fake returning `True`/`False` still reads as `true`/`false`. Test in Task 2 by having the fake store Python bools for one flag (see Task 1).

---

### Task 0: Design and plan (docs PR)

- [ ] Commit `plans/visibility-design.md` and `plans/visibility.md`: `jj commit -m "Visibility: design and plan" plans/visibility-design.md plans/visibility.md`, bookmark `vis-0-spec-plan`. Push and PR after the user's OK.

### Task 1: Fake Poser visibility

**Files:**
- Modify: `python/fake_poser.py` (`ActorType`, around line 127; `FigureType`, around line 344)
- Test: `python/tests/test_fake_poser.py`

**Interfaces:**
- Produces: on `ActorType`, `Visible()`/`SetVisible(v)`, `VisibleInRender()`/`SetVisibleInRender(v)`, `VisibleInCamera()`/`SetVisibleInCamera(v)`, `VisibleInReflections()`/`SetVisibleInReflections(v)`, `VisibleInIDL()/SetVisibleInIDL(v)`; on `FigureType`, `Visible()`/`SetVisible(v)`. Each getter returns what was last set; defaults: `1` for all, except `VisibleInIDL`, which defaults to `True` and stores what it is given unchanged (Review Focus 5).

- [ ] **Step 1: Failing tests** in `test_fake_poser.py`: `test_actor_visibility_flags_default_on` (each of the five getters on a new `ActorType("Ball")` is truthy; `VisibleInIDL()` is `True`), `test_actor_visibility_flags_round_trip` (set each to `0`, read `0`; set back to `1`, read `1`), `test_figure_visible_round_trip` (default `1`, set `0`, read `0`).
- [ ] **Step 2:** `cd python && python3 -m unittest tests.test_fake_poser -v` fails with `AttributeError`.
- [ ] **Step 3:** Implement. The existing unused `self.visible = True` on `ActorType` becomes the backing store for `Visible` (check with `grep -rn "\.visible\b" python` first that nothing else reads it), or is replaced by a `self._vis` dict; either is fine.
- [ ] **Step 4:** Python suite and `mix test` green.
- [ ] **Step 5:** `jj commit -m "Fake Poser: actor and figure visibility" python/fake_poser.py python/tests/test_fake_poser.py`, bookmark `vis-1-fake`.

### Task 2: Actor properties

**Files:**
- Modify: `lib/ex_poser/actor.ex`
- Test: `test/ex_poser/actor_test.exs`

**Interfaces:**
- Consumes: Task 1's fake methods.
- Produces:
  - `@type prop :: :visible | :visible_in_render | :visible_in_camera | :visible_in_reflections | :visible_in_idl`
  - `get(t(), String.t() | prop(), keyword()) :: {:ok, value() | boolean()} | {:error, Error.t()}` (and `get!/3`)
  - `set/3`, `set/4`, `set!/3`, `set!/4` as today, also taking a `prop()` key with a boolean, and maps whose keys are `String.t() | prop()`.
  - `props() :: [prop()]`, sorted A–Z (public, documented, group "Values").

- [ ] **Step 1: Failing tests** (A–Z among the existing ones):
  - `"get reads a visibility property as a boolean"`: `Actor.get(@hip, :visible, server: c) == {:ok, true}`; `Actor.get(@ball, :visible_in_idl, server: c) == {:ok, true}` (the Python-bool default).
  - `"set writes a visibility property"`: `Actor.set(@ball, :visible_in_camera, false, server: c) == {:ok, :ok}`, then `get` gives `{:ok, false}`; `Actor.set!(@ball, :visible_in_camera, true, server: c) == :ok`, `get!` gives `true`.
  - `"set with a map mixes dials and properties in one request"`: count before/after with `Client.request_count/1` differs by 1; afterwards `get(@hip, "xtran")` is `{:ok, 1.0}` and `get(@hip, :visible)` is `{:ok, false}`.
  - `"bad property keys and values raise before any request"`: `get(@hip, :nope)`, `set(@hip, :nope, true)`, `set(@hip, :visible, "yes")`, `set(@hip, :visible, 1)`, `set(@hip, %{"xtran" => 1.0, visible: "no"})` each raise `ArgumentError` (messages per Global Constraints for `:nope` and `"yes"`); request count unchanged.
  - `"props lists the visibility keys"`: `Actor.props() == [:visible, :visible_in_camera, :visible_in_idl, :visible_in_reflections, :visible_in_render]`.
  - Every new test ends with `assert_no_handles(c)` where it makes requests.
- [ ] **Step 2:** `mix test test/ex_poser/actor_test.exs` fails (no clause / undefined `props/0`).
- [ ] **Step 3:** Implement. `get/3` gets a clause for an atom key: check it, `Batch.call(b, a, getter, [])`, decode. `set/3` and `set/4` get clauses for an atom key (no value guard, so a bad value reaches the check and raises `ArgumentError`, not `FunctionClauseError`). `set_all/3` checks every pair first, then builds one batch: a string key goes to `Batch.set/3` as today, an atom key to `Batch.call(b, a, setter, [1 | 0])`. Update `@spec`s and the moduledoc's "Common tasks" with one visibility line and a link to [Rendering](rendering.md) (the section lands in Task 5; the link target is the file, which exists).
- [ ] **Step 4:** All checks green; `actor.ex` stays under 500 lines.
- [ ] **Step 5:** `jj commit -m "Actor: visibility properties" lib/ex_poser/actor.ex test/ex_poser/actor_test.exs`, bookmark `vis-2-actor`.

### Task 3: Figure visibility

**Files:**
- Modify: `lib/ex_poser/figure.ex`
- Test: `test/ex_poser/figure_test.exs`

**Interfaces:**
- Produces: `@type prop :: :visible`; `get(t(), prop(), keyword()) :: {:ok, boolean()} | {:error, Error.t()}`, `get!/3`; `set(t(), prop(), boolean())`, `set(t(), %{prop() => boolean()}, keyword())`, `set(t(), prop(), boolean(), keyword())`, `set!/3`, `set!/4`, all `{:ok, :ok}`; `props() :: [prop()]` == `[:visible]`.

- [ ] **Step 1: Failing tests:** `"get reads visible as a boolean"` (`{:ok, true}` by default), `"set writes visible"` (set `false`, read `false`; `set!` back, `get!` `true`; the map form `set(f, %{visible: false}, server: c)`), `"bad keys and values raise before any request"` (`:nope` key, `"yes"` value; request count unchanged), `"props lists visible"`. A missing figure gives `{:error, %Error{kind: :not_found}}`.
- [ ] **Step 2:** `mix test test/ex_poser/figure_test.exs` fails.
- [ ] **Step 3:** Implement as in Task 2 (property keys only; no dials on a figure). The small encode/decode/check helpers are repeated privately rather than shared: they are a few lines each, and a shared module for two keys tables is not worth it.
- [ ] **Step 4:** All checks green.
- [ ] **Step 5:** `jj commit -m "Figure: visible property" lib/ex_poser/figure.ex test/ex_poser/figure_test.exs`, bookmark `vis-3-figure`.

### Task 4: Live test and findings

**Files:**
- Create: `test/live/live_visibility_test.exs` (`@moduletag :poser`), `plans/visibility-findings.md`

- [ ] **Step 1:** One test, `"actor and figure visibility round-trip on live Poser"`, on the scene's first figure and its `"hip"`: read all five actor props and the figure's `:visible`, print the raw results too (`Batch.call` the getters directly, so the findings can say whether Poser returns ints or bools); set each to `false`, read back `false`; hide the figure and print the hip's `:visible` (does hiding a figure hide its actors?); restore every original value in `on_exit`.
- [ ] **Step 2:** The user runs `mix test --only poser test/live/live_visibility_test.exs` with a figure loaded and pastes the output.
- [ ] **Step 3:** Write `plans/visibility-findings.md`: raw return types, the figure→actor answer, anything else seen. If Poser returns something the decoder doesn't handle, stop and bring it to the user.
- [ ] **Step 4:** `jj commit -m "Visibility: live test and findings" test/live/live_visibility_test.exs plans/visibility-findings.md`, bookmark `vis-4-live`.

### Task 5: Docs

**Files:**
- Modify: `guides/rendering.md` (new section "Show and hide for a shot"), `guides/concepts.md` (one row), `guides/idiomatic-api.cheatmd` (one entry), `lib/ex_poser/figure.ex` moduledoc ("Common tasks" line)

- [ ] **Step 1:** The guide section: the five actor flags and what each one does in a shot (from PoserPython's docs and Task 4's findings), the figure flag, the mixed-map example, and the finding on whether hiding a figure hides its parts. Say plainly that restoring is the caller's job.
- [ ] **Step 2:** `mix docs` with no warnings; `mix test` green (doctests).
- [ ] **Step 3:** `jj commit -m "Visibility docs: guide, concepts, cheatsheet" <files>`, bookmark `vis-5-docs`. This is the last task.
