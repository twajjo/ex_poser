defmodule ExPoser.SuperFly do
  @moduledoc """
  The SuperFly renderer's options: samples, bounces, caustics, clamping,
  depth of field, motion blur and the render device, on Poser's
  `SuperFlyOptionsType`. [Rendering](rendering.md#renderer-options)
  explains the options, presets and devices.

  There is no struct and no handle. The options belong to the scene's
  current SuperFly options object, which every request looks up afresh.
  Each option is an atom key from `props/0`, read with `get/2` and set with
  `set/1`, `set/2` or `set/3`. Several keys are read or set in one batch.
  Keys and values are checked before anything is sent, so a bad one raises
  `ArgumentError` and changes nothing.

  `settings/1` reads every option as a plain map that `set/1` takes back, so
  an application can keep that map as a preset and set it again later.

  `set` sends its keys in sorted order. If Poser rejects a setter, the
  batch stops there: the options before it are set, the rest are not, and
  the error's `details.index` is that setter's position in sorted key order.

  Values by kind:

    * samples and bounces (`:pixel_samples`, `:max_bounces`, …) take an integer
    * `:depth_of_field`, `:motion_blur`, `:progressive_refinement`, the
      caustics and the sample-all-lights pair are flags: an integer, `1` on
      and `0` off. Poser's docs call them booleans, but Poser reads them as
      `1` or `0`.
    * `:clamp_direct_samples`, `:clamp_indirect_samples` and
      `:filter_glossy` take a number, sent as a float
    * `:device` takes a string, one of those `devices/1` lists

      iex> :pixel_samples in ExPoser.SuperFly.props()
      true
  """

  alias ExPoser.{Batch, Error, Ref, Settings}

  # key => {getter, setter, kind}
  @props %{
    ao_samples: {"AOSamples", "SetAOSamples", :int},
    bucket_size: {"BucketSize", "SetBucketSize", :int},
    clamp_direct_samples: {"ClampDirectSamples", "SetClampDirectSamples", :float},
    clamp_indirect_samples: {"ClampIndirectSamples", "SetClampIndirectSamples", :float},
    depth_of_field: {"DepthOfField", "SetDepthOfField", :int},
    device: {"Device", "SetDevice", :string},
    diffuse_bounces: {"DiffuseBounces", "SetDiffuseBounces", :int},
    diffuse_samples: {"DiffuseSamples", "SetDiffuseSamples", :int},
    filter_glossy: {"FilterGlossy", "SetFilterGlossy", :float},
    glossy_bounces: {"GlossyBounces", "SetGlossyBounces", :int},
    glossy_samples: {"GlossySamples", "SetGlossySamples", :int},
    max_bounces: {"MaxBounces", "SetMaxBounces", :int},
    max_transparent_bounces: {"MaxTransparentBounces", "SetMaxTransparentBounces", :int},
    mesh_light_samples: {"MeshLightSamples", "SetMeshLightSamples", :int},
    min_bounces: {"MinBounces", "SetMinBounces", :int},
    min_transparent_bounces: {"MinTransparentBounces", "SetMinTransparentBounces", :int},
    motion_blur: {"MotionBlur", "SetMotionBlur", :int},
    pixel_samples: {"PixelSamples", "SetPixelSamples", :int},
    progressive_refinement: {"ProgressiveRefinement", "SetProgressiveRefinement", :int},
    reflective_caustics: {"ReflectiveCaustics", "SetReflectiveCaustics", :int},
    refractive_caustics: {"RefractiveCaustics", "SetRefractiveCaustics", :int},
    sample_all_lights_direct: {"SampleAllLightsDirect", "SetSampleAllLightsDirect", :int},
    sample_all_lights_indirect: {"SampleAllLightsIndirect", "SetSampleAllLightsIndirect", :int},
    subsurface_samples: {"SubsurfaceSamples", "SetSubsurfaceSamples", :int},
    transmission_bounces: {"TransmissionBounces", "SetTransmissionBounces", :int},
    transmission_samples: {"TransmissionSamples", "SetTransmissionSamples", :int},
    volume_bounces: {"VolumeBounces", "SetVolumeBounces", :int},
    volume_samples: {"VolumeSamples", "SetVolumeSamples", :int}
  }

  @table %{target: :superfly, label: "SuperFly", props: @props}

  @doc group: "Devices"
  @doc """
  The render devices SuperFly can use, named as Poser lists them: the GPUs,
  their `OptiX:` forms, the CPU and the multi-device choices. Read only: choose one with `set(:device, name)`.
  Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.SuperFly.devices()
      #=> {:ok, ["NVIDIA GeForce GTX 1050 Ti", "OptiX:NVIDIA GeForce GTX 1050 Ti",
      #=>        "Intel Core i7-6900K CPU @ 3.20GHz", "Multi Device", ...]}
  """
  @spec devices(keyword()) :: {:ok, [String.t()]} | {:error, Error.t()}
  def devices(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])

    with {:ok, [devices]} <- Batch.new() |> Batch.call(:superfly, "Devices") |> Batch.run(opts),
         do: {:ok, devices}
  end

  @doc group: "Devices"
  @doc """
  Like `devices/1`, but returns the list and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.SuperFly.devices!()
      #=> ["NVIDIA GeForce GTX 1050 Ti", "OptiX:NVIDIA GeForce GTX 1050 Ti", ...]
  """
  @spec devices!(keyword()) :: [String.t()]
  def devices!(opts \\ []), do: opts |> devices() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads one SuperFly option (an atom from `props/0`) or several (a list of
  them, which gives a map from each key to its value), in one batch.
  Options: `:server`, `:timeout`. An unknown key or option raises
  `ArgumentError` before any request.

  ## Examples

      ExPoser.SuperFly.get(:pixel_samples)
      #=> {:ok, 4}
      ExPoser.SuperFly.get([:device, :depth_of_field])
      #=> {:ok, %{device: "Intel Core i7-6900K CPU @ 3.20GHz", depth_of_field: 0}}
  """
  @spec get(atom() | [atom()], keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(key_or_keys, opts \\ []), do: Settings.get(@table, key_or_keys, opts)

  @doc group: "Settings"
  @doc """
  Like `get/2`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.SuperFly.get!(:pixel_samples)
      #=> 4
  """
  @spec get!(atom() | [atom()], keyword()) :: term()
  def get!(key_or_keys, opts \\ []), do: key_or_keys |> get(opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  The SuperFly option keys that `get/2` and `set/3` accept, sorted.

  ## Examples

      iex> :max_bounces in ExPoser.SuperFly.props()
      true
      iex> :nope in ExPoser.SuperFly.props()
      false
  """
  @spec props() :: [atom()]
  def props, do: Settings.props(@table)

  @doc group: "Settings"
  @doc """
  Sets several SuperFly options (`set(%{key => value})`), in one batch. See
  the module doc for the values each kind takes.

  ## Examples

      ExPoser.SuperFly.set(%{pixel_samples: 20, depth_of_field: 1})
      #=> {:ok, :ok}
  """
  @spec set(map()) :: {:ok, :ok} | {:error, Error.t()}
  def set(attrs) when is_map(attrs), do: set(attrs, [])

  @doc group: "Settings"
  @doc """
  Sets a map of options with options (`set(map, opts)`), or one option and
  value (`set(key, value)`). See `set/1`.

  ## Examples

      ExPoser.SuperFly.set(%{pixel_samples: 20}, timeout: 5_000)
      #=> {:ok, :ok}
      ExPoser.SuperFly.set(:device, "OptiX:NVIDIA GeForce GTX 1050 Ti")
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

      ExPoser.SuperFly.set(:motion_blur, 1, timeout: 5_000)
      #=> {:ok, :ok}
  """
  @spec set(atom(), term(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(key, value, opts), do: set(%{key => value}, opts)

  @doc group: "Settings"
  @doc """
  Like `set/1`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.SuperFly.set!(%{pixel_samples: 20})
      #=> :ok
  """
  @spec set!(map()) :: :ok
  def set!(attrs) when is_map(attrs), do: attrs |> set() |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/2`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.SuperFly.set!(:pixel_samples, 20)
      #=> :ok
  """
  @spec set!(map(), keyword()) :: :ok
  @spec set!(atom(), term()) :: :ok
  def set!(attrs_or_key, opts_or_value), do: attrs_or_key |> set(opts_or_value) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Like `set/3`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.SuperFly.set!(:pixel_samples, 20, timeout: 5_000)
      #=> :ok
  """
  @spec set!(atom(), term(), keyword()) :: :ok
  def set!(key, value, opts), do: key |> set(value, opts) |> Ref.unwrap!()

  @doc group: "Settings"
  @doc """
  Reads every SuperFly option in one batch, as a map from each key in
  `props/0` to its value. An option Poser reads as `None` is left out, so
  the map can be given back to `set/1` unchanged. Options: `:server`,
  `:timeout`.

  ## Examples

      ExPoser.SuperFly.settings()
      #=> {:ok, %{pixel_samples: 4, device: "Intel Core i7-6900K CPU @ 3.20GHz", ...}}
  """
  @spec settings(keyword()) :: {:ok, %{atom() => term()}} | {:error, Error.t()}
  def settings(opts \\ []), do: Settings.settings(@table, opts)

  @doc group: "Settings"
  @doc """
  Like `settings/1`, but returns the map and raises `ExPoser.Error` on failure.

  ## Examples

      final = ExPoser.SuperFly.settings!()
      ExPoser.SuperFly.set!(final)
      #=> :ok
  """
  @spec settings!(keyword()) :: %{atom() => term()}
  def settings!(opts \\ []), do: opts |> settings() |> Ref.unwrap!()

  @doc false
  # The option table, for the test that checks its names against Poser's API.
  @spec table() :: %{atom() => {String.t(), String.t(), Settings.kind()}}
  def table, do: @props
end
