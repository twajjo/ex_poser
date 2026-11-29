defmodule ExPoser.Batch.Runner do
  @moduledoc false
  # Sends the chunks `ExPoser.Batch.Compiler` makes, one request each, and
  # turns the replies into the caller's results. On failure it releases every
  # handle the batch made, moves the frame back and maps the error to the
  # caller's op.

  alias ExPoser.{Client, Codec, Error, ShaderNode}

  @scene {:call, "Scene", []}
  @read_frame {:invoke, {:result, 0}, "Frame", []}

  @spec run_chunks(list(), tuple(), keyword(), map()) :: {:ok, [term()]} | {:error, Error.t()}
  def run_chunks([], _kinds, _opts, st), do: {:ok, st.acc |> Enum.reverse() |> Enum.concat()}

  def run_chunks([{wire, roles} | rest], kinds, opts, st) do
    wire = substitute(wire, st.orig, st.created)

    case Client.batch(wire, opts) do
      {:ok, results} ->
        release(lookup_handles(results, roles) ++ created_handles(results, roles, kinds), opts)

        st = %{
          st
          | orig: orig(st.orig, wire, results),
            moved: st.moved or moves?(wire, roles),
            created: Map.merge(st.created, created_names(results, roles, kinds))
        }

        run_chunks(rest, kinds, opts, %{
          st
          | acc: [caller_results(results, roles, kinds) | st.acc]
        })

      {:error, %Error{kind: :batch_failed, details: details}} ->
        %{index: i, cause: cause, partial: partial} = details
        release(Codec.handles_in(partial) ++ acc_handles(st), opts)
        orig = orig(st.orig, wire, partial)
        if st.moved or moves?(Enum.take(wire, i), roles), do: restore(orig, opts)
        {:error, map_error(i, cause, partial, wire, roles)}

      {:error, error} ->
        release(acc_handles(st), opts)
        if st.moved or moves?(wire, roles), do: restore(st.orig, opts)
        {:error, error}
    end
  end

  # Caller results of chunks that already ran; the caller never receives them.
  defp acc_handles(st), do: st.acc |> Enum.concat() |> Codec.handles_in()

  # A caller op whose receiver is a lookup that found nothing is a not_found
  # for that lookup's path; any other failure keeps the caller's index.
  defp caller_error(i, k, cause, partial, wire, roles) do
    with {:result, j} when is_map_key(roles, j) <- wire |> Enum.at(i) |> target(),
         {{:lookup, [_ | _] = prefix, _}, nil} <- {roles[j], Enum.at(partial, j)} do
      not_found(prefix, k, cause)
    else
      _ -> with_index(cause, k)
    end
  end

  defp caller_results(results, roles, kinds) do
    for {result, i} <- Enum.with_index(results), {:caller, k} <- [roles[i]] do
      case elem(kinds, k) do
        :ok -> :ok
        {:created, tree} -> created_node(tree, results, i)
        :value -> result
      end
    end
  end

  # The CreateNode handles of a finished chunk; the caller never gets them.
  defp created_handles(results, roles, kinds) do
    for {result, i} <- Enum.with_index(results),
        {:caller, k} <- [roles[i]],
        match?({:created, _}, elem(kinds, k)),
        do: result
  end

  # k => InternalName for each CreateNode of a finished chunk, for later chunks.
  defp created_names(results, roles, kinds) do
    for {_, i} <- Enum.with_index(results),
        {:caller, k} <- [roles[i]],
        match?({:created, _}, elem(kinds, k)),
        into: %{},
        do: {k, Enum.at(results, i + 1)}
  end

  # The CreateNode handle is at `i`; its InternalName and Name reads follow.
  defp created_node(tree, results, i) do
    %ShaderNode{tree: tree, internal: Enum.at(results, i + 1), name: Enum.at(results, i + 2)}
  end

  defp lookup_handles(results, roles) do
    results
    |> Enum.with_index()
    |> Enum.filter(fn {_, i} -> match?({:lookup, _, _}, roles[i]) end)
    |> Enum.map(&elem(&1, 0))
    |> Codec.handles_in()
  end

  defp map_error(i, cause, partial, wire, roles) do
    case roles[i] do
      {:lookup, [_ | _] = prefix, k} ->
        not_found(prefix, k, cause)

      {:lookup, [], k} ->
        with_index(cause, k)

      {_, k} ->
        caller_error(i, k, cause, partial, wire, roles)
    end
  end

  defp moves?(wire, roles) do
    wire
    |> Enum.with_index()
    |> Enum.any?(fn {op, i} ->
      match?({:invoke, _, "SetFrame", _}, op) and match?({:frame, _}, roles[i])
    end)
  end

  defp not_found(path, k, cause), do: Error.not_found(path, k, cause)

  # The first chunk of a framed batch reads the original frame at wire op 1.
  defp orig(nil, [_, @read_frame | _], [_, frame | _]), do: frame
  defp orig(orig, _wire, _results), do: orig

  defp release([], _opts), do: :ok
  defp release(handles, opts), do: Client.release(handles, opts)

  defp restore(nil, _opts), do: :ok

  defp restore(orig, opts) do
    ops = [@scene, {:invoke, {:result, 0}, "SetFrame", [orig]}]

    case Client.batch(ops, opts) do
      {:ok, results} ->
        release(Codec.handles_in(results), opts)

      {:error, %Error{kind: :batch_failed, details: %{partial: p}}} ->
        release(Codec.handles_in(p), opts)

      {:error, _} ->
        :ok
    end
  end

  defp substitute(wire, orig, created) do
    Enum.map(wire, fn
      {:invoke, t, "SetFrame", [:original_frame]} when orig != nil ->
        {:invoke, t, "SetFrame", [orig]}

      # Markers only come from creates in earlier chunks, whose names are recorded.
      {:invoke, t, "NodeByInternalName", [{:created_name, k}]} ->
        {:invoke, t, "NodeByInternalName", [Map.fetch!(created, k)]}

      op ->
        op
    end)
  end

  defp target({:invoke, target, _method, _args}), do: target
  defp target(_), do: nil

  defp with_index(%Error{details: details} = cause, k),
    do: %{cause | details: Map.merge(details || %{}, %{index: k})}
end
