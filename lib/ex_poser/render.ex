defmodule ExPoser.Render do
  @moduledoc """
  The scene's render settings: the renderer, output size and frame range,
  resolution, background and the render flags.
  [Rendering](rendering.md) explains the keys, presets and units.

  There is no struct and no handle. Each setting is an atom key from
  `props/0`, read with `get/2` and set with `set/1`, `set/2` or `set/3`.
  Several keys are read or set in one batch. Keys and values are checked
  before anything is sent, so a bad one raises `ArgumentError` and changes
  nothing.

  `set` sends its keys in sorted order. If Poser rejects a setter, the
  batch stops there: the settings before it are set, the rest are not, and
  the error's `details.index` is that setter's position in sorted key order.

  The renderer (`:engine`) is one of `:preview`, `:firefly`, `:poser4`,
  `:sketch` or `:superfly`. A renderer code ExPoser doesn't know reads back
  as an integer, and an integer is passed through when set.

  `render/1` runs Poser's `Render()` with the current settings, waits for
  it to finish, and returns the file it wrote to Poser's render folder.
  Poser's main thread is busy while it renders, so other requests wait.
  Don't change the scene from elsewhere (another process or Poser's own
  window) until `render/1` returns.

  `cache_location/1`, `files/1` and `read_file/2` find and fetch the files
  in the render folder. Nothing outside that folder can be read.

      iex> :engine in ExPoser.Render.props()
      true
  """

  alias ExPoser.{Batch, Client, Const, Error, Ref, Settings}

  @default_chunk 4 * 1024 * 1024
  @image_formats ~w(bmp jpg pct png tif)
  @max_chunk 16 * 1024 * 1024
  @render_timeout 1_800_000
  @redeploy "the Poser add-on is too old for this call: " <>
              "redeploy it (scripts/deploy_addon.sh) and restart Poser"

  # key => {getter, setter, kind}
  @props %{
    anti_aliased: {"RenderAntiAliased", "SetRenderAntiAliased", :int},
    background_color: {"BackgroundColor", "SetBackgroundColor", :color},
    background_image: {"BackgroundImage", "SetBackgroundImage", :string},
    background_movie: {"BackgroundMovie", "SetBackgroundMovie", :string},
    bump_maps: {"RenderBumpMaps", "SetRenderBumpMaps", :int},
    cast_shadows: {"RenderCastShadows", "SetRenderCastShadows", :int},
    dim_autoscale: {"RenderDimAutoscale", "SetRenderDimAutoscale", :int},
    engine: {"CurrentRenderEngine", "SetCurrentRenderEngine", {:enum, :render_engine_code}},
    foreground_color: {"ForegroundColor", "SetForegroundColor", :color},
    ground_color: {"GroundColor", "SetGroundColor", :color},
    ground_shadows: {"GroundShadows", "SetGroundShadows", :int},
    ignore_shader_trees: {"RenderIgnoreShaderTrees", "SetRenderIgnoreShaderTrees", :int},
    on_bg_color: {"RenderOnBGColor", "SetRenderOnBGColor", :int},
    on_bg_pict: {"RenderOnBGPict", "SetRenderOnBGPict", :int},
    on_black: {"RenderOnBlack", "SetRenderOnBlack", :int},
    output_range: {"OutputRange", "SetOutputRange", :pair},
    output_res: {"OutputRes", "SetOutputRes", :pair},
    over_type: {"RenderOverType", "SetRenderOverType", :int},
    resolution: {"Resolution", "SetResolution", :resolution},
    resolution_scale: {"ResolutionScale", "SetResolutionScale", :int},
    shadow_color: {"ShadowColor", "SetShadowColor", :color},
    texture_maps: {"RenderTextureMaps", "SetRenderTextureMaps", :int},
    to_new_window: {"RenderToNewWindow", "SetRenderToNewWindow", :int}
  }

  @table %{target: :scene, label: "render", props: @props}

  @doc group: "Files"
  @doc """
  The full path of Poser's render folder, where each render's file goes
  (Poser's `RenderCacheLocation()`). Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Render.cache_location()
      #=> {:ok, "F:\\\\ProgramData\\\\Poser14\\\\RenderCache"}
  """
  @spec cache_location(keyword()) :: {:ok, String.t()} | {:error, Error.t()}
  def cache_location(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    Client.call("RenderCacheLocation", [], opts)
  end

  @doc group: "Files"
  @doc """
  Like `cache_location/1`, but returns the path and raises `ExPoser.Error`
  on failure.
  """
  @spec cache_location!(keyword()) :: String.t()
  def cache_location!(opts \\ []), do: opts |> cache_location() |> Ref.unwrap!()

  @doc group: "Files"
  @doc """
  The files directly in Poser's render folder, sorted by name, each as a
  map with its `:name`, `:size` in bytes and `:mtime` (a UTC `DateTime`,
  to the second). Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Render.files()
      #=> {:ok, [%{name: "2026-11-30_20h22m05s.exr", size: 3145728, mtime: ~U[2026-11-30 20:22:11Z]}]}
  """
  @spec files(keyword()) ::
          {:ok, [%{name: String.t(), size: non_neg_integer(), mtime: DateTime.t()}]}
          | {:error, Error.t()}
  def files(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    check_timeout!(opts[:timeout])

    with {:ok, entries} <- opts |> Client.list_render_files() |> old_bridge_error() do
      {:ok, Enum.map(entries, &file_entry/1)}
    end
  end

  @doc group: "Files"
  @doc "Like `files/1`, but returns the list and raises `ExPoser.Error` on failure."
  @spec files!(keyword()) :: [%{name: String.t(), size: non_neg_integer(), mtime: DateTime.t()}]
  def files!(opts \\ []), do: opts |> files() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads one render setting (an atom from `props/0`) or several (a list of
  them, which gives a map from each key to its value), in one batch. A
  colour is an `{r, g, b}` tuple, and the output size and frame range are
  `{x, y}` tuples. Options: `:server`, `:timeout`. An unknown key or option
  raises `ArgumentError` before any request.

  ## Examples

      ExPoser.Render.get(:engine)
      #=> {:ok, :firefly}
      ExPoser.Render.get([:output_res, :background_color])
      #=> {:ok, %{output_res: {640, 480}, background_color: {0.5, 0.5, 0.5}}}
  """
  @spec get(atom() | [atom()], keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(key_or_keys, opts \\ []), do: Settings.get(@table, key_or_keys, opts)

  @doc group: "Settings"
  @doc """
  Like `get/2`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.get!(:engine)
      #=> :firefly
  """
  @spec get!(atom() | [atom()], keyword()) :: term()
  def get!(key_or_keys, opts \\ []), do: key_or_keys |> get(opts) |> Ref.unwrap!()

  @doc false
  # Public only so a test can reach it. An add-on older than the file
  # operations answers them with bad_request: say to redeploy it.
  @spec old_bridge_error(term()) :: term()
  def old_bridge_error({:error, %Error{kind: :bad_request}}),
    do: {:error, %Error{kind: :bad_request, message: @redeploy}}

  def old_bridge_error(result), do: result

  @doc group: "Settings"
  @doc """
  The render setting keys that `get/2` and `set/3` accept, sorted.

  ## Examples

      iex> :output_res in ExPoser.Render.props()
      true
      iex> :nope in ExPoser.Render.props()
      false
  """
  @spec props() :: [atom()]
  def props, do: Settings.props(@table)

  @doc group: "Files"
  @doc """
  Reads a whole file from Poser's render folder. `name` is a file name
  from `files/1` or a full path in that folder. A path anywhere else is
  refused with `%ExPoser.Error{kind: :python, class: "PermissionError"}`,
  and a file that isn't there gives `class: "FileNotFoundError"`.

  The file comes over in pieces of `:chunk` bytes (default 4 MiB, at most
  16 MiB), one request each. Options: `:chunk`, `:server`, `:timeout` (per
  request).

  ## Examples

      ExPoser.Render.read_file("2026-11-30_20h22m05s.exr")
      #=> {:ok, <<118, 47, 49, 1, ...>>}
  """
  @spec read_file(String.t(), keyword()) :: {:ok, binary()} | {:error, Error.t()}
  def read_file(name, opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout, chunk: @default_chunk])
    {chunk, opts} = Keyword.pop!(opts, :chunk)
    check_name!(name)
    check_chunk!(chunk)
    check_timeout!(opts[:timeout])
    read_chunks(name, 0, chunk, opts, [])
  end

  @doc group: "Files"
  @doc "Like `read_file/2`, but returns the bytes and raises `ExPoser.Error` on failure."
  @spec read_file!(String.t(), keyword()) :: binary()
  def read_file!(name, opts \\ []), do: name |> read_file(opts) |> Ref.unwrap!()

  @doc group: "Rendering"
  @doc """
  Renders the scene with the current settings, waits for the render to
  finish, and returns the file Poser added to its render folder:
  `%{path: full_path, name: file_name, size: bytes}`. Fetch its bytes with
  `read_file/2`.

  It lists the folder, renders, and lists it again. If no file is new or
  changed, the error is `:not_found`. If several are, it is `:ambiguous`,
  with them in `details.files`. It never guesses.

  Options: `:server`, and `:timeout` for the render (default 30 minutes,
  `:infinity` allowed). If the wait times out or the connection drops,
  Poser goes on rendering and the file still lands in the folder, where
  `files/1` finds it.

  ## Examples

      ExPoser.Render.render()
      #=> {:ok, %{path: "F:\\\\ProgramData\\\\Poser14\\\\RenderCache\\\\2026-11-30_20h22m05s.exr",
      #=>         name: "2026-11-30_20h22m05s.exr", size: 3145728}}
  """
  @spec render(keyword()) ::
          {:ok, %{path: String.t(), name: String.t(), size: non_neg_integer()}}
          | {:error, Error.t()}
  def render(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, timeout: @render_timeout])
    check_timeout!(opts[:timeout])
    server = Keyword.take(opts, [:server])

    with {:ok, folder} <- cache_location(server),
         {:ok, before} <- files(server),
         {:ok, _} <- Batch.new() |> Batch.call(:scene, "Render") |> Batch.run(opts),
         {:ok, now} <- files(server) do
      rendered_file(now -- before, folder)
    end
  end

  @doc group: "Rendering"
  @doc "Like `render/1`, but returns the file's map and raises `ExPoser.Error` on failure."
  @spec render!(keyword()) :: %{path: String.t(), name: String.t(), size: non_neg_integer()}
  def render!(opts \\ []), do: opts |> render() |> Ref.unwrap!()

  @doc group: "Rendering"
  @doc """
  Saves the last render as an image at `path` (Poser's `SaveImage`), at the
  render size. A PNG keeps the alpha channel. `format` is one of `"bmp"`,
  `"jpg"`, `"pct"`, `"png"` or `"tif"`.

  `path` is on Poser's machine. To fetch the copy with `read_file/2`, save
  it into the render folder (`cache_location/1`).

  Options: `:compression`, `:server`, `:timeout`. `:compression` is an
  integer (default 0; the quality from 10 to 100 for `"jpg"`), or for
  `"tif"` an atom from `ExPoser.Const.tiff_keys/0`, such as `:lzw`. A bad
  format, path or compression raises `ArgumentError` before any request.

  ## Examples

      ExPoser.Render.save_image("png", "F:\\\\ProgramData\\\\Poser14\\\\RenderCache\\\\shot_01.png")
      #=> {:ok, :ok}
      ExPoser.Render.save_image("tif", "C:\\\\renders\\\\shot_01.tif", compression: :lzw)
      #=> {:ok, :ok}
  """
  @spec save_image(String.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def save_image(format, path, opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout, compression: 0])
    {compression, opts} = Keyword.pop!(opts, :compression)
    check_image_format!(format)
    check_path!(path)
    code = compression_code!(format, compression)

    with {:ok, _} <-
           Batch.new() |> Batch.call(:scene, "SaveImage", [format, path, code]) |> Batch.run(opts),
         do: {:ok, :ok}
  end

  @doc group: "Rendering"
  @doc "Like `save_image/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec save_image!(String.t(), String.t(), keyword()) :: :ok
  def save_image!(format, path, opts \\ []),
    do: format |> save_image(path, opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Sets several render settings (`set(%{key => value})`), in one batch.

  Values by kind:

    * a flag or number setting (`:on_black`, `:over_type`, …) takes an integer
    * a colour takes an `{r, g, b}` tuple of numbers
    * `:output_res` and `:output_range` take an `{x, y}` tuple of integers
    * `:background_image` and `:background_movie` take a string
    * `:engine` takes a renderer atom or an integer code
    * `:resolution` takes a number, or `{n, :inches}` or `{n, :cm}`

  ## Examples

      ExPoser.Render.set(%{engine: :superfly, output_res: {1920, 1080}})
      #=> {:ok, :ok}
  """
  @spec set(map()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs) when is_map(attrs), do: set(attrs, [])

  @doc group: "Settings"
  @doc """
  Sets a map of settings with options (`set(map, opts)`), or one setting
  and value (`set(key, value)`). See `set/1`.

  ## Examples

      ExPoser.Render.set(%{on_black: 1}, timeout: 5_000)
      #=> {:ok, :ok}
      ExPoser.Render.set(:resolution, {2, :cm})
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

      ExPoser.Render.set(:engine, :firefly, timeout: 5_000)
      #=> {:ok, :ok}
  """
  @spec set(atom(), term(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(key, value, opts), do: set(%{key => value}, opts)

  @doc group: "Settings"
  @doc """
  Like `set/1`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.set!(%{on_black: 1})
      #=> :ok
  """
  @spec set!(map()) :: :ok
  def set!(attrs) when is_map(attrs), do: attrs |> set() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.set!(:on_black, 1)
      #=> :ok
  """
  @spec set!(map(), keyword()) :: :ok
  @spec set!(atom(), term()) :: :ok
  def set!(attrs_or_key, opts_or_value), do: attrs_or_key |> set(opts_or_value) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/3`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.set!(:on_black, 1, timeout: 5_000)
      #=> :ok
  """
  @spec set!(atom(), term(), keyword()) :: :ok
  def set!(key, value, opts), do: key |> set(value, opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads every render setting in one batch, as a map from each key in
  `props/0` to its value. A setting Poser reads as `None` is left out, so
  the map can be given back to `set/1` unchanged. Options: `:server`,
  `:timeout`.

  ## Examples

      ExPoser.Render.settings()
      #=> {:ok, %{engine: :firefly, output_res: {640, 480}, ...}}
  """
  @spec settings(keyword()) :: {:ok, %{atom() => term()}} | {:error, Error.t()}
  def settings(opts \\ []), do: Settings.settings(@table, opts)

  @doc group: "Settings"
  @doc """
  Like `settings/1`, but returns the map and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.settings!() |> ExPoser.Render.set!()
      #=> :ok
  """
  @spec settings!(keyword()) :: %{atom() => term()}
  def settings!(opts \\ []), do: opts |> settings() |> Ref.unwrap!()

  @doc false
  # The property table, for the test that checks its names against Poser's API.
  @spec table() :: %{atom() => {String.t(), String.t(), Settings.kind()}}
  def table, do: @props

  defp check_chunk!(chunk) when is_integer(chunk) and chunk in 1..@max_chunk//1, do: :ok

  defp check_chunk!(chunk) do
    raise ArgumentError, "chunk must be an integer from 1 to #{@max_chunk}, got #{inspect(chunk)}"
  end

  defp check_image_format!(format) when format in @image_formats, do: :ok

  defp check_image_format!(format) do
    raise ArgumentError,
          "format must be one of #{inspect(@image_formats)}, got #{inspect(format)}"
  end

  # The bridge can't decode a name that isn't UTF-8, and its bad_request would
  # read as "redeploy the add-on" after old_bridge_error/1.
  defp check_name!(name) do
    if is_binary(name) and String.valid?(name) do
      :ok
    else
      raise ArgumentError, "name must be a UTF-8 string, got #{inspect(name)}"
    end
  end

  defp check_path!(path) when is_binary(path), do: :ok

  defp check_path!(path) do
    raise ArgumentError, "path must be a string, got #{inspect(path)}"
  end

  # Checked here, not left to the client: the client's own bad_request for a
  # bad timeout would read as "redeploy the add-on" after old_bridge_error/1.
  # nil means the client's default.
  defp check_timeout!(timeout)
       when is_nil(timeout) or timeout == :infinity or (is_integer(timeout) and timeout >= 0),
       do: :ok

  defp check_timeout!(timeout) do
    raise ArgumentError,
          "timeout must be a whole number of milliseconds or :infinity, got #{inspect(timeout)}"
  end

  defp compression_code!(_format, code) when is_integer(code), do: code

  defp compression_code!("tif", key) when is_atom(key) do
    if key in Const.tiff_keys() do
      Const.tiff(key)
    else
      raise ArgumentError,
            "TIFF compression must be one of #{inspect(Const.tiff_keys())}, got #{inspect(key)}"
    end
  end

  defp compression_code!(_format, compression) do
    raise ArgumentError,
          "compression must be an integer (or, for \"tif\", a key from " <>
            "ExPoser.Const.tiff_keys/0), got #{inspect(compression)}"
  end

  defp file_entry({name, size, mtime}),
    do: %{name: name, size: size, mtime: DateTime.from_unix!(mtime)}

  # Stops at the file's size, or at an empty piece if the file shrank meanwhile.
  defp read_chunks(name, offset, chunk, opts, acc) do
    case name |> Client.read_render_file(offset, chunk, opts) |> old_bridge_error() do
      {:ok, {bytes, total}} when offset + byte_size(bytes) >= total or bytes == "" ->
        {:ok, IO.iodata_to_binary([acc, bytes])}

      {:ok, {bytes, _total}} ->
        read_chunks(name, offset + byte_size(bytes), chunk, opts, [acc, bytes])

      error ->
        error
    end
  end

  # The path uses the folder's own separator: Poser's folder is a Windows path.
  defp rendered_file([%{name: name, size: size}], folder) do
    sep = if String.contains?(folder, "\\"), do: "\\", else: "/"
    {:ok, %{path: String.trim_trailing(folder, sep) <> sep <> name, name: name, size: size}}
  end

  defp rendered_file([], folder),
    do: {:error, %Error{kind: :not_found, message: "the render added no file to #{folder}"}}

  defp rendered_file(files, folder) do
    {:error,
     %Error{
       kind: :ambiguous,
       message: "the render added #{length(files)} files to #{folder}",
       details: %{files: files}
     }}
  end
end
