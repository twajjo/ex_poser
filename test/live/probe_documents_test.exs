defmodule ExPoser.ProbeDocumentsTest do
  @moduledoc """
  Throwaway probes for the 3c-4 design: what Poser's document calls do,
  and whether any of them shows a dialog that holds Poser's main thread.
  Run one at a time, in order, with a scratch scene loaded and Poser in
  view, e.g. `mix test --only probe_doc_1 test/live/probe_documents_test.exs`.
  If Poser shows a dialog, note what it says and click it away: the probe
  waits up to 10 minutes and prints how long the call took.

  The probes save `ex_poser_probe_doc.pz3` in Poser's temp folder
  (`poser.TempLocation()`) and change the open scene.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, Events, Light, Scene}

  @moduletag :poser
  @moduletag timeout: 900_000

  @wait 600_000

  setup do
    c = start_client(ExPoser.Session.default_path())
    :ok = Events.subscribe(:generation_changed)
    %{c: c}
  end

  @tag :probe_doc_1
  test "probe 1: DocumentPath, then SaveDocument(path)", %{c: c} do
    IO.puts("probe 1: DocumentPath before: #{inspect(doc_path(c))}")
    path = probe_file(c)
    timed(c, "SaveDocument", [path])
    IO.puts("probe 1: DocumentPath after: #{inspect(doc_path(c))}")
    IO.puts("probe 1: file on disk: #{inspect(File.stat(to_wsl(path)))}")
    generation_events()
  end

  @tag :probe_doc_2
  test "probe 2: NewDocument with unsaved changes; old handles", %{c: c} do
    {:ok, old_scene} = Client.call("Scene", [], server: c)
    dirty(c)
    timed(c, "NewDocument", [])
    generation_events()

    IO.puts(
      "probe 2: old scene handle: #{inspect(Client.invoke(old_scene, "Frame", [], server: c))}"
    )

    IO.puts("probe 2: DocumentPath of the new document: #{inspect(doc_path(c))}")
  end

  @tag :probe_doc_3
  test "probe 3: SaveDocument() with no path on a never-saved document", %{c: c} do
    IO.puts("probe 3: DocumentPath before: #{inspect(doc_path(c))}")
    timed(c, "SaveDocument", [])
    IO.puts("probe 3: DocumentPath after: #{inspect(doc_path(c))}")
    generation_events()
  end

  @tag :probe_doc_4
  test "probe 4: RevertDocument on a never-saved document with changes", %{c: c} do
    timed(c, "NewDocument", [])
    dirty(c)
    lights(c, "probe 4: lights before revert")
    timed(c, "RevertDocument", [])
    lights(c, "probe 4: lights after revert")
    IO.puts("probe 4: DocumentPath after: #{inspect(doc_path(c))}")
    generation_events()
  end

  @tag :probe_doc_5
  test "probe 5: OpenDocument with unsaved changes", %{c: c} do
    dirty(c)
    timed(c, "OpenDocument", [probe_file(c)])
    IO.puts("probe 5: DocumentPath after: #{inspect(doc_path(c))}")
    generation_events()
  end

  @tag :probe_doc_6
  test "probe 6: RevertDocument on a saved document with changes", %{c: c} do
    IO.puts("probe 6: DocumentPath: #{inspect(doc_path(c))}")
    dirty(c)
    lights(c, "probe 6: lights before revert")
    timed(c, "RevertDocument", [])
    lights(c, "probe 6: lights after revert")
    IO.puts("probe 6: DocumentPath after: #{inspect(doc_path(c))}")
    generation_events()
  end

  @tag :probe_doc_7
  test "probe 7: CloseDocument() and CloseDocument(1) with unsaved changes", %{c: c} do
    dirty(c)
    timed(c, "CloseDocument", [])
    generation_events()
    IO.puts("probe 7: Scene() after close: #{inspect(Client.call("Scene", [], server: c))}")
    IO.puts("probe 7: DocumentPath after close: #{inspect(doc_path(c))}")
    timed(c, "NewDocument", [])
    dirty(c)
    timed(c, "CloseDocument", [1])
    generation_events()
    IO.puts("probe 7: Scene() after close(1): #{inspect(Client.call("Scene", [], server: c))}")
    timed(c, "NewDocument", [])
  end

  # An unsaved change: a new light.
  defp dirty(c) do
    light = Light.create!(server: c)
    IO.puts("  (scene changed: created #{inspect(light)})")
  end

  defp doc_path(c) do
    Batch.new() |> Batch.call(:scene, "DocumentPath") |> Batch.run(server: c)
  end

  defp generation_events do
    events = collect_events([])
    IO.puts("  generation_changed events: #{inspect(events)}")
  end

  defp collect_events(acc) do
    receive do
      {:poser_event, :generation_changed, gen} -> collect_events([gen | acc])
    after
      2_000 -> Enum.reverse(acc)
    end
  end

  defp lights(c, label) do
    names = Enum.map(Scene.lights!(server: c), & &1.actor.name)
    IO.puts("#{label}: #{inspect(names)}")
  end

  defp probe_file(c) do
    {:ok, temp} = Client.call("TempLocation", [], server: c)
    temp <> "\\ex_poser_probe_doc.pz3"
  end

  defp timed(c, name, args) do
    t0 = System.monotonic_time(:millisecond)
    result = Client.call(name, args, server: c, timeout: @wait)
    ms = System.monotonic_time(:millisecond) - t0

    IO.puts(
      "  #{name}(#{Enum.map_join(args, ", ", &inspect/1)}) -> #{inspect(result)} after #{ms} ms"
    )

    result
  end

  # "C:\\Users\\x/y" -> "/mnt/c/Users/x/y"
  defp to_wsl(<<drive, ":", rest::binary>>),
    do: "/mnt/" <> String.downcase(<<drive>>) <> String.replace(rest, "\\", "/")
end
