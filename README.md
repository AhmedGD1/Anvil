# Anvil

A Godot 4 editor plugin (C# and GDScript) that generates compile-time safe constants for the names your project already has.

Typos become compile errors instead of silent runtime bugs.

```csharp
using Anvil;

AddToGroup(GlobalGroups.Enemy);
Input.IsActionPressed(InputActions.Attack);

CollisionLayer = PhysicsLayers3D.Player;
CollisionMask = PhysicsLayers3D.Player | PhysicsLayers3D.Enemy;
```

```gdscript
add_to_group(Anvil.GlobalGroups.ENEMY)
Input.is_action_pressed(Anvil.InputActions.ATTACK)

collision_layer = Anvil.PhysicsLayers3D.PLAYER
collision_mask = Anvil.PhysicsLayers3D.PLAYER | Anvil.PhysicsLayers3D.ENEMY
```

The plugin itself is written in GDScript and reads everything through `ProjectSettings` and `AudioServer`. It never loads your C# assembly, so generation keeps working while the project is broken and needs no build first.

## Installation

1. Copy `addons/anvil` into your project's `addons/` folder.
2. Enable it in **Project → Project Settings → Plugins**.
3. Anvil writes `addons/anvil/generated/anvil.gd` when the plugin loads. If the project root has a `.csproj` file, it also writes `addons/anvil/generated/Anvil.g.cs`. Regenerate any time with **Project → Tools → Generate Anvil IDs**.

Generation runs automatically on:

| Trigger | Notes |
| --- | --- |
| Editor startup / plugin enabled | Debounced 1 second |
| Project settings changed | Any setting, debounced 1 second |
| Tools menu | Always runs |

## Generated files

| File | Contents |
| --- | --- |
| `anvil.gd` | GDScript: `class_name Anvil` with inner classes `GlobalGroups`, `InputActions`, `AudioBuses`, `PhysicsLayers2D/3D`, `RenderLayers2D/3D`, `NavigationLayers2D/3D`, `AvoidanceLayers` |
| `Anvil.g.cs` | C# (only when a root `.csproj` exists): `namespace Anvil` with the same classes |

`anvil.gd` uses `class_name Anvil` and declares each generated class as an inner class. GDScript has no namespaces, so this keeps every generated name under one global class and avoids collisions with other user classes. Access them as `Anvil.GlobalGroups`, `Anvil.PhysicsLayers3D`, and so on. A project class named `Anvil` would conflict with it.

Both files live in `addons/anvil/generated/`. Files are written atomically and only when their content changes.

## Global groups

Generated from **Project Settings → Globals → Groups**.

```csharp
AddToGroup(GlobalGroups.Enemy);

[Export(PropertyHint.Enum, GlobalGroups.HintString)]
public string TargetGroup;
```

```gdscript
add_to_group(Anvil.GlobalGroups.ENEMY)
```

## Input actions

Generated from **Project Settings → Input Map**. Actions whose name starts with `ui_` are excluded.

```csharp
if (Input.IsActionPressed(InputActions.Attack)) { }

// Godot has its own InputName hint, so our HintString const isn't needed here.
[Export(PropertyHint.InputName)]
public string inputActionName;
```

```gdscript
if Input.is_action_pressed(Anvil.InputActions.ATTACK):
   pass
```

## Audio buses

Generated from the current audio bus layout.

```csharp
AudioServer.SetBusVolumeDb(AudioServer.GetBusIndex(AudioBuses.Music), -6f);
```

```gdscript
AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Anvil.AudioBuses.MUSIC), -6.0)
```

## Layers

Generated from the *named* layers in **Project Settings → Layer Names**. Each constant is a bit mask, ready for `CollisionLayer`, `CollisionMask`, `RenderingServer` calls and `[Export(PropertyHint.Layers...)]`. In C# it is a `uint`; in GDScript it is an `int`.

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

A class with no named layers is emitted empty rather than omitted, so adding names later never changes the set of generated classes.

## Naming rules

Classes are PascalCase in both languages. Settings names become PascalCase member constants in C# and CONSTANT_CASE member constants in GDScript:

| Input | C# | GDScript |
| --- | --- | --- |
| `no_pixel` | `NoPixel` | `NO_PIXEL` |
| `hello-world` | `HelloWorld` | `HELLO_WORLD` |
| `2fast` | `_2Fast` | `_2_FAST` |
| `enemy` | `Enemy` | `ENEMY` |

## HintString

`GlobalGroups`, `InputActions`, `AudioBuses` and any class built from strings expose a hint string for inspector dropdowns: `HintString` in C#, `HINT_STRING` in GDScript.

```csharp
[Export(PropertyHint.Enum, AudioBuses.HintString)]
public string Bus;
```

In GDScript it is a regular `const HINT_STRING` on the inner class (for example `Anvil.GlobalGroups.HINT_STRING`); GDScript's `@export_enum` annotation only accepts literals.

Names containing a comma are excluded from the hint string (with a warning) because the hint format is comma separated.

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

The GDScript output uses `"class_name": "Anvil"` instead of `"namespace"`. Both outputs share the same `classes` list, so each class spec renders to both languages.

A class spec is `{ "name", "members" }` plus optional `"hint"` (array of names) and `"declaration"` (C# only, defaults to `public static class`). Member names are C#-style identifiers; GDScript renders them in `CONSTANT_CASE` (`NoPixel` → `NO_PIXEL`). A member is either:

| `type` | C# | GDScript |
| --- | --- | --- |
| `"string"` | `public static readonly StringName Name = "value";` | `const NAME := &"value"` |
| `"uint"` | `public const uint Name = value;` | `const NAME := value` |

To add a new settings-backed class, write a function that returns a class spec and append it to the shared `classes` list in `get_outputs()`. No changes to `src/generator.gd` are needed.

## File structure

```txt
addons/anvil/
├── LICENSE
├── plugin.cfg
├── plugin.gd          # EditorPlugin: signals, debounce, Tools menu
├── src/
│   ├── generator.gd   # renders C# and GDScript, writes atomically, deletes stale output
│   ├── sources.gd     # one function per generated class
│   └── naming.gd      # identifier sanitizing and literal escaping
└── generated/
    ├── anvil.gd
    └── Anvil.g.cs     # only when the project root has a .csproj
```

## Known limitations

- Generated files are managed by Anvil — don't hand-edit them; changes are overwritten on the next regeneration.
- Layers, groups, and input actions come from project settings, so they regenerate when the editor reports a setting change (or from the Tools command).
- Audio buses come from the current `AudioServer` layout, so they regenerate when the plugin loads or from the Tools command. Changes made to the audio bus layout do not currently trigger regeneration automatically.
- The root `.csproj` check runs on each generation. Adding or removing a `.csproj` adds or removes `Anvil.g.cs` on the next run, not immediately.
- The generated GDScript reserves the global class name `Anvil`; a project script with `class_name Anvil` will conflict.

## License

MIT
