# Combat Flow

Plug-and-play 2D melee combat for Godot: combos with input buffering, hitboxes,
health, knockback, hitstop and hit flash. Works in side-view and top-down games.

Your character script stays yours. There is no base class to inherit, no
autoload and no project setting to change. Every node is useful on its own: a
crate needs only health and a hurtbox. An optional editor menu, **Add Combat Setup**,
adds the nodes to your character for you.

## Download

Pick the edition for the language you write your game in. Both have the same nodes,
settings and demo.

| | GDScript edition | C# edition |
|---|---|---|
| Works in | The standard Godot | The .NET build of Godot |
| The plugin | `combat_flow_gdscript_<version>.zip` | `combat_flow_csharp_<version>.zip` |
| A playable demo project | `combat_flow_gdscript_demo_<version>.zip` | `combat_flow_csharp_demo_<version>.zip` |
| How to install and use it | [GDScript guide](gdscript/README.md) | [C# guide](csharp/README.md) |

**[Download the latest release](https://github.com/gesot/combat-flow/releases/latest)**.
Not sure which Godot you have? If its title or file name does not say "mono" or ".NET",
it is the standard one: take GDScript.

The green **Code** button downloads this whole repository instead, with both editions
and their tests.

Tested on Godot 4.8 and 4.6.2.

## Support

Combat Flow is free. If it saved you time, you can
[support me on Ko-fi](https://ko-fi.com/gesot).

## License

Code and sounds: MIT, see [LICENSE](LICENSE). Demo art: CC0, by Luiz Melo and
Ansimuz, see [CREDITS](gdscript/demo/assets/CREDITS.md).
