defmodule ExPoser.Light.Rig do
  @moduledoc false
  # The snapshot and apply engine behind `ExPoser.Light.snapshot/2`,
  # `snapshot_all/1` and `apply/2`, and the light creation `create` uses.

  alias ExPoser.{Actor, Batch, Client, Error, Light, Ref, Scene}
  alias ExPoser.Light.{Props, Snapshot}

  @spec check_snapshot!(Snapshot.t()) :: :ok
  def check_snapshot!(%Snapshot{name: name, type: type, dials: dials, props: props}) do
    unless is_binary(name), do: raise(ArgumentError, "snapshot name must be a string")
    Props.encode!(:type, type)

    Enum.each(dials, fn {dial, value} ->
      unless is_binary(dial) and is_number(value) do
        raise ArgumentError,
              "snapshot dials map internal-name strings to numbers, got " <>
                "#{inspect(dial)} => #{inspect(value)}"
      end
    end)

    Enum.each(props, fn {key, value} ->
      case key do
        :color ->
          raise ArgumentError, "a snapshot's props can't hold :color; colour is in its dials"

        :type ->
          raise ArgumentError, "a snapshot's props can't hold :type; use its :type field"

        _ ->
          :ok
      end

      Props.encode!(key, value)
    end)
  end

  @spec check_unique!([Snapshot.t()]) :: :ok
  def check_unique!(snapshots) do
    names = Enum.map(snapshots, & &1.name)

    case names -- Enum.uniq(names) do
      [] -> :ok
      [name | _] -> raise ArgumentError, "duplicate snapshot name #{inspect(name)}"
    end
  end

  # One light per entry of `names` (a string, or nil for Poser's default
  # name), made in one request, in the same order. The `doomed` lights are
  # deleted first, in the same request. Nothing to do sends nothing.
  @spec create_lights([String.t() | nil], [Light.t()], keyword()) ::
          {:ok, [Light.t()]} | {:error, Error.t()}
  def create_lights([], [], _opts), do: {:ok, []}

  def create_lights(names, doomed, opts) do
    deletes =
      doomed
      |> Enum.with_index()
      |> Enum.flat_map(fn {light, i} ->
        [
          Ref.lookup_op({:actor, light.actor.internal}, {:result, 0}, :scene),
          {:invoke, {:result, 1 + 2 * i}, "Delete", []}
        ]
      end)

    {ops, slots} =
      Enum.reduce(names, {[{:call, "Scene", []}] ++ deletes, []}, fn name, {ops, slots} ->
        at = length(ops)
        named = if(name, do: [{:invoke, {:result, at}, "SetName", [name]}], else: [])
        tail = at + length(named) + 1

        added =
          [{:invoke, {:result, 0}, "CreateLight", []}] ++
            named ++
            [{:invoke, {:result, at}, "InternalName", []}, {:invoke, {:result, at}, "Name", []}]

        {ops ++ added, slots ++ [{tail, tail + 1}]}
      end)

    case Client.batch(ops, opts) do
      {:ok, results} ->
        Ref.release_in(results, opts)

        {:ok,
         for {internal, label} <- slots do
           actor = %Actor{
             figure: nil,
             internal: Enum.at(results, internal),
             name: Enum.at(results, label)
           }

           %Light{actor: actor}
         end}

      {:error, %Error{kind: :batch_failed, details: %{partial: partial}} = error} ->
        Ref.release_in(partial, opts)
        {:error, error}

      {:error, _} = error ->
        error
    end
  end

  # One snapshot per light: dial names for all lights (two requests), then
  # one batch that reads every property and dial of every light.
  @spec read_snapshots([Light.t()], term(), keyword()) ::
          {:ok, [Snapshot.t()]} | {:error, Error.t()}
  def read_snapshots(lights, frame, run) do
    prop_keys = [:type | Props.table() |> Map.keys() |> List.delete(:type) |> Enum.sort()]

    with {:ok, rows} <- Ref.children_many(lights, "Parameters", [], run) do
      keys_per_light =
        Enum.map(rows, fn dials -> prop_keys ++ Enum.map(dials, & &1["InternalName"]) end)

      pairs = Enum.zip(lights, keys_per_light)

      with {:ok, results} <- pairs |> snapshot_batch(frame) |> Batch.run(run) do
        {:ok, snapshots_from(pairs, results)}
      end
    end
  end

  @spec run_apply([Snapshot.t()], :merge | :replace, term(), keyword()) ::
          {:ok, %{skipped: [{String.t(), String.t()}]}} | {:error, Error.t()}
  def run_apply([], :merge, _frame, _run), do: {:ok, %{skipped: []}}

  def run_apply([], :replace, _frame, run) do
    with {:ok, lights} <- Scene.lights(run),
         {:ok, []} <- create_lights([], lights, run) do
      {:ok, %{skipped: []}}
    end
  end

  def run_apply(snapshots, :merge, frame, run) do
    with {:ok, lights} <- Scene.lights(run),
         {:ok, matched} <- match_lights(snapshots, lights),
         {:ok, targets} <- fill_missing(snapshots, matched, run) do
      write_snapshots(snapshots, targets, frame, run)
    end
  end

  def run_apply(snapshots, :replace, frame, run) do
    with {:ok, lights} <- Scene.lights(run),
         {:ok, targets} <- create_lights(Enum.map(snapshots, & &1.name), lights, run) do
      write_snapshots(snapshots, targets, frame, run)
    end
  end

  # Splits the results by key type: atom keys are properties (into `props`,
  # minus `:type`), string keys are dial internal names (into `dials`).
  defp build_snapshot(light, keys, results) do
    values = keys |> Props.decode_all(results) |> Map.new()
    {type, values} = Map.pop!(values, :type)
    {props, dials} = Enum.split_with(values, fn {key, _value} -> is_atom(key) end)

    %Snapshot{name: light.actor.name, type: type, dials: Map.new(dials), props: Map.new(props)}
  end

  # Replaces each nil in `matched` with a light created for its snapshot, in
  # one request, or sends nothing when none is missing.
  defp fill_missing(snapshots, matched, run) do
    missing = for {snapshot, nil} <- Enum.zip(snapshots, matched), do: snapshot.name

    with {:ok, created} <- create_lights(missing, [], run) do
      {filled, []} =
        Enum.map_reduce(matched, created, fn
          nil, [light | rest] -> {light, rest}
          light, rest -> {light, rest}
        end)

      {:ok, filled}
    end
  end

  # One light per snapshot, nil where none matches, or the first ambiguous
  # name in snapshot order.
  defp match_lights(snapshots, lights) do
    by_name = Enum.group_by(lights, & &1.actor.name)
    found = Enum.map(snapshots, &Map.get(by_name, &1.name, []))

    case Enum.find(found, &match?([_, _ | _], &1)) do
      nil -> {:ok, Enum.map(found, &List.first/1)}
      matches -> {:error, %Error{kind: :ambiguous, details: %{matches: matches}}}
    end
  end

  defp mutate_batch(rows, frame) do
    Enum.reduce(rows, Batch.new(), fn {light, snapshot, present}, acc ->
      dials = Enum.filter(Enum.sort(snapshot.dials), fn {dial, _value} -> dial in present end)
      pairs = [{:type, snapshot.type} | Enum.sort(snapshot.props)] ++ dials

      Enum.reduce(pairs, acc, fn {key, value}, b ->
        Props.add_set(b, light, {key, Props.encode!(key, value)}, nil, frame)
      end)
    end)
  end

  defp skipped(rows) do
    for {_light, snapshot, present} <- rows,
        {dial, _value} <- Enum.sort_by(snapshot.dials, &elem(&1, 0)),
        dial not in present,
        do: {snapshot.name, dial}
  end

  defp snapshot_batch(pairs, frame) do
    Enum.reduce(pairs, Batch.new(), fn {light, keys}, acc ->
      Enum.reduce(keys, acc, &Props.add_get(&2, light, &1, nil, frame))
    end)
  end

  defp snapshots_from(pairs, results) do
    {snapshots, []} =
      Enum.map_reduce(pairs, results, fn {light, keys}, rest ->
        {mine, rest} = Enum.split(rest, length(keys))
        {build_snapshot(light, keys, mine), rest}
      end)

    snapshots
  end

  # Reads each target's dial names, then writes every snapshot onto its
  # target in one batch.
  defp write_snapshots(snapshots, targets, frame, run) do
    with {:ok, dial_rows} <- Ref.children_many(targets, "Parameters", [], run),
         present = Enum.map(dial_rows, fn rows -> Enum.map(rows, & &1["InternalName"]) end),
         rows = Enum.zip([targets, snapshots, present]),
         {:ok, _} <- rows |> mutate_batch(frame) |> Batch.run(run) do
      {:ok, %{skipped: skipped(rows)}}
    end
  end
end
