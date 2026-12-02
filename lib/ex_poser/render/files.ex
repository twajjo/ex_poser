defmodule ExPoser.Render.Files do
  @moduledoc false
  # The render-folder operations behind `ExPoser.Render.files/1` and
  # `ExPoser.Render.read_file/2`: option checks, listing, the chunked read,
  # and the "redeploy" error for an add-on without the file operations.

  alias ExPoser.{Client, Error}

  @default_chunk 4 * 1024 * 1024
  @max_chunk 16 * 1024 * 1024
  @redeploy "the Poser add-on is too old for this call: " <>
              "redeploy it (scripts/deploy_addon.sh) and restart Poser"

  # Checked here, not left to the client: the client's own bad_request for a
  # bad timeout would read as "redeploy the add-on" after old_bridge_error/1.
  # nil means the client's default.
  @spec check_timeout!(term()) :: :ok
  def check_timeout!(timeout)
      when is_nil(timeout) or timeout == :infinity or (is_integer(timeout) and timeout >= 0),
      do: :ok

  def check_timeout!(timeout) do
    raise ArgumentError,
          "timeout must be a whole number of milliseconds or :infinity, got #{inspect(timeout)}"
  end

  @spec list(keyword()) ::
          {:ok, [%{name: String.t(), size: non_neg_integer(), mtime: DateTime.t()}]}
          | {:error, Error.t()}
  def list(opts) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    check_timeout!(opts[:timeout])

    with {:ok, entries} <- opts |> Client.list_render_files() |> old_bridge_error() do
      {:ok, Enum.map(entries, &file_entry/1)}
    end
  end

  # An add-on older than the file operations answers them with bad_request:
  # say to redeploy it. Public so a test can reach it.
  @spec old_bridge_error(term()) :: term()
  def old_bridge_error({:error, %Error{kind: :bad_request}}),
    do: {:error, %Error{kind: :bad_request, message: @redeploy}}

  def old_bridge_error(result), do: result

  @spec read(String.t(), keyword()) :: {:ok, binary()} | {:error, Error.t()}
  def read(name, opts) do
    opts = Keyword.validate!(opts, [:server, :timeout, chunk: @default_chunk])
    {chunk, opts} = Keyword.pop!(opts, :chunk)
    check_name!(name)
    check_chunk!(chunk)
    check_timeout!(opts[:timeout])
    read_chunks(name, 0, chunk, opts, [])
  end

  defp check_chunk!(chunk) when is_integer(chunk) and chunk in 1..@max_chunk//1, do: :ok

  defp check_chunk!(chunk) do
    raise ArgumentError, "chunk must be an integer from 1 to #{@max_chunk}, got #{inspect(chunk)}"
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
end
