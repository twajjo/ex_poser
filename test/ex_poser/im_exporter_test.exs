defmodule ExPoser.ImExporterTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Error, ImExporter}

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

    for fun <- [&ImExporter.import/3, &ImExporter.export/3] do
      assert_raise ArgumentError, fn -> fun.("obj", <<255>>, server: c) end
      assert_raise ArgumentError, fn -> fun.("obj", "/x.obj", options: %{"1" => 1}, server: c) end
      assert_raise ArgumentError, fn -> fun.("obj", "/x.obj", options: [{1, 1}], server: c) end
      assert_raise ArgumentError, fn -> fun.(<<255>>, "/x.obj", server: c) end
    end

    assert Client.request_count(server: c) == before
  end

  @tag :tmp_dir
  test "bang forms", %{c: c, tmp_dir: dir} do
    assert ImExporter.export_options!("obj", server: c) == %{21 => 100.0, 24 => 1}
    assert ImExporter.export_option_name!("obj", 21, server: c) == "Percent scale"

    assert ImExporter.import_options!("obj", server: c) ==
             %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}

    assert ImExporter.import_option_name!("obj", 1, server: c) == "Place on floor"

    error = assert_raise Error, fn -> ImExporter.import_options!("zzz", server: c) end
    assert %Error{kind: :python, message: "File suffix string is unrecognized"} = error

    path = Path.join(dir, "bang.obj")
    assert ImExporter.export!("obj", path, server: c) == :ok
    assert %Actor{figure: nil, internal: "bang:1"} = ImExporter.import!("obj", path, server: c)
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "export records the call and writes the file", %{c: c, tmp_dir: dir} do
    path = Path.join(dir, "out.obj")
    assert {:ok, :ok} = ImExporter.export("obj", path, server: c)
    assert [{"Export", {"obj", nil, ^path}}] = im_calls(c)
    assert File.exists?(path)
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "export with options: sends them", %{c: c, tmp_dir: dir} do
    path = Path.join(dir, "out.obj")
    assert {:ok, :ok} = ImExporter.export("obj", path, options: %{21 => 50.0}, server: c)
    assert [{"Export", {"obj", nil, ^path, %{21 => 50.0}}}] = im_calls(c)
    assert_no_handles(c)
  end

  test "export_options and export_option_name", %{c: c} do
    assert {:ok, %{21 => 100.0, 24 => 1}} = ImExporter.export_options("obj", server: c)
    assert {:ok, "Percent scale"} = ImExporter.export_option_name("obj", 21, server: c)
    assert_no_handles(c)
  end

  test "import from a missing file is the Poser error", %{c: c} do
    assert {:error, %Error{kind: :python, message: "Error importing file"}} =
             ImExporter.import("obj", "/none/x.obj", server: c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "import returns the new prop", %{c: c, tmp_dir: dir} do
    path = touch(dir, "scene.obj")

    assert {:ok, %Actor{figure: nil, internal: "scene:1", name: "scene"}} =
             ImExporter.import("obj", path, server: c)

    assert [{"Import", {"obj", nil, ^path}}] = im_calls(c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "import with an unknown suffix leaves no handles", %{c: c, tmp_dir: dir} do
    path = touch(dir, "scene.zzz")

    assert {:error, %Error{kind: :python, message: "File suffix string is unrecognized"}} =
             ImExporter.import("zzz", path, server: c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "import with nothing selected before returns the new prop", %{c: c, tmp_dir: dir} do
    path = touch(dir, "scene.obj")
    {:ok, _} = Client.call("FakeClearSelection", [], server: c)

    assert {:ok, %Actor{figure: nil, internal: "scene:1", name: "scene"}} =
             ImExporter.import("obj", path, server: c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "import with options: sends them", %{c: c, tmp_dir: dir} do
    path = touch(dir, "scene.obj")
    assert {:ok, %Actor{}} = ImExporter.import("obj", path, options: %{1 => 1}, server: c)
    assert [{"Import", {"obj", nil, ^path, %{1 => 1}}}] = im_calls(c)
    assert_no_handles(c)
  end

  test "import/2 is exported" do
    Code.ensure_loaded!(ExPoser.ImExporter)
    assert function_exported?(ExPoser.ImExporter, :import, 2)
  end

  test "import_options and import_option_name", %{c: c} do
    assert ImExporter.import_options("obj", server: c) ==
             {:ok, %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}}

    assert {:ok, "Place on floor"} = ImExporter.import_option_name("obj", 1, server: c)
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "plugin: is passed through", %{c: c, tmp_dir: dir} do
    path = Path.join(dir, "out.obj")
    assert {:ok, :ok} = ImExporter.export("obj", path, plugin: "Wavefront OBJ", server: c)
    assert [{"Export", {"obj", "Wavefront OBJ", ^path}}] = im_calls(c)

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

  defp im_calls(c) do
    {:ok, calls} = Client.call("FakeImExportCalls", [], server: c)
    calls
  end

  defp touch(dir, name) do
    path = Path.join(dir, name)
    File.write!(path, "x")
    path
  end
end
