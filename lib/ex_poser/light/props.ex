defmodule ExPoser.Light.Props do
  @moduledoc false
  # Light properties: the property and enum tables, and the batch ops that
  # read and write properties, dials and the colour, and aiming. Used by
  # `ExPoser.Light` and `ExPoser.Camera`.

  alias ExPoser.{Actor, Batch, Client, Error, Parameter, Ref}

  @props %{
    type: {"LightType", "SetLightType"},
    attenuation: {"LightAttenType", "SetLightAttenType"},
    on: {"LightOn", "SetLightOn"},
    preview: {"LightPreview", "SetLightPreview"},
    shadow: {"Shadow", "SetShadow"},
    casts_shadows: {"CastsShadows", "SetCastsShadows"},
    ray_trace_shadows: {"RayTraceShadows", "SetRayTraceShadows"},
    shadow_bias_min: {"ShadowBiasMin", "SetShadowBiasMin"},
    shadow_bias_max: {"ShadowBiasMax", "SetShadowBiasMax"},
    shadow_blur_radius: {"ShadowBlurRadius", "SetShadowBlurRadius"},
    shadow_raytrace_softness: {"ShadowRaytraceSoftness", "SetShadowRaytraceSoftness"},
    shadow_samples: {"ShadowSamples", "SetShadowSamples"},
    ambient_occlusion: {"AmbientOcclusion", "SetAmbientOcclusion"},
    ambient_occlusion_bias: {"AmbientOcclusionBias", "SetAmbientOcclusionBias"},
    ambient_occlusion_distance: {"AmbientOcclusionDistance", "SetAmbientOcclusionDistance"},
    ambient_occlusion_strength: {"AmbientOcclusionStrength", "SetAmbientOcclusionStrength"}
  }

  @enums %{
    type: %{infinite: 0, spot: 1, point: 2, image: 3, area: 4},
    attenuation: %{poser: 0, inverse_linear: 1, inverse_square: 2}
  }

  @color_codes [23, 24, 25]

  @spec add_get(Batch.t(), struct(), term(), [String.t()] | nil, term()) :: Batch.t()
  def add_get(b, light, :color, colors, frame),
    do: Enum.reduce(colors, b, &Batch.get(&2, dial(light.actor, &1), frame: frame))

  def add_get(b, light, key, _colors, frame) when is_binary(key),
    do: Batch.get(b, dial(light.actor, key), frame: frame)

  def add_get(b, light, key, _colors, _frame) do
    {getter, _setter} = Map.fetch!(@props, key)
    Batch.call(b, light, getter, [])
  end

  @spec add_set(Batch.t(), struct(), {term(), term()}, [String.t()] | nil, term()) :: Batch.t()
  def add_set(b, light, {:color, {r, g, bl}}, colors, frame) do
    colors
    |> Enum.zip([r, g, bl])
    |> Enum.reduce(b, fn {name, value}, acc ->
      Batch.set(acc, dial(light.actor, name), value, frame: frame)
    end)
  end

  def add_set(b, light, {key, value}, _colors, frame) when is_binary(key),
    do: Batch.set(b, dial(light.actor, key), value, frame: frame)

  def add_set(b, light, {key, value}, _colors, _frame) do
    {_getter, setter} = Map.fetch!(@props, key)
    Batch.call(b, light, setter, [value])
  end

  @spec check_key!(term()) :: :ok
  def check_key!(key) when is_binary(key) or key == :color, do: :ok
  def check_key!(key) when is_map_key(@props, key), do: :ok

  def check_key!(key),
    do: raise(ArgumentError, "unknown light property #{inspect(key)}")

  # The internal names of the three colour dials, found by parm code in one
  # request, when `keys` include :color. Handles are released.
  @spec color_dials(struct(), [term()], keyword()) ::
          {:ok, [String.t()] | nil} | {:error, Error.t()}
  def color_dials(light, keys, opts) do
    if :color in keys do
      ops =
        [
          {:call, "Scene", []},
          {:invoke, {:result, 0}, "ActorByInternalName", [light.actor.internal]}
        ] ++
          for(code <- @color_codes, do: {:invoke, {:result, 1}, "ParameterByCode", [code]}) ++
          for(i <- 2..4, do: {:invoke, {:result, i}, "InternalName", []})

      case Client.batch(ops, opts) do
        {:ok, results} ->
          # A failed release is not worth failing the caller's call for.
          Ref.release_in(results, opts)
          {:ok, Enum.drop(results, 5)}

        {:error, %Error{kind: :batch_failed, details: %{partial: partial}} = error} ->
          Ref.release_in(partial, opts)
          {:error, error}

        {:error, _} = error ->
          error
      end
    else
      {:ok, nil}
    end
  end

  @spec decode_all([term()], list()) :: [{term(), term()}]
  def decode_all(keys, results) do
    {pairs, []} =
      Enum.map_reduce(keys, results, fn key, rest ->
        {mine, rest} = Enum.split(rest, if(key == :color, do: 3, else: 1))
        {{key, decode(key, mine)}, rest}
      end)

    pairs
  end

  # A dial of `actor`, named by its internal name. Shared with cameras.
  @spec dial(Actor.t(), String.t()) :: Parameter.t()
  def dial(%Actor{} = actor, internal) when is_binary(internal),
    do: %Parameter{actor: actor, internal: internal, name: internal}

  @spec encode!(term(), term()) :: term()
  def encode!(:color, {r, g, b} = color) when is_number(r) and is_number(g) and is_number(b),
    do: color

  def encode!(:color, other),
    do: raise(ArgumentError, "color must be {r, g, b}, got #{inspect(other)}")

  def encode!(key, value) when key in [:type, :attenuation] do
    case {value, @enums[key]} do
      {code, _} when is_integer(code) -> code
      {atom, codes} when is_map_key(codes, atom) -> codes[atom]
      {other, _} -> raise ArgumentError, "unknown #{key} #{inspect(other)}"
    end
  end

  def encode!(key, value) do
    check_key!(key)
    value
  end

  # Reads `keys` (strings are dials; atoms are checked by the caller) of an
  # owner with an `actor` field, a light or a camera.
  @spec run_get(struct(), [term()], keyword()) :: {:ok, map()} | {:error, Error.t()}
  def run_get(owner, keys, opts) do
    {frame, run} = split(opts)

    with {:ok, colors} <- color_dials(owner, keys, run) do
      batch = Enum.reduce(keys, Batch.new(), &add_get(&2, owner, &1, colors, frame))

      with {:ok, results} <- Batch.run(batch, run) do
        {:ok, keys |> decode_all(results) |> Map.new()}
      end
    end
  end

  # Aims a light or camera at a ref struct, or clears the target with nil.
  @spec run_point_at(struct(), term(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def run_point_at(owner, target, opts) do
    unless is_nil(target) or Ref.ref?(target) do
      raise ArgumentError, "point_at target must be a ref struct or nil, got #{inspect(target)}"
    end

    opts = Keyword.validate!(opts, [:server, :timeout])
    batch = Batch.call(Batch.new(), owner, "PointAt", [target])
    with {:ok, _} <- Batch.run(batch, opts), do: {:ok, :ok}
  end

  # Sets `{key, value}` pairs, already checked and encoded, in order.
  @spec run_set(struct(), [{term(), term()}], keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def run_set(owner, pairs, opts) do
    {frame, run} = split(opts)

    with {:ok, colors} <- color_dials(owner, Enum.map(pairs, &elem(&1, 0)), run) do
      batch = Enum.reduce(pairs, Batch.new(), &add_set(&2, owner, &1, colors, frame))
      with {:ok, _} <- Batch.run(batch, run), do: {:ok, :ok}
    end
  end

  # Checks a light's options and splits them into the frame and the run
  # options. `:mode` is accepted for `ExPoser.Light.apply/2`.
  @spec split(keyword()) :: {term(), keyword()}
  def split(opts) do
    opts = Keyword.validate!(opts, [:frame, :mode, :server, :timeout])
    {Batch.check_frame!(opts[:frame]), Keyword.take(opts, [:server, :timeout])}
  end

  # The property table: atom => {getter, setter}.
  @spec table() :: %{atom() => {String.t(), String.t()}}
  def table, do: @props

  defp decode(:color, [r, g, b]), do: {r, g, b}
  defp decode(key, [value]) when key in [:type, :attenuation], do: decode_enum(key, value)
  defp decode(_key, [value]), do: value

  defp decode_enum(key, code) do
    Enum.find_value(@enums[key], code, fn {atom, value} -> value == code && atom end)
  end
end
