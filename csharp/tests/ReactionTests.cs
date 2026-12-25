#nullable enable
#pragma warning disable CS0618 // SetAnimationLoop also exists in older Godot versions
using System.Reflection;
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

public static class ReactionTests
{
    private static readonly CombatAttack Push = new() { Knockback = new Vector2(100, -50), Hitstun = 0.1f };

    private static CombatHit Hit(CombatAttack attack) =>
        new() { Attack = attack, Damage = 1, Knockback = attack.Knockback };

    public static async Task KnockbackAndStun(TestContext t)
    {
        var target = t.Target();
        var knock = t.Add(new CombatKnockback(), target.Body);
        int started = 0, ended = 0;
        knock.StunStarted += _ => started++;
        knock.StunEnded += () => ended++;
        target.Hurtbox.ReceiveHit(Hit(Push));
        t.Equal(new Vector2(100, -50), target.Body.Velocity, "velocity");
        t.Check(knock.IsStunned, "stunned");
        await t.Physics(9);
        t.Check(!knock.IsStunned, "recovered");
        t.Equal(1, started, "StunStarted count");
        t.Equal(1, ended, "StunEnded count");
    }

    // Godot only logs an exception thrown in a signal handler, so also call the handler directly.
    public static Task HitWithoutAttack(TestContext t)
    {
        var target = t.Target();
        var knock = t.Add(new CombatKnockback(), target.Body);
        var hit = new CombatHit { Damage = 1, Knockback = new Vector2(100, -50) };
        t.Equal(CombatHitResult.Landed, target.Hurtbox.ReceiveHit(hit), "result");
        t.Equal(new Vector2(100, -50), target.Body.Velocity, "velocity");
        t.Check(!knock.IsStunned, "no stun");
        typeof(CombatKnockback).GetMethod("OnHurt", BindingFlags.Instance | BindingFlags.NonPublic)!.Invoke(knock, new object[] { hit });
        return Task.CompletedTask;
    }

    public static Task Resistance(TestContext t)
    {
        var target = t.Target();
        var knock = t.Add(new CombatKnockback { Resistance = 0.5f }, target.Body);
        target.Hurtbox.ReceiveHit(Hit(Push));
        t.Equal(new Vector2(50, -25), target.Body.Velocity, "half");
        var boss = t.Target();
        knock = t.Add(new CombatKnockback { Resistance = 1f }, boss.Body);
        boss.Hurtbox.ReceiveHit(Hit(Push));
        t.Equal(Vector2.Zero, boss.Body.Velocity, "none");
        t.Check(!knock.IsStunned, "no stun");
        return Task.CompletedTask;
    }

    public static async Task StunCancelsAttack(TestContext t)
    {
        var target = t.Target();
        var frames = new SpriteFrames();
        frames.AddFrame("default", new PlaceholderTexture2D());
        frames.SetAnimationLoop("default", false);
        frames.SetAnimationSpeed("default", 1);
        var combo = new CombatComboController
        {
            Sprite = t.Add(new AnimatedSprite2D { SpriteFrames = frames }, target.Body),
            Hitbox = t.Hitbox(target.Body),
        };
        combo.Attacks.Add(new CombatAttack { Animation = "default" });
        t.Add(combo, target.Body);
        t.Add(new CombatKnockback { ComboController = combo }, target.Body);
        combo.RequestAttack();
        target.Hurtbox.ReceiveHit(Hit(new CombatAttack()));
        t.Check(combo.IsAttacking, "a hit without stun does not cancel");
        target.Hurtbox.ReceiveHit(Hit(Push));
        t.Check(!combo.IsAttacking, "stun cancels");
        await t.Frames(1);
    }

    // Top-down: no gravity, pushed straight away from the attacker.
    public static async Task RadialKnockback(TestContext t)
    {
        var attacker = t.Add(new CharacterBody2D());
        CombatHitbox box = t.Hitbox(attacker);
        var target = t.Target(new Vector2(0, -10));
        t.Add(new CombatKnockback(), target.Body);
        box.Activate(new CombatAttack { Knockback = new Vector2(80, 0), KnockbackMode = CombatKnockbackMode.Radial });
        await t.Physics(4);
        t.Check(target.Body.Velocity.IsEqualApprox(new Vector2(0, -80)), $"velocity {target.Body.Velocity}");
    }

    public static async Task HitstopOverlapRestoresOnce(TestContext t)
    {
        Engine.TimeScale = 0.8;
        CombatHitstop.Request(0.1);
        t.Equal(CombatHitstop.Scale, Engine.TimeScale, "slowed");
        await t.Frames(3);
        CombatHitstop.Request(0.2);
        CombatHitstop.Request(0.01);
        await t.Frames(8);
        t.Check(CombatHitstop.IsActive, "extended to the latest end");
        await t.Frames(7);
        t.Check(!CombatHitstop.IsActive, "ended");
        t.Equal(0.8, Engine.TimeScale, "original speed");
    }

    public static async Task HitstopWhilePausedAndDisabled(TestContext t)
    {
        CombatHitstop.Request(0.05);
        t.Tree.Paused = true;
        await t.Frames(8);
        t.Equal(1.0, Engine.TimeScale, "restored while paused");
        CombatHitstop.Request(0.5);
        CombatHitstop.Enabled = false;
        t.Equal(1.0, Engine.TimeScale, "disabling restores");
        CombatHitstop.Request(0.5);
        t.Equal(1.0, Engine.TimeScale, "disabled");
    }

    public static async Task HitstopKeepsGameSpeedChange(TestContext t)
    {
        CombatHitstop.Request(0.05);
        Engine.TimeScale = 0.5; // the game starts slow motion
        await t.Frames(8);
        t.Equal(0.5, Engine.TimeScale, "game's choice kept");
    }

    public static async Task LandedHitTriggersHitstop(TestContext t)
    {
        CombatHitbox box = t.Hitbox(t.Add(new CharacterBody2D()));
        var target = t.Target();
        var attack = new CombatAttack { Hitstop = 0.1f };
        target.Hurtbox.Invulnerable = true;
        box.Activate(attack);
        await t.Physics(4);
        t.Check(!CombatHitstop.IsActive, "blocked hit does not");
        target.Hurtbox.Invulnerable = false;
        box.Activate(attack);
        await t.Physics(3);
        t.Check(CombatHitstop.IsActive, "landed hit does");
    }

    public static async Task FlashOverlapRestoresOriginal(TestContext t)
    {
        var target = t.Target();
        target.Body.Modulate = Colors.Blue;
        var flash = t.Add(new CombatFlash(), target.Body);
        target.Hurtbox.ReceiveHit(Hit(Push));
        t.Equal(flash.Color, target.Body.Modulate, "tinted");
        await t.Frames(4);
        target.Hurtbox.ReceiveHit(Hit(Push));
        await t.Frames(4);
        t.Equal(flash.Color, target.Body.Modulate, "still tinted");
        await t.Frames(5);
        t.Equal(Colors.Blue, target.Body.Modulate, "original");
    }

    public static async Task FreedListenersDoNotBreakHits(TestContext t)
    {
        var target = t.Target();
        int Connections() => target.Hurtbox.GetSignalConnectionList(CombatHurtbox.SignalName.Hurt).Count;
        int before = Connections();
        t.Add(new CombatFlash(), target.Body).QueueFree();
        t.Add(new CombatKnockback(), target.Body).QueueFree();
        t.Equal(before + 2, Connections(), "connected");
        await t.Frames(2);
        t.Equal(before, Connections(), "connections left");
        t.Equal(CombatHitResult.Landed, target.Hurtbox.ReceiveHit(Hit(Push)), "result");
    }
}
