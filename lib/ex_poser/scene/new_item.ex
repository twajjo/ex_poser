defmodule ExPoser.Scene.NewItem do
  @moduledoc false
  # Reads what a load added to the scene: the current figure or actor before
  # the load and again after it. Shared by `Library.Load` and, later, the
  # importer.

  alias ExPoser.{Error, Ref}

  @doc false
  @spec check_path!(term()) :: :ok
  def check_path!(path) do
    unless is_binary(path) and String.valid?(path) do
      raise ArgumentError, "path must be a UTF-8 string, got #{inspect(path)}"
    end

    :ok
  end

  # `before` and `load` are steps: `(keyword() -> {:ok, list()} | {:error, Error.t()})`.
  # The last result of each is the current handle. `build` turns the new
  # item's row into the struct to return.
  @doc false
  @spec read(
          (keyword() -> {:ok, list()} | {:error, Error.t()}),
          (keyword() -> {:ok, list()} | {:error, Error.t()}),
          String.t(),
          (map() -> struct()),
          keyword()
        ) :: {:ok, struct()} | {:error, Error.t()}
  def read(before, load, path, build, opts) do
    with {:ok, old} <- read_step(before, ["InternalName"], opts),
         {:ok, new} <- read_step(load, ["InternalName", "Name"], opts) do
      if new == nil or (old != nil and old["InternalName"] == new["InternalName"]) do
        {:error, %Error{kind: :not_loaded, message: "nothing new was loaded from #{path}"}}
      else
        {:ok, build.(new)}
      end
    end
  end

  defp read_handle(nil, _methods, _opts), do: {:ok, nil}

  defp read_handle(handle, methods, opts) do
    with {:ok, [row]} <- Ref.read_children([handle], methods, opts), do: {:ok, row}
  end

  defp read_step(step, methods, opts) do
    # An {:error, _} step is passed through: releasing its partial handles is
    # the step's job (`Batch.run` already does it).
    with {:ok, results} <- step.(opts) do
      row = read_handle(List.last(results), methods, opts)
      Ref.release_in(results, opts)
      row
    end
  end
end
