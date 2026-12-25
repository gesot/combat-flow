#nullable enable
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

public static class HealthTests
{
    private static CombatHit Hit(int damage) => new() { Attack = new CombatAttack(), Damage = damage };

    private static CombatHealth Make(TestContext t, int hp = 5, float invulnerability = 0f) =>
        t.Add(new CombatHealth { MaxHealth = hp, InvulnerabilityTime = invulnerability });

    public static Task DamageUpdatesAndSignals(TestContext t)
    {
        CombatHealth h = Make(t);
        int changed = -1, damaged = 0;
        h.HealthChanged += (current, _) => changed = current;
        h.Damaged += _ => damaged++;
        t.Equal(CombatHitResult.Landed, h.ApplyHit(Hit(2)), "result");
        t.Equal(3, h.Current, "hp");
        t.Equal(3, changed, "signal hp");
        t.Equal(1, damaged, "Damaged count");
        return Task.CompletedTask;
    }

    public static Task DiesOnceAndClamps(TestContext t)
    {
        CombatHealth h = Make(t);
        int died = 0;
        h.Died += _ => died++;
        h.ApplyHit(Hit(99));
        t.Equal(CombatHitResult.Ignored, h.ApplyHit(Hit(1)), "hit while dead");
        t.Equal(0, h.Current, "hp");
        t.Equal(1, died, "Died count");
        t.Check(GodotObject.IsInstanceValid(h) && !h.IsQueuedForDeletion(), "not freed");
        return Task.CompletedTask;
    }

    public static Task NegativeAndZeroDamage(TestContext t)
    {
        CombatHealth h = Make(t, invulnerability: 1f);
        h.ApplyHit(Hit(1));
        h.Revive(3);
        int changed = 0;
        h.HealthChanged += (_, _) => changed++;
        t.Equal(CombatHitResult.Landed, h.ApplyHit(Hit(-4)), "negative lands");
        t.Equal(CombatHitResult.Landed, h.ApplyHit(Hit(0)), "zero lands");
        t.Equal(3, h.Current, "hp");
        t.Equal(0, changed, "HealthChanged count");
        t.Check(!h.IsInvulnerable, "no invulnerability");
        return Task.CompletedTask;
    }

    public static async Task InvulnerabilityBlocksThenExpires(TestContext t)
    {
        CombatHealth h = Make(t, invulnerability: 0.1f);
        h.ApplyHit(Hit(1));
        t.Equal(CombatHitResult.Blocked, h.ApplyHit(Hit(1)), "during");
        await t.Physics(9);
        t.Equal(CombatHitResult.Landed, h.ApplyHit(Hit(1)), "after");
        t.Equal(3, h.Current, "hp");
    }

    public static Task HealAndRevive(TestContext t)
    {
        CombatHealth h = Make(t);
        h.ApplyHit(Hit(3));
        h.Heal(-5);
        t.Equal(2, h.Current, "negative heal");
        h.Heal(int.MaxValue);
        t.Equal(5, h.Current, "clamped heal");
        h.ApplyHit(Hit(5));
        h.Heal(2);
        t.Equal(0, h.Current, "heal while dead");
        h.Revive(2);
        t.Equal(2, h.Current, "revive amount");
        t.Check(!h.IsDead, "alive");
        h.ApplyHit(Hit(2));
        t.Check(h.IsDead, "can die again");
        h.Revive();
        t.Equal(5, h.Current, "full revive");
        return Task.CompletedTask;
    }

    public static Task LoweringMaxClampsCurrent(TestContext t)
    {
        CombatHealth h = Make(t);
        h.MaxHealth = 3;
        t.Equal(3, h.Current, "lowered");
        h.MaxHealth = 8;
        t.Equal(3, h.Current, "raising does not heal");
        h.MaxHealth = -1;
        t.Equal(1, h.MaxHealth, "minimum");
        return Task.CompletedTask;
    }

    public static Task KnockbackModes(TestContext t)
    {
        var side = new CombatAttack { Knockback = new Vector2(30, -40) };
        var radial = new CombatAttack { Knockback = new Vector2(30, -40), KnockbackMode = CombatKnockbackMode.Radial };
        Vector2 zero = Vector2.Zero;
        t.Equal(new Vector2(30, -40), CombatHit.ResolveKnockback(side, zero, new Vector2(5, 90), zero), "side right");
        t.Equal(new Vector2(-30, -40), CombatHit.ResolveKnockback(side, zero, new Vector2(-5, 90), zero), "side left");
        t.Equal(new Vector2(-30, -40), CombatHit.ResolveKnockback(side, zero, zero, Vector2.Left), "side same spot");
        t.Check(CombatHit.ResolveKnockback(radial, zero, new Vector2(0, 7), zero).IsEqualApprox(new Vector2(0, 50)), "radial down");
        t.Check(CombatHit.ResolveKnockback(radial, zero, zero, Vector2.Up).IsEqualApprox(new Vector2(0, -50)), "radial same spot");
        t.Check(CombatHit.ResolveKnockback(radial, zero, zero, zero).IsEqualApprox(new Vector2(50, 0)), "radial no direction");
        return Task.CompletedTask;
    }
}
