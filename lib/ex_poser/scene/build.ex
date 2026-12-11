defmodule ExPoser.Scene.Build do
  @moduledoc false
  # Builds structs from the rows Poser returns ("InternalName", "Name").
  # Used by ExPoser.Scene and ExPoser.Library.Load.

  alias ExPoser.{Actor, Camera, Figure, Light}

  @spec actor(map()) :: Actor.t()
  def actor(row), do: %Actor{figure: nil, internal: row["InternalName"], name: row["Name"]}

  @spec camera(map()) :: Camera.t()
  def camera(row), do: %Camera{actor: actor(row)}

  @spec figure(map()) :: Figure.t()
  def figure(row), do: %Figure{internal: row["InternalName"], name: row["Name"]}

  @spec light(map()) :: Light.t()
  def light(row), do: %Light{actor: actor(row)}
end
