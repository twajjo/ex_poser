defmodule ExPoser.LiveMovieMakerTest do
  @moduledoc """
  Movie settings and numbered stills against a real Poser with the add-on
  deployed. Excluded by default; run with `mix test --only poser`. The tests
  put back the settings they change. Motion blur is only read, because Poser
  ignores the amount when blur is off, so it might not be put back.

  The stills test may move Poser's current frame. It leaves
  `ex_poser_live_0001.png` and `ex_poser_live_0002.png` in Poser's render
  folder and overwrites them each run: the bridge has no way to delete a file.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, MovieMaker, Render}

  @moduletag :poser

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "movie settings are set, read back and restored", %{c: c} do
    orig = MovieMaker.settings!(server: c)
    formats = MovieMaker.output_formats!(server: c)
    IO.puts("settings: #{inspect(orig)}")
    IO.puts("formats: #{inspect(formats)}")
    assert {on, amount} = orig.motion_blur
    assert is_integer(on) and is_number(amount)

    changes = %{
      auto_make_movie: 1 - orig.auto_make_movie,
      frame_options: {24, 2},
      movie_format: length(formats) - 1,
      output_end_frame: orig.output_end_frame + 1
    }

    try do
      :ok = MovieMaker.set!(changes, server: c)
      assert MovieMaker.get!(Map.keys(changes), server: c) == changes
    after
      orig |> Map.take(Map.keys(changes)) |> MovieMaker.set!(server: c)
    end

    assert MovieMaker.settings!(server: c) == orig
    assert {:ok, %{"handles" => 0}} = Client.stats(server: c)
  end

  test "render_images writes two numbered stills", %{c: c} do
    keys = [:auto_make_movie, :output_start_frame, :output_end_frame]
    orig = MovieMaker.get!(keys, server: c)
    orig_res = Render.get!(:output_res, server: c)
    before = Render.files!(server: c)

    try do
      MovieMaker.set!(%{auto_make_movie: 0, output_start_frame: 0, output_end_frame: 1},
        server: c
      )

      Render.set!(:output_res, {320, 240}, server: c)
      path = Render.cache_location!(server: c) <> "\\ex_poser_live_0000.png"
      assert MovieMaker.render_images(path, server: c) == {:ok, :ok}
    after
      Render.set!(:output_res, orig_res, server: c)
      MovieMaker.set!(orig, server: c)
    end

    written = Render.files!(server: c) -- before
    IO.puts("written: #{inspect(written)}")
    assert Enum.map(written, & &1.name) == ["ex_poser_live_0001.png", "ex_poser_live_0002.png"]
    assert MovieMaker.get!(keys, server: c) == orig
    assert {:ok, %{"handles" => 0}} = Client.stats(server: c)
  end
end
