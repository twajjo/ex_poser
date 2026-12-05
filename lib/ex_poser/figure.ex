defmodule ExPoser.Figure do
  @moduledoc """
  A figure, as listed in the GUI's figure menu (e.g. "Figure 1"), and the
  parent of its body parts.

  `internal` is Poser's internal name and the key; `name` is the GUI label,
  which can be renamed or repeated. The struct is a path, not a live object:
  it holds no handle and works across reconnects.

      iex> inspect(%ExPoser.Figure{internal: "figure 1", name: "Andy"})
      "#ExPoser.Figure<figure 1>"
      iex> ExPoser.Ref.path(%ExPoser.Figure{internal: "figure 1", name: "Andy"})
      [figure: "figure 1"]

  ## Getting one

  `ExPoser.Scene.figures/1` lists them and `ExPoser.Scene.figure/2` finds one by
  internal or display name. A struct built by hand with the right `internal`
  works too; `name` is only for display.

  ## Common tasks

      {:ok, parts} = ExPoser.Figure.actors(fig)
      {:ok, arm} = ExPoser.Figure.actor(fig, "Left Forearm")
      {:ok, bend} = ExPoser.Figure.parameter(fig, "Left Forearm", "Bend")
      {:ok, :ok} = ExPoser.Figure.set(fig, :visible, false)

  See [Posing](posing.md) and
  [Show and hide for a shot](rendering.md#show-and-hide-for-a-shot).
  """

  @enforce_keys [:internal, :name]
  defstruct [:internal, :name]

  @type t :: %__MODULE__{internal: String.t(), name: String.t()}

  @typedoc "A property key; `props/0` lists them."
  @type prop :: :visible

  alias ExPoser.{Actor, Batch, Error, Material, Parameter, Ref}

  # Properties: atom key => {getter, setter}.
  @props %{visible: {"Visible", "SetVisible"}}

  @doc group: "Lookup"
  @doc """
  Finds a body part by internal name (`"hip"`) or by display name (`"Hip"`).

  The internal name is tried first and costs one round trip, and a hit always
  wins. A display name costs two more and can match several parts, which gives
  `:ambiguous` with the candidates under `details.matches`. No match gives
  `:not_found`. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.actor(figure, "hip")
      #=> {:ok, #ExPoser.Actor<figure 1/hip>}
      ExPoser.Figure.actor(figure, "nope")
      #=> {:error, %ExPoser.Error{kind: :not_found, ...}}
  """
  @spec actor(t(), String.t(), keyword()) :: {:ok, Actor.t()} | {:error, Error.t()}
  def actor(%__MODULE__{} = f, name, opts \\ []) when is_binary(name) do
    opts = run_opts(opts)
    guess = %Actor{figure: f, internal: name, name: name}
    Ref.lookup(guess, f, "Actors", name, &build(f, &1), opts)
  end

  @doc group: "Lookup"
  @doc """
  Like `actor/3`, but returns the struct and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.actor!(figure, "hip")
      #=> #ExPoser.Actor<figure 1/hip>
  """
  @spec actor!(t(), String.t(), keyword()) :: Actor.t()
  def actor!(f, name, opts \\ []), do: f |> actor(name, opts) |> Ref.unwrap!()

  @doc group: "Lookup"
  @doc """
  Lists the figure's body parts, in Poser's order. Props, cameras and lights
  belong to the scene, not the figure; see `ExPoser.Scene.actors/1`.
  Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.actors(figure)
      #=> {:ok, [#ExPoser.Actor<figure 1/hip>, ...]}
  """
  @spec actors(t(), keyword()) :: {:ok, [Actor.t()]} | {:error, Error.t()}
  def actors(%__MODULE__{} = f, opts \\ []) do
    opts = run_opts(opts)

    with {:ok, rows} <- Ref.children(f, "Actors", [], opts),
         do: {:ok, Enum.map(rows, &build(f, &1))}
  end

  @doc group: "Lookup"
  @doc """
  Like `actors/2`, but returns the list and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.actors!(figure)
      #=> [#ExPoser.Actor<figure 1/hip>, ...]
  """
  @spec actors!(t(), keyword()) :: [Actor.t()]
  def actors!(f, opts \\ []), do: f |> actors(opts) |> Ref.unwrap!()

  @doc group: "Properties"
  @doc """
  Reads one property (an atom from `props/0`), true or false. An unknown
  property raises `ArgumentError`. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.get(figure, :visible)
      #=> {:ok, true}
  """
  @spec get(t(), prop(), keyword()) :: {:ok, boolean()} | {:error, Error.t()}
  def get(%__MODULE__{} = f, key, opts \\ []) when is_atom(key) do
    {getter, _setter} = prop!(key)

    with {:ok, [v]} <- Batch.new() |> Batch.call(f, getter, []) |> Batch.run(run_opts(opts)),
         do: {:ok, flag(v)}
  end

  @doc group: "Properties"
  @doc """
  Like `get/3`, but returns the value and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.get!(figure, :visible)
      #=> true
  """
  @spec get!(t(), prop(), keyword()) :: boolean()
  def get!(f, key, opts \\ []), do: f |> get(key, opts) |> Ref.unwrap!()

  @doc group: "Escape hatch"
  @doc """
  The figure's `%ExPoser.Handle{}`, for calls this library doesn't wrap.

  The handle belongs to the caller: release it with `ExPoser.Client.release/2`.
  Options: `:server`, `:timeout`.

  ## Examples

      {:ok, h} = ExPoser.Figure.handle(figure)
      ExPoser.Client.invoke(h, "Name")
      #=> {:ok, "Figure 1"}
      ExPoser.Client.release([h])
  """
  @spec handle(t(), keyword()) :: {:ok, ExPoser.Handle.t()} | {:error, Error.t()}
  def handle(%__MODULE__{} = f, opts \\ []) do
    Batch.new()
    |> Batch.call(f, "InternalName", [])
    |> Batch.call(:scene, "FigureByInternalName", [f.internal])
    |> Batch.run(run_opts(opts))
    |> Actor.to_handle(f)
  end

  @doc group: "Escape hatch"
  @doc """
  Like `handle/2`, but returns the handle and raises `ExPoser.Error` on failure.

  ## Examples

      h = ExPoser.Figure.handle!(figure)
      ExPoser.Client.release([h])
  """
  @spec handle!(t(), keyword()) :: ExPoser.Handle.t()
  def handle!(f, opts \\ []), do: f |> handle(opts) |> Ref.unwrap!()

  @doc group: "Materials"
  @doc """
  Finds one of the figure's materials by display name. A name Poser doesn't
  have gives `:not_found`. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.material(figure, "Skin")
      #=> {:ok, #ExPoser.Material<Skin>}
  """
  @spec material(t(), String.t(), keyword()) :: {:ok, Material.t()} | {:error, Error.t()}
  def material(%__MODULE__{} = f, name, opts \\ []) when is_binary(name),
    do: Material.find(%Material{owner: f, name: name}, run_opts(opts))

  @doc group: "Materials"
  @doc """
  Like `material/3`, but returns the struct and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.material!(figure, "Skin")
      #=> #ExPoser.Material<Skin>
  """
  @spec material!(t(), String.t(), keyword()) :: Material.t()
  def material!(f, name, opts \\ []), do: f |> material(name, opts) |> Ref.unwrap!()

  @doc group: "Materials"
  @doc """
  Lists the figure's materials, in Poser's order. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.materials(figure)
      #=> {:ok, [#ExPoser.Material<Skin>, #ExPoser.Material<Hair>]}
  """
  @spec materials(t(), keyword()) :: {:ok, [Material.t()]} | {:error, Error.t()}
  def materials(%__MODULE__{} = f, opts \\ []), do: Material.list(f, run_opts(opts))

  @doc group: "Materials"
  @doc """
  Like `materials/2`, but returns the list and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.materials!(figure)
      #=> [#ExPoser.Material<Skin>, #ExPoser.Material<Hair>]
  """
  @spec materials!(t(), keyword()) :: [Material.t()]
  def materials!(f, opts \\ []), do: f |> materials(opts) |> Ref.unwrap!()

  @doc group: "Lookup"
  @doc """
  Finds a dial on one of the figure's body parts, each by internal or display
  name; see `actor/3` and `ExPoser.Actor.parameter/3`. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.parameter(figure, "hip", "xtran")
      #=> {:ok, #ExPoser.Parameter<figure 1/hip/xtran>}
  """
  @spec parameter(t(), String.t(), String.t(), keyword()) ::
          {:ok, Parameter.t()} | {:error, Error.t()}
  def parameter(%__MODULE__{} = f, actor_name, parm_name, opts \\ [])
      when is_binary(actor_name) and is_binary(parm_name) do
    opts = run_opts(opts)
    with {:ok, a} <- actor(f, actor_name, opts), do: Actor.parameter(a, parm_name, opts)
  end

  @doc group: "Lookup"
  @doc """
  Like `parameter/4`, but returns the struct and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.parameter!(figure, "hip", "xtran")
      #=> #ExPoser.Parameter<figure 1/hip/xtran>
  """
  @spec parameter!(t(), String.t(), String.t(), keyword()) :: Parameter.t()
  def parameter!(f, actor_name, parm_name, opts \\ []),
    do: f |> parameter(actor_name, parm_name, opts) |> Ref.unwrap!()

  @doc group: "Properties"
  @doc """
  The property keys `get/3` and `set/3` take, A to Z: `:visible`, whether
  the whole figure is shown.

  ## Examples

      ExPoser.Figure.props()
      #=> [:visible]
  """
  @spec props() :: [prop()]
  def props, do: @props |> Map.keys() |> Enum.sort()

  @doc group: "Properties"
  @doc """
  Sets properties (atoms from `props/0`), either one
  (`set(f, :visible, false)`) or several in one round trip
  (`set(f, %{visible: false})`). A property takes `true` or `false`. An
  unknown property or a non-boolean value raises `ArgumentError` before
  any request. Options: `:server`, `:timeout`.

  ## Examples

      ExPoser.Figure.set(figure, :visible, false)
      #=> {:ok, :ok}
      ExPoser.Figure.set(figure, %{visible: true})
      #=> {:ok, :ok}
  """
  @spec set(t(), prop() | %{prop() => boolean()}, boolean() | keyword()) ::
          {:ok, :ok} | {:error, Error.t()}
  def set(f, key_or_map, value_or_opts \\ [])

  def set(%__MODULE__{} = f, values, opts) when is_map(values) and is_list(opts),
    do: set_all(f, Enum.to_list(values), opts)

  def set(%__MODULE__{} = f, key, value) when is_atom(key), do: set(f, key, value, [])

  @doc group: "Properties"
  @doc """
  Sets one property; see `set/3`.

  ## Examples

      ExPoser.Figure.set(figure, :visible, false, timeout: 10_000)
      #=> {:ok, :ok}
  """
  @spec set(t(), prop(), boolean(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(%__MODULE__{} = f, key, value, opts) when is_atom(key) and is_list(opts),
    do: set_all(f, [{key, value}], opts)

  @doc group: "Properties"
  @doc """
  Like `set/3`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.set!(figure, :visible, false)
      #=> :ok
  """
  @spec set!(t(), prop() | %{prop() => boolean()}, boolean() | keyword()) :: :ok
  def set!(f, key_or_map, value_or_opts \\ []),
    do: f |> set(key_or_map, value_or_opts) |> Ref.unwrap!()

  @doc group: "Properties"
  @doc """
  Like `set/4`, but returns `:ok` and raises `ExPoser.Error` on failure.

  ## Examples

      ExPoser.Figure.set!(figure, :visible, false, timeout: 10_000)
      #=> :ok
  """
  @spec set!(t(), prop(), boolean(), keyword()) :: :ok
  def set!(f, key, value, opts), do: f |> set(key, value, opts) |> Ref.unwrap!()

  defp build(f, row), do: %Actor{figure: f, internal: row["InternalName"], name: row["Name"]}

  # Poser takes 1 and 0 for a flag.
  defp encode!(_key, true), do: 1
  defp encode!(_key, false), do: 0

  defp encode!(key, value),
    do: raise(ArgumentError, "#{key} must be true or false, got #{inspect(value)}")

  # Python truthiness: Poser may answer 1/0 or True/False.
  defp flag(v), do: v not in [0, false, nil]

  defp prop!(key) do
    case @props do
      %{^key => pair} -> pair
      _ -> raise ArgumentError, "unknown figure property #{inspect(key)}"
    end
  end

  defp run_opts(opts), do: Keyword.validate!(opts, [:server, :timeout])

  # Every pair is checked before the batch is built, so a bad one sends nothing.
  defp set_all(f, pairs, opts) do
    calls =
      Enum.map(pairs, fn {key, value} ->
        {_getter, setter} = prop!(key)
        {setter, encode!(key, value)}
      end)

    batch =
      Enum.reduce(calls, Batch.new(), fn {setter, arg}, b -> Batch.call(b, f, setter, [arg]) end)

    with {:ok, _} <- Batch.run(batch, run_opts(opts)), do: {:ok, :ok}
  end

  defimpl Inspect do
    def inspect(%{internal: internal}, _opts), do: "#ExPoser.Figure<#{internal}>"
  end
end
