defmodule ExPoser.ImExporter do
  @moduledoc """
  Poser's importer and exporter for geometry files such as OBJ. Each
  function wraps one PoserPython `ImExporter` call, named in its doc.

  The first argument is the format, given as a file suffix such as `"obj"`.
  Poser rejects a suffix it doesn't know with an `ExPoser.Error` of kind
  `:python`. Paths are on Poser's machine.

  ## Format options

  Poser identifies a format's options by integer keys. `import_options/2` and
  `export_options/2` read the keys and their values, and
  `import_option_name/3` and `export_option_name/3` give a key's readable
  name. Pass the ones you want to change to `import/3` or `export/3` as
  `options:`. This import puts the prop on the floor:

      ExPoser.ImExporter.import_option_name("obj", 1)
      #=> {:ok, "Place on floor"}

      ExPoser.ImExporter.import("obj", "C:\\\\Props\\\\chair.obj", options: %{1 => 1})
      #=> {:ok, %ExPoser.Actor{figure: nil, name: "chair", ...}}

  Call `import` with its module name, as here. A bare `import(format, path)`
  is Elixir's own `import`.

  ## Function options

  Every function takes `:server`, `:timeout` and `plugin:`, a plugin name.
  Poser needs a plugin only when several handle the format; the default `nil`
  (Python `None`) works when only one does. A bad argument or option raises
  `ArgumentError` before any request. The values in `options:` aren't
  checked: one that can't be sent to Poser gives an error of kind
  `:bad_request`.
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

  An OBJ export also writes a `.mtl` file with the same base name beside the
  `.obj`. Exporting over an existing file, or into a folder that doesn't
  exist, hasn't been tested.

  The call blocks until the file is written. A scene with one figure took
  about 5 s on Poser 14. Pass `:timeout` if a large scene may need more than
  the client's 120 s. A `:timeout` error doesn't mean the export failed: it
  may still finish, so look at the file before you try again.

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
      #=> {:ok, %{17 => 0, 18 => 0, 19 => 29, 21 => 100.0, ...}}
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

  The prop is named after the file. An OBJ exported from a whole scene comes
  back as one prop, figures included. Only the current actor is returned, so
  if a file adds several, you get one of them; a file with several separate
  objects hasn't been tested.

  For OBJ, the options decide where the prop lands. Centered (key 0) was on
  by default and centres the prop on the origin, so half of it can be below
  the floor. Place on floor (key 1) was off; set it to 1 to stand the prop on
  the floor.

  The call blocks until the import ends. **If the file doesn't exist, Poser
  shows an error dialog** and the call waits until someone presses OK, then
  returns an error of kind `:python`. A `:timeout` stops the waiting but
  doesn't close the dialog.

  A `:timeout` error doesn't mean the import failed: it may still finish.
  Look at the scene before you try again, or you can get the prop twice.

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

  The values aren't always the same: one OBJ option read 1 in one run and 0
  in another. Pass the options you depend on yourself.

  ## Examples

      ExPoser.ImExporter.import_options("obj")
      #=> {:ok, %{0 => 1, 1 => 0, 2 => 100.0, 3 => 1, ...}}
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
