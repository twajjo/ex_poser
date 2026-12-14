defmodule ExPoser.ImExporterTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, Error, ImExporter}

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bad arguments raise before any request", %{c: c} do
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> ImExporter.import_options(<<255>>, server: c) end
    assert_raise ArgumentError, fn -> ImExporter.export_options("obj", plugin: 1, server: c) end
    # apply/3 keeps the compiler from flagging the deliberately wrong argument.
    assert_raise ArgumentError, fn ->
      # credo:disable-for-next-line Credo.Check.Refactor.Apply
      apply(ImExporter, :import_option_name, ["obj", "0", [server: c]])
    end

    assert_raise ArgumentError, fn ->
      ImExporter.export_option_name("obj", 0, bogus: 1, server: c)
    end

    assert_raise ArgumentError, fn -> ImExporter.import_options("obj", bogus: 1, server: c) end
    assert Client.request_count(server: c) == before
  end

  test "bang forms", %{c: c} do
    assert ImExporter.export_options!("obj", server: c) == %{21 => 100.0, 24 => 1}
    assert ImExporter.export_option_name!("obj", 21, server: c) == "Percent scale"

    assert ImExporter.import_options!("obj", server: c) ==
             %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}

    assert ImExporter.import_option_name!("obj", 1, server: c) == "Place on floor"

    error = assert_raise Error, fn -> ImExporter.import_options!("zzz", server: c) end
    assert %Error{kind: :python, message: "File suffix string is unrecognized"} = error
    assert_no_handles(c)
  end

  test "export_options and export_option_name", %{c: c} do
    assert {:ok, %{21 => 100.0, 24 => 1}} = ImExporter.export_options("obj", server: c)
    assert {:ok, "Percent scale"} = ImExporter.export_option_name("obj", 21, server: c)
    assert_no_handles(c)
  end

  test "import_options and import_option_name", %{c: c} do
    assert ImExporter.import_options("obj", server: c) ==
             {:ok, %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}}

    assert {:ok, "Place on floor"} = ImExporter.import_option_name("obj", 1, server: c)
    assert_no_handles(c)
  end

  test "plugin: is passed through", %{c: c} do
    assert ImExporter.import_options("obj", plugin: "Wavefront OBJ", server: c) ==
             {:ok, %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}}

    assert {:ok, "Place on floor"} =
             ImExporter.import_option_name("obj", 1, plugin: "Wavefront OBJ", server: c)

    assert_no_handles(c)
  end

  test "unknown suffix unwraps to the Poser error and leaves no handles", %{c: c} do
    assert {:error, %Error{kind: :python, message: "File suffix string is unrecognized"}} =
             ImExporter.import_options("zzz", server: c)

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))
end
