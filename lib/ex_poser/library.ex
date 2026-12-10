defmodule ExPoser.Library do
  @moduledoc """
  Poser's content library: where it is on Poser's machine, and the entry
  point to loading and saving library files.

  This module reads the library folders. `Library.Load` loads library files
  into the scene, and `Library.Save` saves scene items as library files. Both
  wrap PoserPython's `LoadLibrary*` and `SaveLibrary*` calls, one function each.
  `Selection` selects the current figure or actor.

  Many of these calls work on Poser's current figure or actor. Those
  functions select the one they are given first, and leave it selected.
  Loading a figure, prop or hair leaves the new item selected. Light, camera,
  material and preview functions leave the selection alone.
  [Library content](library.md) has the whole picture.

  Options for every function: `:server`, `:timeout`. A bad argument or
  option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Client, Error, Ref}

  @doc """
  Poser's content root folder, the first library (Poser's
  `ContentRootLocation()`).

  ## Examples

      ExPoser.Library.content_root()
      #=> {:ok, "C:\\\\Users\\\\me\\\\Documents\\\\Poser 12 Content\\\\Runtime\\\\Libraries"}
  """
  @spec content_root(keyword()) :: {:ok, String.t()} | {:error, Error.t()}
  def content_root(opts \\ []), do: call_library("ContentRootLocation", opts)

  @doc "Like `content_root/1`, but returns the path and raises `ExPoser.Error` on failure."
  @spec content_root!(keyword()) :: String.t()
  def content_root!(opts \\ []), do: opts |> content_root() |> Ref.unwrap!()

  @doc """
  The library folders Poser searches (Poser's `Libraries()`), as a list of
  paths on Poser's machine.

  ## Examples

      ExPoser.Library.folders()
      #=> {:ok, ["C:\\\\Poser Content\\\\Runtime\\\\Libraries"]}
  """
  @spec folders(keyword()) :: {:ok, [String.t()]} | {:error, Error.t()}
  def folders(opts \\ []), do: call_library("Libraries", opts)

  @doc "Like `folders/1`, but returns the list and raises `ExPoser.Error` on failure."
  @spec folders!(keyword()) :: [String.t()]
  def folders!(opts \\ []), do: opts |> folders() |> Ref.unwrap!()

  defp call_library(name, opts) do
    opts = Keyword.validate!(opts, [:server, :timeout])
    Client.call(name, [], opts)
  end
end
