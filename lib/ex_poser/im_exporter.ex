defmodule ExPoser.ImExporter do
  @moduledoc """
  Poser's importer and exporter for geometry files such as OBJ. This
  module imports and exports a file, reads the default options of a format
  and the readable names of its option keys. Each function wraps one
  PoserPython `ImExporter` call, named in its doc. Options for every
  function: `:server`, `:timeout` and `plugin:`, a plugin name. Poser needs
  one only when several plugins handle the format; the default `nil`
  (Python `None`) works when only one does. `import/3` and `export/3` also
  take `options:`, a map from integer option key to value. A bad argument or
  option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Actor, Client, Error, Ref}
  alias ExPoser.Scene.{Build, NewItem}

  @scene {:call, "Scene", []}

  @doc """
  Exports the scene to the file at `path` (Poser's
  `ImExporter.Export(suffix, plugin, path[, options])`). `format` is the file
  suffix, such as `"obj"`. Poser exports every visible object, because the
  selection callback isn't supported. `options:` is a map from integer
  option key to value, as `export_options/2` returns; leave it out for
  Poser's defaults.

  ## Examples

      ExPoser.ImExporter.export("obj", "/tmp/scene.obj", options: %{21 => 50.0})
      #=> {:ok, :ok}
  """
  @spec export(String.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def export(format, path, opts \\ []) do
    {args, opts} = file_args!(format, path, opts)

    with {:ok, _} <- run("Export", args, opts), do: {:ok, :ok}
  end

  @doc "Like `export/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec export!(String.t(), String.t(), keyword()) :: :ok
  def export!(format, path, opts \\ []), do: format |> export(path, opts) |> Ref.unwrap!()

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
  Imports the file at `path` into the scene (Poser's
  `ImExporter.Import(suffix, plugin, path[, options])`) and returns the new
  prop as an `ExPoser.Actor` with `figure: nil`. The prop becomes the
  current actor. Returns `{:error, %ExPoser.Error{kind: :not_loaded}}` when
  nothing new became current. `format` is the file suffix, such as `"obj"`.
  `options:` is a map from integer option key to value, as
  `import_options/2` returns; leave it out for Poser's defaults.

  Always call it qualified, as `ExPoser.ImExporter.import/2,3`: an
  unqualified `import(format, path)` is Elixir's own `import` special form,
  so it never reaches this function.

  ## Examples

      ExPoser.ImExporter.import("obj", "/tmp/scene.obj")
      #=> {:ok, %ExPoser.Actor{figure: nil, name: "scene", ...}}
  """
  @spec import(String.t(), String.t(), keyword()) :: {:ok, Actor.t()} | {:error, Error.t()}
  def import(format, path, opts \\ []) do
    {args, opts} = file_args!(format, path, opts)

    before = fn opts ->
      batch([@scene, {:invoke, {:result, 0}, "CurrentActor", []}], opts)
    end

    load = fn opts ->
      calls = [
        @scene,
        {:invoke, {:result, 0}, "ImExporter", []},
        {:invoke, {:result, 1}, "Import", args},
        {:invoke, {:result, 0}, "CurrentActor", []}
      ]

      batch(calls, opts)
    end

    NewItem.read(before, load, path, &Build.actor/1, opts)
  end

  @doc "Like `import/3`, but returns the prop and raises `ExPoser.Error` on failure."
  @spec import!(String.t(), String.t(), keyword()) :: Actor.t()
  def import!(format, path, opts \\ []), do: format |> import(path, opts) |> Ref.unwrap!()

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

  defp batch(calls, opts) do
    case Client.batch(calls, opts) do
      {:ok, _results} = ok ->
        ok

      {:error, %Error{kind: :batch_failed, details: %{cause: cause, partial: partial}}} ->
        Ref.release_in(partial, opts)
        {:error, cause}

      {:error, _} = error ->
        error
    end
  end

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

  defp check_options!(nil), do: :ok

  defp check_options!(options) do
    unless is_map(options) and Enum.all?(Map.keys(options), &is_integer/1) do
      raise ArgumentError,
            "options: must be nil or a map with integer keys, got: #{inspect(options)}"
    end

    :ok
  end

  # Checks every argument; returns `{wire_args, client_opts}` for Export and Import.
  defp file_args!(format, path, opts) do
    check_format!(format)
    NewItem.check_path!(path)
    {options, opts} = Keyword.pop(opts, :options)
    check_options!(options)
    {plugin, opts} = split_opts!(opts)
    args = [format, plugin, path]
    {if(options == nil, do: args, else: args ++ [options]), opts}
  end

  # One batch: Scene, then its ImExporter, then `method`. Releases every handle.
  defp run(method, args, opts) do
    calls = [
      @scene,
      {:invoke, {:result, 0}, "ImExporter", []},
      {:invoke, {:result, 1}, method, args}
    ]

    with {:ok, results} <- batch(calls, opts) do
      Ref.release_in(results, opts)
      {:ok, List.last(results)}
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
