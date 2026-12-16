# Anvil

A Godot 4 (C#) editor plugin that generates compile-time safe constants for the names and paths your project already has.

Typos become compile errors instead of silent runtime bugs.

```csharp
using Anvil;

AddToGroup(GlobalGroups.Enemy);
Input.IsActionPressed(InputActions.Attack);

CollisionLayer = PhysicsLayers3D.Player;
CollisionMask = PhysicsLayers3D.Player | PhysicsLayers3D.Enemy;

GD.Load<PackedScene>(UidMap.SampleScene);
```

The plugin itself is written in GDScript and reads everything through `ProjectSettings`, `EditorFileSystem` and `ResourceLoader`. It never loads your C# assembly, so generation keeps working while the project is broken and needs no build first.

## Installation

1. Copy `addons/anvil` into your project's `addons/` folder.
2. Enable it in **Project → Project Settings → Plugins**.
3. Anvil writes `addons/anvil/generated/Anvil.g.cs` and `UidMap.g.cs` after the editor finishes scanning the project. Regenerate any time with **Project → Tools → Generate Anvil IDs**.

Generation runs automatically on:

| Trigger | Notes |
| --- | --- |
| Editor startup / plugin enabled | Once the editor's filesystem scan finishes |
| Project settings changed | Any setting, debounced 1 second |
| Filesystem changed | After the editor rescans, debounced 1 second |
| Tools menu | Always runs |

## Generated files

| File | Contents |
| --- | --- |
| `Anvil.g.cs` | `GlobalGroups`, `InputActions`,  `AudioBuses`, `LayerClasses` |
| `UidMap.g.cs` | One constant per `.tscn` / `.res` / `.tres` / `.gdshader` resource |

Both live in `addons/anvil/generated/`, which contains a `.gdignore` so Godot doesn't try to import the C# output. Files are written atomically and only when their content changes. Anything in that folder that Anvil no longer generates is deleted, so renaming an output never leaves a stale duplicate class behind.

## Global groups

Generated from **Project Settings → Globals → Groups**.

```csharp
AddToGroup(GlobalGroups.Enemy);

[Export(PropertyHint.Enum, GlobalGroups.HintString)]
public string TargetGroup;
```

## Input actions

Generated from **Project Settings → Input Map**. Built-in `ui_*` actions are excluded.

```csharp
if (Input.IsActionPressed(InputActions.Attack)) { }

// Godot has its own InputName hint, so our HintString const isn't needed here.
[Export(PropertyHint.InputName)]
public string inputActionName;
```

## Audio buses

Generated from the current audio bus layout.

```csharp
AudioServer.SetBusVolumeDb(AudioServer.GetBusIndex(AudioBuses.Music), -6f);
```

## Layers

Generated from the *named* layers in **Project Settings → Layer Names**. Each constant is a `uint` bit mask, ready for `CollisionLayer`, `CollisionMask`, `RenderingServer` calls and `[Export(PropertyHint.Layers...)]`.

| Class | Source | Bits |
| --- | --- | --- |
| `PhysicsLayers2D` | 2D Physics | 32 |
| `PhysicsLayers3D` | 3D Physics | 32 |
| `RenderLayers2D` | 2D Render | 20 |
| `RenderLayers3D` | 3D Render | 20 |
| `NavigationLayers2D` | 2D Navigation | 32 |
| `NavigationLayers3D` | 3D Navigation | 32 |
| `AvoidanceLayers` | Avoidance | 32 |

```csharp
CollisionLayer = PhysicsLayers2D.Player;
CollisionMask = PhysicsLayers2D.Walls | PhysicsLayers2D.Enemies;

LightCullMask = RenderLayers3D.World;

agent.NavigationLayers = NavigationLayers3D.Ground;

NavigationServer2D.AgentSetAvoidanceLayers(agentRid, AvoidanceLayers.Agents);
```

`AvoidanceLayers` is a single class because Godot has one shared avoidance layer set, not a separate 2D/3D pair. Layer 1 is `1`, layer 32 is `2147483648`.

A class with no named layers is emitted empty rather than omitted, so adding names later never changes the set of generated classes.

## Resource UIDs

`UidMap` gives every resource a constant whose value is its `uid://` string. Moving a file changes neither its name nor its UID, so existing references keep working; renaming it removes the old constant, which turns every stale call site into a compile error.

```csharp
GD.Load<PackedScene>(UidMap.SampleScene);
GD.Load<Material>(UidMap.PixelMaterial);
```

| Property | Behavior |
| --- | --- |
| Extensions | `tscn`, `res`, `tres` `gdshader` |
| Name | PascalCase of the file name (`sample_scene.tscn` → `SampleScene`) |
| Value | `uid://...` from `ResourceLoader.get_resource_uid` |
| Source of the file list | `EditorFileSystem`, so `.gdignore` and editor state are respected |
| Files without a UID | Skipped. |

```csharp
// res://scenes/sample_scene.tscn  ->  UidMap.SampleScene == "uid://b1j7j3ba3hauk"
GetTree().ChangeSceneToPacked(GD.Load<PackedScene>(UidMap.SampleScene));
```

### Name collisions

A constant is always the bare file name, never the folder path. If two files share a name, Anvil does **not** invent a prefix or suffix — it reports the clash and skips the later path:

```shell
ERROR: Anvil: skipped resource 'res://tests/beta/thing.tscn'
       (name 'Thing' is already used by 'res://tests/alpha/thing.tscn'); rename one of them.
```

Rename one of the files and the next generation is clean. Keeping names derived only from the file name is deliberate: a generated constant should never silently point at a different resource.

## Naming rules

Settings names and file names are converted to C# identifiers the same way:

| Input | Output |
| --- | --- |
| `no_pixel` | `NoPixel` |
| `hello-world` | `HelloWorld` |
| `2fast` | `_2Fast` |
| `enemy` | `Enemy` |

Characters that can't appear in an identifier are dropped. Two entries that reduce to the same identifier are not merged: the first is kept and the rest are reported and skipped. The same happens for an entry that would collide with its own class name or with `HintString`.

## HintString

`GlobalGroups`, `InputActions`, `AudioBuses` and any class built from strings expose a `HintString` for inspector dropdowns.

```csharp
[Export(PropertyHint.Enum, AudioBuses.HintString)]
public string Bus;
```

Names containing a comma are excluded from `HintString` (with a warning) because the hint format is comma separated.

## `using static`

Drop the class prefix when you use one class a lot.

```csharp
using static Anvil.GlobalGroups;
using static Anvil.InputActions;

AddToGroup(Enemy);
if (Input.IsActionPressed(Attack)) { }
```

## Adding a source

Everything is driven by `src/sources.gd`. `get_outputs()` returns one entry per generated file, and each entry lists class specs:

```gdscript
{
    "file": "Anvil.g.cs",
    "namespace": "Anvil",
    "classes": [
        _string_class("MyIds", names, "my id"),
        _bitmask_class("MyLayers", "layer_names/2d_render/", 20, "my layer"),
    ],
}
```

A class spec is `{ "name", "members" }` plus optional `"hint"` (array of names) and `"declaration"` (defaults to `public static class`). A member is either:

| `type` | Emitted as |
| --- | --- |
| `"string"` | `public static readonly StringName Name = "value";` |
| `"uint"` | `public const uint Name = value;` |

To add a new settings-backed class, write a function that returns a class spec and append it to the right output. No changes to `src/generator.gd` are needed.

## File structure

```txt
addons/anvil/
├── LICENSE
├── plugin.cfg
├── plugin.gd          # EditorPlugin: signals, debounce, Tools menu
├── src/
│   ├── generator.gd   # renders C#, writes atomically, deletes stale output
│   ├── sources.gd     # one function per generated class
│   └── naming.gd      # identifier sanitizing and literal escaping
└── generated/
    ├── .gdignore
    ├── Anvil.g.cs
    └── UidMap.g.cs
```

## Known limitations

- Generated files are overwritten on every run — don't hand-edit them.
- `UidMap` covers the whole project, including `res://addons/`. Filter paths in `_project_files()` if that's unwanted.
- Resources without a UID header are skipped. Files saved by the editor always have one; resources written by tools outside the editor may not.
- A name collision must be fixed by renaming a file. Because the surviving constant is the first path in sort order, adding a file that sorts earlier moves the name — the error names both files when that happens.
- Layers, groups, input actions and buses come from project settings, so they only regenerate after the editor reports the change (or you run the Tools command).

## License

MIT
