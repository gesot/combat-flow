#nullable disable
using Godot;

namespace CombatFlow;

public enum CombatHitResult
{
    /// <summary>The hit connected.</summary>
    Landed,

    /// <summary>The target was invulnerable.</summary>
    Blocked,

    /// <summary>The target was dead or on the same team.</summary>
    Ignored,
}

/// <summary>What one hit carries. Passed to every hit signal.</summary>
public partial class CombatHit : RefCounted
{
    /// <summary>May be null for a hit you made yourself. Such a hit does not stun.</summary>
    public CombatAttack Attack { get; set; }

    /// <summary>Final damage, after the hurtbox's multiplier.</summary>
    public int Damage { get; set; }

    /// <summary>Who dealt the hit. May have been freed if you keep the hit around.</summary>
    public Node Attacker { get; set; }

    public CombatHurtbox Target { get; set; }

    /// <summary>Roughly where the hit connected, for sparks and sounds.</summary>
    public Vector2 Position { get; set; }

    /// <summary>Velocity to give the target, already pointing the right way.</summary>
    public Vector2 Knockback { get; set; }

    public int Team { get; set; }

    /// <summary>Turns an attack's knockback into a world-space velocity.</summary>
    /// <param name="fallbackDirection">Used when attacker and target are at the same spot.</param>
    public static Vector2 ResolveKnockback(CombatAttack attack, Vector2 from, Vector2 to, Vector2 fallbackDirection)
    {
        const float tooClose = 0.01f;
        Vector2 away = to - from;

        if (attack.KnockbackMode == CombatKnockbackMode.Radial)
        {
            if (away.Length() < tooClose)
                away = fallbackDirection;
            if (away.Length() < tooClose)
                away = Vector2.Right;
            return away.Normalized() * attack.Knockback.Length();
        }

        float x = Mathf.Abs(away.X) >= tooClose ? away.X : fallbackDirection.X;
        return new Vector2(x < 0f ? -attack.Knockback.X : attack.Knockback.X, attack.Knockback.Y);
    }
}
