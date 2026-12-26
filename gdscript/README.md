# Combat Flow for GDScript

This is the GDScript edition. It is tested on Godot 4.8 and 4.6.2 (standard builds).
There is also a C# edition for the .NET build of Godot. Install only one of them: they use
the same folder and class names.

## Install

To look around first, or to start from a working player and enemy, use the demo zip
(`combat_flow_gdscript_demo_<version>.zip`): unzip it, open `project.godot` in Godot, and press F5. For your own game:

1. Copy `addons/combat_flow` into your project's `addons` folder. The addon zip
   contains exactly that folder, so you can unzip it into your project.
2. Optional: turn on **Combat Flow** in **Project > Project Settings > Plugins** to
   get the **Add Combat Setup** menu and warnings about setup mistakes.

The `Combat...` nodes now show up in **Create New Node**.

To update, close Godot, replace the folder, and open the project again.

To remove the addon, turn the plugin off, delete the `Combat...` nodes from your
scenes, then delete the folder.

## Quick start: a 3-hit combo

You need a `CharacterBody2D` with an `AnimatedSprite2D` or `AnimationPlayer`
that has attack animations with looping turned off.

**1. Add the nodes.** Open your player's scene, select the `CharacterBody2D`, and
choose **Add Combat Setup > Player** above the 2D view. It adds the nodes below and
connects them. It keeps nodes that are already there, never touches your scripts,
and one Ctrl+Z removes it all.

```
Player (CharacterBody2D)
├── AnimatedSprite2D
├── CombatHealth
├── CombatHurtbox
│   └── CollisionShape2D      covers the part that can be hit
├── CombatHitbox
│   └── CollisionShape2D      covers the area the sword reaches
├── CombatComboController
├── CombatKnockback
└── CombatFlash
```

The two shapes are fitted to your art: the hurtbox to the body's own shape or the
drawn body, the hitbox to animations with "attack" in their name. Check them and
adjust. They only detect hits: to stand on
floors, the player also needs a `CollisionShape2D` of its own, directly under
`Player`. You can also add the nodes by hand. To
attack, a player needs only `CombatHitbox` and `CombatComboController`.

**2. Fill in CombatComboController.** Check that `sprite` (or `player`) and
`hitbox` are set, then add three new `CombatAttack` entries to `attacks`. For each
one set `animation`, and the frames that should deal damage: `active_start` and
`active_end`. Frames count from 0. For a 5-hit combo, add five entries.

Set `input_action` to your attack button's action from
**Project Settings > Input Map**.

**3. Let the combo own the animation.** In your script, play other animations only
between attacks:

```gdscript
@export var combo: CombatComboController

func _physics_process(delta: float) -> void:
	if not combo.is_attacking:
		play_idle_or_run_animation()
```

**4. Give something to hit.** Use **Add Combat Setup > Enemy** on another
character, or **Breakable object** on a `StaticBody2D`. The smallest target is:

```
Enemy
├── CombatHealth
└── CombatHurtbox
    └── CollisionShape2D
```

The menu sets `team` to 1 for players and 2 for enemies, so that a side cannot hurt
itself. Do the same if you add the boxes by hand.

`demo/demo_player.gd` is a complete example with movement and jumping.

## Recipes

### Turning around

Set the hitbox's `flip_with` to your sprite, and only change the sprite. **Add Combat
Setup** does this for you.

```gdscript
sprite.flip_h = facing < 0
```

If your script moves the hitbox itself, leave `flip_with` empty. Never turn a hitbox
with a negative scale, because Godot's physics does not support it.

### Attacks with a different reach

Put several collision shapes under the hitbox and give them names, such as
`LightShape` and `HeavyShape`. Then type the name in each attack's `hitbox_shape`.
Only that shape hits during the attack. The demo player works this way.

### Breakable crate

Use **Add Combat Setup > Breakable object** on a `StaticBody2D`, then:

```gdscript
$CombatHealth.died.connect(func(_hit): queue_free())
```

### Knockback and stun

Add `CombatKnockback` under a `CharacterBody2D`. It sets `velocity`; your script
still moves the body. Skip input while stunned:

```gdscript
var direction := 0.0 if knockback.is_stunned else Input.get_axis("left", "right")
```

If your script sets `velocity.x` directly, use `move_toward` instead, or the
knockback is overwritten on the next tick. Give the attack some `hitstun` as well.

### Top-down knockback

Set the attack's `knockback_mode` to `RADIAL`. The target is pushed directly away
from the attacker, using the length of `knockback`.

### Spikes and contact damage

Add a `CombatHitbox` with a `default_attack`, turn on `start_active`, and set
`rehit_interval` to something like `0.6`.

### Your own attack input

Leave `input_action` empty and call the combo when you like, for example to spend
stamina first. Unlike `input_action`, this does not check for stun or death.

```gdscript
if Input.is_action_just_pressed("attack") and not knockback.is_stunned and spend_stamina():
	combo.request_attack()
```

### Dash attack

```gdscript
combo.play_attack(dash_attack) # an exported CombatAttack, outside the combo
```

### Dodge

```gdscript
hurtbox.invulnerable = true # attackers get hit_blocked instead of hit_landed
```

### Projectile

Give the bullet a `CombatHitbox` with `start_active` and `default_attack`. Set
`attacker` to whoever fired it and copy their `team`. Free it on `hit_landed`.

### Sparks and sounds

```gdscript
hitbox.hit_landed.connect(func(hit): spawn_spark(hit.position))
combo.attack_started.connect(func(_attack): play_swing_sound())
```

## Reference

### CombatAttack (Resource)

