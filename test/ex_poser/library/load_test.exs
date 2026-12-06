defmodule ExPoser.Library.LoadTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Figure, Material}
  alias ExPoser.Library.Load
  alias ExPoser.Scene

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bad arguments raise before any request", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    actor = %Actor{internal: "chest", name: "chest"}
    material = %Material{owner: actor, name: "Skin"}
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> Load.camera(<<255>>, server: c) end
    # apply/3 keeps the compiler from flagging the deliberately wrong argument.
    # credo:disable-for-next-line Credo.Check.Refactor.Apply
    assert_raise ArgumentError, fn -> apply(Load, :light, [:nope, [server: c]]) end
    assert_raise ArgumentError, fn -> Load.pose(figure, <<255>>, server: c) end
    assert_raise ArgumentError, fn -> Load.pose(actor, "/x.pz2", server: c) end
    assert_raise ArgumentError, fn -> Load.face(actor, "/x.fc2", server: c) end
    assert_raise ArgumentError, fn -> Load.hand(figure, "/x.hd2", left: 1, server: c) end
    assert_raise ArgumentError, fn -> Load.hand(figure, "/x.hd2", nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Load.material_collection(figure, "/x.mc6", server: c) end
    assert_raise ArgumentError, fn -> Load.material_set(actor, "/x.mt5", server: c) end
    assert_raise ArgumentError, fn -> Load.face(figure, "/x.fc2", nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Load.pose(figure, "/x.pz2", nope: 1, server: c) end

    assert_raise ArgumentError, fn ->
      Load.material_set(material, "/x.mt5", nope: 1, server: c)
    end

    assert_raise ArgumentError, fn ->
      Load.material_collection(actor, "/x.mc6", nope: 1, server: c)
    end

    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "bang forms", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    [material | _] = Actor.materials!(actor, server: c)
    assert Load.camera!("/c.cm2", server: c) == :ok
    assert Load.face!(figure, "/f.fc2", server: c) == :ok
    assert Load.hand!(figure, "/h.hd2", server: c) == :ok
    assert Load.light!("/l.lt2", server: c) == :ok
    assert Load.material_collection!(actor, "/m.mc6", server: c) == :ok
    assert Load.material_set!(material, "/m.mt5", server: c) == :ok
    assert Load.pose!(figure, "/p.pz2", server: c) == :ok
    assert_no_handles(c)
  end

  test "camera and light are one call each", %{c: c} do
    # Each is one batch (the scene is looked up in it) plus a release.
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Load.camera("/c.cm2", server: c)
    assert {:ok, :ok} = Load.light("/l.lt2", server: c)
    assert Client.request_count(server: c) == before + 4

    assert [{"LoadLibraryCamera", {"/c.cm2"}, _, _}, {"LoadLibraryLight", {"/l.lt2"}, _, _}] =
             calls(c)

    assert_no_handles(c)
  end

  test "face, hand and pose select the figure and load in one request", %{c: c} do
    figure = Scene.figure!("figure 2", server: c)

    for {fun, name, path} <- [
          {&Load.face/3, "LoadLibraryFace", "/f.fc2"},
          {&Load.hand/3, "LoadLibraryHand", "/h.hd2"},
          {&Load.pose/3, "LoadLibraryPose", "/p.pz2"}
        ] do
      before = Client.request_count(server: c)
      assert {:ok, :ok} = fun.(figure, path, server: c)
      # One batch, plus the release of the handle it looked up.
      assert Client.request_count(server: c) == before + 2
      assert {^name, args, "figure 2", _} = c |> calls() |> List.last()
      assert elem(args, 0) == path
    end

    assert_no_handles(c)
  end

  test "hand left: true sends 1, and no option sends only the path", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    {:ok, :ok} = Load.hand(figure, "/h.hd2", server: c)
    {:ok, :ok} = Load.hand(figure, "/h.hd2", left: true, server: c)
    {:ok, :ok} = Load.hand(figure, "/h.hd2", left: false, server: c)

    assert [
             {"LoadLibraryHand", {"/h.hd2"}, _, _},
             {"LoadLibraryHand", {"/h.hd2", 1}, _, _},
             {"LoadLibraryHand", {"/h.hd2", 0}, _, _}
           ] = calls(c)

    assert_no_handles(c)
  end

  test "material_collection and material_set call the actor and the material", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    [%Material{} = material | _] = Actor.materials!(actor, server: c)
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Load.material_collection(actor, "/m.mc6", server: c)
    assert {:ok, :ok} = Load.material_set(material, "/m.mt5", server: c)
    assert Client.request_count(server: c) == before + 4

    assert [{"LoadMaterialCollection", {"/m.mc6"}, _, _}, {"LoadMaterialSet", {"/m.mt5"}, _, _}] =
             calls(c)

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp calls(c) do
    {:ok, calls} = Client.call("FakeLibraryCalls", [], server: c)
    calls
  end
end
