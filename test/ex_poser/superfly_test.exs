defmodule ExPoser.SuperFlyTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, SuperFly}

  doctest ExPoser.SuperFly

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "a flag takes an integer, not a boolean", %{c: c} do
    before = Client.request_count(server: c)

    for value <- [true, false] do
      assert_raise ArgumentError, fn -> SuperFly.set(:depth_of_field, value, server: c) end
    end

    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "bang forms", %{c: c} do
    assert SuperFly.get!(:pixel_samples, server: c) == 10
    assert SuperFly.set!(:pixel_samples, 12, server: c) == :ok
    assert SuperFly.set!(%{pixel_samples: 14}, server: c) == :ok
    assert SuperFly.settings!(server: c).pixel_samples == 14
    assert_no_handles(c)
  end

  test "devices lists the render devices", %{c: c} do
    assert SuperFly.devices(server: c) == {:ok, ["CPU"]}
    assert SuperFly.devices!(server: c) == ["CPU"]
    assert_no_handles(c)
  end

  test "get reads one key and a list", %{c: c} do
    assert {:ok, "CPU"} = SuperFly.get(:device, server: c)

    assert {:ok, %{pixel_samples: 10, depth_of_field: 0}} =
             SuperFly.get([:pixel_samples, :depth_of_field], server: c)

    assert_no_handles(c)
  end

  test "invalid values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    for {key, value} <- [{:nope, 1}, {:device, :cuda}, {:pixel_samples, nil}] do
      assert_raise ArgumentError, fn -> SuperFly.set(key, value, server: c) end
    end

    assert_raise ArgumentError, fn -> SuperFly.get(:nope, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "props table names exist in priv/poser_api.json" do
    methods =
      "priv/poser_api.json"
      |> File.read!()
      |> JSON.decode!()
      |> get_in(["classes", "SuperFlyOptionsType", "methods"])
      |> Enum.map(& &1["name"])

    assert length(SuperFly.props()) == 28
    assert SuperFly.props() == Enum.sort(SuperFly.props())

    for {_key, {getter, setter, _kind}} <- SuperFly.table() do
      assert getter in methods
      assert setter in methods
    end
  end

  test "set round-trips each kind", %{c: c} do
    attrs = %{pixel_samples: 20, clamp_direct_samples: 3, depth_of_field: 1, device: "CUDA"}
    assert {:ok, :ok} = SuperFly.set(attrs, server: c)

    assert {:ok, read} = SuperFly.get(Map.keys(attrs), server: c)
    assert read == %{attrs | clamp_direct_samples: 3.0}
    assert is_float(read.clamp_direct_samples)
    assert_no_handles(c)
  end

  test "settings then set changes nothing", %{c: c} do
    first = SuperFly.settings!(server: c)
    assert map_size(first) == 28
    assert SuperFly.set!(first, server: c) == :ok
    assert SuperFly.settings!(server: c) == first
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))
end
