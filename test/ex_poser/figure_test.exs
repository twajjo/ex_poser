defmodule ExPoser.FigureTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Error, Figure, Handle, Parameter}

  @fig %Figure{internal: "figure 1", name: "Figure 1"}

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "a missing figure is not_found from actor", %{c: c} do
    ghost = %Figure{internal: "ghost", name: "ghost"}

    assert {:error, %Error{kind: :not_found, details: %{path: [figure: "ghost"]}}} =
             Figure.actor(ghost, "hip", server: c)

    assert_no_handles(c)
  end

  test "actor finds by internal then display name", %{c: c} do
    assert {:ok, %Actor{internal: "hip", figure: @fig}} = Figure.actor(@fig, "hip", server: c)
    assert %Actor{internal: "hip"} = Figure.actor!(@fig, "hip", server: c)

    assert {:error, %Error{kind: :not_found, details: %{path: path}}} =
             Figure.actor(@fig, "nope", server: c)

    assert path == [figure: "figure 1", name: "nope"]
    assert_raise Error, fn -> Figure.actor!(@fig, "nope", server: c) end
    assert_no_handles(c)
  end

  test "actors lists the body parts with their figure", %{c: c} do
    assert {:ok, [%Actor{figure: @fig, internal: "hip"}, _, _] = parts} =
             Figure.actors(@fig, server: c)

    assert Enum.map(parts, & &1.internal) == ["hip", "chest", "ünïcode 頭"]
    assert [_, _, _] = Figure.actors!(@fig, server: c)
    assert_no_handles(c)
  end

  test "bad keys and values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    assert_raise ArgumentError, "unknown figure property :nope", fn ->
      Figure.get(@fig, :nope, server: c)
    end

    assert_raise ArgumentError, "unknown figure property :nope", fn ->
      Figure.set(@fig, :nope, true, server: c)
    end

    assert_raise ArgumentError, ~s(unknown figure property "visible"), fn ->
      Figure.get(@fig, "visible", server: c)
    end

    assert_raise ArgumentError, ~s(unknown figure property "visible"), fn ->
      Figure.set(@fig, "visible", true, server: c)
    end

    assert_raise ArgumentError, ~s(unknown figure property "visible"), fn ->
      Figure.set(@fig, "visible", true, timeout: 5_000, server: c)
    end

    assert_raise ArgumentError, ~s(visible must be true or false, got "yes"), fn ->
      Figure.set(@fig, :visible, "yes", server: c)
    end

    assert_raise ArgumentError, fn -> Figure.set(@fig, %{visible: 0}, server: c) end
    assert Client.request_count(server: c) == before
  end

  test "get of a missing figure is not_found", %{c: c} do
    ghost = %Figure{internal: "ghost", name: "ghost"}
    assert {:error, %Error{kind: :not_found}} = Figure.get(ghost, :visible, server: c)
    assert_no_handles(c)
  end

  test "get reads visible as a boolean", %{c: c} do
    assert Figure.get(@fig, :visible, server: c) == {:ok, true}
    assert_no_handles(c)
  end

  test "handle returns a live handle the caller releases", %{c: c} do
    assert {:ok, %Handle{} = h} = Figure.handle(@fig, server: c)
    assert {:ok, "figure 1"} = Client.invoke(h, "InternalName", [], server: c)
    {:ok, _} = Client.release([h], server: c)

    h2 = Figure.handle!(@fig, server: c)
    {:ok, _} = Client.release([h2], server: c)

    assert {:error, %Error{kind: :not_found}} =
             Figure.handle(%Figure{internal: "zz", name: "zz"}, server: c)

    assert_no_handles(c)
  end

  test "parameter composes actor and parameter lookups", %{c: c} do
    assert {:ok, %Parameter{internal: "xtran", actor: %Actor{internal: "hip"}}} =
             Figure.parameter(@fig, "hip", "xtran", server: c)

    assert %Parameter{internal: "xtran"} = Figure.parameter!(@fig, "hip", "xTran", server: c)
    assert {:error, %Error{kind: :not_found}} = Figure.parameter(@fig, "hip", "zz", server: c)
    assert {:error, %Error{kind: :not_found}} = Figure.parameter(@fig, "zz", "xtran", server: c)
    assert_no_handles(c)
  end

  test "props lists visible" do
    assert Figure.props() == [:visible]
  end

  test "set writes visible", %{c: c} do
    assert Figure.set(@fig, :visible, false, server: c) == {:ok, :ok}
    assert Figure.get(@fig, :visible, server: c) == {:ok, false}
    assert Figure.set!(@fig, :visible, true, server: c) == :ok
    assert Figure.get!(@fig, :visible, server: c) == true
    assert Figure.set(@fig, %{visible: false}, server: c) == {:ok, :ok}
    assert Figure.get(@fig, :visible, server: c) == {:ok, false}
    assert Figure.set!(@fig, %{visible: true}, server: c) == :ok
    assert_no_handles(c)
  end

  test "unknown options raise", %{c: c} do
    assert_raise ArgumentError, fn -> Figure.actors(@fig, server: c, bogus: 1) end
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))
end
