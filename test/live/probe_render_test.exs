defmodule ExPoser.ProbeRenderTest do
  @moduledoc """
  Throwaway probes for the 3c-3 design: what Render() does and what it
  writes. Run with `mix test --only probe_render test/live/probe_render_test.exs`
  against a real Poser. Reads Poser's render folder through WSL's /mnt view
  of the Windows drive. Puts the output size back afterwards.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, Render, Scene}

  @moduletag :poser
  @moduletag :probe_render
  @moduletag timeout: 900_000

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "probes: render folder, Render(), interleaving, SaveImage", %{c: c} do
    {:ok, folder} = Client.call("RenderCacheLocation", [], server: c)
    {:ok, temp} = Client.call("TempLocation", [], server: c)
    wsl = to_wsl(folder)
    IO.puts("probe 1: RenderCacheLocation #{inspect(folder)} -> #{inspect(wsl)}")
    IO.puts("probe 1: settings #{inspect(Render.get!([:engine, :output_res], server: c))}")
    before = listing(wsl)
    IO.puts("probe 1: #{map_size(before)} files before")

    orig = Render.get!([:output_res], server: c)
    pinger = Task.async(fn -> ping_loop(c, System.monotonic_time(:millisecond), []) end)

    try do
      :ok = Render.set!(:output_res, {320, 240}, server: c)
      t0 = System.monotonic_time(:millisecond)

      result =
        Batch.new() |> Batch.call(:scene, "Render") |> Batch.run(server: c, timeout: 600_000)

      ms = System.monotonic_time(:millisecond) - t0
      IO.puts("probe 2: Render() -> #{inspect(result)} after #{ms} ms")
    after
      send(pinger.pid, :stop)
      Render.set!(orig, server: c)
    end

    pings = Task.await(pinger, 60_000)

    IO.puts(
      "probe 3: scene.frame replies during the render (ms since start, latency): #{inspect(pings)}"
    )

    after_render = listing(wsl)
    new = for {name, info} <- after_render, before[name] != info, do: {name, info}
    IO.puts("probe 4: new or changed files: #{inspect(Enum.sort(new))}")

    png = temp <> "/ex_poser_probe_saveimage.png"

    saved =
      Batch.new() |> Batch.call(:scene, "SaveImage", ["png", png, 0]) |> Batch.run(server: c)

    IO.puts("probe 5: SaveImage -> #{inspect(saved)}; file #{inspect(png)}")
    IO.puts("probe 5: exists #{File.exists?(to_wsl(png))}, size #{file_size(to_wsl(png))}")
  end

  @tag :probe_render_superfly
  test "probes: SuperFly render, files and heartbeat latency", %{c: c} do
    {:ok, folder} = Client.call("RenderCacheLocation", [], server: c)
    wsl = to_wsl(folder)
    orig = Render.get!([:engine, :output_res], server: c)
    before = listing(wsl)
    pinger = Task.async(fn -> heartbeat_loop(c, System.monotonic_time(:millisecond), []) end)

    try do
      :ok = Render.set!(%{engine: :superfly, output_res: {320, 240}}, server: c)
      t0 = System.monotonic_time(:millisecond)

      result =
        Batch.new() |> Batch.call(:scene, "Render") |> Batch.run(server: c, timeout: 1_800_000)

      ms = System.monotonic_time(:millisecond) - t0
      IO.puts("probe 6: SuperFly Render() -> #{inspect(result)} after #{ms} ms")
    after
      send(pinger.pid, :stop)
      Render.set!(orig, server: c)
    end

    pings = Task.await(pinger, 60_000)
    worst = pings |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 0 end)
    IO.puts("probe 7: heartbeat pings (ms since start, latency): #{inspect(pings)}")
    IO.puts("probe 7: worst heartbeat latency #{worst} ms (client gives up at 15000)")
    new = for {name, info} <- listing(wsl), before[name] != info, do: {name, info}
    IO.puts("probe 8: new or changed files: #{inspect(Enum.sort(new))}")
  end

  defp file_size(path) do
    case File.stat(path) do
      {:ok, %{size: size}} -> size
      _ -> nil
    end
  end

  # Client.ping is answered on the bridge's reader thread, like the heartbeat.
  defp heartbeat_loop(c, start, acc) do
    receive do
      :stop -> Enum.reverse(acc)
    after
      500 ->
        t = System.monotonic_time(:millisecond)
        Client.ping(server: c, timeout: 60_000)
        now = System.monotonic_time(:millisecond)
        heartbeat_loop(c, start, [{t - start, now - t} | acc])
    end
  end

  # name => {size, mtime} for the files directly in `dir`
  defp listing(dir) do
    for name <- File.ls!(dir),
        {:ok, %{type: :regular, size: size, mtime: mtime}} <- [File.stat(Path.join(dir, name))],
        into: %{},
        do: {name, {size, mtime}}
  end

  defp ping_loop(c, start, acc) do
    receive do
      :stop -> Enum.reverse(acc)
    after
      500 ->
        t = System.monotonic_time(:millisecond)
        Scene.frame(server: c, timeout: 60_000)
        now = System.monotonic_time(:millisecond)
        ping_loop(c, start, [{t - start, now - t} | acc])
    end
  end

  # "C:\\Users\\x/y" -> "/mnt/c/Users/x/y"
  defp to_wsl(<<drive, ":", rest::binary>>),
    do: "/mnt/" <> String.downcase(<<drive>>) <> String.replace(rest, "\\", "/")
end
