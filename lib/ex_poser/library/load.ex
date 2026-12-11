defmodule ExPoser.Library.Load do
  @moduledoc """
  Loads figures, props, hair, poses, hands, faces, lights, cameras, material
  sets and material collections from library files into the scene. Each
  function wraps one PoserPython call, named in its doc. `figure/2`,
  `prop/2` and `hair/3` return the new item; the others return
  `{:ok, :ok}`. Paths are on Poser's machine.

  ## Selection

  `face/3`, `hand/3` and `pose/3` act on Poser's current figure, so they
  send `SelectFigure` and the load in one request. That changes the scene's
  selection and leaves it on the figure. `material_collection/3` and
  `material_set/3` act on the actor or material they are called on and do
  not select. `camera/2` and `light/2` act on the scene and leave the
  selection alone.

  ## New items

  `figure/2`, `prop/2` and `hair/3` add something to the scene, so they
  return it. Each reads the current figure or actor (`CurrentFigure` or
  `CurrentActor`) before the load and again after it, and returns the item
  that is current afterwards. When there is none, or it is the one that was
  current before, the result is `{:error, %ExPoser.Error{kind: :not_loaded}}`.
  Another client could change the selection between the two reads.

  A missing file is different. Poser raises nothing for it, but searches
  its other runtimes. In a test with a figure file, Poser answered no
  requests for about 10 minutes and then showed dialogs that someone had to
  dismiss, so expect `:timeout` rather than `:not_loaded`. See
  [Library content](library.md#calls-that-block).

  ## Dialogs and timeouts

  Some loads open a dialog in Poser: a hand pose for another figure type,
  and a material collection with materials the actor lacks. The call waits
  until someone answers it in Poser. The one-request guarantee holds only
  when no dialog appears.

  A `:timeout` error does not mean the load failed. A hand pose was
  applied while its call timed out, and a figure may have been added. Read
  the scene to find out.

  Options for every function: `:server`, `:timeout`. A bad argument or
  option raises `ArgumentError` before any request.
  """

  alias ExPoser.{Actor, Batch, Error, Figure, Material, Ref}
  alias ExPoser.Scene.Build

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
  Loads a figure file (Poser's `LoadLibraryFigure(path)`) and returns the
  new figure. A batch reads `CurrentFigure` first, then another sends the
  load and reads `CurrentFigure` again. The load makes the new figure
  current, so it changes the selection.

  The result is `:not_loaded` when the current figure afterwards is the
  same one as before. A missing file makes Poser search its runtimes and
  answer no requests, for about 10 minutes in a test, so expect `:timeout`
  (see the moduledoc). A `:timeout` does not mean the load failed. Another client could change the selection between the two
  steps.

  ## Examples

      ExPoser.Library.Load.figure("C:\\\\Library\\\\Figure\\\\andy.cr2")
      #=> {:ok, #ExPoser.Figure<Andy>}
  """
  @spec figure(String.t(), keyword()) :: {:ok, Figure.t()} | {:error, Error.t()}
  def figure(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    new_item([], "LoadLibraryFigure", path, "CurrentFigure", &Build.figure/1, opts)
  end

  @doc "Like `figure/2`, but returns the figure and raises `ExPoser.Error` on failure."
  @spec figure!(String.t(), keyword()) :: Figure.t()
  def figure!(path, opts \\ []), do: path |> figure(opts) |> Ref.unwrap!()

  @doc """
  Loads a hair file onto `figure` and returns the new hair. A batch sends
  `SelectFigure` and reads `CurrentActor`, then another sends `SelectFigure`,
  `LoadLibraryHair(path)` and reads `CurrentActor` again. It selects
  `figure` and leaves the hair as the current actor.

  The hair is a scene-level actor, so its `figure` is `nil`. The result is
  `:not_loaded` when the current actor afterwards is the same one as
  before. A missing file makes Poser search its runtimes (see the
  moduledoc). A `:timeout` does not mean the load failed. Another client could change the selection between the two steps.

  ## Examples

      ExPoser.Library.Load.hair(figure, "C:\\\\Library\\\\Hair\\\\wig.hr2")
      #=> {:ok, #ExPoser.Actor<wig>}
  """
  @spec hair(Figure.t(), String.t(), keyword()) :: {:ok, Actor.t()} | {:error, Error.t()}
  def hair(figure, path, opts \\ [])

  def hair(%Figure{} = figure, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])

    new_item(
      [{:scene, "SelectFigure", [figure]}],
      "LoadLibraryHair",
      path,
      "CurrentActor",
      &Build.actor/1,
      opts
    )
  end

  def hair(other, _path, _opts) do
    raise ArgumentError, "hair takes a figure, got #{inspect(other)}"
  end

  @doc "Like `hair/3`, but returns the actor and raises `ExPoser.Error` on failure."
  @spec hair!(Figure.t(), String.t(), keyword()) :: Actor.t()
  def hair!(figure, path, opts \\ []), do: figure |> hair(path, opts) |> Ref.unwrap!()

  @doc """
  Loads a hand pose onto `figure` (Poser's `SelectFigure`, then
  `LoadLibraryHand(path)` or `LoadLibraryHand(path, left)`, in one
  request). It acts on the current figure, so it selects `figure` and
  leaves it selected.

  Option `:left`, a boolean, is sent as `1` or `0`. Without it only the
  path is sent, and Poser loads the right hand. `left: true` wasn't tried
  on Poser 14.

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
  ones untouched. In a test the call took 25 s, which included the time the
  dialog was up.

  ## Examples

      ExPoser.Library.Load.material_collection(actor, "C:\\\\Library\\\\mats.mc6")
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

  @doc """
  Loads a prop file (Poser's `LoadLibraryProp(path)`) and returns the new
  prop. A batch reads `CurrentActor` first, then another sends the load and
  reads `CurrentActor` again. The load makes the prop the current actor, so
  it changes the selection.

  It returns the current actor only: one actor, even from a file that holds
  several props. The prop is a scene-level actor, so its `figure` is `nil`.
  The result is `:not_loaded` when the current actor afterwards is the same
  one as before. A missing file makes Poser search its runtimes (see the
  moduledoc). A `:timeout` does not mean the load failed. Another client could change the selection between the two
  steps.

  ## Examples

      ExPoser.Library.Load.prop("C:\\\\Library\\\\Props\\\\ball.pp2")
      #=> {:ok, #ExPoser.Actor<ball>}
  """
  @spec prop(String.t(), keyword()) :: {:ok, Actor.t()} | {:error, Error.t()}
  def prop(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    new_item([], "LoadLibraryProp", path, "CurrentActor", &Build.actor/1, opts)
  end

  @doc "Like `prop/2`, but returns the actor and raises `ExPoser.Error` on failure."
  @spec prop!(String.t(), keyword()) :: Actor.t()
  def prop!(path, opts \\ []), do: path |> prop(opts) |> Ref.unwrap!()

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

  defp new_item(setup, load, path, current, build, opts) do
    before = setup ++ [{:scene, current, []}]
    load_calls = setup ++ [{:scene, load, [path]}, {:scene, current, []}]

    with {:ok, old} <- read_current(before, ["InternalName"], opts),
         {:ok, new} <- read_current(load_calls, ["InternalName", "Name"], opts) do
      if new == nil or (old != nil and old["InternalName"] == new["InternalName"]) do
        {:error, %Error{kind: :not_loaded, message: "nothing new was loaded from #{path}"}}
      else
        {:ok, build.(new)}
      end
    end
  end

  defp read_current(calls, methods, opts) do
    with {:ok, results} <- run_batch(calls, opts) do
      read_handle(List.last(results), methods, opts)
    end
  end

  defp read_handle(nil, _methods, _opts), do: {:ok, nil}

  defp read_handle(handle, methods, opts) do
    rows = Ref.read_children([handle], methods, opts)
    Ref.release_in(handle, opts)
    with {:ok, [row]} <- rows, do: {:ok, row}
  end

  defp run(calls, opts) do
    with {:ok, _} <- run_batch(calls, opts), do: {:ok, :ok}
  end

  defp run_batch(calls, opts) do
    batch =
      Enum.reduce(calls, Batch.new(), fn {ref, method, args}, batch ->
        Batch.call(batch, ref, method, args)
      end)

    Batch.run(batch, opts)
  end
end
