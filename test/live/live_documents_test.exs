defmodule ExPoser.LiveDocumentsTest do
  @moduledoc """
  Documents against a real Poser with the add-on deployed. Excluded by
  default; run with `mix test --only poser test/live/live_documents_test.exs`.

  It replaces the open scene and drops its unsaved changes, so run it on a
  scratch scene. It leaves `ex_poser_live_doc.pz3` in Poser's temp folder
  (`TempLocation()`), overwritten each run: the bridge has no way to delete
  a file.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, Document, Light, Scene}

  @moduletag :poser
  @moduletag timeout: 300_000

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "save as, path, open with discard after a change, revert, close with discard", %{c: c} do
    {:ok, temp} = Client.call("TempLocation", [], server: c)
    file = temp <> "\\ex_poser_live_doc.pz3"
    IO.puts("file: #{inspect(file)}")

    timed("new!", fn -> Document.new!(server: c) end)
    timed("save!(file)", fn -> Document.save!(file, server: c) end)
    assert timed("path!", fn -> Document.path!(server: c) end) == file
    lights = light_count(c)

    Light.create!(server: c)
    assert light_count(c) == lights + 1
    timed("open!(file, discard: true)", fn -> Document.open!(file, discard: true, server: c) end)
    assert light_count(c) == lights
    assert Document.path!(server: c) == file

    Light.create!(server: c)
    assert light_count(c) == lights + 1
    timed("revert!", fn -> Document.revert!(server: c) end)
    assert light_count(c) == lights

    timed("close!(discard: true)", fn -> Document.close!(discard: true, server: c) end)
    IO.puts("path after close: #{inspect(Document.path(server: c))}")
    timed("new!", fn -> Document.new!(server: c) end)
    assert Document.path!(server: c) == nil
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp light_count(c), do: length(Scene.lights!(server: c))

  defp timed(label, fun) do
    {micros, result} = :timer.tc(fun)
    IO.puts("#{label}: #{div(micros, 1000)} ms")
    result
  end
end
