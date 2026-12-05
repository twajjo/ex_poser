defmodule ExPoser.LibraryTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, Library}

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "folders and content_root", %{c: c} do
    folders = ["/fake/Runtime/Libraries", "/fake/Extra/Libraries"]
    assert {:ok, ^folders} = Library.folders(server: c)
    assert Library.folders!(server: c) == folders
    assert {:ok, "/fake/Runtime/Libraries"} = Library.content_root(server: c)
    assert Library.content_root!(server: c) == "/fake/Runtime/Libraries"
    assert_raise ArgumentError, fn -> Library.folders(nope: 1) end
    assert_raise ArgumentError, fn -> Library.content_root(nope: 1) end
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))
end
