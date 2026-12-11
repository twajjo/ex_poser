defmodule ExPoser.Library.Save do
  @moduledoc """
  Saves the scene, a figure or an actor to library files: poses, hands,
  faces, figures, hair, props, lights, cameras, material collections, material
  sets and a preview image. Each function wraps one PoserPython call, named
  in its doc, and returns `{:ok, :ok}`. Paths are on Poser's machine.

  ## Selection

  `face/3`, `figure/3`, `hand/3` and `pose/3` save Poser's current figure, so
  they send `SelectFigure` and the save in one request. That changes the
  scene's selection and leaves it on the figure. `hair/3` and `prop/3` do the
  same with an actor: they send `SelectActor` and the save in one request, and
  leave the selection on the actor. `material_collection/3` and
  `material_set/3` act on the actor or material they are given and leave the
  selection alone. `camera/2`, `light/2` and `preview/2` save the scene and
  leave the selection alone.

  ## Files

  Every save overwrites an existing file without asking. Every save but
  `preview/2` also writes a `.png` thumbnail with the same base name beside
  it (`x.pz2` makes `x.png`). ExPoser checks neither.

  A `:timeout` error does not mean the save failed. Read the file to find out.

  ## Options

  Poser takes arguments by position only. `frames: {start, end}` takes
  non-negative integers and sends `1, start, end` after the path. Without it
  nothing is sent after the path. `pose/3` also takes `include_morphs:`, a
  boolean sent as `1` or `0` straight after the path, so there `frames:`
  without `include_morphs:` raises `ArgumentError`.

  Options for every function: `:server`, `:timeout`, plus the ones named in
  its doc. A bad argument or option raises `ArgumentError` before any
  request.
  """

  alias ExPoser.{Actor, Batch, Error, Figure, Material, Ref}

  @doc """
  Saves the scene's cameras (Poser's `SaveLibraryCamera(path)`). It acts on
  the scene and leaves the selection alone. It overwrites an existing file
  without asking and writes a `.png` thumbnail beside it. A `:timeout` does
  not mean the save failed.

  Option `:frames`, `{start, end}`, saves a frame range.

  ## Examples

      ExPoser.Library.Save.camera("C:\\\\Library\\\\Camera\\\\front.cm2")
      #=> {:ok, :ok}
  """
  @spec camera(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def camera(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout, :frames])
    {frames, opts} = Keyword.pop(opts, :frames)
    run([{:scene, "SaveLibraryCamera", [path | frames_args!(frames)]}], opts)
  end

  @doc "Like `camera/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec camera!(String.t(), keyword()) :: :ok
  def camera!(path, opts \\ []), do: path |> camera(opts) |> Ref.unwrap!()

  @doc """
  Saves `figure`'s face (Poser's `SelectFigure`, then `SaveLibraryFace(path)`,
  in one request). It selects `figure` and leaves it selected. It overwrites
  an existing file without asking and writes a `.png` thumbnail beside it. A
  `:timeout` does not mean the save failed.

  Option `:frames`, `{start, end}`, saves a frame range.

  ## Examples

      ExPoser.Library.Save.face(figure, "C:\\\\Library\\\\Face\\\\smile.fc2")
      #=> {:ok, :ok}
  """
  @spec face(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def face(figure, path, opts \\ []) do
    save_figure("SaveLibraryFace", figure, path, [:frames], opts, &frames_only!/1)
  end

  @doc "Like `face/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec face!(Figure.t(), String.t(), keyword()) :: :ok
  def face!(figure, path, opts \\ []), do: figure |> face(path, opts) |> Ref.unwrap!()

  @doc """
  Saves `figure` and the props attached to it (Poser's `SelectFigure`, then
  `SaveLibraryFigure(path)`, in one request). It selects `figure` and leaves
  it selected. It overwrites an existing file without asking and writes a
  `.png` thumbnail beside it. A `:timeout` does not mean the save failed.

  ## Examples

      ExPoser.Library.Save.figure(figure, "C:\\\\Library\\\\Figure\\\\andy.cr2")
      #=> {:ok, :ok}
  """
  @spec figure(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def figure(figure, path, opts \\ []) do
    save_figure("SaveLibraryFigure", figure, path, [], opts, fn _ -> [] end)
  end

  @doc "Like `figure/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec figure!(Figure.t(), String.t(), keyword()) :: :ok
  def figure!(figure, path, opts \\ []), do: figure |> figure(path, opts) |> Ref.unwrap!()

  @doc """
  Saves the hair `actor` (Poser's `SelectActor`, then `SaveLibraryHair(path)`,
  in one request). The select changes the selection and leaves it on
  `actor`. It overwrites an existing file without asking and writes a `.png`
  thumbnail beside it. Poser writes the hair's parent as `UNIVERSE`. A
  `:timeout` does not mean the save failed.

  ## Examples

      ExPoser.Library.Save.hair(hair, "C:\\\\Library\\\\Hair\\\\long.hr2")
      #=> {:ok, :ok}
  """
  @spec hair(Actor.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def hair(actor, path, opts \\ []), do: save_actor("SaveLibraryHair", actor, path, opts)

  @doc "Like `hair/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec hair!(Actor.t(), String.t(), keyword()) :: :ok
  def hair!(actor, path, opts \\ []), do: actor |> hair(path, opts) |> Ref.unwrap!()

  @doc """
  Saves `figure`'s hand pose (Poser's `SelectFigure`, then
  `SaveLibraryHand(path)`, in one request). It selects `figure` and leaves it
  selected. It writes the right hand only: no way to save a left hand was
  found. It overwrites an existing file without asking and writes a `.png`
  thumbnail beside it. A `:timeout` does not mean the save failed.

  Option `:frames`, `{start, end}`, saves a frame range.

  ## Examples

      ExPoser.Library.Save.hand(figure, "C:\\\\Library\\\\Hand\\\\fist.hd2")
      #=> {:ok, :ok}
  """
  @spec hand(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def hand(figure, path, opts \\ []) do
    save_figure("SaveLibraryHand", figure, path, [:frames], opts, &frames_only!/1)
  end

  @doc "Like `hand/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec hand!(Figure.t(), String.t(), keyword()) :: :ok
  def hand!(figure, path, opts \\ []), do: figure |> hand(path, opts) |> Ref.unwrap!()

  @doc """
  Saves the scene's lights (Poser's `SaveLibraryLight(path)`). It acts on the
  scene and leaves the selection alone. It overwrites an existing file
  without asking and writes a `.png` thumbnail beside it. A `:timeout` does
  not mean the save failed.

  Option `:frames`, `{start, end}`, saves a frame range.

  ## Examples

      ExPoser.Library.Save.light("C:\\\\Library\\\\Light\\\\three_point.lt2")
      #=> {:ok, :ok}
  """
  @spec light(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def light(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout, :frames])
    {frames, opts} = Keyword.pop(opts, :frames)
    run([{:scene, "SaveLibraryLight", [path | frames_args!(frames)]}], opts)
  end

  @doc "Like `light/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec light!(String.t(), keyword()) :: :ok
  def light!(path, opts \\ []), do: path |> light(opts) |> Ref.unwrap!()

  @doc """
  Saves the materials of `actor` that are flagged selected (the actor's
  `SaveMaterialCollection(path)`). It acts on `actor` and does not select. It
  overwrites an existing file without asking and writes a `.png` thumbnail
  beside it. A `:timeout` does not mean the save failed.

  Poser saves only the materials flagged with `SetSelected(1)`. With none
  flagged it writes an empty collection. `SelectMaterial` does not count.
  This function does not flag or unflag anything.

  ## Examples

      ExPoser.Material.set(material, :selected, 1)
      ExPoser.Library.Save.material_collection(actor, "C:\\\\Library\\\\mats.mc6")
      #=> {:ok, :ok}
  """
  @spec material_collection(Actor.t(), String.t(), keyword()) ::
          {:ok, :ok} | {:error, Error.t()}
  def material_collection(actor, path, opts \\ [])

  def material_collection(%Actor{} = actor, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{actor, "SaveMaterialCollection", [path]}], opts)
  end

  def material_collection(other, _path, _opts) do
    raise ArgumentError, "material_collection takes an actor, got #{inspect(other)}"
  end

  @doc "Like `material_collection/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec material_collection!(Actor.t(), String.t(), keyword()) :: :ok
  def material_collection!(actor, path, opts \\ []),
    do: actor |> material_collection(path, opts) |> Ref.unwrap!()

  @doc """
  Saves `material` as a material set (the material's `SaveMaterialSet(path)`).
  It acts on that material and does not select. It overwrites an existing
  file without asking and writes a `.png` thumbnail beside it. Poser writes
  the material under `actor $CURRENT`. A `:timeout` does not mean the save
  failed.

  ## Examples

      ExPoser.Library.Save.material_set(material, "C:\\\\Library\\\\Materials\\\\gold.mt5")
      #=> {:ok, :ok}
  """
  @spec material_set(Material.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def material_set(material, path, opts \\ [])

  def material_set(%Material{} = material, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{material, "SaveMaterialSet", [path]}], opts)
  end

  def material_set(other, _path, _opts) do
    raise ArgumentError, "material_set takes a material, got #{inspect(other)}"
  end

  @doc "Like `material_set/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec material_set!(Material.t(), String.t(), keyword()) :: :ok
  def material_set!(material, path, opts \\ []),
    do: material |> material_set(path, opts) |> Ref.unwrap!()

  @doc """
  Saves `figure`'s pose (Poser's `SelectFigure`, then `SaveLibraryPose(path)`,
  in one request). It selects `figure` and leaves it selected. It overwrites
  an existing file without asking and writes a `.png` thumbnail beside it. A
  `:timeout` does not mean the save failed.

  Options: `:include_morphs`, a boolean sent as `1` or `0`, and `:frames`,
  `{start, end}`, which saves a frame range. `frames:` without
  `include_morphs:` raises `ArgumentError`, because Poser takes
  `include_morphs` first.

  ## Examples

      ExPoser.Library.Save.pose(figure, "C:\\\\Library\\\\Pose\\\\walk.pz2", include_morphs: true)
      #=> {:ok, :ok}
  """
  @spec pose(Figure.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def pose(figure, path, opts \\ []) do
    save_figure("SaveLibraryPose", figure, path, [:include_morphs, :frames], opts, &pose_args!/1)
  end

  @doc "Like `pose/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec pose!(Figure.t(), String.t(), keyword()) :: :ok
  def pose!(figure, path, opts \\ []), do: figure |> pose(path, opts) |> Ref.unwrap!()

  @doc """
  Saves a preview image of the scene (Poser's `SaveLibraryPreview(path)`). It
  acts on the scene and leaves the selection alone. It overwrites an existing
  file without asking. The file is a PNG, and with a `.png` path no separate
  thumbnail appeared (other extensions weren't tried). A `:timeout` does not
  mean the save failed.

  ## Examples

      ExPoser.Library.Save.preview("C:\\\\Library\\\\preview.png")
      #=> {:ok, :ok}
  """
  @spec preview(String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def preview(path, opts \\ []) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{:scene, "SaveLibraryPreview", [path]}], opts)
  end

  @doc "Like `preview/2`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec preview!(String.t(), keyword()) :: :ok
  def preview!(path, opts \\ []), do: path |> preview(opts) |> Ref.unwrap!()

  @doc """
  Saves the prop `actor` (Poser's `SelectActor`, then `SaveLibraryProp(path)`,
  in one request). The select changes the selection and leaves it on
  `actor`. It overwrites an existing file without asking and writes a `.png`
  thumbnail beside it. A `:timeout` does not mean the save failed.

  For a prop with a parent, Poser shows a dialog asking whether to save it as
  a smart prop. The call waits until someone answers in Poser, so it can time
  out. Answering Yes wrote `smartparent` with the parent. PoserPython has no
  way to answer or avoid the dialog.

  ## Examples

      ExPoser.Library.Save.prop(prop, "C:\\\\Library\\\\Props\\\\hat.pp2")
      #=> {:ok, :ok}
  """
  @spec prop(Actor.t(), String.t(), keyword()) :: {:ok, :ok} | {:error, Error.t()}
  def prop(actor, path, opts \\ []), do: save_actor("SaveLibraryProp", actor, path, opts)

  @doc "Like `prop/3`, but returns `:ok` and raises `ExPoser.Error` on failure."
  @spec prop!(Actor.t(), String.t(), keyword()) :: :ok
  def prop!(actor, path, opts \\ []), do: actor |> prop(path, opts) |> Ref.unwrap!()

  defp check_path!(path) do
    unless is_binary(path) and String.valid?(path) do
      raise ArgumentError, "path must be a UTF-8 string, got #{inspect(path)}"
    end
  end

  defp frames_args!(nil), do: []

  defp frames_args!({first, last})
       when is_integer(first) and is_integer(last) and first >= 0 and last >= 0,
       do: [1, first, last]

  defp frames_args!(other) do
    raise ArgumentError,
          "frames must be {start, end} with non-negative integers, got #{inspect(other)}"
  end

  defp frames_only!(opts), do: opts |> Keyword.get(:frames) |> frames_args!()

  defp morphs_args!(nil), do: []
  defp morphs_args!(true), do: [1]
  defp morphs_args!(false), do: [0]

  defp morphs_args!(other),
    do: raise(ArgumentError, "include_morphs must be true or false, got #{inspect(other)}")

  defp pose_args!(opts) do
    morphs = Keyword.get(opts, :include_morphs)
    frames = Keyword.get(opts, :frames)

    if frames != nil and morphs == nil do
      raise ArgumentError, "frames needs include_morphs, which Poser takes first"
    end

    morphs_args!(morphs) ++ frames_args!(frames)
  end

  defp run(calls, opts) do
    batch =
      Enum.reduce(calls, Batch.new(), fn {ref, method, args}, batch ->
        Batch.call(batch, ref, method, args)
      end)

    with {:ok, _} <- Batch.run(batch, opts), do: {:ok, :ok}
  end

  defp save_actor(method, %Actor{} = actor, path, opts) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout])
    run([{:scene, "SelectActor", [actor]}, {:scene, method, [path]}], opts)
  end

  defp save_actor(method, other, _path, _opts) do
    raise ArgumentError, "#{method} takes an actor, got #{inspect(other)}"
  end

  # `extra` names the function's own options; `encode` turns them into the
  # positional arguments after the path.
  defp save_figure(method, %Figure{} = figure, path, extra, opts, encode) do
    check_path!(path)
    opts = Keyword.validate!(opts, [:server, :timeout] ++ extra)
    {own, opts} = Keyword.split(opts, extra)
    args = [path | encode.(own)]
    run([{:scene, "SelectFigure", [figure]}, {:scene, method, args}], opts)
  end

  defp save_figure(method, other, _path, _extra, _opts, _encode) do
    raise ArgumentError, "#{method} takes a figure, got #{inspect(other)}"
  end
end