| Setting | Default | Meaning |
|---|---|---|
| `animation` | | Animation to play. Not needed when used only by a hitbox |
| `active_start`, `active_end` | 0, 0 | Frames that deal damage, inclusive. An end below the start never hits |
| `chain_from` | -1 | First frame where a buffered press may start the next attack. -1 waits for the animation to end |
| `hitbox_shape` | | Name of the shape under the hitbox to use. Empty uses the shapes as set in the scene |
| `damage` | 1 | 0 still lands and knocks back. Negative counts as 0 |
| `knockback` | (0, 0) | Speed given to the target. Negative Y is up |
| `knockback_mode` | SIDE_VIEW | `SIDE_VIEW`: X points away from the attacker, Y as written. `RADIAL`: directly away |
| `hitstun` | 0 | Seconds the target is stunned. Needs `CombatKnockback` |
| `hitstop` | 0 | Seconds the whole game slows down on a landed hit |

### CombatComboController

| | |
|---|---|
| `attacks` | The combo, in order |
| `hitbox`, `sprite` or `player` | What to drive. `sprite` wins if both are set |
| `input_action` | Optional Input Map action that attacks. Ignored while stunned or dead |
| `player_fps` (12) | Turns AnimationPlayer time into frame numbers |
| `buffer_time` (0.25) | How long an early press is remembered |
| `combo_reset_time` (0.15) | How long after an attack ends the combo can continue |
| `loop_combo` (off) | Lets the last attack chain into the first |
| `request_attack()` | Call on button press when `input_action` is empty |
| `play_attack(attack)` | One-off attack. Ends the combo. Returns false if it cannot play |
| `cancel()` | Stops the attack and the combo. Leaves the animation to you |
| `is_attacking`, `current_attack`, `combo_index` | `combo_index` is -1 outside a combo |
| Signals | `attack_started(attack)`, `attack_finished(attack, interrupted)`, `combo_ended` |

### CombatHitbox (Area2D)

| | |
|---|---|
| `team` (0) | The same non-zero team cannot hurt itself. 0 hits and is hit by everyone |
| `attacker` | Never hit by this box; knockback points away from it. When empty: the nearest parent that is a physics body or has a `CombatHealth`, otherwise the box itself |
| `default_attack`, `start_active`, `rehit_interval` | For spikes and contact damage. An interval of 0 hits each target once per activation |
| `flip_with` | Optional sprite. The box changes sides when its `flip_h` changes. `ConvexPolygonShape2D` shapes move but are not mirrored |
| `activate(attack)`, `deactivate()`, `is_active` | For use without a combo controller |
| Signals | `hit_landed(hit)`, `hit_blocked(hit)` |

A target with several hurtboxes is hit once per activation. If several are
touched at once, a vulnerable one wins, then the highest `damage_multiplier`.

### CombatHurtbox (Area2D)

| | |
|---|---|
| `health` | Found automatically when empty. Optional |
| `team`, `invulnerable` | |
| `damage_multiplier` (1) | For weak spots and armour |
| `receive_hit(hit)` | Returns `LANDED`, `BLOCKED` or `IGNORED` |
| Signal | `hurt(hit)` |

### CombatHealth

| | |
|---|---|
| `max_health` (5), `invulnerability_time` (0) | |
| `apply_hit(hit)`, `heal(amount)`, `revive(amount)` | `revive()` restores full health |
| `current`, `is_dead`, `is_invulnerable` | |
| Signals | `health_changed(current, maximum)`, `damaged(hit)`, `died(hit)` |

It never frees its owner. Decide what death means in `died`. To remove the target
there, use `queue_free()`, not `free()`, because the hit is still being processed.

### CombatKnockback

`body` (defaults to the parent), `hurtbox` (defaults to all under `body`),
`combo_controller` (its attack is cancelled by hits with `hitstun`),
`resistance` (0 to 1, reduces knockback and stun), `is_stunned`,
`stun_started(seconds)`, `stun_ended`.

### CombatFlash

`target` (defaults to the parent), `hurtbox`, `color`, `duration`, `flash()`.

### CombatHitstop (static)

Slows `Engine.time_scale`, so it affects the whole game. Set
`CombatHitstop.enabled = false` to turn it off everywhere, for example from an
accessibility option. `CombatHitstop.scale` (0.05) is the game speed during it.

### CombatHit

What every hit signal carries: `attack`, `damage`, `attacker`, `target`,
`position`, `knockback`, `team`.

## Troubleshooting

With the plugin on, select a `Combat...` node to see what is wrong with it at the top
of the inspector, or use **Add Combat Setup > Check this scene** to check them all.

**Nothing gets hit.** Turn on **Debug > Visible Collision Shapes** and check that
the shapes overlap during the active frames. Check that the hitbox's collision
mask includes the hurtbox's layer, that `monitoring` and `monitorable` are on, and
that both sides do not share a non-zero `team`.

**The attack ends at once.** Your script changed or paused the animation. Only
play other animations while `is_attacking` is false.

**Warning that an attack animation loops.** Turn looping off for it.

**Knockback does nothing.** See the knockback recipe: your movement code is
probably overwriting `velocity`.

**A larger game.** Everything works on the default collision layers, but a
dedicated layer for hurtboxes avoids needless overlap checks.

## Support

Combat Flow is free. If it saved you time, you can
[support me on Ko-fi](https://ko-fi.com/gesot).

## License

Code and sounds: MIT, see the LICENSE file. Demo art: CC0, by Luiz Melo and
Ansimuz, see [CREDITS](demo/assets/CREDITS.md).
