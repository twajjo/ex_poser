defmodule ExPoser.ImExporter do
  @moduledoc """
  Poser's importer and exporter for geometry files such as OBJ. This
  module reads the default options of a format and the readable names of
  its option keys. Each function wraps one PoserPython `ImExporter` call,
  named in its doc. Options for every function: `:server`, `:timeout` and
  `plugin:`, a plugin name. Poser needs one only when several plugins handle
  the format; the default `nil` (Python `None`) works when only one does.
  A bad argument or option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Client, Error, Ref}

  @doc """
  Reads the readable name of an export option (Poser's
  `ImExporter.ExportOptionString(suffix, plugin, key)`). `format` is the
  file suffix, such as `"obj"`, and `key` is an integer option key.

  ## Examples

      ExPoser.ImExporter.export_option_name("obj", 21)
      #=> {:ok, "Percent scale"}
  """
  @spec export_option_name(String.t(), integer(), keyword()) ::
          {:ok, String.t()} | {:error, Error.t()}
  def export_option_name(format, key, opts \\ []) do
    check_format!(format)
    check_key!(key)
    {plugin, opts} = split_opts!(opts)
    run("ExportOptionString", [format, plugin, key], opts)
  end

  @doc "Like `export_option_name/3`, but returns the name and raises `ExPoser.Error` on failure."
  @spec export_option_name!(String.t(), integer(), keyword()) :: String.t()
  def export_option_name!(format, key, opts \\ []),
    do: format |> export_option_name(key, opts) |> Ref.unwrap!()

  @doc """
  Reads the default export options of a format (Poser's
  `ImExporter.ExportOptions(suffix, plugin)`) as a map from integer option
  key to value. Use `export_option_name/3` for the readable name of a key.

  ## Examples

      ExPoser.ImExporter.export_options("obj")
      #=> {:ok, %{21 => 100.0, 24 => 1}}
  """
  @spec export_options(String.t(), keyword()) ::
          {:ok, %{integer() => number()}} | {:error, Error.t()}
  def export_options(format, opts \\ []) do
    check_format!(format)
    {plugin, opts} = split_opts!(opts)
    run("ExportOptions", [format, plugin], opts)
  end

  @doc "Like `export_options/2`, but returns the map and raises `ExPoser.Error` on failure."
  @spec export_options!(String.t(), keyword()) :: %{integer() => number()}
  def export_options!(format, opts \\ []), do: format |> export_options(opts) |> Ref.unwrap!()

  @doc """
  Reads the readable name of an import option (Poser's
  `ImExporter.ImportOptionString(suffix, plugin, key)`). `format` is the
  file suffix, such as `"obj"`, and `key` is an integer option key.

  ## Examples

      ExPoser.ImExporter.import_option_name("obj", 1)
      #=> {:ok, "Place on floor"}
  """
  @spec import_option_name(String.t(), integer(), keyword()) ::
          {:ok, String.t()} | {:error, Error.t()}
  def import_option_name(format, key, opts \\ []) do
    check_format!(format)
    check_key!(key)
    {plugin, opts} = split_opts!(opts)
    run("ImportOptionString", [format, plugin, key], opts)
  end

  @doc "Like `import_option_name/3`, but returns the name and raises `ExPoser.Error` on failure."
  @spec import_option_name!(String.t(), integer(), keyword()) :: String.t()
  def import_option_name!(format, key, opts \\ []),
    do: format |> import_option_name(key, opts) |> Ref.unwrap!()

  @doc """
  Reads the default import options of a format (Poser's
  `ImExporter.ImportOptions(suffix, plugin)`) as a map from integer option
  key to value. Use `import_option_name/3` for the readable name of a key.

  ## Examples

      ExPoser.ImExporter.import_options("obj")
      #=> {:ok, %{0 => 1, 1 => 0, 4 => 0.0, 5 => 0.0, 6 => 0.0}}
  """
  @spec import_options(String.t(), keyword()) ::
          {:ok, %{integer() => number()}} | {:error, Error.t()}
  def import_options(format, opts \\ []) do
    check_format!(format)
    {plugin, opts} = split_opts!(opts)
    run("ImportOptions", [format, plugin], opts)
  end

  @doc "Like `import_options/2`, but returns the map and raises `ExPoser.Error` on failure."
  @spec import_options!(String.t(), keyword()) :: %{integer() => number()}
  def import_options!(format, opts \\ []), do: format |> import_options(opts) |> Ref.unwrap!()

  defp check_format!(format) do
    unless is_binary(format) and String.valid?(format) do
      raise ArgumentError, "format must be a UTF-8 string, got: #{inspect(format)}"
    end
  end

  defp check_key!(key) do
    unless is_integer(key) do
      raise ArgumentError, "key must be an integer, got: #{inspect(key)}"
    end
  end

  # One batch: Scene, then its ImExporter, then `method`. Releases every handle.
  defp run(method, args, opts) do
    batch = [
      {:call, "Scene", []},
      {:invoke, {:result, 0}, "ImExporter", []},
      {:invoke, {:result, 1}, method, args}
    ]

    case Client.batch(batch, opts) do
      {:ok, results} ->
        Ref.release_in(results, opts)
        {:ok, List.last(results)}

      {:error, %Error{kind: :batch_failed, details: %{cause: cause, partial: partial}}} ->
        Ref.release_in(partial, opts)
        {:error, cause}

      {:error, _} = error ->
        error
    end
  end

  # Returns `{plugin, client_opts}` after validating every option.
  defp split_opts!(opts) do
    opts = Keyword.validate!(opts, [:server, :timeout, plugin: nil])
    plugin = Keyword.fetch!(opts, :plugin)

    unless is_nil(plugin) or (is_binary(plugin) and String.valid?(plugin)) do
      raise ArgumentError, "plugin: must be nil or a UTF-8 string, got: #{inspect(plugin)}"
    end

    {plugin, Keyword.take(opts, [:server, :timeout])}
  end
end
