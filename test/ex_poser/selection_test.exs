defmodule ExPoser.SelectionTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Batch, Client, Error, Figure, Light, Scene, Selection}

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bad arguments raise before any request", %{c: c} do
    before = Client.request_count(server: c)
    light = %Light{actor: %Actor{internal: "light 1", name: "Key"}}
    assert_raise ArgumentError, fn -> Selection.select(light, server: c) end
    assert_raise ArgumentError, fn -> Selection.select("x", server: c) end
    figure = %Figure{internal: "figure 1", name: "Figure 1"}
    assert_raise ArgumentError, fn -> Selection.select(figure, nope: 1, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "select a body part also selects its figure", %{c: c} do
    figure2 = Scene.figure!("figure 2", server: c)
    {:ok, :ok} = Selection.select(figure2, server: c)
    # Relies on the fake's default scene: "figure 1" has a "chest", "figure 2" a "head".
    chest = Scene.figure!("figure 1", server: c) |> Figure.actor!("chest", server: c)
    assert Selection.select!(chest, server: c) == :ok
    assert current(c, "CurrentActor") == "chest"
    assert current(c, "CurrentFigure") == "figure 1"
    assert_no_handles(c)
  end

  test "select a figure", %{c: c} do
    figure = Scene.figure!("figure 2", server: c)
    assert {:ok, :ok} = Selection.select(figure, server: c)
    assert current(c, "CurrentFigure") == "figure 2"
    assert current(c, "CurrentActor") == "head"
    assert_no_handles(c)
  end

  test "select a struct no longer in the scene is :not_found", %{c: c} do
    gone = %Figure{internal: "gone", name: "Gone"}
    assert {:error, %Error{kind: :not_found}} = Selection.select(gone, server: c)
    assert_raise Error, fn -> Selection.select!(gone, server: c) end
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp current(c, method) do
    {:ok, [handle]} = Batch.new() |> Batch.call(:scene, method) |> Batch.run(server: c)
    {:ok, name} = Client.invoke(handle, "InternalName", [], server: c)
    Client.release(handle, server: c)
    name
  end
end
