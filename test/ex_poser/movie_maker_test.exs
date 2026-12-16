defmodule ExPoser.MovieMakerTest do
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Batch, Client, MovieMaker}

  doctest ExPoser.MovieMaker

  setup do
    server = start_standalone()
    %{c: start_client(server.session)}
  end

  test "bang forms", %{c: c} do
    assert MovieMaker.get!(:output_end_frame, server: c) == 29
    assert MovieMaker.set!(:output_end_frame, 5, server: c) == :ok
    assert MovieMaker.set!(%{output_end_frame: 7}, server: c) == :ok
    assert MovieMaker.settings!(server: c).output_end_frame == 7
    assert_no_handles(c)
  end

  test "get reads one key and a list", %{c: c} do
    assert MovieMaker.get(:frame_options, server: c) == {:ok, {30, 1}}

    assert MovieMaker.get([:motion_blur, :auto_make_movie], server: c) ==
             {:ok, %{motion_blur: {0, 0.5}, auto_make_movie: 1}}

    assert_no_handles(c)
  end

  test "invalid keys and values raise before any request", %{c: c} do
    before = Client.request_count(server: c)

    bad = [
      nope: 1,
      auto_make_movie: false,
      frame_options: 24,
      motion_blur: 1,
      motion_blur: {true, 0.5},
      motion_blur: {1, "0.5"},
      output_res_scale: "half"
    ]

    for {key, value} <- bad do
      assert_raise ArgumentError, fn -> MovieMaker.set(key, value, server: c) end
    end

    assert_raise ArgumentError, fn -> MovieMaker.get(:nope, server: c) end
    assert Client.request_count(server: c) == before
  end

  test "output_formats lists the movie formats", %{c: c} do
    assert {:ok, ["MP4 (H.264-AAC)" | _] = formats} = MovieMaker.output_formats(server: c)
    assert MovieMaker.output_formats!(server: c) == formats
    assert_no_handles(c)
  end

  test "output_res_scale can be set but not read", %{c: c} do
    assert MovieMaker.set(:output_res_scale, 1, server: c) == {:ok, :ok}

    assert_raise ArgumentError, ~r/set-only/, fn ->
      MovieMaker.get(:output_res_scale, server: c)
    end

    refute Map.has_key?(MovieMaker.settings!(server: c), :output_res_scale)
    assert_no_handles(c)
  end

  test "props table names exist in priv/poser_api.json" do
    methods =
      "priv/poser_api.json"
      |> File.read!()
      |> JSON.decode!()
      |> get_in(["classes", "MovieMakerType", "methods"])
      |> Enum.map(& &1["name"])

    for {_key, {getter, setter, _kind}} <- MovieMaker.table() do
      assert getter == nil or getter in methods
      assert setter in methods
    end
  end

  @tag :tmp_dir
  test "render_images changes no settings", %{c: c, tmp_dir: dir} do
    MovieMaker.set!(:output_end_frame, 0, server: c)
    before = MovieMaker.settings!(server: c)
    assert MovieMaker.render_images!(Path.join(dir, "shot_0000.png"), server: c) == :ok
    assert MovieMaker.settings!(server: c) == before
    assert_no_handles(c)
  end

  test "render_images checks its arguments before any request", %{c: c} do
    before = Client.request_count(server: c)

    for {path, opts} <- [
          {~c"shot_0000.png", []},
          {"shot_0000.jpg", [compression: "high"]},
          {"shot_0000.png", [timeout: :soon]},
          {"shot_0000.png", [rotate: 90]}
        ] do
      assert_raise ArgumentError, fn ->
        MovieMaker.render_images(path, [server: c] ++ opts)
      end
    end

    assert Client.request_count(server: c) == before
  end

  @tag :tmp_dir
  test "render_images sends :compression only when given", %{c: c, tmp_dir: dir} do
    MovieMaker.set!(:output_end_frame, 0, server: c)
    path = Path.join(dir, "shot_0000.jpg")

    assert MovieMaker.render_images(path, server: c) == {:ok, :ok}
    assert last_render_images(c) == {path}
    assert MovieMaker.render_images(path, compression: 90, server: c) == {:ok, :ok}
    assert last_render_images(c) == {path, 90}
    assert_no_handles(c)
  end

  @tag :tmp_dir
  test "render_images writes the frame range as numbered stills", %{c: c, tmp_dir: dir} do
    MovieMaker.set!(%{output_start_frame: 2, output_end_frame: 4}, server: c)
    path = Path.join(dir, "shot_0000.png")

    assert MovieMaker.render_images(path, timeout: :infinity, server: c) == {:ok, :ok}
    assert Enum.sort(File.ls!(dir)) == ["shot_0003.png", "shot_0004.png", "shot_0005.png"]
    assert_no_handles(c)
  end

  test "set round-trips each kind", %{c: c} do
    attrs = %{movie_format: 8, frame_options: {24, 2}, motion_blur: {1, 1}}
    assert MovieMaker.set(attrs, server: c) == {:ok, :ok}

    assert MovieMaker.get(Map.keys(attrs), server: c) ==
             {:ok, %{attrs | motion_blur: {1, 1.0}}}

    assert_no_handles(c)
  end

  test "settings then set changes nothing", %{c: c} do
    first = MovieMaker.settings!(server: c)
    assert map_size(first) == 11
    assert MovieMaker.set!(first, server: c) == :ok
    assert MovieMaker.settings!(server: c) == first
    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  defp last_render_images(c) do
    [args] =
      Batch.new() |> Batch.call(:movie_maker, "FakeLastRenderImages") |> Batch.run!(server: c)

    args
  end
end
