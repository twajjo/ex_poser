defmodule ExPoser.RenderTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, Error, Render}
  alias ExPoser.Render.Files

  doctest ExPoser.Render

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "an old add-on gives the redeploy error" do
    assert {:error, %Error{kind: :bad_request, message: message}} =
             Files.old_bridge_error({:error, %Error{kind: :bad_request, message: "x"}})

    assert message =~ "redeploy"
    assert Files.old_bridge_error({:ok, 1}) == {:ok, 1}
    python = {:error, %Error{kind: :python, class: "OSError"}}
    assert Files.old_bridge_error(python) == python
  end

  test "an unknown engine code passes through", %{c: c} do
    assert {:ok, :ok} = Render.set(:engine, 7, server: c)
    assert {:ok, 7} = Render.get(:engine, server: c)
    assert_no_handles(c)
  end

  test "bang forms", %{c: c} do
    assert Render.get!(:engine, server: c) == :firefly
    assert Render.set!(:on_black, 1, server: c) == :ok
    assert Render.set!(%{on_black: 0}, server: c) == :ok
    assert_no_handles(c)
  end

  test "bang forms for the render folder", %{c: c} do
    folder = Render.cache_location!(server: c)
    File.write!(Path.join(folder, "a.txt"), "abc")
    assert [%{name: "a.txt"}] = Render.files!(server: c)
    assert Render.read_file!("a.txt", server: c) == "abc"
    assert_raise ExPoser.Error, fn -> Render.read_file!("../x", server: c) end
  end

  test "cache_location is Poser's render folder", %{c: c} do
    assert {:ok, folder} = Render.cache_location(server: c)
    assert File.dir?(folder)
    assert Path.basename(folder) =~ "ex_poser_fake_render_"
  end

  test "empty map and empty list send nothing", %{c: c} do
    before = Client.request_count(server: c)
    assert {:ok, :ok} = Render.set(%{}, server: c)
    assert {:ok, %{}} = Render.get([], server: c)
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "files and read_file check their arguments before any request", %{c: c} do
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> Render.files(timeout: -1, server: c) end
    assert_raise ArgumentError, fn -> Render.read_file("x", timeout: :soon, server: c) end
    assert_raise ArgumentError, fn -> Render.read_file(<<0xFF>>, server: c) end
    assert Client.request_count(server: c) == before
  end

  test "files lists the render folder", %{c: c} do
    assert {:ok, []} = Render.files(server: c)
    assert scene_render(c) == [0]
    assert {:ok, [%{name: name, size: size, mtime: %DateTime{}}]} = Render.files(server: c)
    assert name =~ ~r/\.exr$/
    assert size == byte_size(File.read!(Path.join(Render.cache_location!(server: c), name)))
    assert_no_handles(c)
  end

  test "get reads one key and a list", %{c: c} do
    assert {:ok, :firefly} = Render.get(:engine, server: c)

    assert {:ok, %{output_res: {640, 480}, background_color: {0.5, 0.5, 0.5}}} =
             Render.get([:output_res, :background_color], server: c)

    assert_no_handles(c)
  end

  test "invalid values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    bad = [
      {:nope, 1},
      {:on_black, nil},
      {:engine, :bogus},
      {:shadow_color, {1, 2}},
      {:output_res, {1920.0, 1080}},
      {:background_image, 5},
      {:resolution, {72, :mm}},
      {:resolution, {"72", :cm}}
    ]

    for {key, value} <- bad do
      assert_raise ArgumentError, fn -> Render.set(key, value, server: c) end
    end

    assert_raise ArgumentError, fn -> Render.get(:nope, server: c) end
    assert Client.request_count(server: c) == before
    assert_no_handles(c)
  end

  test "props table names exist in priv/poser_api.json" do
    methods =
      "priv/poser_api.json"
      |> File.read!()
      |> JSON.decode!()
      |> get_in(["classes", "SceneType", "methods"])
      |> Enum.map(& &1["name"])

    assert length(Render.props()) == 23
    assert Render.props() == Enum.sort(Render.props())

    for {_key, {getter, setter, _kind}} <- Render.table() do
      assert getter in methods
      assert setter in methods
    end
  end

  test "read_file reads in chunks", %{c: c} do
    folder = Render.cache_location!(server: c)

    for {name, content} <- [{"six.txt", "abcdef"}, {"seven.txt", "abcdefg"}] do
      File.write!(Path.join(folder, name), content)
      assert {:ok, ^content} = Render.read_file(name, chunk: 3, server: c)
    end

    assert_raise ArgumentError, fn -> Render.read_file("six.txt", chunk: 0, server: c) end
  end

  test "read_file refuses a path outside the render folder", %{c: c} do
    assert {:error, %Error{kind: :python, class: "PermissionError"}} =
             Render.read_file("../x", server: c)
  end

  test "read_file returns the whole file", %{c: c} do
    assert scene_render(c) == [0]
    folder = Render.cache_location!(server: c)
    [%{name: name}] = Render.files!(server: c)
    assert {:ok, bytes} = Render.read_file(name, server: c)
    assert bytes == File.read!(Path.join(folder, name))
    assert {:ok, ^bytes} = Render.read_file(Path.join(folder, name), server: c)
  end

  test "render returns the file it added", %{c: c} do
    assert {:ok, %{path: path, name: name, size: size}} = Render.render(server: c)
    assert byte_size(File.read!(path)) == size
    assert [%{name: ^name}] = Render.files!(server: c)
    assert_no_handles(c)
  end

  test "render takes a timeout", %{c: c} do
    assert {:ok, %{}} = Render.render(timeout: :infinity, server: c)
    assert_raise ArgumentError, fn -> Render.render(timeout: :soon, server: c) end
    assert_no_handles(c)
  end

  test "render with no new file is not_found", %{c: c} do
    fake_render_files(c, 0)
    assert {:error, %Error{kind: :not_found, message: message}} = Render.render(server: c)
    assert message =~ "the render added no file to"
    assert_no_handles(c)
  end

  test "render with two new files is ambiguous", %{c: c} do
    fake_render_files(c, 2)

    assert {:error, %Error{kind: :ambiguous, details: %{files: [%{name: _}, %{name: _}]}}} =
             Render.render(server: c)

    assert_no_handles(c)
  end

  test "render! returns the file or raises", %{c: c} do
    assert %{name: _} = Render.render!(server: c)
    fake_render_files(c, 0)
    assert_raise Error, fn -> Render.render!(server: c) end
    assert_no_handles(c)
  end

  test "save_image checks its arguments before any request", %{c: c} do
    before = Client.request_count(server: c)
    assert_raise ArgumentError, fn -> Render.save_image("gif", "x.gif", server: c) end
    assert_raise ArgumentError, fn -> Render.save_image("png", ~c"x.png", server: c) end

    assert_raise ArgumentError, fn ->
      Render.save_image("png", "x.png", compression: :lzw, server: c)
    end

    assert_raise ArgumentError, fn ->
      Render.save_image("tif", "x.tif", compression: :nope, server: c)
    end

    assert_raise ArgumentError, fn ->
      Render.save_image("jpg", "x.jpg", compression: "high", server: c)
    end

    assert Client.request_count(server: c) == before
  end

  test "save_image takes a TIFF compression atom", %{c: c} do
    path = Path.join(Render.cache_location!(server: c), "copy.tif")
    assert {:ok, :ok} = Render.save_image("tif", path, compression: :lzw, server: c)
    assert last_save_image(c) == {"tif", path, 16_384}
    assert_no_handles(c)
  end

  test "save_image writes a named copy", %{c: c} do
    path = Path.join(Render.cache_location!(server: c), "copy.png")
    assert {:ok, :ok} = Render.save_image("png", path, server: c)
    assert last_save_image(c) == {"png", path, 0}
    assert {:ok, bytes} = Render.read_file("copy.png", server: c)
    assert bytes == File.read!(path)
    assert Render.save_image!("jpg", path, compression: 90, server: c) == :ok
    assert last_save_image(c) == {"jpg", path, 90}
    assert_no_handles(c)
  end

  test "set round-trips each kind", %{c: c} do
    attrs = %{
      engine: :superfly,
      output_res: {1920, 1080},
      shadow_color: {0, 0, 1},
      background_image: "C:/bg.png",
      on_black: 1
    }

    assert {:ok, :ok} = Render.set(attrs, server: c)

    assert {:ok, read} = Render.get(Map.keys(attrs), server: c)
    assert read == %{attrs | shadow_color: {0.0, 0.0, 1.0}}
    assert_no_handles(c)
  end

  test "set takes a resolution with or without a unit", %{c: c} do
    assert {:ok, :ok} = Render.set(:resolution, 150, server: c)
    assert {:ok, 150.0} = Render.get(:resolution, server: c)
    assert {:ok, :ok} = Render.set(:resolution, {2, :cm}, server: c)
    assert {:ok, 2.0} = Render.get(:resolution, server: c)
    assert_no_handles(c)
  end

  test "settings leaves out nil values", %{c: c} do
    fake_none_getters(c, 1)
    settings = Render.settings!(server: c)

    for key <- [:cast_shadows, :ignore_shader_trees, :ground_shadows] do
      refute Map.has_key?(settings, key)
    end

    assert Render.set!(settings, server: c) == :ok
    fake_none_getters(c, 0)
    assert_no_handles(c)
  end

  test "settings reads every key in one request", %{c: c} do
    before = Client.request_count(server: c)
    Render.get!(:engine, server: c)
    one_get = Client.request_count(server: c) - before

    before = Client.request_count(server: c)
    assert {:ok, settings} = Render.settings(server: c)
    assert Client.request_count(server: c) - before == one_get
    assert settings |> Map.keys() |> Enum.sort() == Render.props()
    assert_no_handles(c)
  end

  test "settings then set changes nothing", %{c: c} do
    first = Render.settings!(server: c)
    assert Render.set!(first, server: c) == :ok
    assert Render.settings!(server: c) == first
    assert_no_handles(c)
  end

  test "two renders give two files", %{c: c} do
    first = Render.render!(server: c)
    second = Render.render!(server: c)
    assert first.name != second.name
    assert length(Render.files!(server: c)) == 2
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp fake_none_getters(c, on) do
    Batch.new() |> Batch.call(:scene, "SetFakeNoneGetters", [on]) |> Batch.run!(server: c)
  end

  defp fake_render_files(c, n) do
    Batch.new() |> Batch.call(:scene, "SetFakeRenderFiles", [n]) |> Batch.run!(server: c)
  end

  defp last_save_image(c) do
    [args] = Batch.new() |> Batch.call(:scene, "FakeLastSaveImage") |> Batch.run!(server: c)
    args
  end

  defp scene_render(c) do
    Batch.new() |> Batch.call(:scene, "Render") |> Batch.run!(server: c)
  end
end
