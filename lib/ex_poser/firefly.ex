defmodule ExPoser.FireFly do
  @moduledoc """
  The FireFly renderer's options: pixel samples, ray depth, global
  illumination, tone mapping, texture cache and the other settings on
  Poser's `TempestOptionsType`. [Rendering](rendering.md#renderer-options)
  explains the options, presets and what Poser does with them.

  There is no struct and no handle. The options belong to the scene's
  current FireFly options object, which every request looks up afresh. Each
  option is an atom key from `props/0`, read with `get/2` and set with
  `set/1`, `set/2` or `set/3`. Several keys are read or set in one batch.
  Keys and values are checked before anything is sent, so a bad one raises
  `ArgumentError` and changes nothing.

  `settings/1` reads every option as a plain map that `set/1` takes back, so
  an application can keep that map as a preset (a quick draft, a final
  render) and set it again later.

  `set` sends its keys in sorted order. If Poser rejects a setter, the
  batch stops there: the options before it are set, the rest are not, and
  the error's `details.index` is that setter's position in sorted key order.

  Values by kind:

    * on/off flags and counts (`:pixel_samples`, `:use_gi`, …) take an integer
    * `:gamma`, `:gi_intensity`, `:min_shading_rate` and the other
      fractional options take a number, sent as a float
    * `:ray_accelerator` takes one of `ExPoser.Const.ray_accelerator_code_keys/0`
      (`:default`, `:embree`, `:hbvo`, `:kdtree`, `:voxel`) or an integer code
    * `:texture_cache_compression` takes `:rle`, `:zip` or an integer code
    * `:hider` takes an integer or a string, and reads back as Poser gives it

  A code ExPoser doesn't know reads back as an integer.

  `:texture_cache_size` is set-only: Poser's `TextureCacheSize()` getter
  fails, so `get/2` raises `ArgumentError` for it before any request, and
  `settings/1` leaves it out. `set` sends it like any other key.

  `save_preset/2` and `load_preset/2` write and read Poser's own `.prp`
  render preset files, as the Render Settings dialog does.

      iex> :pixel_samples in ExPoser.FireFly.props()
      true
  """

  alias ExPoser.{Batch, Error, Ref, Settings}

  # key => {getter, setter, kind}
  @props %{
    auto_value: {"AutoValue", "SetAutoValue", :int},
    bucket_size: {"BucketSize", "SetBucketSize", :int},
    depth_of_field: {"DepthOfField", "SetDepthOfField", :int},
    displacement: {"Displacement", "SetDisplacement", :int},
    displacement_bounds: {"DisplacementBounds", "SetDisplacementBounds", :float},
    draw_toon_outline: {"DrawToonOutline", "SetDrawToonOutline", :int},
    filter_size: {"FilterSize", "SetFilterSize", :int},
    filter_type: {"FilterType", "SetFilterType", :int},
    gamma: {"Gamma", "SetGamma", :float},
    gi_intensity: {"GIIntensity", "SetGIIntensity", :float},
    gi_max_error: {"GIMaxError", "SetGIMaxError", :float},
    gi_num_bounces: {"GINumBounces", "SetGINumBounces", :int},
    gi_num_samples: {"GINumSamples", "SetGINumSamples", :int},
    gi_only_render: {"GIOnlyRender", "SetGIOnlyRender", :int},
    gi_pass_scale: {"GIPassScale", "SetGIPassScale", :float},
    hdri_output: {"HDRIOutput", "SetHDRIOutput", :int},
    hider: {"Hider", "SetHider", :int_or_string},
    manual: {"Manual", "SetManual", :int},
    max_error: {"MaxError", "SetMaxError", :float},
    max_ray_depth: {"MaxRayDepth", "SetMaxRayDepth", :int},
    max_sample_size: {"MaxSampleSize", "SetMaxSampleSize", :float},
    max_texture_res: {"MaxTextureRes", "SetMaxTextureRes", :int},
    min_shading_rate: {"MinShadingRate", "SetMinShadingRate", :float},
    motion_blur: {"MotionBlur", "SetMotionBlur", :int},
    pixel_samples: {"PixelSamples", "SetPixelSamples", :int},
    ray_accelerator: {"RayAccelerator", "SetRayAccelerator", {:enum, :ray_accelerator_code}},
    ray_tracing: {"RayTracing", "SetRayTracing", :int},
    remove_backfacing: {"RemoveBackfacing", "SetRemoveBackfacing", :int},
    shadow_only_render: {"ShadowOnlyRender", "SetShadowOnlyRender", :int},
    shadows: {"Shadows", "SetShadows", :int},
    smooth_polys: {"SmoothPolys", "SetSmoothPolys", :int},
    texture_cache_compression:
      {"TextureCacheCompression", "SetTextureCacheCompression", {:enum, :texture_compressor_code}},
    # set-only: TextureCacheSize() fails in Poser (3c-2 findings)
    texture_cache_size: {nil, "SetTextureCacheSize", :int},
    texture_filtering: {"TextureFiltering", "SetTextureFiltering", :int},
    tone_exposure: {"ToneExposure", "SetToneExposure", :float},
    tone_gain: {"ToneGain", "SetToneGain", :float},
    tone_mapper: {"ToneMapper", "SetToneMapper", :int},
    toon_outline_style: {"ToonOutlineStyle", "SetToonOutlineStyle", :int},
    use_gamma: {"UseGamma", "SetUseGamma", :int},
    use_gi: {"UseGI", "SetUseGI", :int},
    use_irradiance_cache: {"UseIrradianceCache", "SetUseIrradianceCache", :int},
    use_occlusion_culling: {"UseOcclusionCulling", "SetUseOcclusionCulling", :int},
    use_sss: {"UseSSS", "SetUseSSS", :int},
    use_texture_cache: {"UseTextureCache", "SetUseTextureCache", :int}
  }

  @table %{target: :firefly, label: "FireFly", props: @props}

  @doc group: "Settings"
  @doc """
  Reads one FireFly option (an atom from `props/0`) or several (a list of
  them, which gives a map from each key to its value), in one batch.
  Options: `:server`, `:timeout`. An unknown key or option, or the set-only
  `:texture_cache_size`, raises `ArgumentError` before any request.

  ## Examples

      ExPoser.FireFly.get(:pixel_samples)
      #=> {:ok, 3}
      ExPoser.FireFly.get([:gamma, :ray_accelerator])
      #=> {:ok, %{gamma: 2.200000047683716, ray_accelerator: :default}}
  """
  @spec get(atom() | [atom()], keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(key_or_keys, opts \\ []), do: Settings.get(@table, key_or_keys, opts)

  @doc group: "Settings"
  @doc """
  Like `get/2`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.get!(:pixel_samples)
      #=> 3
  """
  @spec get!(atom() | [atom()], keyword()) :: term()
  def get!(key_or_keys, opts \\ []), do: key_or_keys |> get(opts) |> Ref.unwrap!()

  @doc group: "Presets"
  @doc """
  Loads the FireFly options from a `.prp` preset file at `path`, a path on
  the machine Poser runs on. Options: `:server`, `:timeout`. A `path` that
  isn't a string raises `ArgumentError` before any request. A file Poser
  can't load is an `{:error, %ExPoser.Error{}}`.

  ## Examples

      ExPoser.FireFly.load_preset("C:/Presets/final.prp")
      #=> {:ok, :ok}
  """
  @spec load_preset(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def load_preset(path, opts \\ []), do: run_preset("LoadPreset", path, opts)

  @doc group: "Presets"
  @doc """
  Like `load_preset/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.load_preset!("C:/Presets/final.prp")
      #=> :ok
  """
  @spec load_preset!(String.t(), keyword()) :: :ok
  def load_preset!(path, opts \\ []), do: path |> load_preset(opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  The FireFly option keys that `get/2` and `set/3` accept, sorted.

  ## Examples

      iex> :gi_intensity in ExPoser.FireFly.props()
      true
      iex> :nope in ExPoser.FireFly.props()
      false
  """
  @spec props() :: [atom()]
  def props, do: Settings.props(@table)

  @doc group: "Presets"
  @doc """
  Saves the current FireFly options to a `.prp` preset file at `path`, a
  path on the machine Poser runs on. Options: `:server`, `:timeout`. A
  `path` that isn't a string raises `ArgumentError` before any request.

  ## Examples

      ExPoser.FireFly.save_preset("C:/Presets/final.prp")
      #=> {:ok, :ok}
  """
  @spec save_preset(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def save_preset(path, opts \\ []), do: run_preset("SavePreset", path, opts)

  @doc group: "Presets"
  @doc """
  Like `save_preset/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.save_preset!("C:/Presets/final.prp")
      #=> :ok
  """
  @spec save_preset!(String.t(), keyword()) :: :ok
  def save_preset!(path, opts \\ []), do: path |> save_preset(opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Sets several FireFly options (`set(%{key => value})`), in one batch. See
  the module doc for the values each kind takes.

  ## Examples

      ExPoser.FireFly.set(%{pixel_samples: 6, gamma: 2.2, ray_accelerator: :embree})
      #=> {:ok, :ok}
  """
  @spec set(map()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs) when is_map(attrs), do: set(attrs, [])

  @doc group: "Settings"
  @doc """
  Sets a map of options with options (`set(map, opts)`), or one option and
  value (`set(key, value)`). See `set/1`.

  ## Examples

      ExPoser.FireFly.set(%{pixel_samples: 6}, timeout: 5_000)
      #=> {:ok, :ok}
      ExPoser.FireFly.set(:texture_cache_compression, :zip)
      #=> {:ok, :ok}
  """
  @spec set(map(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  @spec set(atom(), term()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs, opts) when is_map(attrs) and is_list(opts), do: Settings.set(@table, attrs, opts)

  def set(key, value) when not is_map(key), do: set(key, value, [])

  @doc group: "Settings"
  @doc """
  Sets one option and value, with options. See `set/1`.

  ## Examples

      ExPoser.FireFly.set(:use_gi, 1, timeout: 5_000)
      #=> {:ok, :ok}
  """
  @spec set(atom(), term(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(key, value, opts), do: set(%{key => value}, opts)

  @doc group: "Settings"
  @doc """
  Like `set/1`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.set!(%{pixel_samples: 6})
      #=> :ok
  """
  @spec set!(map()) :: :ok
  def set!(attrs) when is_map(attrs), do: attrs |> set() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.set!(:pixel_samples, 6)
      #=> :ok
  """
  @spec set!(map(), keyword()) :: :ok
  @spec set!(atom(), term()) :: :ok
  def set!(attrs_or_key, opts_or_value), do: attrs_or_key |> set(opts_or_value) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/3`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.FireFly.set!(:pixel_samples, 6, timeout: 5_000)
      #=> :ok
  """
  @spec set!(atom(), term(), keyword()) :: :ok
  def set!(key, value, opts), do: key |> set(value, opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads every FireFly option in one batch, as a map from each key in
  `props/0` to its value, apart from the set-only `:texture_cache_size`.
  An option Poser reads as `None` is left out, so
  the map can be given back to `set/1` unchanged. Options: `:server`,
  `:timeout`.

  ## Examples

      ExPoser.FireFly.settings()
      #=> {:ok, %{pixel_samples: 3, gamma: 2.200000047683716, ...}}
  """
  @spec settings(keyword()) :: {:ok, %{atom() => term()}} | {:error, Error.t()}
  def settings(opts \\ []), do: Settings.settings(@table, opts)

  @doc group: "Settings"
  @doc """
  Like `settings/1`, but returns the map and raises `ExPoser.Error` on failure.

  ## Examples

      draft = ExPoser.FireFly.settings!()
      ExPoser.FireFly.set!(draft)
      #=> :ok
  """
  @spec settings!(keyword()) :: %{atom() => term()}
  def settings!(opts \\ []), do: opts |> settings() |> Ref.unwrap!()

  @doc false
  # The option table, for the test that checks its names against Poser's API.
  @spec table() :: %{atom() => {String.t() | nil, String.t(), Settings.kind()}}
  def table, do: @props

  # Calls LoadPreset or SavePreset with `path`, after checking it and `opts`.
  defp run_preset(method, path, opts) do
    if not is_binary(path),
      do: raise(ArgumentError, "#{method} takes a string path, got #{inspect(path)}")

    opts = Keyword.validate!(opts, [:server, :timeout])

    with {:ok, _} <- Batch.new() |> Batch.call(:firefly, method, [path]) |> Batch.run(opts),
         do: {:ok, :ok}
  end
end
