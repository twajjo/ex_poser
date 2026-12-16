defmodule ExPoser.Settings do
  @moduledoc false
  # The shared, table-driven core behind ExPoser.Render, ExPoser.FireFly,
  # ExPoser.SuperFly and ExPoser.MovieMaker: key lookup, value checks, encoding,
  # batching and decoding of getter/setter pairs on one target ref. A table is %{target: ref, label:
  # name, props: %{key => {getter, setter, kind}}}. Keys and values are checked
  # before any request, `set` sends its keys in sorted order, and `settings`
  # leaves out nil values. A key whose getter is nil is set-only (Poser can't
  # read it): `get` raises for it before any request, and `settings` skips it.

  alias ExPoser.{Batch, Const, Error, Ref}

  @type kind ::
          :int
          | :float
          | :string
          | :int_or_string
          | :color
          | :pair
          | :flag_and_float
          | :resolution
          | {:enum, atom()}
  @type table :: %{
          target: Ref.ref(),
          label: String.t(),
          props: %{atom() => {String.t() | nil, String.t(), kind()}}
        }

  @doc false
  @spec get(table(), atom() | [atom()], keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(_table, [], opts) do
    run_opts(opts)
    {:ok, %{}}
  end

  def get(table, keys, opts) when is_list(keys) do
    getters = Enum.map(keys, &fetch_getter!(table, &1))
    opts = run_opts(opts)
    batch = Enum.reduce(getters, Batch.new(), &Batch.call(&2, table.target, &1))

    with {:ok, results} <- Batch.run(batch, opts) do
      {:ok,
       keys
       |> Enum.zip(results)
       |> Map.new(fn {key, value} -> {key, decode(table, key, value)} end)}
    end
  end

  def get(table, key, opts) do
    with {:ok, map} <- get(table, [key], opts), do: {:ok, Map.fetch!(map, key)}
  end

  @doc false
  @spec props(table()) :: [atom()]
  def props(table), do: table.props |> Map.keys() |> Enum.sort()

  @doc false
  @spec set(table(), map(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def set(table, attrs, opts) when is_map(attrs) and is_list(opts) do
    calls = attrs |> Enum.sort() |> Enum.map(fn {key, value} -> check!(table, key, value) end)
    opts = run_opts(opts)
    run_calls(table, calls, opts)
  end

  @doc false
  @spec settings(table(), keyword()) :: {:ok, %{atom() => term()}} | {:error, Error.t()}
  def settings(table, opts) do
    readable = for key <- props(table), elem(table.props[key], 0), do: key

    with {:ok, map} <- get(table, readable, opts),
         do: {:ok, map |> Enum.reject(fn {_key, value} -> is_nil(value) end) |> Map.new()}
  end

  # Checks `key` and `value` and returns the setter's `{method, args}`.
  # Raises `ArgumentError` for an unknown key or a value of the wrong shape.
  defp check!(table, key, value) do
    {_getter, setter, kind} = fetch_prop!(table, key)
    {setter, encode!(kind, key, value)}
  end

  defp decode(table, key, value) do
    case {elem(Map.fetch!(table.props, key), 2), value} do
      {{:enum, group}, code} ->
        group |> enum_atoms() |> Map.get(code, code)

      {kind, list} when kind in [:color, :pair, :flag_and_float] and is_list(list) ->
        List.to_tuple(list)

      _ ->
        value
    end
  end

  defp encode!(:color, _key, {r, g, b}) when is_number(r) and is_number(g) and is_number(b),
    do: [r * 1.0, g * 1.0, b * 1.0]

  defp encode!({:enum, _group}, _key, code) when is_integer(code), do: [code]

  defp encode!({:enum, group} = kind, key, value) when is_atom(value) do
    if value in enum_keys(group),
      do: [apply(Const, group, [value])],
      else: raise_bad!(kind, key, value)
  end

  defp encode!(:flag_and_float, _key, {on, n}) when is_integer(on) and is_number(n),
    do: [on, n * 1.0]

  defp encode!(:float, _key, value) when is_number(value), do: [value * 1.0]

  defp encode!(:int, _key, value) when is_integer(value), do: [value]

  defp encode!(:int_or_string, _key, value) when is_integer(value) or is_binary(value),
    do: [value]

  defp encode!(:pair, _key, {x, y}) when is_integer(x) and is_integer(y), do: [x, y]

  defp encode!(:resolution, _key, n) when is_number(n), do: [n * 1.0]
  defp encode!(:resolution, _key, {n, :inches}) when is_number(n), do: [n * 1.0, 0]
  defp encode!(:resolution, _key, {n, :cm}) when is_number(n), do: [n * 1.0, 1]

  defp encode!(:string, _key, value) when is_binary(value), do: [value]

  defp encode!(kind, key, value), do: raise_bad!(kind, key, value)

  # code => atom for a Const group
  defp enum_atoms(group), do: Map.new(enum_keys(group), &{apply(Const, group, [&1]), &1})

  defp enum_keys(group), do: apply(Const, :"#{group}_keys", [])

  defp fetch_getter!(table, key) do
    case fetch_prop!(table, key) do
      {nil, _setter, _kind} ->
        raise ArgumentError,
              "#{table.label} key #{inspect(key)} is set-only: Poser can't read it back"

      {getter, _setter, _kind} ->
        getter
    end
  end

  defp fetch_prop!(table, key) do
    case table.props do
      %{^key => prop} ->
        prop

      _ ->
        raise ArgumentError,
              "unknown #{table.label} key #{inspect(key)}, expected one of #{inspect(props(table))}"
    end
  end

  defp kind_label(:color), do: "{r, g, b} tuple of numbers"
  defp kind_label({:enum, group}), do: "Const.#{group} atom or integer code"
  defp kind_label(:flag_and_float), do: "{on, amount} tuple, an integer and a number"
  defp kind_label(:float), do: "number"
  defp kind_label(:int), do: "integer"
  defp kind_label(:int_or_string), do: "integer or string"
  defp kind_label(:pair), do: "{x, y} tuple of integers"
  defp kind_label(:resolution), do: "number, {n, :inches} or {n, :cm}"
  defp kind_label(:string), do: "string"

  defp raise_bad!(kind, key, value) do
    raise ArgumentError, "#{inspect(key)} takes a #{kind_label(kind)}, got #{inspect(value)}"
  end

  defp run_calls(_table, [], _opts), do: {:ok, :ok}

  defp run_calls(table, calls, opts) do
    batch =
      Enum.reduce(calls, Batch.new(), fn {setter, args}, b ->
        Batch.call(b, table.target, setter, args)
      end)

    with {:ok, _} <- Batch.run(batch, opts), do: {:ok, :ok}
  end

  defp run_opts(opts), do: Keyword.validate!(opts, [:server, :timeout])
end
