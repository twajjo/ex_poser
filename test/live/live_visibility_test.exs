defmodule ExPoser.LiveVisibilityTest do
  @moduledoc """
  Visibility against a real Poser with the add-on deployed. Excluded by
  default; run with `mix test --only poser test/live/live_visibility_test.exs`
  with a figure loaded that has a `hip`.

  It hides and shows the scene's first figure and that figure's hip, then
  puts back the values it found. It prints Poser's raw answers, for
  `plans/visibility-findings.md`.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Batch, Client, Figure, Scene}

  @moduletag :poser
  @moduletag timeout: 300_000

  @getters %{
    visible: "Visible",
    visible_in_camera: "VisibleInCamera",
    visible_in_idl: "VisibleInIDL",
    visible_in_reflections: "VisibleInReflections",
    visible_in_render: "VisibleInRender"
  }

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "actor and figure visibility round-trip on live Poser", %{c: c} do
    [fig | _] = Scene.figures!(server: c)
    hip = Figure.actor!(fig, "hip", server: c)
    IO.puts("figure: #{inspect(fig)}, actor: #{inspect(hip)}")

    actor_before = Map.new(Actor.props(), &{&1, Actor.get!(hip, &1, server: c)})
    fig_before = Figure.get!(fig, :visible, server: c)
    IO.puts("raw figure Visible: #{inspect(raw(fig, "Visible", c))}")

    for key <- Actor.props(),
        do: IO.puts("raw hip #{@getters[key]}: #{inspect(raw(hip, @getters[key], c))}")

    try do
      for key <- Actor.props() do
        assert Actor.set!(hip, key, false, server: c) == :ok
        assert Actor.get!(hip, key, server: c) == false
        IO.puts("raw hip #{@getters[key]} after false: #{inspect(raw(hip, @getters[key], c))}")
        Actor.set!(hip, key, actor_before[key], server: c)
      end

      assert Figure.set!(fig, :visible, false, server: c) == :ok
      assert Figure.get!(fig, :visible, server: c) == false
      IO.puts("raw figure Visible after false: #{inspect(raw(fig, "Visible", c))}")
      IO.puts("hip :visible with the figure hidden: #{Actor.get!(hip, :visible, server: c)}")

      Figure.set!(fig, :visible, true, server: c)
      IO.puts("hip :visible with the figure shown: #{Actor.get!(hip, :visible, server: c)}")
    after
      Figure.set!(fig, :visible, fig_before, server: c)
      Actor.set!(hip, actor_before, server: c)
    end

    assert Figure.get!(fig, :visible, server: c) == fig_before
    assert Map.new(Actor.props(), &{&1, Actor.get!(hip, &1, server: c)}) == actor_before
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  # What Poser answers, before ExPoser turns it into true or false.
  defp raw(ref, getter, c) do
    {:ok, [v]} = Batch.new() |> Batch.call(ref, getter, []) |> Batch.run(server: c)
    v
  end
end
