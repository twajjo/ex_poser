defmodule ExPoser.FireFlyTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, FireFly}

  doctest ExPoser.FireFly

  @preset "C:/presets/final.prp"

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "a non-binary path raises before any request", %{c: c} do
    # hidden from the type checker, which would warn about a literal atom path
    path = Enum.random([:final])
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> FireFly.save_preset(path, server: c) end
    assert_raise ArgumentError, fn -> FireFly.load_preset(path, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "an unknown enum code passes through", %{c: c} do
    assert {:ok, :ok} = FireFly.set(:ray_accelerator, 9, server: c)
    assert {:ok, 9} = FireFly.get(:ray_accelerator, server: c)
    assert_no_handles(c)
  end

  test "bang forms", %{c: c} do
    assert FireFly.get!(:pixel_samples, server: c) == 3
    assert FireFly.set!(:pixel_samples, 4, server: c) == :ok
    assert FireFly.set!(%{pixel_samples: 5}, server: c) == :ok
    assert FireFly.settings!(server: c).pixel_samples == 5
    assert FireFly.save_preset!(@preset, server: c) == :ok
    assert FireFly.load_preset!(@preset, server: c) == :ok
    assert_raise ExPoser.Error, fn -> FireFly.load_preset!("C:/presets/none.prp", server: c) end
    assert_no_handles(c)
  end

  test "get reads one key and a list", %{c: c} do
    assert {:ok, 3} = FireFly.get(:pixel_samples, server: c)

    assert {:ok, %{gamma: 2.2, ray_accelerator: :default}} =
             FireFly.get([:gamma, :ray_accelerator], server: c)

    assert_no_handles(c)
  end

  test "hider takes a string too", %{c: c} do
    assert {:ok, :ok} = FireFly.set(:hider, "raytrace", server: c)
    assert {:ok, "raytrace"} = FireFly.get(:hider, server: c)
    assert_no_handles(c)
  end

  test "invalid values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    bad = [
      {:nope, 1},
      {:pixel_samples, 1.5},
      {:pixel_samples, true},
      {:gamma, "2"},
      {:ray_accelerator, :bogus},
      {:hider, nil}
    ]

    for {key, value} <- bad do
      assert_raise ArgumentError, fn -> FireFly.set(key, value, server: c) end
    end

    assert_raise ArgumentError, fn -> FireFly.get(:nope, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "load_preset of an unknown path is an error", %{c: c} do
    assert {:error, %ExPoser.Error{}} = FireFly.load_preset("C:/presets/none.prp", server: c)
    assert_no_handles(c)
  end

  test "props table names exist in priv/poser_api.json" do
    methods =
      "priv/poser_api.json"
      |> File.read!()
      |> JSON.decode!()
      |> get_in(["classes", "TempestOptionsType", "methods"])
      |> Enum.map(& &1["name"])

    assert length(FireFly.props()) == 44
    assert FireFly.props() == Enum.sort(FireFly.props())

    for {_key, {getter, setter, _kind}} <- FireFly.table() do
      assert is_nil(getter) or getter in methods
      assert setter in methods
    end
  end

  test "save then load restores the options", %{c: c} do
    assert {:ok, :ok} = FireFly.set(:pixel_samples, 6, server: c)
    assert {:ok, :ok} = FireFly.save_preset(@preset, server: c)
    assert {:ok, :ok} = FireFly.set(:pixel_samples, 2, server: c)
    assert {:ok, :ok} = FireFly.load_preset(@preset, server: c)
    assert {:ok, 6} = FireFly.get(:pixel_samples, server: c)
    assert_no_handles(c)
  end

  test "set round-trips each kind", %{c: c} do
    attrs = %{
      pixel_samples: 6,
      gamma: 2,
      ray_accelerator: :embree,
      texture_cache_compression: :zip,
      hider: 1
    }

    assert {:ok, :ok} = FireFly.set(attrs, server: c)

    assert {:ok, read} = FireFly.get(Map.keys(attrs), server: c)
    assert read == %{attrs | gamma: 2.0}
    assert is_float(read.gamma)
    assert_no_handles(c)
  end

  test "settings reads all 43 readable keys in one request", %{c: c} do
    before = Client.request_count(server: c)
    FireFly.get!(:pixel_samples, server: c)
    one_get = Client.request_count(server: c) - before

    before = Client.request_count(server: c)
    assert {:ok, settings} = FireFly.settings(server: c)
    assert Client.request_count(server: c) - before == one_get
    assert settings |> Map.keys() |> Enum.sort() == FireFly.props() -- [:texture_cache_size]
    assert map_size(settings) == 43
    assert_no_handles(c)
  end

  test "settings then set changes nothing", %{c: c} do
    first = FireFly.settings!(server: c)
    assert FireFly.set!(first, server: c) == :ok
    assert FireFly.settings!(server: c) == first
    assert_no_handles(c)
  end

  test "texture_cache_size is set-only", %{c: c} do
    assert {:ok, :ok} = FireFly.set(:texture_cache_size, 1024, server: c)

    assert Batch.new() |> Batch.call(:firefly, "FakeTextureCacheSize") |> Batch.run!(server: c) ==
             [1024]

    before = Client.request_count(server: c)

    assert_raise ArgumentError, ~r/set-only/, fn ->
      FireFly.get(:texture_cache_size, server: c)
    end

    assert_raise ArgumentError, fn ->
      FireFly.get([:pixel_samples, :texture_cache_size], server: c)
    end

    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))
end
