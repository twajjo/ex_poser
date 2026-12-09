defmodule ExPoser.LiveLibraryTest do
  @moduledoc """
  Library loads and saves against a real Poser with the add-on deployed.
  Excluded by default. Run it with
  `mix test --only poser test/live/live_library_test.exs` on a scratch scene
  with V4 as the first figure. It adds figures, props, hair, lights and
  cameras, and changes materials.

  It writes `ex_poser_live_*` files and their `.png`s to `P:\\ex_poser_probe\\`,
  overwriting them each run.

  It uses Poser 14 bonus content only, under
  `P:\\Poser 14  Bonus  Content\\Runtime\\libraries\\` (note the two double
  spaces in that path).
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Actor, Batch, Client, Figure, Material, Scene}
  alias ExPoser.Library.{Load, Save}

  @moduletag :poser
  @moduletag timeout: 300_000

  @bonus "P:\\Poser 14  Bonus  Content\\Runtime\\libraries\\"
  @local_out "/mnt/p/ex_poser_probe"
  @out "P:\\ex_poser_probe\\"

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "loads: figure, prop, hair, pose, light, camera and material set", %{c: c} do
    [v4 | _] = Scene.figures!(server: c)
    IO.puts("v4: #{inspect(v4)}")

    fish =
      timed("Load.figure!(Angelfish)", fn ->
        Load.figure!(@bonus <> "Character\\Legacy Animals\\Sea life\\Angelfish.cr2", server: c)
      end)

    assert %Figure{} = fish

    pyramid =
      timed("Load.prop!(Pyramid)", fn ->
        Load.prop!(@bonus <> "Props\\Primitives\\Morphing Primitives\\Pyramid.pp2", server: c)
      end)

    assert %Actor{} = pyramid

    hair =
      timed("Load.hair!(v4, Female Skull Cap)", fn ->
        Load.hair!(v4, @bonus <> "Hair\\Judy\\SkullCaps\\Female Skull Cap.hr2", server: c)
      end)

    assert %Actor{} = hair

    {:ok, [parent]} = Batch.new() |> Batch.call(hair, "Parent", []) |> Batch.run(server: c)
    label = parent && parent.label
    Client.release([parent], server: c)
    IO.puts("hair parent: #{inspect(label)}")
    assert label =~ "Head"

    assert :ok ==
             timed("Load.pose!(v4, Hero Action 09)", fn ->
               Load.pose!(
                 v4,
                 @bonus <> "Pose\\Judy\\Action\\Comic Book\\Hero Action 09.pz2",
                 server: c
               )
             end)

    assert :ok ==
             timed("Load.light!(Moonlight)", fn ->
               Load.light!(@bonus <> "light\\Basic Lights\\Moonlight.lt2", server: c)
             end)

    assert :ok ==
             timed("Load.camera!(Cam Scene 01)", fn ->
               Load.camera!(@bonus <> "camera\\Coquette LaFemme\\Cam Scene 01.cm2", server: c)
             end)

    [first | _] = Actor.materials!(hair, server: c)
    IO.puts("hair first material: #{inspect(first.name)}")

    assert :ok ==
             timed("Load.material_set!(first, Gold)", fn ->
               Load.material_set!(
                 first,
                 @bonus <> "Materials\\SuperFly Basics\\Gold.mt5",
                 server: c
               )
             end)

    assert_no_handles(c)
  end

  test "saves: pose, light, preview, hair, figure and material collection write the file and its png",
       %{c: c} do
    [v4 | _] = Scene.figures!(server: c)
    IO.puts("v4: #{inspect(v4)}")

    hair =
      timed("Load.hair!(v4, Female Skull Cap)", fn ->
        Load.hair!(v4, @bonus <> "Hair\\Judy\\SkullCaps\\Female Skull Cap.hr2", server: c)
      end)

    [first | _] = Actor.materials!(hair, server: c)
    Material.set!(first, :selected, 1, server: c)

    check_save(c, "pose", "pz2", fn path -> Save.pose!(v4, path, server: c) end)
    check_save(c, "light", "lt2", fn path -> Save.light!(path, server: c) end)
    check_save(c, "preview", "png", fn path -> Save.preview!(path, server: c) end)
    check_save(c, "hair", "hr2", fn path -> Save.hair!(hair, path, server: c) end)
    check_save(c, "figure", "cr2", fn path -> Save.figure!(v4, path, server: c) end)

    check_save(c, "material_collection", "mc6", fn path ->
      Save.material_collection!(hair, path, server: c)
    end)

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  # Saves one kind to `P:\ex_poser_probe\ex_poser_live_<kind>.<ext>`. When
  # the test machine sees P: as @local_out, removes the old file and its png
  # first and asserts both exist after (a preview's png is the file itself,
  # so only the file is checked). Otherwise prints the path to check by hand.
  defp check_save(c, kind, ext, save_fun) do
    name = "ex_poser_live_#{kind}"
    path = @out <> name <> "." <> ext
    local = Path.join(@local_out, name <> "." <> ext)
    local_png = Path.join(@local_out, name <> ".png")

    if File.dir?(@local_out) do
      File.rm(local)
      File.rm(local_png)
    end

    assert :ok == timed("Save.#{kind}!", fn -> save_fun.(path) end)

    if File.dir?(@local_out) do
      assert File.exists?(local), "missing #{local}"
      if ext != "png", do: assert(File.exists?(local_png), "missing #{local_png}")
    else
      IO.puts("check by hand: #{path} (and #{name}.png)")
    end

    assert_no_handles(c)
  end

  defp timed(label, fun) do
    {micros, result} = :timer.tc(fun)
    IO.puts("#{label}: #{div(micros, 1000)} ms")
    result
  end
end
