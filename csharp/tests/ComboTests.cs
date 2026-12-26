#nullable enable
#pragma warning disable CS0618 // SetAnimationLoop also exists in older Godot versions
using System.Collections.Generic;
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

// Attack animations are 6 frames at 30 fps, so 2 ticks per frame and 12 per attack.
public static class ComboTests
{
    private sealed class Rig
    {
        public CombatComboController Combo = null!;
        public AnimatedSprite2D? Sprite;
        public AnimationPlayer? Player;
        public CombatHitbox Hitbox = null!;
        public CombatHealth Target = null!;
        public readonly List<string> Log = new();
    }

    private static CombatAttack Attack(string name, int start = 2, int end = 3, int chain = 4) =>
        new() { Animation = name, ActiveStart = start, ActiveEnd = end, ChainFrom = chain };

    private static Rig Make(TestContext t, bool player = false, bool looping = false, double fps = 30, params CombatAttack[] attacks)
    {
        if (attacks.Length == 0)
            attacks = new[] { Attack("a"), Attack("b"), Attack("c") };
        var rig = new Rig();
        var body = t.Add(new CharacterBody2D());
        rig.Hitbox = t.Hitbox(body);
        rig.Combo = new CombatComboController { Hitbox = rig.Hitbox, PlayerFps = (float)fps };
        rig.Combo.Attacks.AddRange(attacks);
        if (player)
        {
            var library = new AnimationLibrary();
            foreach (string name in new[] { "a", "b", "c", "idle" })
                library.AddAnimation(name, new Animation
                {
                    Length = 6f / (float)fps,
                    LoopMode = looping ? Animation.LoopModeEnum.Linear : Animation.LoopModeEnum.None,
                });
            rig.Player = t.Add(new AnimationPlayer(), body);
            rig.Player.AddAnimationLibrary("", library);
            rig.Combo.Player = rig.Player;
        }
        else
        {
            var frames = new SpriteFrames();
            foreach (string name in new[] { "a", "b", "c", "idle" })
            {
                frames.AddAnimation(name);
                frames.SetAnimationSpeed(name, fps);
                frames.SetAnimationLoop(name, looping || name == "idle");
                for (int i = 0; i < 6; i++)
                    frames.AddFrame(name, new PlaceholderTexture2D());
            }
            rig.Sprite = t.Add(new AnimatedSprite2D { SpriteFrames = frames }, body);
            rig.Combo.Sprite = rig.Sprite;
        }
        t.Add(rig.Combo, body);
        rig.Target = t.Target(hp: 100).Health;
        rig.Combo.AttackStarted += a => rig.Log.Add($"+{a.Animation}");
        rig.Combo.AttackFinished += (a, interrupted) => rig.Log.Add($"{(interrupted ? "!" : "-")}{a.Animation}");
        rig.Combo.ComboEnded += () => rig.Log.Add("end");
        return rig;
    }

    private static void Expect(TestContext t, Rig rig, string expected) =>
        t.Equal(expected, string.Join(" ", rig.Log), "events");

    private static async Task ThreeHits(TestContext t, bool player)
    {
        Rig rig = Make(t, player);
        await t.Physics(3);
        rig.Combo.RequestAttack();
        t.Check(rig.Combo.IsAttacking && rig.Combo.ComboIndex == 0, "starts immediately");
        for (int i = 0; i < 40; i++)
        {
            if (rig.Combo.ComboIndex is 0 or 1)
                rig.Combo.RequestAttack();
            await t.Frames(1);
        }
        Expect(t, rig, "+a -a +b -b +c -c end");
        t.Equal(97, rig.Target.Current, "three hits");
        t.Check(!rig.Combo.IsAttacking && rig.Combo.ComboIndex == -1, "back to rest");
    }

    public static Task ThreeHitsSprite(TestContext t) => ThreeHits(t, false);
    public static Task ThreeHitsPlayer(TestContext t) => ThreeHits(t, true);

    private static async Task ActiveFrames(TestContext t, bool player)
    {
        Rig rig = Make(t, player);
        await t.Frames(3);
        rig.Combo.RequestAttack();
        int first = -1, last = -1;
        for (int i = 0; i < 20; i++)
        {
            await t.Frames(1);
            if (!rig.Hitbox.IsActive)
                continue;
            if (first < 0)
                first = i;
            last = i;
        }
        t.Check(first is >= 3 and <= 5, $"opens around tick 4, got {first}");
        t.Check(last - first is >= 2 and <= 4, $"open about 4 ticks, got {last - first + 1}");
    }

    public static Task ActiveFramesSprite(TestContext t) => ActiveFrames(t, false);
    public static Task ActiveFramesPlayer(TestContext t) => ActiveFrames(t, true);

    public static async Task ChainWaitsForAnimationEnd(TestContext t)
    {
        Rig rig = Make(t, attacks: new[] { Attack("a", chain: -1), Attack("b") });
        rig.Combo.BufferTime = 1f;
        rig.Combo.RequestAttack();
        rig.Combo.RequestAttack();
        await t.Frames(9);
        Expect(t, rig, "+a");
        await t.Frames(6);
        Expect(t, rig, "+a -a +b");
    }

