defmodule ExPoser.LiveImExportTest do
  @moduledoc """
  ImExporter import and export against a real Poser with the add-on deployed.
  Excluded by default. Run it with
  `mix test --only poser test/live/live_imexport_test.exs`. It adds one prop
  to the scene, the imported scene.

  It writes `ex_poser_live_imexport.obj` (and the `.mtl` Poser writes beside
  it) to `P:\\ex_poser_probe\\`, overwriting them each run. Create that
  folder before the run.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Error, ImExporter}

  @moduletag :poser
  @moduletag timeout: 900_000

  @local_out "/mnt/p/ex_poser_probe"
  @out "P:\\ex_poser_probe\\"

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "export to OBJ, then import it back with Place on floor", %{c: c} do
    assert File.dir?(@local_out),
           "create the folder P:\\ex_poser_probe\\ (#{@local_out} in WSL) before running"

    path = @out <> "ex_poser_live_imexport.obj"

    assert {:ok, :ok} ==
             timed("ImExporter.export(obj)", fn ->
               ImExporter.export("obj", path, server: c)
             end)

    assert File.exists?(Path.join(@local_out, "ex_poser_live_imexport.obj"))

    result =
      timed("ImExporter.import(obj, Place on floor)", fn ->
        ImExporter.import("obj", path, options: %{1 => 1}, server: c)
      end)

    IO.puts("imported: #{inspect(result)}")
    assert {:ok, %Actor{figure: nil, name: "ex_poser_live_imexport"}} = result

    assert_no_handles(c)
  end

  test "options and names", %{c: c} do
    assert {:ok, import_opts} = ImExporter.import_options("obj", server: c)
    assert {:ok, export_opts} = ImExporter.export_options("obj", server: c)

    for opts <- [import_opts, export_opts] do
      assert is_map(opts)
      assert map_size(opts) > 0
      assert Enum.all?(Map.keys(opts), &is_integer/1)
    end

    assert {:ok, "Place on floor"} == ImExporter.import_option_name("obj", 1, server: c)

    IO.puts("import options: #{inspect(import_opts)}")

    for key <- Enum.sort(Map.keys(import_opts)) do
      IO.puts("  import #{key}: #{inspect(ImExporter.import_option_name("obj", key, server: c))}")
    end

    IO.puts("export options: #{inspect(export_opts)}")

    for key <- Enum.sort(Map.keys(export_opts)) do
      IO.puts("  export #{key}: #{inspect(ImExporter.export_option_name("obj", key, server: c))}")
    end

    assert_no_handles(c)
  end

  test "unknown suffix", %{c: c} do
    assert {:error, %Error{kind: :python}} = ImExporter.import_options("zzz", server: c)

    assert {:error, %Error{kind: :python}} =
             ImExporter.export("zzz", @out <> "ex_poser_live_imexport.zzz", server: c)

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp timed(label, fun) do
    {micros, result} = :timer.tc(fun)
    IO.puts("#{label}: #{div(micros, 1000)} ms")
    result
  end
end
