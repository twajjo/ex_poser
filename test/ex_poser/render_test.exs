defmodule ExPoser.RenderTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, Render}

  doctest ExPoser.Render

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "an unknown engine code passes through", %{c: c} do
    assert {:ok, :ok} = Render.set(:engine, 7, server: c)
    assert {:ok, 7} = Render.get(:engine, server: c)
    assert_no_handles(c)
  end

  test "bang forms", %{c: c} do
    assert Render.get!(:engine, server: c) == :firefly
    assert Render.set!(:on_black, 1, server: c) == :ok
    assert Render.set!(%{on_black: 0}, server: c) == :ok
    assert_no_handles(c)
  end

  test "empty map and empty list send nothing", %{c: c} do
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Render.set(%{}, server: c)
    assert {:ok, %{}} = Render.get([], server: c)
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "get reads one key and a list", %{c: c} do
    assert {:ok, :firefly} = Render.get(:engine, server: c)

    assert {:ok, %{output_res: {640, 480}, background_color: {0.5, 0.5, 0.5}}} =
             Render.get([:output_res, :background_color], server: c)

    assert_no_handles(c)
  end

  test "invalid values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    bad = [
      {:nope, 1},
      {:on_black, nil},
      {:engine, :bogus},
      {:shadow_color, {1, 2}},
      {:output_res, {1920.0, 1080}},
      {:background_image, 5},
      {:resolution, {72, :mm}},
      {:resolution, {"72", :cm}}
    ]

    for {key, value} <- bad do
      assert_raise ArgumentError, fn -> Render.set(key, value, server: c) end
    end

    assert_raise ArgumentError, fn -> Render.get(:nope, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "props table names exist in priv/poser_api.json" do
    methods =
      "priv/poser_api.json"
      |> File.read!()
      |> JSON.decode!()
      |> get_in(["classes", "SceneType", "methods"])
      |> Enum.map(& &1["name"])

    assert length(Render.props()) == 23
    assert Render.props() == Enum.sort(Render.props())

    for {_key, {getter, setter, _kind}} <- Render.table() do
      assert getter in methods
      assert setter in methods
    end
  end

  test "set round-trips each kind", %{c: c} do
    attrs = %{
      engine: :superfly,
      output_res: {1920, 1080},
      shadow_color: {0, 0, 1},
      background_image: "C:/bg.png",
      on_black: 1
    }

    assert {:ok, :ok} = Render.set(attrs, server: c)

    assert {:ok, read} = Render.get(Map.keys(attrs), server: c)
    assert read == %{attrs | shadow_color: {0.0, 0.0, 1.0}}
    assert_no_handles(c)
  end

  test "set takes a resolution with or without a unit", %{c: c} do
    assert {:ok, :ok} = Render.set(:resolution, 150, server: c)
    assert {:ok, 150.0} = Render.get(:resolution, server: c)
    assert {:ok, :ok} = Render.set(:resolution, {2, :cm}, server: c)
    assert {:ok, 2.0} = Render.get(:resolution, server: c)
    assert_no_handles(c)
  end

  test "settings leaves out nil values", %{c: c} do
    fake_none_getters(c, 1)
    settings = Render.settings!(server: c)

    for key <- [:cast_shadows, :ignore_shader_trees, :ground_shadows] do
      refute Map.has_key?(settings, key)
    end

    assert Render.set!(settings, server: c) == :ok
    fake_none_getters(c, 0)
    assert_no_handles(c)
  end

  test "settings reads every key in one request", %{c: c} do
    before = Client.request_count(server: c)
    Render.get!(:engine, server: c)
    one_get = Client.request_count(server: c) - before

    before = Client.request_count(server: c)
    assert {:ok, settings} = Render.settings(server: c)
    assert Client.request_count(server: c) - before == one_get
    assert settings |> Map.keys() |> Enum.sort() == Render.props()
    assert_no_handles(c)
  end

  test "settings then set changes nothing", %{c: c} do
    first = Render.settings!(server: c)
    assert Render.set!(first, server: c) == :ok
    assert Render.settings!(server: c) == first
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp fake_none_getters(c, on) do
    Batch.new() |> Batch.call(:scene, "SetFakeNoneGetters", [on]) |> Batch.run!(server: c)
  end
end
