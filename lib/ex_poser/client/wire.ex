defmodule ExPoser.Client.Wire do
  @moduledoc false
  # Turns `ExPoser.Client` requests into protocol frames. Pure: no state and
  # no I/O.

  alias ExPoser.{Codec, Error}

  # Malformed arguments must not crash the shared client: report them to the caller.
  @spec build_frame(term(), non_neg_integer()) :: {:ok, tuple()} | {:error, Error.t()}
  def build_frame(req, id) do
    {:ok, frame(req, id)}
  rescue
    e in [ArgumentError, FunctionClauseError, Protocol.UndefinedError] ->
      {:error, %Error{kind: :bad_request, message: Exception.message(e)}}
  end

  @spec frame(term(), non_neg_integer()) :: tuple()
  def frame({:call, name, args, kw}, id), do: {:C, id, name, Codec.to_wire(args), kw_map(kw)}

  def frame({:invoke, target, method, args, kw}, id),
    do: {:I, id, Codec.to_wire(target), method, Codec.to_wire(args), kw_map(kw)}

  def frame({:get_attr, target, attr}, id), do: {:G, id, Codec.to_wire(target), attr}
  def frame({:batch, ops}, id), do: {:B, id, Enum.map(ops, &batch_op/1)}
  def frame({:release, handles}, id), do: {:R, id, Codec.to_wire(handles)}

  def frame({:raw, module, function, args}, id),
    do: {:X, id, module, function, Codec.to_wire(args)}

  def frame(:ping, id), do: {:ping, id}
  def frame(:stats, id), do: {:S, id}
  def frame(:list_render_files, id), do: {:L, id}

  def frame({:read_render_file, name, offset, length}, id),
    do: {:F, id, name, offset, length}

  defp batch_op({:call, name, args}), do: batch_op({:call, name, args, []})
  defp batch_op({:call, name, args, kw}), do: {:C, name, Codec.to_wire(args), kw_map(kw)}
  defp batch_op({:invoke, t, m, args}), do: batch_op({:invoke, t, m, args, []})

  defp batch_op({:invoke, t, m, args, kw}),
    do: {:I, Codec.to_wire(t), m, Codec.to_wire(args), kw_map(kw)}

  defp batch_op({:get_attr, t, attr}), do: {:G, Codec.to_wire(t), attr}

  defp kw_map(kw), do: Map.new(kw, fn {k, v} -> {to_string(k), Codec.to_wire(v)} end)
end
