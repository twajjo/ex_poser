defmodule ExPoser.DocumentTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, Document, Error}

  setup do
    server = start_standalone()

    folder =
      Path.join(System.tmp_dir!(), "ex_poser_document_test_#{System.unique_integer([:positive])}")

    File.mkdir_p!(folder)
    on_exit(fn -> File.rm_rf!(folder) end)
    %{c: start_client(server.session), folder: folder}
  end

  test "bad arguments raise before any request", %{c: c} do
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> Document.open(<<0xFF>>, server: c) end
    assert_raise ArgumentError, fn -> Document.save(<<0xFF>>, server: c) end
    assert_raise ArgumentError, fn -> Document.open("x.pz3", discard: 1, server: c) end
    assert_raise ArgumentError, fn -> Document.close(discard: "yes", server: c) end
    assert_raise ArgumentError, fn -> Document.close(nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Document.save(nil) end
    assert_raise ArgumentError, fn -> Document.save(:x) end
    assert Client.request_count(server: c) == before
  end

  test "bang forms", %{c: c, folder: folder} do
    assert_raise Error, fn -> Document.save!(server: c) end
    path = Path.join(folder, "a.pz3")
    assert Document.save!(path, server: c) == :ok
    assert Document.save!(server: c) == :ok
    assert Document.path!(server: c) == path
    assert Document.open!(path, discard: true, server: c) == :ok
    assert Document.revert!(server: c) == :ok
    assert Document.close!(discard: true, server: c) == :ok
    assert Document.new!(server: c) == :ok
    assert_no_handles(c)
  end

  test "close sends CloseDocument(0), or (1) with discard: true", %{c: c} do
    assert {:ok, :ok} = Document.close(server: c)
    assert {:ok, :ok} = Document.close(discard: true, server: c)
    assert document_calls(c) == [{"CloseDocument", {0}}, {"CloseDocument", {1}}]
    assert_no_handles(c)
  end

  test "new replaces the scene and old handles go stale", %{c: c} do
    {:ok, old} = Client.call("Scene", [], server: c)
    assert {:ok, :ok} = Document.new(server: c)
    assert {:error, %Error{kind: :stale_handle}} = Client.invoke(old, "Frame", [], server: c)
    assert document_calls(c) == [{"NewDocument", {}}]
  end

  test "open with discard: true is one request: CloseDocument(1) then OpenDocument",
       %{c: c, folder: folder} do
    path = saved(c, folder)
    {:ok, old} = Client.call("Scene", [], server: c)
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Document.open(path, discard: true, server: c)
    assert Client.request_count(server: c) == before + 1
    assert {:error, %Error{kind: :stale_handle}} = Client.invoke(old, "Frame", [], server: c)
    assert Enum.take(document_calls(c), -2) == [{"CloseDocument", {1}}, {"OpenDocument", {path}}]
  end

  test "open with discard: true that fails after the close is a batch error",
       %{c: c, folder: folder} do
    missing = Path.join(folder, "missing.pz3")

    assert {:error, %Error{kind: :batch_failed, details: %{index: 1}}} =
             Document.open(missing, discard: true, server: c)

    assert document_calls(c) == [{"CloseDocument", {1}}, {"OpenDocument", {missing}}]
    assert_no_handles(c)
  end

  test "open without discard sends only OpenDocument", %{c: c, folder: folder} do
    path = saved(c, folder)
    {:ok, old} = Client.call("Scene", [], server: c)
    assert {:ok, :ok} = Document.open(path, server: c)
    assert {:error, %Error{kind: :stale_handle}} = Client.invoke(old, "Frame", [], server: c)
    assert Enum.take(document_calls(c), -1) == [{"OpenDocument", {path}}]
    assert {:ok, ^path} = Document.path(server: c)
  end

  test "path is nil before the first save", %{c: c} do
    assert {:ok, nil} = Document.path(server: c)
    assert_no_handles(c)
  end

  test "revert reloads a saved document and does nothing on a never-saved one",
       %{c: c, folder: folder} do
    assert {:ok, :ok} = Document.revert(server: c)
    assert {:ok, nil} = Document.path(server: c)
    path = saved(c, folder)
    assert {:ok, :ok} = Document.revert(server: c)
    assert {:ok, ^path} = Document.path(server: c)
    assert Enum.take(document_calls(c), -1) == [{"RevertDocument", {}}]
    assert_no_handles(c)
  end

  test "save in place on a never-saved document is Poser's error", %{c: c} do
    assert {:error, %Error{kind: :python, class: "error"}} = Document.save(server: c)
    assert_no_handles(c)
  end

  test "save(path) saves as", %{c: c, folder: folder} do
    path = Path.join(folder, "a.pz3")
    assert {:ok, :ok} = Document.save(path, server: c)
    assert File.exists?(path)
    assert {:ok, ^path} = Document.path(server: c)
    assert {:ok, :ok} = Document.save(server: c)
    assert document_calls(c) == [{"SaveDocument", {path}}, {"SaveDocument", {}}]
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp document_calls(c) do
    {:ok, calls} = Client.call("FakeDocumentCalls", [], server: c)
    calls
  end

  defp saved(c, folder) do
    path = Path.join(folder, "a.pz3")
    {:ok, :ok} = Document.save(path, server: c)
    path
  end
end
