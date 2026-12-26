#nullable disable
using Godot;

namespace CombatFlow;

public enum CombatKnockbackMode
{
    /// <summary>X pushes away from the attacker, Y is used as written.</summary>
    SideView,

    /// <summary>Pushes directly away from the attacker, using the vector's length.</summary>
    Radial,
}

/// <summary>One attack, edited in the inspector.</summary>
[GlobalClass]
public partial class CombatAttack : Resource
{
    /// <summary>Animation to play. Not needed for attacks used only by a hitbox, such as spikes.</summary>
    [Export] public StringName Animation { get; set; } = "";

    [ExportGroup("Timing (frames)")]

    /// <summary>First frame that deals damage.</summary>
    [Export] public int ActiveStart { get; set; }

    /// <summary>Last frame that deals damage.</summary>
    [Export] public int ActiveEnd { get; set; }

    /// <summary>First frame where a buffered press may start the next attack. -1 waits for the animation to end.</summary>
    [Export] public int ChainFrom { get; set; } = -1;

    [ExportGroup("Hit")]

    /// <summary>
    /// Optional. Name of the collision shape under the hitbox that this attack uses, for
    /// attacks that reach further than others. When empty, the shapes are used as set in the scene.
    /// </summary>
    [Export] public StringName HitboxShape { get; set; } = "";

    [Export] public int Damage { get; set; } = 1;
    [Export] public Vector2 Knockback { get; set; }
    [Export] public CombatKnockbackMode KnockbackMode { get; set; } = CombatKnockbackMode.SideView;

    /// <summary>Seconds the target is stunned. Needs a CombatKnockback node on the target.</summary>
    [Export(PropertyHint.Range, "0,2,0.01,or_greater,suffix:s")] public float Hitstun { get; set; }

    /// <summary>Seconds the whole game slows down when this attack lands.</summary>
    [Export(PropertyHint.Range, "0,0.5,0.01,or_greater,suffix:s")] public float Hitstop { get; set; }
}
