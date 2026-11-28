# Materials

## Materials

A material belongs to a figure or an actor. `ExPoser.Figure.materials/2` and
`ExPoser.Actor.materials/2` list them. A material is found by its display
name, and it has no internal name.

```elixir
figure = ExPoser.Scene.figure!("Andy")
ExPoser.Figure.materials!(figure)
#=> [#ExPoser.Material<Skin>, #ExPoser.Material<Hair>]

[skin | _] = ExPoser.Figure.materials!(figure)
```

An `ExPoser.Material` is a name path, not a live handle: it holds its owner
and its name, so it can be kept and reused. Each call looks the material up
again, and a material that no longer exists gives `:not_found`.

The shader API is Poser's own, and each material has its own shader tree.
This library mimics PoserPython. It adds no policy of its own.

## Flat settings

A material has flat settings that PoserPython reads and writes with a method
pair, such as `DiffuseColor`/`SetDiffuseColor`. They are named by the atoms
in `ExPoser.Material.props/0`: colours (`:diffuse_color`), map file names
(`:texture_map`), numbers (`:bump_strength`, `:ns`) and `:selected`. A colour
is a `{r, g, b}` tuple.

```elixir
ExPoser.Material.get(skin, :diffuse_color)
#=> {:ok, {1.0, 1.0, 1.0}}

ExPoser.Material.set(skin, %{texture_map: "skin.png", bump_strength: 0.5})
#=> {:ok, :ok}
```

`get/3` also takes a list of keys and returns a map. An unknown key or a
value of the wrong shape raises `ArgumentError` before any request.

## Layers

`ExPoser.Material.layers/2` lists a material's layers, `layer/3` finds one
by name, and `ExPoser.MaterialLayer.delete/2` removes one.

```elixir
ExPoser.Material.create_layer(skin, "Wet")
#=> {:ok, :ok}

ExPoser.Material.layers!(skin)
#=> [#ExPoser.MaterialLayer<Layer_1>]

layer = ExPoser.Material.layer!(skin, "Layer_1")
ExPoser.MaterialLayer.delete(layer)
#=> {:ok, :ok}
```

> #### Poser names the layer {: .warning}
>
> `create_layer` returns `{:ok, :ok}`, not the new layer. Poser keeps the name
> you gave as the layer's display name, and names the layer itself
> `Layer_<n>`. That is the name this library uses, so list the layers to
> find the new one.
>
> The material's actor must also be the scene's current actor. If it isn't,
> Poser refuses with an error such as "Cannot add Material Layer to
> Light".

## Shader trees and nodes

A shader tree is a struct, and building one sends nothing. A material has a
main tree, and so does a layer. The scene has an atmosphere tree and a
background tree.

```elixir
tree = ExPoser.Material.tree(skin)
layer_tree = ExPoser.MaterialLayer.tree(layer)
sky = ExPoser.Scene.atmosphere_tree()
backdrop = ExPoser.Scene.background_tree()
```

`ExPoser.ShaderTree.nodes/2` lists a tree's nodes. `node/3` finds one by
internal name, or by display name; a display name shared by several nodes
gives `:ambiguous`. `create_node/3` makes a node of one of Poser's types,
such as `"image_map"`.

```elixir
ExPoser.ShaderTree.nodes!(tree)
#=> [#ExPoser.ShaderNode<PoserSurface>, #ExPoser.ShaderNode<Image_Map>]

node = ExPoser.ShaderTree.node!(tree, "Image_Map")
new = ExPoser.ShaderTree.create_node!(tree, "image_map")
```

A node has a `:name`, a `:type`, a `:location` and a `:root` flag. You can
set the name and the location.

```elixir
ExPoser.ShaderNode.get(node, :location)
#=> {:ok, {120, 40}}

ExPoser.ShaderNode.get(node, [:type, :root])
#=> {:ok, %{type: "image_map", root: 0}}

ExPoser.ShaderNode.set(node, %{name: "Colour map", location: {120, 40}})
#=> {:ok, :ok}

ExPoser.ShaderNode.delete(new)
#=> {:ok, :ok}
```

## Inputs and links

A node has inputs and outputs. `ExPoser.ShaderNode.inputs/2` and `outputs/2`
list them, and `input/2` and `output/2` build one from its internal name
without sending anything.

