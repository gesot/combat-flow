#nullable disable
using Godot;

namespace CombatFlow;

/// <summary>The area that can be hit. Works without a CombatHealth, for targets that only react.</summary>
[GlobalClass]
public partial class CombatHurtbox : Area2D
{
    /// <summary>A hit landed here. Fires after health is updated.</summary>
    [Signal] public delegate void HurtEventHandler(CombatHit hit);

    /// <summary>Optional. Found automatically when left empty.</summary>
    [Export] public CombatHealth Health { get; set; }

    /// <summary>The same non-zero team cannot hurt itself. 0 hits and is hit by everyone.</summary>
    [Export] public int Team { get; set; }

    /// <summary>Blocks every hit while on. Useful for dodges.</summary>
    [Export] public bool Invulnerable { get; set; }

    [Export(PropertyHint.Range, "0,5,0.05,or_greater")] public float DamageMultiplier { get; set; } = 1f;

    /// <summary>The thing being hit: the health node's parent, or this hurtbox's parent.</summary>
    public Node Entity
    {
        get
        {
            CombatHealth health = ResolveHealth();
            return (health != null ? health.GetParent() : GetParent()) ?? this;
        }
    }

    public override void _Ready() => ResolveHealth();

    /// <summary>Delivers a hit. Hitboxes call this; you can too, for example from a raycast.</summary>
    public CombatHitResult ReceiveHit(CombatHit hit)
    {
        CombatHealth health = ResolveHealth();
        if ((Team != 0 && Team == hit.Team) || (health != null && health.IsDead))
            return CombatHitResult.Ignored;
        if (Invulnerable)
            return CombatHitResult.Blocked;

        hit.Target = this;
        hit.Damage = Mathf.Max(0, Mathf.RoundToInt(hit.Damage * DamageMultiplier));

        CombatHitResult result = health != null ? health.ApplyHit(hit) : CombatHitResult.Landed;
        if (result == CombatHitResult.Landed)
            EmitSignal(SignalName.Hurt, hit);
        return result;
    }

    internal CombatHealth ResolveHealth()
    {
        if (IsInstanceValid(Health))
            return Health;

        // Look beside this node, then further up, so a hurtbox nested under a
        // flipped visual still finds it. Never look outside the character.
        Health = null;
        for (Node node = GetParent(); node != null; node = node.GetParent())
        {
            Health = CombatUtil.FindChild<CombatHealth>(node);
            if (Health != null || node is PhysicsBody2D || node == Owner)
                break;
        }
        return Health;
    }
}