    public static async Task BufferExpires(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.BufferTime = 0.05f;
        rig.Combo.RequestAttack();
        rig.Combo.RequestAttack();
        await t.Frames(20);
        Expect(t, rig, "+a -a");
    }

    public static async Task ResetCountsFromAttackEnd(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.ComboResetTime = 0.15f; // shorter than the 0.2 s attack
        rig.Combo.RequestAttack();
        await t.Frames(17);
        Expect(t, rig, "+a -a");
        rig.Combo.RequestAttack();
        t.Equal(1, rig.Combo.ComboIndex, "continues");
        await t.Frames(30);
        Expect(t, rig, "+a -a +b -b end");
        rig.Combo.RequestAttack();
        t.Equal(0, rig.Combo.ComboIndex, "starts over");
    }

    public static async Task LoopCombo(TestContext t)
    {
        Rig rig = Make(t, attacks: new[] { Attack("a"), Attack("b") });
        rig.Combo.LoopCombo = true;
        for (int i = 0; i < 22; i++)
        {
            rig.Combo.RequestAttack();
            await t.Frames(1);
        }
        Expect(t, rig, "+a -a +b -b +a");
    }

    public static async Task LastAttackPlaysOutWithoutLoop(TestContext t)
    {
        Rig rig = Make(t, attacks: new[] { Attack("a") });
        rig.Combo.RequestAttack();
        await t.Frames(9);
        rig.Combo.RequestAttack();
        Expect(t, rig, "+a");
        await t.Frames(6);
        Expect(t, rig, "+a -a end +a");
    }

    // The first window is still open when the next attack, open from frame 0, begins.
    public static async Task ChainBetweenOpenWindowsHitsTwice(TestContext t)
    {
        Rig rig = Make(t, attacks: new[] { Attack("a", 0, 5, 2), Attack("a", 0, 5, 2) });
        await t.Physics(3);
        rig.Combo.RequestAttack();
        rig.Combo.RequestAttack();
        await t.Frames(14);
        t.Check(rig.Combo.IsAttacking, "the same animation starts again from its first frame");
        await t.Frames(6);
        t.Equal(98, rig.Target.Current, "hp");
    }

    private static async Task ExternalChange(TestContext t, bool player)
    {
        Rig rig = Make(t, player);
        rig.Combo.RequestAttack();
        await t.Frames(3);
        rig.Sprite?.Play("idle");
        rig.Player?.Play("idle");
        await t.Frames(2);
        Expect(t, rig, "+a !a end");
        rig.Log.Clear();
        rig.Combo.RequestAttack();
        await t.Frames(3);
        rig.Sprite?.Stop();
        rig.Player?.Stop();
        await t.Frames(2);
        Expect(t, rig, "+a !a end");
        t.Check(!rig.Hitbox.IsActive, "box closed");
    }

    public static Task ExternalChangeSprite(TestContext t) => ExternalChange(t, false);
    public static Task ExternalChangePlayer(TestContext t) => ExternalChange(t, true);

    public static async Task FreedSpriteEndsAttack(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.RequestAttack();
        await t.Frames(2);
        rig.Sprite!.Free();
        await t.Frames(2);
        t.Check(!rig.Combo.IsAttacking, "not stuck");
        rig.Combo.RequestAttack();
        t.Check(!rig.Combo.IsAttacking, "refuses");
    }

    private static async Task Looping(TestContext t, bool player)
    {
        Rig rig = Make(t, player, looping: true);
        rig.Combo.RequestAttack();
        await t.Frames(16);
        Expect(t, rig, "+a -a");
        await t.Physics(3);
        t.Equal(99, rig.Target.Current, "one hit");
    }

    public static Task LoopingAnimationSprite(TestContext t) => Looping(t, false);
    public static Task LoopingAnimationPlayer(TestContext t) => Looping(t, true);

    // Very common in user scripts: go back to idle when an animation finishes.
    public static async Task IdleOnAnimationFinished(TestContext t)
    {
        foreach (bool player in new[] { false, true })
        {
            Rig rig = Make(t, player);
            if (player)
                rig.Player!.AnimationFinished += _ => rig.Player.Play("idle");
            else
                rig.Sprite!.AnimationFinished += () => rig.Sprite.Play("idle");
            rig.Combo.RequestAttack();
            await t.Frames(16);
            Expect(t, rig, "+a -a");
        }
    }

    // The whole attack takes less than one frame, like a long hitch.
    private static async Task Hitch(TestContext t, bool player)
    {
        Rig rig = Make(t, player, fps: 1000);
        await t.Physics(3);
        rig.Combo.RequestAttack();
        await t.Physics(6);
        t.Equal(99, rig.Target.Current, "hp");
    }

    public static Task HitchSprite(TestContext t) => Hitch(t, false);
    public static Task HitchPlayer(TestContext t) => Hitch(t, true);

