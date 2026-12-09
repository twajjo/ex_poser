defmodule ExPoser.Library.SaveTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Client, Figure, Scene}
  alias ExPoser.Library.Save

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bad arguments raise before any request", %{c: c} do
    figure = Scene.figure!("figure 1", server: c)
    actor = %Actor{internal: "chest", name: "chest"}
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
    assert length(calls(c)) == 9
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

    for {fun, file} <- [{&Save.hair/3, "r.hr2"}, {&Save.prop/3, "q.pp2"}] do
      assert {:ok, :ok} = fun.(actor, Path.join(dir, file), server: c)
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
