# Combat Flow

Plug-and-play 2D melee combat for Godot: combos with input buffering, hitboxes,
health, knockback, hitstop and hit flash. Works in side-view and top-down games.

Your character script stays yours. There is no base class to inherit, no
autoload, no plugin to enable and no project setting to change. Every node is
useful on its own: a crate needs only health and a hurtbox.

This is the C# edition. It is tested on Godot 4.8 and 4.6.2 (.NET builds).

## Install

1. Copy `addons/combat_flow` into your project's `addons` folder.
2. Build the project. If it has no C# solution yet, use
   **Project > Tools > C# > Create C# solution** first.

The `Combat...` nodes now show up in **Create New Node**.

## Quick start: a 3-hit combo

You need a `CharacterBody2D` with an `AnimatedSprite2D` or `AnimationPlayer`
that has attack animations with looping turned off.

**1. Give the player a hitbox and a combo.** Add these under your player:

```
Player (CharacterBody2D)
├── AnimatedSprite2D
├── CombatHitbox
│   └── CollisionShape2D      covers the area the sword reaches
└── CombatComboController
```

**2. Fill in CombatComboController.** Set `Sprite` (or `Player`) and `Hitbox`,
then add three new `CombatAttack` entries to `Attacks`. For each one set
`Animation`, and the frames that should deal damage: `ActiveStart` and `ActiveEnd`.
Frames count from 0.

**3. Call it from your script.**

```csharp
using CombatFlow;

[Export] public CombatComboController Combo { get; set; }

public override void _PhysicsProcess(double delta)
{
    if (Input.IsActionJustPressed("attack"))
        Combo.RequestAttack();

    // The combo owns the animation while attacking.
    if (!Combo.IsAttacking)
        PlayIdleOrRunAnimation();
}
```

**4. Give something to hit.**

```
Enemy
├── CombatHealth
└── CombatHurtbox
    └── CollisionShape2D
```

If the player also has a hurtbox, set `Team` to 1 on the player's boxes and 2 on
the enemy's.

`demo/DemoPlayer.cs` is a complete example with movement and jumping.

## Recipes

### Turning around

Mirror the hitbox's position. Do not give it a negative scale.

```csharp
sprite.FlipH = facing < 0;
hitbox.Position = new Vector2(46 * facing, hitbox.Position.Y);
```

### Breakable crate

Add `CombatHealth` and `CombatHurtbox` to a `StaticBody2D`, then:

```csharp
GetNode<CombatHealth>("CombatHealth").Died += _ => QueueFree();
```

### Knockback and stun

Add `CombatKnockback` under a `CharacterBody2D`. It sets `Velocity`; your script
still moves the body. Skip input while stunned:

```csharp
float direction = Knockback.IsStunned ? 0f : Input.GetAxis("left", "right");
```

If your script sets `Velocity.X` directly, use `Mathf.MoveToward` instead, or the
knockback is overwritten on the next tick. Give the attack some `Hitstun` as well.

### Top-down knockback

Set the attack's `KnockbackMode` to `Radial`. The target is pushed directly away
from the attacker, using the length of `Knockback`.

### Spikes and contact damage

Add a `CombatHitbox` with a `DefaultAttack`, turn on `StartActive`, and set
`RehitInterval` to something like `0.6`.

### Dash attack

```csharp
Combo.PlayAttack(DashAttack); // an exported CombatAttack, outside the combo
```

### Dodge

```csharp
Hurtbox.Invulnerable = true; // attackers get HitBlocked instead of HitLanded
```

### Projectile

Give the bullet a `CombatHitbox` with `StartActive` and `DefaultAttack`. Set
`Attacker` to whoever fired it and copy their `Team`. Free it on `HitLanded`.

### Sparks and sounds

```csharp
Hitbox.HitLanded += hit => SpawnSpark(hit.Position);
Combo.AttackStarted += attack => PlaySwingSound();
```

## Reference

### CombatAttack (Resource)

| Setting | Default | Meaning |
|---|---|---|
| `Animation` | | Animation to play. Not needed when used only by a hitbox |
| `ActiveStart`, `ActiveEnd` | 0, 0 | Frames that deal damage, inclusive. An end below the start never hits |
| `ChainFrom` | -1 | First frame where a buffered press may start the next attack. -1 waits for the animation to end |
| `Damage` | 1 | 0 still lands and knocks back. Negative counts as 0 |
| `Knockback` | (0, 0) | Speed given to the target. Negative Y is up |
| `KnockbackMode` | SideView | `SideView`: X points away from the attacker, Y as written. `Radial`: directly away |
| `Hitstun` | 0 | Seconds the target is stunned. Needs `CombatKnockback` |
| `Hitstop` | 0 | Seconds the whole game slows down on a landed hit |

