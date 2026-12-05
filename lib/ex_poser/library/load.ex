defmodule ExPoser.Library.Load do
  @moduledoc """
  Loads poses, hands, faces, lights, cameras, material sets and material
  collections from library files into the scene. Each function wraps one
  PoserPython call, named in its doc, and returns `{:ok, :ok}`. Paths are on
  Poser's machine.

  ## Selection

  `face/3`, `hand/3` and `pose/3` act on Poser's current figure, so they
  send `SelectFigure` and the load in one request. That changes the scene's
  selection and leaves it on the figure. `material_collection/3` and
  `material_set/3` act on the actor or material they are called on and do
  not select. `camera/2` and `light/2` act on the scene and leave the
  selection alone.

  ## Dialogs and timeouts

  Some loads open a dialog in Poser: a hand pose for another figure type,
  and a material collection with materials the actor lacks. The call waits
  until someone answers it in Poser. The one-request guarantee holds only
  when no dialog appears.

  A `:timeout` error does not mean the load failed. A hand pose was
  applied while its call timed out. Read the scene to find out.

  Options for every function: `:server`, `:timeout`. A bad argument or
  option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Actor, Batch, Error, Figure, Material, Ref}

  @doc """
  Loads a camera file (Poser's `LoadLibraryCamera(path)`). It acts on the
  scene and leaves the selection alone. It sets the cameras the file names,
  and adds the shadow cameras the file held.

  ## Examples

      ExPoser.Library.Load.camera("C:\\\\Library\\\\Camera\\\\front.cm2")
      #=> {:ok, :ok}
  """
  @spec camera(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def camera(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{:scene, "LoadLibraryCamera", [path]}], opts)
  end

  @doc "Like `camera/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec camera!(String.t(), keyword()) :: :ok
  def camera!(path, opts \\ []), do: path |> camera(opts) |> Ref.unwrap!()

  @doc """
  Loads a face file onto `figure` (Poser's `SelectFigure`, then
  `LoadLibraryFace(path)`, in one request). It acts on the current figure,
  so it selects `figure` and leaves it selected.

  A face made for another figure type changes nothing, and Poser says
  nothing about it.

  ## Examples

      ExPoser.Library.Load.face(figure, "C:\\\\Library\\\\Face\\\\smile.fc2")
      #=> {:ok, :ok}
  """
  @spec face(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def face(figure, path, opts \\ []), do: load_on_figure("LoadLibraryFace", figure, [path], opts)

  @doc "Like `face/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec face!(Figure.t(), String.t(), keyword()) :: :ok
  def face!(figure, path, opts \\ []), do: figure |> face(path, opts) |> Ref.unwrap!()

  @doc """
  Loads a hand pose onto `figure` (Poser's `SelectFigure`, then
  `LoadLibraryHand(path)` or `LoadLibraryHand(path, left)`, in one
  request). It acts on the current figure, so it selects `figure` and
  leaves it selected.

  Option `:left`, a boolean, is sent as `1` or `0`. Without it only the
  path is sent, and Poser loads the right hand.

  A hand pose for another figure type makes Poser show the dialog "pose not
  intended for a figure of this type", and the call waits until someone
  answers it in Poser. The pose was still applied when the dialog was left
  unanswered. A `:timeout` here does not mean the pose failed.

  ## Examples

      ExPoser.Library.Load.hand(figure, "C:\\\\Library\\\\Hand\\\\fist.hd2", left: true)
      #=> {:ok, :ok}
  """
  @spec hand(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def hand(figure, path, opts \\ []) do
    opts = Keyword.validate!(opts, [:server, :timeout, :left])
    {left, opts} = Keyword.pop(opts, :left)
    load_on_figure("LoadLibraryHand", figure, [path | left_args!(left)], opts)
  end

  @doc "Like `hand/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec hand!(Figure.t(), String.t(), keyword()) :: :ok
  def hand!(figure, path, opts \\ []), do: figure |> hand(path, opts) |> Ref.unwrap!()

  @doc """
  Loads a light file (Poser's `LoadLibraryLight(path)`). It acts on the
  scene and leaves the selection alone.

  It replaces the light set: the lights the file names are kept and
  updated, and all other lights are removed.

  ## Examples

      ExPoser.Library.Load.light("C:\\\\Library\\\\Light\\\\three_point.lt2")
      #=> {:ok, :ok}
  """
  @spec light(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def light(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{:scene, "LoadLibraryLight", [path]}], opts)
  end

  @doc "Like `light/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec light!(String.t(), keyword()) :: :ok
  def light!(path, opts \\ []), do: path |> light(opts) |> Ref.unwrap!()

  @doc """
  Loads a material collection onto `actor` (the actor's
  `LoadMaterialCollection(path)`). It acts on that actor and does not
  select.

  A collection with materials the actor lacks makes Poser show the dialog
  "material does not exist, create it?", and the call waits until someone
  answers it in Poser. Yes adds the missing materials and leaves existing
  ones untouched. The call can take many seconds even without a dialog, so
  pass a long `:timeout`.

  ## Examples

      ExPoser.Library.Load.material_collection(actor, "C:\\\\Library\\\\mats.mc6", timeout: 60_000)
      #=> {:ok, :ok}
  """
  @spec material_collection(Actor.t(), String.t(), keyword()) ::
          {:ok, :ok} | {:error, Error.t()}
  def material_collection(actor, path, opts \\ [])

  def material_collection(%Actor{} = actor, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{actor, "LoadMaterialCollection", [path]}], opts)
  end

  def material_collection(other, _path, _opts) do
    raise ArgumentError, "material_collection takes an actor, got #{inspect(other)}"
  end

  @doc "Like `material_collection/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec material_collection!(Actor.t(), String.t(), keyword()) :: :ok
  def material_collection!(actor, path, opts \\ []),
    do: actor |> material_collection(path, opts) |> Ref.unwrap!()

  @doc """
  Loads a material set onto `material` (the material's
  `LoadMaterialSet(path)`). It acts on that material and does not select.
  The settings change at once.

  ## Examples

      ExPoser.Library.Load.material_set(material, "C:\\\\Library\\\\Materials\\\\gold.mt5")
      #=> {:ok, :ok}
  """
  @spec material_set(Material.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def material_set(material, path, opts \\ [])

  def material_set(%Material{} = material, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{material, "LoadMaterialSet", [path]}], opts)
  end

  def material_set(other, _path, _opts) do
    raise ArgumentError, "material_set takes a material, got #{inspect(other)}"
  end

  @doc "Like `material_set/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec material_set!(Material.t(), String.t(), keyword()) :: :ok
  def material_set!(material, path, opts \\ []),
    do: material |> material_set(path, opts) |> Ref.unwrap!()

  @doc """
  Loads a pose file onto `figure` (Poser's `SelectFigure`, then
  `LoadLibraryPose(path)`, in one request). It acts on the current figure,
  so it selects `figure` and leaves it selected. It sets that figure's
  dials only.

  ## Examples

      ExPoser.Library.Load.pose(figure, "C:\\\\Library\\\\Pose\\\\walk.pz2")
      #=> {:ok, :ok}
  """
  @spec pose(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def pose(figure, path, opts \\ []), do: load_on_figure("LoadLibraryPose", figure, [path], opts)

  @doc "Like `pose/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec pose!(Figure.t(), String.t(), keyword()) :: :ok
  def pose!(figure, path, opts \\ []), do: figure |> pose(path, opts) |> Ref.unwrap!()

  defp check_path!(path) do
    unless is_binary(path) and String.valid?(path) do
      raise ArgumentError, "path must be a UTF-8 string, got #{inspect(path)}"
    end
  end

  defp left_args!(nil), do: []
  defp left_args!(true), do: [1]
  defp left_args!(false), do: [0]

  defp left_args!(other),
    do: raise(ArgumentError, "left must be true or false, got #{inspect(other)}")

  defp load_on_figure(method, %Figure{} = figure, [path | _] = args, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{:scene, "SelectFigure", [figure]}, {:scene, method, args}], opts)
  end

  defp load_on_figure(method, other, _args, _opts) do
    raise ArgumentError, "#{method} takes a figure, got #{inspect(other)}"
  end

  defp run(calls, opts) do
    batch =
      Enum.reduce(calls, Batch.new(), fn {ref, method, args}, batch ->
        Batch.call(batch, ref, method, args)
      end)

    with {:ok, _} <- Batch.run(batch, opts), do: {:ok, :ok}
  end
end
