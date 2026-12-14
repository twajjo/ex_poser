defmodule ExPoser.Selection do
  @moduledoc """
  The scene's current figure and actor. PoserPython's library calls work on
  them, so `select/2` is how to aim one.

  Selecting an actor that is a body part also makes its figure current.
  Selecting a prop leaves the current figure alone. Which actor becomes
  current after selecting a figure is not settled.
  `ExPoser.ImExporter.import/3` makes the imported prop the current actor.
  """

  alias ExPoser.{Actor, Batch, Error, Figure, Ref}

  @doc """
  Makes `figure` (Poser's `SelectFigure`) or `actor` (Poser's `SelectActor`)
  current. A struct that is no longer in the scene gives
  `%ExPoser.Error{kind: :not_found}`.

  ## Examples

      ExPoser.Selection.select(figure)
      #=> {:ok, :ok}
  """
  @spec select(Figure.t() | Actor.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def select(target, opts \\ []) do
    method = method!(target)
    opts = Keyword.validate!(opts, [:server, :timeout])

    with {:ok, _} <- Batch.new() |> Batch.call(:scene, method, [target]) |> Batch.run(opts),
         do: {:ok, :ok}
  end

  @doc "Like `select/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec select!(Figure.t() | Actor.t(), keyword()) :: :ok
  def select!(target, opts \\ []), do: target |> select(opts) |> Ref.unwrap!()

  defp method!(%Figure{}), do: "SelectFigure"
  defp method!(%Actor{}), do: "SelectActor"

  defp method!(other) do
    raise ArgumentError,
          "select takes a figure or an actor, got #{inspect(other)}"
  end
end