    public static async Task BadSetupDoesNotCrash(TestContext t)
    {
        var empty = t.Add(new CombatComboController());
        empty.RequestAttack();
        t.Check(!empty.PlayAttack(null), "null attack");
        await t.Frames(2);
        t.Check(!empty.IsAttacking, "empty");

        Rig rig = Make(t, attacks: new[] { Attack("missing"), null!, Attack("a", start: 50, end: 60) });
        rig.Combo.RequestAttack();
        t.Check(!rig.Combo.IsAttacking, "missing animation");
        rig.Combo.PlayAttack(rig.Combo.Attacks[2]);
        rig.Combo.Hitbox = null;
        await t.Frames(20);
        t.Check(!rig.Combo.IsAttacking, "finished");
        t.Equal(100, rig.Target.Current, "window after the end never hits");
    }

    public static async Task CancelAndPlayAttack(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.RequestAttack();
        rig.Combo.RequestAttack();
        rig.Combo.Cancel();
        await t.Frames(3);
        Expect(t, rig, "+a !a end");
        rig.Log.Clear();
        rig.Combo.RequestAttack();
        t.Check(rig.Combo.PlayAttack(Attack("c")), "one-off plays");
        t.Equal(-1, rig.Combo.ComboIndex, "outside combo");
        await t.Frames(6);
        rig.Combo.RequestAttack();
        await t.Frames(8);
        Expect(t, rig, "+a !a end +c -c +a");
    }

    public static async Task AttackAgainFromFinishedSignal(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.AttackFinished += (_, _) =>
        {
            if (rig.Log.Count < 3)
                rig.Combo.RequestAttack();
        };
        rig.Combo.RequestAttack();
        await t.Frames(15);
        Expect(t, rig, "+a -a +b");
    }

    private static async Task Press(TestContext t, InputEvent input)
    {
        Input.ParseInputEvent(input);
        await t.Frames(2);
    }

    // Uses the demo project's "attack" action.
    public static async Task InputActionAttacks(TestContext t)
    {
        Rig rig = Make(t);
        await t.Physics(3);
        var press = new InputEventAction { Action = "attack", Pressed = true };
        var release = new InputEventAction { Action = "attack", Pressed = false };

        await Press(t, press);
        t.Check(!rig.Combo.IsAttacking, "nothing happens when InputAction is empty");
        await Press(t, release);

        rig.Combo.InputAction = "attack";
        await Press(t, press);
        t.Check(rig.Combo.IsAttacking, "attacks");
        await Press(t, release);

        rig.Combo.Cancel();
        rig.Combo.InputAction = "no_such_action";
        await Press(t, press);
        t.Check(!rig.Combo.IsAttacking, "an unknown action is ignored");
        await Press(t, release);
    }

    public static async Task InputActionIgnoredWhileStunnedOrDead(TestContext t)
    {
        Rig rig = Make(t);
        rig.Combo.InputAction = "attack";
        Node body = rig.Combo.GetParent();
        var health = t.Add(new CombatHealth { MaxHealth = 2 }, body);
        CombatHurtbox hurtbox = t.Hurtbox(body);
        var knockback = t.Add(new CombatKnockback { ComboController = rig.Combo }, body);
        await t.Physics(3);
        var press = new InputEventAction { Action = "attack", Pressed = true };
        var release = new InputEventAction { Action = "attack", Pressed = false };

        var stun = new CombatAttack { Damage = 1, Hitstun = 0.2f };
        hurtbox.ReceiveHit(new CombatHit { Attack = stun, Damage = 1 });
        t.Check(knockback.IsStunned, "stunned");
        await Press(t, press);
        t.Check(!rig.Combo.IsAttacking, "not while stunned");
        await Press(t, release);

        await t.Physics(20);
        await Press(t, press);
        t.Check(rig.Combo.IsAttacking, "after the stun");
        await Press(t, release);

        rig.Combo.Cancel();
        hurtbox.ReceiveHit(new CombatHit { Attack = new CombatAttack(), Damage = 5 });
        t.Check(health.IsDead, "dead");
        await Press(t, press);
        t.Check(!rig.Combo.IsAttacking, "not while dead");
        await Press(t, release);
    }

    // A half-pressed trigger keeps sending events while it moves.
    public static async Task HeldTriggerIsOnePress(TestContext t)
    {
        const string action = "test_trigger";
        InputMap.AddAction(action, 0.3f);
        InputMap.ActionAddEvent(action, new InputEventJoypadMotion { Axis = JoyAxis.TriggerRight, AxisValue = 1f });
        Rig rig = Make(t);
        rig.Combo.InputAction = action;
        await t.Physics(3);
        await Press(t, new InputEventJoypadMotion { Axis = JoyAxis.TriggerRight, AxisValue = 0.5f });
        t.Check(rig.Combo.IsAttacking, "the first event attacks");
        for (int i = 0; i < 25; i++)
            await Press(t, new InputEventJoypadMotion { Axis = JoyAxis.TriggerRight, AxisValue = 0.5f + i * 0.02f });
        Expect(t, rig, "+a -a end");
        await Press(t, new InputEventJoypadMotion { Axis = JoyAxis.TriggerRight, AxisValue = 0f });
        InputMap.EraseAction(action);
    }
}
