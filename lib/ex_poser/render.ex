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

      iex> :engine in ExPoser.Render.props()
      true
  """

  alias ExPoser.{Batch, Const, Error, Ref}

  # key => {getter, setter, kind}
  @props %{
    anti_aliased: {"RenderAntiAliased", "SetRenderAntiAliased", :int},
    background_color: {"BackgroundColor", "SetBackgroundColor", :color},
    background_image: {"BackgroundImage", "SetBackgroundImage", :string},
    background_movie: {"BackgroundMovie", "SetBackgroundMovie", :string},
    bump_maps: {"RenderBumpMaps", "SetRenderBumpMaps", :int},
    cast_shadows: {"RenderCastShadows", "SetRenderCastShadows", :int},
    dim_autoscale: {"RenderDimAutoscale", "SetRenderDimAutoscale", :int},
    engine: {"CurrentRenderEngine", "SetCurrentRenderEngine", :engine},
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

  # renderer atom => code, and code => atom
  @engine_codes Map.new(Const.render_engine_code_keys(), &{&1, Const.render_engine_code(&1)})
  @engines Map.new(@engine_codes, fn {engine, code} -> {code, engine} end)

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
  def get(key_or_keys, opts \\ [])

  def get([], opts) do
    run_opts(opts)
    {:ok, %{}}
  end

  def get(keys, opts) when is_list(keys) do
    getters = Enum.map(keys, &elem(fetch_prop!(&1), 0))
    opts = run_opts(opts)
    batch = Enum.reduce(getters, Batch.new(), &Batch.call(&2, :scene, &1))

    with {:ok, results} <- Batch.run(batch, opts) do
      {:ok,
       keys |> Enum.zip(results) |> Map.new(fn {key, value} -> {key, decode(key, value)} end)}
    end
  end

  def get(key, opts) do
    with {:ok, map} <- get([key], opts), do: {:ok, Map.fetch!(map, key)}
  end

  @doc group: "Settings"
  @doc """
  Like `get/2`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Render.get!(:engine)
      #=> :firefly
  """
  @spec get!(atom() | [atom()], keyword()) :: term()
  def get!(key_or_keys, opts \\ []), do: key_or_keys |> get(opts) |> Ref.unwrap!()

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
  def props, do: @props |> Map.keys() |> Enum.sort()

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
  def set(attrs, opts) when is_map(attrs) and is_list(opts) do
    calls = attrs |> Enum.sort() |> Enum.map(fn {key, value} -> check!(key, value) end)
    opts = run_opts(opts)
    run_calls(calls, opts)
  end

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
  def settings(opts \\ []) do
    with {:ok, map} <- get(props(), opts),
         do: {:ok, map |> Enum.reject(fn {_key, value} -> is_nil(value) end) |> Map.new()}
  end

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
  @spec table() :: %{atom() => {String.t(), String.t(), atom()}}
  def table, do: @props

  # Checks `key` and `value` and returns the setter's `{method, args}`.
  # Raises `ArgumentError` for an unknown key or a value of the wrong shape.
  defp check!(key, value) do
    {_getter, setter, kind} = fetch_prop!(key)
    {setter, encode!(kind, key, value)}
  end

  defp decode(key, value) do
    case {elem(Map.fetch!(@props, key), 2), value} do
      {:engine, code} -> Map.get(@engines, code, code)
      {kind, list} when kind in [:color, :pair] and is_list(list) -> List.to_tuple(list)
      _ -> value
    end
  end

  defp encode!(:color, _key, {r, g, b}) when is_number(r) and is_number(g) and is_number(b),
    do: [r * 1.0, g * 1.0, b * 1.0]

  defp encode!(:engine, _key, code) when is_integer(code), do: [code]

  defp encode!(:engine, _key, engine) when is_map_key(@engine_codes, engine),
    do: [Map.fetch!(@engine_codes, engine)]

  defp encode!(:int, _key, value) when is_integer(value), do: [value]

  defp encode!(:pair, _key, {x, y}) when is_integer(x) and is_integer(y), do: [x, y]

  defp encode!(:resolution, _key, n) when is_number(n), do: [n * 1.0]
  defp encode!(:resolution, _key, {n, :inches}) when is_number(n), do: [n * 1.0, 0]
  defp encode!(:resolution, _key, {n, :cm}) when is_number(n), do: [n * 1.0, 1]

  defp encode!(:string, _key, value) when is_binary(value), do: [value]

  defp encode!(kind, key, value), do: raise_bad!(kind, key, value)

  defp fetch_prop!(key) do
    case @props do
      %{^key => prop} ->
        prop

      _ ->
        raise ArgumentError,
              "unknown render key #{inspect(key)}, expected one of #{inspect(props())}"
    end
  end

  defp kind_label(:color), do: "{r, g, b} tuple of numbers"
  defp kind_label(:engine), do: "renderer atom or integer code"
  defp kind_label(:int), do: "integer"
  defp kind_label(:pair), do: "{x, y} tuple of integers"
  defp kind_label(:resolution), do: "number, {n, :inches} or {n, :cm}"
  defp kind_label(:string), do: "string"

  defp raise_bad!(kind, key, value) do
    raise ArgumentError, "#{inspect(key)} takes a #{kind_label(kind)}, got #{inspect(value)}"
  end

  defp run_calls([], _opts), do: {:ok, :ok}

  defp run_calls(calls, opts) do
    batch =
      Enum.reduce(calls, Batch.new(), fn {setter, args}, b ->
        Batch.call(b, :scene, setter, args)
      end)

    with {:ok, _} <- Batch.run(batch, opts), do: {:ok, :ok}
  end

  defp run_opts(opts), do: Keyword.validate!(opts, [:server, :timeout])
end
