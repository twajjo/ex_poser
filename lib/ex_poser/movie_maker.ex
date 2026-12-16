defmodule ExPoser.MovieMaker do
  @moduledoc """
  The scene's movie settings, on Poser's `MovieMakerType`: the frame range,
  frame rate, movie format and renderer, antialiasing, motion blur, and what
  Poser does after it renders the frames.

  There is no struct and no handle. Each setting is an atom key from
  `props/0`, read with `get/2` and set with `set/1`, `set/2` or `set/3`.
  Several keys are read or set in one batch. Keys and values are checked
  before anything is sent, so a bad one raises `ArgumentError` and changes
  nothing.

  `set` sends its keys in sorted order. If Poser rejects a setter, the
  batch stops there: the settings before it are set, the rest are not, and
  the error's `details.index` is that setter's position in sorted key order.

  Values by key:

    * `:output_start_frame` and `:output_end_frame` take an integer. Frames
      count from 0, so each is one less than the number in Poser's window.
    * `:frame_options` takes `{rate, increment}`, two integers
    * `:movie_format` takes an integer, an index into `output_formats/1`
    * `:movie_renderer` takes an integer, Poser's own code for the renderer
    * `:antialias`, `:auto_delete_frames`, `:auto_make_movie`,
      `:auto_open_folder` and `:auto_play_movie` are flags: an integer, `1`
      on and `0` off
    * `:motion_blur` takes `{on, amount}`, an integer flag and a number.
      Poser ignores the amount when `on` is `0`.
    * `:output_res_scale` takes a number. Poser can't read it back, so `get/2`
      raises for it and `settings/1` leaves it out.

  The movie's size follows the scene's, `:output_res` in `ExPoser.Render`.

      iex> :auto_make_movie in ExPoser.MovieMaker.props()
      true
  """

  alias ExPoser.{Batch, Error, Ref, Settings}

  # key => {getter, setter, kind}
  @props %{
    antialias: {"Antialias", "SetAntialias", :int},
    auto_delete_frames: {"GetAutoDeleteFrames", "SetAutoDeleteFrames", :int},
    auto_make_movie: {"GetAutoMakeMovie", "SetAutoMakeMovie", :int},
    auto_open_folder: {"GetAutoOpenFolder", "SetAutoOpenFolder", :int},
    auto_play_movie: {"GetAutoPlayMovie", "SetAutoPlayMovie", :int},
    frame_options: {"FrameOptions", "SetFrameOptions", :pair},
    motion_blur: {"MotionBlur", "SetMotionBlur", :flag_and_float},
    movie_format: {"MovieFormat", "SetMovieFormat", :int},
    movie_renderer: {"MovieRenderer", "SetMovieRenderer", :int},
    output_end_frame: {"OutputEndFrame", "SetOutputEndFrame", :int},
    output_res_scale: {nil, "SetOutputResScale", :float},
    output_start_frame: {"OutputStartFrame", "SetOutputStartFrame", :int}
  }

  @table %{target: :movie_maker, label: "MovieMaker", props: @props}

  @doc group: "Settings"
  @doc """
  Reads one movie setting (an atom from `props/0`) or several (a list of
  them, which gives a map from each key to its value), in one batch.
  Options: `:server`, `:timeout`. An unknown key or option raises
  `ArgumentError` before any request.

  ## Examples

      ExPoser.MovieMaker.get(:output_end_frame)
      #=> {:ok, 29}
      ExPoser.MovieMaker.get([:frame_options, :auto_make_movie])
      #=> {:ok, %{frame_options: {30, 1}, auto_make_movie: 1}}
  """
  @spec get(atom() | [atom()], keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(key_or_keys, opts \\ []), do: Settings.get(@table, key_or_keys, opts)

  @doc group: "Settings"
  @doc """
  Like `get/2`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.MovieMaker.get!(:output_end_frame)
      #=> 29
  """
  @spec get!(atom() | [atom()], keyword()) :: term()
  def get!(key_or_keys, opts \\ []), do: key_or_keys |> get(opts) |> Ref.unwrap!()

  @doc group: "Formats"
  @doc """
  The names of the movie formats Poser can write, in order. A format's
  position in the list, from 0, is its `:movie_format` value. Options:
  `:server`, `:timeout`.

  ## Examples

      ExPoser.MovieMaker.output_formats()
      #=> {:ok, ["MP4 (H.264-AAC)", "iPhone Movie (480x320)", ...]}
  """
  @spec output_formats(keyword()) :: {:ok, [String.t()]} | {:error, Error.t()}
  def output_formats(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])

    with {:ok, [formats]} <-
           Batch.new() |> Batch.call(:movie_maker, "OutputFormats") |> Batch.run(opts),
         do: {:ok, formats}
  end

  @doc group: "Formats"
  @doc """
  Like `output_formats/1`, but returns the list and raises `ExPoser.Error`
  on failure.

  ## Examples

      ExPoser.MovieMaker.output_formats!()
      #=> ["MP4 (H.264-AAC)", "iPhone Movie (480x320)", ...]
  """
  @spec output_formats!(keyword()) :: [String.t()]
  def output_formats!(opts \\ []), do: opts |> output_formats() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  The movie setting keys that `set/3` accepts, sorted. `get/2` reads all of
  them except `:output_res_scale`.

  ## Examples

      iex> :frame_options in ExPoser.MovieMaker.props()
      true
      iex> :nope in ExPoser.MovieMaker.props()
      false
  """
  @spec props() :: [atom()]
  def props, do: Settings.props(@table)

  @doc group: "Settings"
  @doc """
  Sets several movie settings (`set(%{key => value})`), in one batch. See
  the module doc for the value each key takes.

  ## Examples

      ExPoser.MovieMaker.set(%{output_start_frame: 0, output_end_frame: 9})
      #=> {:ok, :ok}
  """
  @spec set(map()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs) when is_map(attrs), do: set(attrs, [])

  @doc group: "Settings"
  @doc """
  Sets a map of settings with options (`set(map, opts)`), or one setting
  and value (`set(key, value)`). See `set/1`.

  ## Examples

      ExPoser.MovieMaker.set(%{output_end_frame: 9}, timeout: 5_000)
      #=> {:ok, :ok}
      ExPoser.MovieMaker.set(:auto_make_movie, 0)
      #=> {:ok, :ok}
  """
  @spec set(map(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  @spec set(atom(), term()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs, opts) when is_map(attrs) and is_list(opts), do: Settings.set(@table, attrs, opts)

  def set(key, value) when not is_map(key), do: set(key, value, [])

  @doc group: "Settings"
  @doc """
  Sets one setting and value, with options. See `set/1`.

  ## Examples

      ExPoser.MovieMaker.set(:motion_blur, {1, 0.5}, timeout: 5_000)
      #=> {:ok, :ok}
  """
  @spec set(atom(), term(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(key, value, opts), do: set(%{key => value}, opts)

  @doc group: "Settings"
  @doc """
  Like `set/1`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.MovieMaker.set!(%{output_end_frame: 9})
      #=> :ok
  """
  @spec set!(map()) :: :ok
  def set!(attrs) when is_map(attrs), do: attrs |> set() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.MovieMaker.set!(:auto_make_movie, 0)
      #=> :ok
  """
  @spec set!(map(), keyword()) :: :ok
  @spec set!(atom(), term()) :: :ok
  def set!(attrs_or_key, opts_or_value), do: attrs_or_key |> set(opts_or_value) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/3`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.MovieMaker.set!(:auto_make_movie, 0, timeout: 5_000)
      #=> :ok
  """
  @spec set!(atom(), term(), keyword()) :: :ok
  def set!(key, value, opts), do: key |> set(value, opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads every movie setting except `:output_res_scale` in one batch, as a
  map from each key to its value. The map can be given back to `set/1`, with
  one exception: if blur was off, its amount isn't put back, because Poser
  ignores the amount then. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.MovieMaker.settings()
      #=> {:ok, %{output_start_frame: 0, output_end_frame: 29, frame_options: {30, 1}, ...}}
  """
  @spec settings(keyword()) :: {:ok, %{atom() => term()}} | {:error, Error.t()}
  def settings(opts \\ []), do: Settings.settings(@table, opts)

  @doc group: "Settings"
  @doc """
  Like `settings/1`, but returns the map and raises `ExPoser.Error` on failure.

  ## Examples

      before = ExPoser.MovieMaker.settings!()
      ExPoser.MovieMaker.set!(before)
      #=> :ok
  """
  @spec settings!(keyword()) :: %{atom() => term()}
  def settings!(opts \\ []), do: opts |> settings() |> Ref.unwrap!()

  @doc false
  # The setting table, for the test that checks its names against Poser's API.
  @spec table() :: %{atom() => {String.t() | nil, String.t(), Settings.kind()}}
  def table, do: @props
end
