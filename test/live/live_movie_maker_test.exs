defmodule ExPoser.LiveMovieMakerTest do
  @moduledoc """
  Movie settings against a real Poser with the add-on deployed. Excluded by
  default; run with `mix test --only poser`. The test puts back the settings
  it changes. Motion blur is only read, because Poser ignores the amount
  when blur is off, so it might not be put back.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, MovieMaker}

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
end