### CombatComboController

| | |
|---|---|
| `Attacks` | The combo, in order |
| `Hitbox`, `Sprite` or `Player` | What to drive. `Sprite` wins if both are set |
| `PlayerFps` (12) | Turns AnimationPlayer time into frame numbers |
| `BufferTime` (0.25) | How long an early press is remembered |
| `ComboResetTime` (0.15) | How long after an attack ends the combo can continue |
| `LoopCombo` (off) | Lets the last attack chain into the first |
| `RequestAttack()` | Call on button press |
| `PlayAttack(attack)` | One-off attack. Ends the combo. Returns false if it cannot play |
| `Cancel()` | Stops the attack and the combo. Leaves the animation to you |
| `IsAttacking`, `CurrentAttack`, `ComboIndex` | `ComboIndex` is -1 outside a combo |
| Signals | `AttackStarted(attack)`, `AttackFinished(attack, interrupted)`, `ComboEnded` |

### CombatHitbox (Area2D)

| | |
|---|---|
| `Team` (0) | The same non-zero team cannot hurt itself. 0 hits and is hit by everyone |
| `Attacker` | Never hit by this box; knockback points away from it. When empty: the nearest parent that is a physics body or has a `CombatHealth`, otherwise the box itself |
| `DefaultAttack`, `StartActive`, `RehitInterval` | For spikes and contact damage. An interval of 0 hits each target once per activation |
| `Activate(attack)`, `Deactivate()`, `IsActive` | For use without a combo controller |
| Signals | `HitLanded(hit)`, `HitBlocked(hit)` |

A target with several hurtboxes is hit once per activation. If several are
touched at once, a vulnerable one wins, then the highest `DamageMultiplier`.

### CombatHurtbox (Area2D)

| | |
|---|---|
| `Health` | Found automatically when empty. Optional |
| `Team`, `Invulnerable` | |
| `DamageMultiplier` (1) | For weak spots and armour |
| `ReceiveHit(hit)` | Returns `Landed`, `Blocked` or `Ignored` |
| Signal | `Hurt(hit)` |

### CombatHealth

| | |
|---|---|
| `MaxHealth` (5), `InvulnerabilityTime` (0) | |
| `ApplyHit(hit)`, `Heal(amount)`, `Revive(amount)` | `Revive()` restores full health |
| `Current`, `IsDead`, `IsInvulnerable` | |
| Signals | `HealthChanged(current, max)`, `Damaged(hit)`, `Died(hit)` |

It never frees its owner. Decide what death means in `Died`. To remove the target
there, use `QueueFree()`, not `Free()`, because the hit is still being processed.

### CombatKnockback

`Body` (defaults to the parent), `Hurtbox` (defaults to all under `Body`),
`ComboController` (its attack is cancelled by hits with `Hitstun`),
`Resistance` (0 to 1, reduces knockback and stun), `IsStunned`,
`StunStarted(seconds)`, `StunEnded`.

### CombatFlash

`Target` (defaults to the parent), `Hurtbox`, `Color`, `Duration`, `Flash()`.

### CombatHitstop (static)

Slows `Engine.TimeScale`, so it affects the whole game. Set
`CombatHitstop.Enabled = false` to turn it off everywhere, for example from an
accessibility option. `CombatHitstop.Scale` (0.05) is the game speed during it.

### CombatHit

What every hit signal carries: `Attack`, `Damage`, `Attacker`, `Target`,
`Position`, `Knockback`, `Team`.

## Troubleshooting

**Nothing gets hit.** Turn on **Debug > Visible Collision Shapes** and check that
the shapes overlap during the active frames. Check that the hitbox's collision
mask includes the hurtbox's layer, that `Monitoring` and `Monitorable` are on, and
that both sides do not share a non-zero `Team`.

**The attack ends at once.** Your script changed or paused the animation. Only
play other animations while `IsAttacking` is false.

**Warning that an attack animation loops.** Turn looping off for it.

**Knockback does nothing.** See the knockback recipe: your movement code is
probably overwriting `Velocity`.

**A larger game.** Everything works on the default collision layers, but a
dedicated layer for hurtboxes avoids needless overlap checks.

## License

Code and sounds: MIT, see [LICENSE](LICENSE). Demo art: CC0, by Luiz Melo and
Ansimuz, see [CREDITS](csharp/demo/assets/CREDITS.md).
