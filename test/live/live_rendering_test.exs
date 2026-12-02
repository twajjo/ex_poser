defmodule ExPoser.LiveRenderingTest do
  @moduledoc """
  Rendering against a real Poser with the add-on deployed. Excluded by
  default; run with `mix test --only poser test/live/live_rendering_test.exs`.
  Each test renders at 320×240 and puts back the renderer and output size.
  Every render leaves its EXR in Poser's render folder, as Poser always
  does, and the save_image test leaves `ex_poser_live.png` there,
  overwritten each run: the bridge has no way to delete a file.
  """
  use ExUnit.Case, async: false

  import PoserTest.ClientCase

  alias ExPoser.{Client, Error, Render}

  @exr_magic <<0x76, 0x2F, 0x31, 0x01>>
  @png_magic <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A>>

  @moduletag :poser
  @moduletag timeout: 900_000

  setup do
    %{c: start_client(ExPoser.Session.default_path())}
  end

  test "a path outside the render folder is refused", %{c: c} do
    assert {:error, %Error{kind: :python, class: "PermissionError"}} =
             Render.read_file("..\\x", server: c)

    assert_no_handles(c)
  end

  test "render on FireFly returns the file it added, and read_file fetches it", %{c: c} do
    restoring_render(c, fn ->
      :ok = Render.set!(%{engine: :firefly, output_res: {320, 240}}, server: c)
      file = Render.render!(server: c)
      IO.puts("FireFly render: #{inspect(file)}")
      assert %{size: size} = Enum.find(Render.files!(server: c), &(&1.name == file.name))
      assert size == file.size
      bytes = Render.read_file!(file.name, server: c)
      assert byte_size(bytes) == file.size
      assert binary_part(bytes, 0, 4) == @exr_magic
    end)

    assert_no_handles(c)
  end

  test "render on SuperFly returns the file it added, read in chunks", %{c: c} do
    restoring_render(c, fn ->
      :ok = Render.set!(%{engine: :superfly, output_res: {320, 240}}, server: c)
      file = Render.render!(server: c)
      IO.puts("SuperFly render: #{inspect(file)}")
      bytes = Render.read_file!(file.path, server: c)
      assert byte_size(bytes) == file.size
      assert binary_part(bytes, 0, 4) == @exr_magic
      assert Render.read_file!(file.name, chunk: 1024 * 1024, server: c) == bytes
    end)

    assert_no_handles(c)
  end

  test "save_image copies the last render into the render folder", %{c: c} do
    restoring_render(c, fn ->
      :ok = Render.set!(%{engine: :firefly, output_res: {320, 240}}, server: c)
      file = Render.render!(server: c)
      path = String.replace_suffix(file.path, file.name, "ex_poser_live.png")
      IO.puts("save_image path: #{inspect(path)}")
      :ok = Render.save_image!("png", path, server: c)
      bytes = Render.read_file!("ex_poser_live.png", server: c)
      IO.puts("save_image: #{byte_size(bytes)} bytes")
      assert binary_part(bytes, 0, 8) == @png_magic
    end)

    assert_no_handles(c)
  end

  defp assert_no_handles(c), do: assert({:ok, %{"handles" => 0}} = Client.stats(server: c))

  # Runs `fun`, then puts back the renderer and output size, even if `fun` fails.
  defp restoring_render(c, fun) do
    orig = Render.get!([:engine, :output_res], server: c)

    try do
      fun.()
    after
      Render.set!(orig, server: c)
    end
  end
end
