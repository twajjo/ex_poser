# Import and export

`ExPoser.ImExporter` reads and writes geometry files such as OBJ. Use it to
bring in a prop or a set made in another program, or to send a posed figure
to one. For Poser's own library files, see [Library content](library.md).

```elixir
alias ExPoser.ImExporter

:ok = ImExporter.export!("obj", "C:\\Exports\\andy_walk.obj")

chair = ImExporter.import!("obj", "C:\\Props\\chair.obj", options: %{1 => 1})
#=> %ExPoser.Actor{figure: nil, name: "chair", ...}
```

The first argument is the format, given as a file suffix. Only OBJ has been
tried. A suffix Poser doesn't know gives an error of kind `:python`. Paths
are on Poser's machine, and a `:plugin` is needed only when several of
Poser's plugins handle the format.

## Export

`ExPoser.ImExporter.export/3` writes every visible object in the scene to one
file. To leave something out, hide it first (see
[Show and hide for a shot](rendering.md#show-and-hide-for-a-shot)).

An OBJ export also writes a `.mtl` file with the same base name:
`andy_walk.obj` comes with `andy_walk.mtl`. In our test no texture files were
copied.

Exporting over an existing file, or into a folder that doesn't exist, hasn't
been tested.

## Import

`ExPoser.ImExporter.import/3` returns the new prop, an `ExPoser.Actor` with no
figure. It is named after the file, and it becomes the current actor. The
current figure stays the same.

An OBJ exported from a whole scene comes back as one prop. A figure in it is
no longer posable. `import/3` returns only the current actor, so if a file adds
several, you get one of them. A file with several separate objects hasn't been
tested.

Always write the module name (`ImExporter.import`). A bare
`import(format, path)` is Elixir's own `import`.

## Options

Poser identifies a format's options by integer keys. Read the keys and their
values with `import_options/2` or `export_options/2`, and a key's name with
`import_option_name/3` or `export_option_name/3`:

```elixir
ImExporter.import_option_name("obj", 1)
#=> {:ok, "Place on floor"}

for {key, value} <- ImExporter.export_options!("obj") do
  {key, ImExporter.export_option_name!("obj", key), value}
end
#=> [{17, "Multi frame export", 0}, {18, "First frame", 0}, ...]
```

Pass the ones you want to change as `options:`. The tables show OBJ's options
on Poser 14, with the values it reported.

### OBJ import

| Key | Name | Value |
|---|---|---|
| 0 | Centered | 1 |
| 1 | Place on floor | 0 |
| 2 | BVH Export/Import Options | 100.0 |
| 3 | Scale the motion capture data automatically? | 1 |
| 4 | OffsetX | 0.0 |
| 5 | OffsetY | 0.0 |
| 6 | OffsetZ | 0.0 |
| 7 | Weld identical vertices | 0 |
| 8 | Make polygon normals consistent | 1 |
| 9 | Flip normals | 0 |
| 10 | Flip U Texture Coordinates | 0 |
| 11 | Flip V Texture Coordinates | 0 |

Keys 2 and 3 are named for motion capture, but Poser lists them for OBJ too.
Key 3 read 0 in one of our runs, so these values aren't always the same. Pass
the options you depend on yourself.

### OBJ export

| Key | Name | Value |
|---|---|---|
| 17 | Multi frame export | 0 |
| 18 | First frame | 0 |
| 19 | Last frame | 29 |
| 21 | Percent scale | 100.0 |
| 23 | Include figure names in polygon groups | 0 |
| 24 | Include body names in polygon groups | 1 |
| 25 | Include existing groups in polygon groups | 0 |
| 26 | Weld body part seams | 1 |
| 27 | As Morph Target (no world transformations) | 0 |
| 28 | Use exact internal names except spaces | 0 |

## Where the prop lands

With the values above, Poser centres an imported prop on the origin, so half
of it can be below the floor. Set Place on floor to stand it on the floor:

```elixir
ImExporter.import("obj", "C:\\Props\\chair.obj", options: %{1 => 1})
```

## When nothing was loaded

Poser's import doesn't return the new prop, so ExPoser reads the current actor
before and after it. If there is none afterwards, or it's the same one as
before, the result is an error of kind `:not_loaded`.

The read before and the import are separate requests. If another client
changes the selection between them, the result can be wrong.

## Calls that block

Both calls block until Poser has finished. On Poser 14, with one figure in the
scene, an export took about 5 s and an import between 1 and 4 s. Pass
`:timeout` if a large scene may need more than the client's 120 s.

A `:timeout` error means that ExPoser stopped waiting. It doesn't cancel the
call, which may still finish. Look at the scene or the file before you try
again: importing a file twice can give you two props.

**Importing a file that doesn't exist shows an error dialog in Poser.** The
call waits until someone presses OK, then returns an error:

```elixir
ImExporter.import("obj", "C:\\Props\\missing.obj")
#=> {:error, %ExPoser.Error{kind: :python, message: "Error importing file", ...}}
```

A `:timeout` stops the waiting but doesn't close the dialog. For unattended
use, check that the file exists before you import it. ExPoser has no call for
that, so the application has to do it.
