defmodule ExPoser.Document do
  @moduledoc """
  Poser's document: start a new scene, open, save, close or revert a scene
  file, and read the open file's path. Each function wraps one PoserPython
  call, named in its doc. [Documents](documents.md) has the whole picture.

  ## The "Save scene?" dialog

  If the scene has unsaved changes, `open/2` and `close/1` without
  `discard: true` make Poser show a "Save scene?" dialog. While it is up,
  the bridge can't answer anything; after 15 seconds every client drops
  and reconnects. Nothing here can tell that a dialog is showing. Not
  every dialog stops the bridge: [Limitations](limitations.md) compares
  the kinds.

  For unattended use, pass `discard: true`. `close(discard: true)` drops
  the changes (`CloseDocument(1)`). `open(path, discard: true)` closes the
  scene the same way, then opens `path`, in one request so nothing runs
  between them.

  If someone cancels the dialog, `open/2` still returns `{:ok, :ok}` and
  the old scene stays. `path/1` shows which file is open.

  ## Old handles

  `new/1`, `open/2`, `revert/1` (of a saved document) and `close/1`
  replace the scene. Every handle taken before is stale afterwards.
  Structs such as an actor or a light hold names, so ExPoser looks them
  up by name in the new scene on their next request, and an old struct
  finds the new scene's actor of the same name if there is one.

  Options for every function: `:server`, `:timeout`. A bad argument or
  option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Batch, Client, Error, Ref}

  @doc """
  Closes the document (Poser's `CloseDocument`). Without `discard: true`
  it is `CloseDocument(0)`, which shows the "Save scene?" dialog if there
  are unsaved changes. With `discard: true` it is `CloseDocument(1)`,
  which drops them.

  Either way, Poser then has no usable scene: every scene call, `path/1`
  included, gives `%ExPoser.Error{kind: :python, message: "Invalid Scene
  object"}` until `new/1` or `open/2`.

  ## Examples

      ExPoser.Document.close(discard: true)
      #=> {:ok, :ok}
  """
  @spec close(keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def close(opts \\ []) do
    {discard, opts} = discard_opt!(opts)
    call_document("CloseDocument", [if(discard, do: 1, else: 0)], opts)
  end

  @doc "Like `close/1`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec close!(keyword()) :: :ok
  def close!(opts \\ []), do: opts |> close() |> Ref.unwrap!()

  @doc """
  Starts a new, empty document (Poser's `NewDocument()`). It never shows
  a dialog.

  ## Examples

      ExPoser.Document.new()
      #=> {:ok, :ok}
  """
  @spec new(keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def new(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    call_document("NewDocument", [], opts)
  end

  @doc "Like `new/1`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec new!(keyword()) :: :ok
  def new!(opts \\ []), do: opts |> new() |> Ref.unwrap!()

  @doc """
  Opens the scene file at `path`, on Poser's machine (Poser's
  `OpenDocument(path)`). Without `discard: true`, unsaved changes show
  the "Save scene?" dialog.

  With `discard: true`, it sends `CloseDocument(1)` and then
  `OpenDocument(path)` in one request. The changes are gone even if the
  open then fails; that error is `%ExPoser.Error{kind: :batch_failed}`
  with `details.index` 1.

  ## Examples

      ExPoser.Document.open("C:\\\\scenes\\\\shot_01.pz3", discard: true)
      #=> {:ok, :ok}
  """
  @spec open(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def open(path, opts \\ []) do
    check_path!(path)
    {discard, opts} = discard_opt!(opts)

    if discard do
      ops = [{:call, "CloseDocument", [1]}, {:call, "OpenDocument", [path]}]
      with {:ok, _} <- Client.batch(ops, opts), do: {:ok, :ok}
    else
      call_document("OpenDocument", [path], opts)
    end
  end

  @doc "Like `open/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec open!(String.t(), keyword()) :: :ok
  def open!(path, opts \\ []), do: path |> open(opts) |> Ref.unwrap!()

  @doc """
  The path of the open scene file (the scene's `DocumentPath()`), or
  `nil` if the document has never been saved or opened.

  ## Examples

      ExPoser.Document.path()
      #=> {:ok, "C:\\\\scenes\\\\shot_01.pz3"}
  """
  @spec path(keyword()) :: {:ok, String.t() | nil} | {:error, Error.t()}
  def path(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])

    with {:ok, [path]} <- Batch.new() |> Batch.call(:scene, "DocumentPath") |> Batch.run(opts),
         do: {:ok, path}
  end

  @doc "Like `path/1`, but returns the path or `nil` and raises `ExPoser.Error` on failure."
  @spec path!(keyword()) :: String.t() | nil
  def path!(opts \\ []), do: opts |> path() |> Ref.unwrap!()

  @doc """
  Reloads the document from its file (Poser's `RevertDocument()`). A
  document that has never been saved stays as it is.

  ## Examples

      ExPoser.Document.revert()
      #=> {:ok, :ok}
  """
  @spec revert(keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def revert(opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    call_document("RevertDocument", [], opts)
  end

  @doc "Like `revert/1`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec revert!(keyword()) :: :ok
  def revert!(opts \\ []), do: opts |> revert() |> Ref.unwrap!()

  @doc """
  `save(opts)` saves the document to its file (Poser's `SaveDocument()`).
  A document that has never been saved gives Poser's error,
  `%ExPoser.Error{kind: :python}`.

  `save(path)` saves it as `path`; see `save/2`.

  ## Examples

      ExPoser.Document.save()
      #=> {:ok, :ok}
      ExPoser.Document.save("C:\\\\scenes\\\\shot_01.pz3")
      #=> {:ok, :ok}
  """
  @spec save(keyword() | String.t()) :: {:ok, :ok} | {:error, Error.t()}
  def save(opts \\ [])

  def save(path) when is_binary(path), do: save(path, [])

  def save(opts) when is_list(opts) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    call_document("SaveDocument", [], opts)
  end

  def save(other) do
    raise ArgumentError,
          "save takes a path (a string) or options (a keyword list), got #{inspect(other)}"
  end

  @doc """
  Saves the document as `path`, on Poser's machine (Poser's
  `SaveDocument(path)`). That file becomes the document's path.

  ## Examples

      ExPoser.Document.save("C:\\\\scenes\\\\shot_01.pz3", timeout: 60_000)
      #=> {:ok, :ok}
  """
  @spec save(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def save(path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    call_document("SaveDocument", [path], opts)
  end

  @doc "Like `save/1`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec save!(keyword() | String.t()) :: :ok
  def save!(opts_or_path \\ []), do: opts_or_path |> save() |> Ref.unwrap!()

  @doc "Like `save/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec save!(String.t(), keyword()) :: :ok
  def save!(path, opts), do: path |> save(opts) |> Ref.unwrap!()

  defp call_document(name, args, opts) do
    with {:ok, _} <- Client.call(name, args, opts), do: {:ok, :ok}
  end

  defp check_path!(path) do
    unless is_binary(path) and String.valid?(path) do
      raise ArgumentError, "path must be a UTF-8 string, got #{inspect(path)}"
    end
  end

  defp discard_opt!(opts) do
    opts = Keyword.validate!(opts, [:server, :timeout, discard: false])
    {discard, opts} = Keyword.pop!(opts, :discard)

    unless is_boolean(discard) do
      raise ArgumentError, "discard must be true or false, got #{inspect(discard)}"
    end

    {discard, opts}
  end
end
