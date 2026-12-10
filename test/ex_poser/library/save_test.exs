defmodule ExPoser.Library.SaveTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Figure, Material, Scene}
  alias ExPoser.Library.Save

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bad arguments raise before any request", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    actor = %Actor{internal: "chest", name: "chest"}
    material = %Material{owner: actor, name: "Skin"}
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> Save.camera("/c.cm2", frames: {-1, 2}, server: c) end
    assert_raise ArgumentError, fn -> Save.camera("/c.cm2", frames: [0, 2], server: c) end
    assert_raise ArgumentError, fn -> Save.camera(<<255>>, server: c) end
    assert_raise ArgumentError, fn -> Save.light("/l.lt2", nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Save.preview("/p.png", frames: {0, 1}, server: c) end
    assert_raise ArgumentError, fn -> Save.pose(figure, "/p.pz2", frames: {0, 10}, server: c) end

    assert_raise ArgumentError, fn ->
      Save.pose(figure, "/p.pz2", include_morphs: 1, server: c)
    end

    assert_raise ArgumentError, fn -> Save.pose(figure, <<255>>, server: c) end
    assert_raise ArgumentError, fn -> Save.pose(actor, "/p.pz2", server: c) end
    assert_raise ArgumentError, fn -> Save.face(actor, "/f.fc2", server: c) end
    assert_raise ArgumentError, fn -> Save.figure(actor, "/f.cr2", server: c) end
    assert_raise ArgumentError, fn -> Save.hand(actor, "/h.hd2", server: c) end
    assert_raise ArgumentError, fn -> Save.hand(figure, "/h.hd2", frames: {0, -3}, server: c) end
    assert_raise ArgumentError, fn -> Save.figure(figure, "/f.cr2", frames: {0, 1}, server: c) end
    assert_raise ArgumentError, fn -> Save.hair(figure, "/h.hr2", server: c) end
    assert_raise ArgumentError, fn -> Save.prop(figure, "/p.pp2", server: c) end
    assert_raise ArgumentError, fn -> Save.hair(actor, <<255>>, server: c) end
    assert_raise ArgumentError, fn -> Save.prop(actor, <<255>>, server: c) end
    assert_raise ArgumentError, fn -> Save.hair(actor, "/h.hr2", nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Save.prop(actor, "/p.pp2", nope: 1, server: c) end
    assert_raise ArgumentError, fn -> Save.material_collection(figure, "/m.mc6", server: c) end
    assert_raise ArgumentError, fn -> Save.material_collection(material, "/m.mc6", server: c) end
    assert_raise ArgumentError, fn -> Save.material_set(actor, "/m.mt5", server: c) end
    assert_raise ArgumentError, fn -> Save.material_collection(actor, <<255>>, server: c) end
    assert_raise ArgumentError, fn -> Save.material_set(material, <<255>>, server: c) end

    assert_raise ArgumentError, fn ->
      Save.material_collection(actor, "/m.mc6", nope: 1, server: c)
    end

    assert_raise ArgumentError, fn ->
      Save.material_set(material, "/m.mt5", nope: 1, server: c)
    end

    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "bang forms", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    assert Save.camera!(Path.join(dir, "c.cm2"), server: c) == :ok
    assert Save.face!(figure, Path.join(dir, "f.fc2"), server: c) == :ok
    assert Save.figure!(figure, Path.join(dir, "g.cr2"), server: c) == :ok
    assert Save.hair!(actor, Path.join(dir, "r.hr2"), server: c) == :ok
    assert Save.hand!(figure, Path.join(dir, "h.hd2"), server: c) == :ok
    assert Save.light!(Path.join(dir, "l.lt2"), server: c) == :ok
    assert Save.pose!(figure, Path.join(dir, "p.pz2"), server: c) == :ok
    assert Save.preview!(Path.join(dir, "v.png"), server: c) == :ok
    assert Save.prop!(actor, Path.join(dir, "q.pp2"), server: c) == :ok
    [material | _] = Actor.materials!(actor, server: c)
    assert Save.material_collection!(actor, Path.join(dir, "m.mc6"), server: c) == :ok
    assert Save.material_set!(material, Path.join(dir, "m.mt5"), server: c) == :ok
    assert length(calls(c)) == 11
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "camera, light and preview save the scene", %{c: c, tmp_dir: dir} do
    camera = Path.join(dir, "c.cm2")
    light = Path.join(dir, "l.lt2")
    preview = Path.join(dir, "v.png")
    # Each is one batch (the scene is looked up in it) plus a release.
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Save.camera(camera, server: c)
    assert {:ok, :ok} = Save.light(light, server: c)
    assert {:ok, :ok} = Save.preview(preview, server: c)
    assert Client.request_count(server: c) == before + 6

    assert [
             {"SaveLibraryCamera", {^camera}, _, _},
             {"SaveLibraryLight", {^light}, _, _},
             {"SaveLibraryPreview", {^preview}, _, _}
           ] = calls(c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "face, figure, hand and pose select the figure and save in one request", %{
    c: c,
    tmp_dir: dir
  } do
    figure = Scene.figure!("figure 2", server: c)

    for {fun, name, file} <- [
          {&Save.face/3, "SaveLibraryFace", "f.fc2"},
          {&Save.figure/3, "SaveLibraryFigure", "g.cr2"},
          {&Save.hand/3, "SaveLibraryHand", "h.hd2"},
          {&Save.pose/3, "SaveLibraryPose", "p.pz2"}
        ] do
      path = Path.join(dir, file)
      before = Client.request_count(server: c)
      assert {:ok, :ok} = fun.(figure, path, server: c)
      # One batch, plus the release of the handle it looked up.
      assert Client.request_count(server: c) == before + 2
      assert {^name, args, "figure 2", _} = c |> calls() |> List.last()
      assert args == {path}
    end

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "frames sends 1, start and end", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    [cam, cam2, lt, fc, hd] = for f <- ~w(c.cm2 c2.cm2 l.lt2 f.fc2 h.hd2), do: Path.join(dir, f)
    {:ok, :ok} = Save.camera(cam, frames: {0, 10}, server: c)
    {:ok, :ok} = Save.light(lt, frames: {2, 5}, server: c)
    {:ok, :ok} = Save.face(figure, fc, frames: {1, 3}, server: c)
    {:ok, :ok} = Save.hand(figure, hd, frames: {4, 8}, server: c)
    {:ok, :ok} = Save.camera(cam2, server: c)

    assert [
             {"SaveLibraryCamera", {^cam, 1, 0, 10}, _, _},
             {"SaveLibraryLight", {^lt, 1, 2, 5}, _, _},
             {"SaveLibraryFace", {^fc, 1, 1, 3}, _, _},
             {"SaveLibraryHand", {^hd, 1, 4, 8}, _, _},
             {"SaveLibraryCamera", {^cam2}, _, _}
           ] = calls(c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "hair and prop select the actor and save in one request", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)

    # hip is current at start, so hair saves chest; prop then saves hip,
    # which hair's select left not current. Each save needs its own select.
    for {fun, name, file, actor_name} <- [
          {&Save.hair/3, "SaveLibraryHair", "r.hr2", "chest"},
          {&Save.prop/3, "SaveLibraryProp", "q.pp2", "hip"}
        ] do
      actor = Figure.actor!(figure, actor_name, server: c)
      path = Path.join(dir, file)
      before = Client.request_count(server: c)
      assert {:ok, :ok} = fun.(actor, path, server: c)
      # One batch, plus the release of the handle it looked up.
      assert Client.request_count(server: c) == before + 2
      # The recorded save has the actor current: it was selected first.
      assert {^name, {^path}, _, ^actor_name} = c |> calls() |> List.last()
    end

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "material_collection saves only flagged materials", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    # The fake gives an actor one material, so the save is made twice: with
    # nothing flagged the file is empty, and with the material flagged it
    # holds that material's name. A save of every material or of none fails one.
    [material] = Actor.materials!(actor, server: c)
    none = Path.join(dir, "none.mc6")
    path = Path.join(dir, "m.mc6")
    assert {:ok, :ok} = Save.material_collection(actor, none, server: c)
    assert File.read!(none) == ""
    assert {:ok, _} = Material.set(material, :selected, 1, server: c)
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Save.material_collection(actor, path, server: c)
    # One batch, plus the release of the handle it looked up.
    assert Client.request_count(server: c) == before + 2
    assert File.read!(path) == material.name <> "\n"
    assert {"SaveMaterialCollection", {^path}, _, _} = c |> calls() |> List.last()
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "material_set saves the material", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    [material | _] = Actor.materials!(actor, server: c)
    path = Path.join(dir, "m.mt5")
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Save.material_set(material, path, server: c)
    # One batch, plus the release of the handle it looked up.
    assert Client.request_count(server: c) == before + 2
    assert File.exists?(path)
    assert {"SaveMaterialSet", {^path}, _, _} = c |> calls() |> List.last()
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "pose include_morphs and frames send in Poser's order", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    p = Path.join(dir, "p.pz2")
    {:ok, :ok} = Save.pose(figure, p, server: c)
    {:ok, :ok} = Save.pose(figure, p, include_morphs: true, server: c)
    {:ok, :ok} = Save.pose(figure, p, include_morphs: false, server: c)
    {:ok, :ok} = Save.pose(figure, p, include_morphs: true, frames: {0, 10}, server: c)

    assert [
             {"SaveLibraryPose", {^p}, _, _},
             {"SaveLibraryPose", {^p, 1}, _, _},
             {"SaveLibraryPose", {^p, 0}, _, _},
             {"SaveLibraryPose", {^p, 1, 1, 0, 10}, _, _}
           ] = calls(c)

    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "saves write the file and its png", %{c: c, tmp_dir: dir} do
    figure = Scene.figure!("figure 1", server: c)
    actor = Figure.actor!(figure, "hip", server: c)
    path = Path.join(dir, "walk.pz2")
    assert {:ok, :ok} = Save.pose(figure, path, server: c)
    assert File.exists?(path)
    assert File.exists?(Path.join(dir, "walk.png"))

    [material | _] = Actor.materials!(actor, server: c)

    for {fun, target, file} <- [
          {&Save.hair/3, actor, "r.hr2"},
          {&Save.material_collection/3, actor, "m.mc6"},
          {&Save.material_set/3, material, "m.mt5"},
          {&Save.prop/3, actor, "q.pp2"}
        ] do
      assert {:ok, :ok} = fun.(target, Path.join(dir, file), server: c)
      assert File.exists?(Path.join(dir, file))
      assert File.exists?(Path.join(dir, Path.rootname(file) <> ".png"))
    end

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp calls(c) do
    {:ok, calls} = Client.call("FakeLibraryCalls", [], server: c)
    calls
  end
end
