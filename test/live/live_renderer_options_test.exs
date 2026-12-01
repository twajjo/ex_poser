defmodule ExPoser.LiveRendererOptionsTest do
  @moduledoc """
  FireFly and SuperFly options against a real Poser with the add-on
  deployed. Excluded by default; run with `mix test --only poser`.
  Each test puts back the options it changes. The preset test leaves
  `ex_poser_live.prp` in Poser's temp folder (`poser.TempLocation()`) and
  overwrites it each run: the bridge has no way to delete a file.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, FireFly, SuperFly}

  @moduletag :poser

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "a saved FireFly preset loads back", %{c: c} do
    {:ok, temp} = Client.call("TempLocation", [], server: c)
    path = temp <> "/ex_poser_live.prp"
    IO.puts("preset path: #{inspect(path)}")
    orig = FireFly.get!([:pixel_samples], server: c)

    restoring(FireFly, c, orig, fn ->
      :ok = FireFly.set!(:pixel_samples, orig.pixel_samples + 2, server: c)
      :ok = FireFly.save_preset!(path, server: c)
      :ok = FireFly.set!(:pixel_samples, orig.pixel_samples, server: c)
      :ok = FireFly.load_preset!(path, server: c)
      assert FireFly.get!(:pixel_samples, server: c) == orig.pixel_samples + 2
    end)

    assert_no_handles(c)
  end

  test "FireFly options are set, read back and restored", %{c: c} do
    orig = FireFly.get!([:pixel_samples, :gamma], server: c)

    restoring(FireFly, c, orig, fn ->
      :ok =
        FireFly.set!(%{pixel_samples: orig.pixel_samples + 1, gamma: orig.gamma + 0.5}, server: c)

      now = FireFly.get!([:pixel_samples, :gamma], server: c)
      assert now.pixel_samples == orig.pixel_samples + 1
      assert_in_delta now.gamma, orig.gamma + 0.5, 1.0e-4
    end)

    assert FireFly.get!([:pixel_samples, :gamma], server: c) == orig
    assert_no_handles(c)
  end

  test "probes: hider, filter type, manual and devices, observed", %{c: c} do
    IO.puts("probe 1: #{inspect(FireFly.get!([:hider, :filter_type], server: c))}")
    IO.puts("probe 3: devices #{inspect(SuperFly.devices!(server: c))}")

    orig = FireFly.settings!(server: c)

    restoring(FireFly, c, orig, fn ->
      :ok = FireFly.set!(:manual, 1 - orig.manual, server: c)
      now = FireFly.settings!(server: c)
      changed = for {k, v} <- orig, k != :manual, now[k] != v, do: {k, v, now[k]}
      IO.puts("probe 2: manual #{orig.manual} -> #{now.manual} changed: #{inspect(changed)}")
    end)

    now = FireFly.settings!(server: c)
    drift = for {k, v} <- orig, now[k] != v, do: {k, v, now[k]}
    IO.puts("probe 2: drift after restore: #{inspect(drift)}")
    assert_no_handles(c)
  end

  test "settings set back unchanged, on each renderer", %{c: c} do
    for mod <- [FireFly, SuperFly] do
      orig = mod.settings!(server: c)
      IO.puts("#{inspect(mod)} settings: #{inspect(orig)}")

      restoring(mod, c, orig, fn ->
        :ok = mod.set!(orig, server: c)
        now = mod.settings!(server: c)
        drift = for {k, v} <- orig, now[k] != v, do: {k, v, now[k]}
        IO.puts("#{inspect(mod)} drift after set back (key, before, after): #{inspect(drift)}")
        assert drift == []
      end)
    end

    assert_no_handles(c)
  end

  test "SuperFly options are set, read back and restored", %{c: c} do
    orig = SuperFly.get!([:pixel_samples, :depth_of_field], server: c)
    new = %{pixel_samples: orig.pixel_samples + 1, depth_of_field: 1 - orig.depth_of_field}

    restoring(SuperFly, c, orig, fn ->
      :ok = SuperFly.set!(new, server: c)
      assert SuperFly.get!([:pixel_samples, :depth_of_field], server: c) == new
    end)

    assert SuperFly.get!([:pixel_samples, :depth_of_field], server: c) == orig
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  # Runs `fun`, then sets `orig` back on `mod`, even if `fun` fails.
  defp restoring(mod, c, orig, fun) do
    fun.()
  after
    mod.set!(orig, server: c)
  end
end