An input's value is read with `ExPoser.ShaderInput.get/2` and written with
`set/3`. The value's shape picks the setter: a string, a `{r, g, b}` tuple of
numbers, or a number.

```elixir
source = ExPoser.ShaderNode.input(node, "Image_Source")
ExPoser.ShaderInput.set(source, "C:/tex/a.png")
#=> {:ok, :ok}

surface = ExPoser.ShaderTree.root!(tree, :firefly)
color = ExPoser.ShaderNode.input(surface, "Diffuse_Color")
ExPoser.ShaderInput.set(color, {1, 0, 0})
#=> {:ok, :ok}

ExPoser.ShaderInput.type(color)
#=> {:ok, :color}
```

`link/3` connects an output to an input. Pass a node instead of an output
for its first output. `source/2` gives the output that feeds an input, or
`nil`, and `unlink/2` disconnects it.

```elixir
ExPoser.ShaderInput.link(color, ExPoser.ShaderNode.output(node, "Color"))
#=> {:ok, :ok}

ExPoser.ShaderInput.source(color)
#=> {:ok, #ExPoser.ShaderOutput<Color>}

ExPoser.ShaderInput.unlink(color)
#=> {:ok, :ok}
```

## Renderer roots

A tree has a root node for each renderer. `ExPoser.ShaderTree.root/3` reads
it, and `set_root/3` sets it. A renderer is `:preview`, `:firefly`,
`:poser4`, `:sketch` or `:superfly`, or an integer code. `root` gives
`nil` when the renderer has no root.

```elixir
ExPoser.ShaderTree.root(tree, :firefly)
#=> {:ok, #ExPoser.ShaderNode<PoserSurface>}

ExPoser.ShaderTree.set_root(node, :superfly)
#=> {:ok, :ok}
```

> #### Only firefly and superfly roots can be set {: .warning}
>
> Poser only honours `set_root` for `:firefly` and `:superfly`. For
> `:preview`, `:poser4` and `:sketch` it returns `:ok` but changes nothing,
> and `root/3` for those renderers reports firefly's root.

## Batches

Material changes can be built in one `ExPoser.Batch`, as in
[Batching](batching.md). The batch functions are `set_material`,
`create_layer`, `create_node`, `delete_node`, `set_node`, `set_input`,
`link`, `unlink` and `set_root`.

A node made in a batch has no internal name until the batch has run.
`ExPoser.Batch.created/1` stands in for the node that the batch's last
`create_node` will make. Use it to name that node's inputs and outputs in
later ops, in the same chunk or a later one.

```elixir
surface = ExPoser.ShaderTree.root!(tree, :firefly)
color = ExPoser.ShaderNode.input(surface, "Diffuse_Color")

b = ExPoser.Batch.new() |> ExPoser.Batch.create_node(tree, "image_map")
image = ExPoser.Batch.created(b)

b
|> ExPoser.Batch.set_input(ExPoser.ShaderNode.input(image, "Image_Source"), "C:/tex/a.png")
|> ExPoser.Batch.link(image, color)
|> ExPoser.Batch.run()
```

`created/1` raises `ArgumentError` unless the last op is a `create_node`. An
op that names a created node must come after its `create_node`, on the same
tree, or `run/2` raises before it sends anything.

## Snapshots

`ExPoser.ShaderTree.snapshot/2` reads a whole tree as plain data, an
`ExPoser.ShaderTree.Snapshot`. It holds the tree and two other fields:

- `nodes`, one map per node, with its internal name, name, type, location
  and root flag, and its inputs and outputs. Each input map has its type, its
  value and `from`, the `{node, output}` internal names it is linked to, or
  `nil`.
- `roots`, a map from each renderer atom to its root node's internal name,
  or `nil`.

```elixir
{:ok, snap} = ExPoser.ShaderTree.snapshot(tree)
Enum.map(snap.nodes, & &1.internal)
snap.roots.firefly
```

A snapshot holds no handles, so it can be stored and compared. It is a
reading only: this library has no function that applies one. Reading takes a
fixed number of requests while the reads fit in one batch chunk.

See [Errors](errors.md) for the error kinds, and
[Limitations](limitations.md) for what the library doesn't do.
