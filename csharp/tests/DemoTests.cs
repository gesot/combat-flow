#nullable enable
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

// Plays the demo with simulated input. Set COMBAT_FLOW_SHOTS to a folder and run
// with a window to also save screenshots.
public static class DemoTests
{
    private static async Task Shot(TestContext t, string name)
    {
        string folder = OS.GetEnvironment("COMBAT_FLOW_SHOTS");
        if (folder == "" || DisplayServer.GetName() == "headless")
            return;
        await t.Tree.ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
        t.World.GetViewport().GetTexture().GetImage().SavePng($"{folder}/{name}.png");
    }

    private static async Task Press(TestContext t, string action, int ticks)
    {
        Input.ParseInputEvent(new InputEventAction { Action = action, Pressed = true });
        await t.Physics(ticks);
        Input.ParseInputEvent(new InputEventAction { Action = action, Pressed = false });
        await t.Physics(1);
    }

    public static async Task PlayerComboHitsDummyAndEnemyFightsBack(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        var dummy = arena.GetNode<CombatHealth>("Dummy/Health");
        var player = arena.GetNode<CharacterBody2D>("Player");
        var playerHealth = arena.GetNode<CombatHealth>("Player/Health");
        var enemy = arena.GetNode<CharacterBody2D>("Enemy");
        await t.Physics(10);
        t.Check(player.IsOnFloor(), "player stands on the ground");
        await Shot(t, "1_start");

        await Press(t, "move_right", 18);
        int heavy = 0;
        arena.GetNode<CombatHitbox>("Player/Hitbox").HitLanded += hit =>
        {
            if (hit.Damage == 3)
                heavy++;
        };
        for (int i = 0; i < 40 && heavy == 0; i++)
        {
            await Press(t, "attack", 1);
            await t.Physics(2);
            if (i == 2)
                await Shot(t, "2_combo");
        }
        await Shot(t, "3_heavy");
        t.Equal(1, heavy, "heavy hits");
        t.Equal(15, dummy.Current, "dummy hp after 1 + 1 + 3");
        t.Check(CombatHitstop.IsActive, "hitstop");

        for (int i = 0; i < 600 && playerHealth.Current == playerHealth.MaxHealth; i++)
            await t.Physics(1);
        await Shot(t, "4_hurt");
        t.Check(playerHealth.Current < playerHealth.MaxHealth, "enemy lands a hit");

        await t.Physics(40);
        var enemyHealth = arena.GetNode<CombatHealth>("Enemy/Health");
        enemy.Position = new Vector2(900, 440);
        await t.Physics(20);
        t.Check(enemyHealth.Current < enemyHealth.MaxHealth, "spikes hurt the enemy");
        await Shot(t, "5_spikes");
    }

    public static async Task DeathAndRespawn(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        await t.Physics(3);
        foreach (string name in new[] { "Player", "Enemy", "Dummy", "Crate1" })
        {
            var health = arena.GetNode<CombatHealth>($"{name}/Health");
            var hurtbox = arena.GetNode<CombatHurtbox>($"{name}/Hurtbox");
            hurtbox.ReceiveHit(new CombatHit { Attack = new CombatAttack(), Damage = 99, Knockback = new Vector2(100, -100) });
            t.Check(health.IsDead, $"{name} died");
        }
        await t.Physics(8);
        await Shot(t, "6_deaths");
        await t.Physics(300);
        foreach (string name in new[] { "Player", "Enemy", "Dummy", "Crate1" })
            t.Check(!arena.GetNode<CombatHealth>($"{name}/Health").IsDead, $"{name} came back");
    }

    private static CombatHit Hit(int damage, float stun = 0f) =>
        new() { Attack = new CombatAttack { Hitstun = stun }, Damage = damage };

    // How often an animation jumped back to an earlier frame.
    private static async Task<int> CountRestarts(TestContext t, AnimatedSprite2D sprite, string animation, int ticks)
    {
        int last = -1, restarts = 0;
        for (int i = 0; i < ticks; i++)
        {
            await t.Physics(1);
            int frame = sprite.Animation == animation ? sprite.Frame : -1;
            if (frame >= 0 && frame < last)
                restarts++;
            last = frame;
        }
        return restarts;
    }

    public static async Task DeathAndHurtAnimationsPlayOnce(TestContext t)
    {
        foreach (string name in new[] { "Player", "Enemy" })
        {
            var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
            var hurtbox = arena.GetNode<CombatHurtbox>($"{name}/Hurtbox");
            var sprite = arena.GetNode<AnimatedSprite2D>($"{name}/Sprite");
            await t.Physics(5);
            hurtbox.ReceiveHit(Hit(1, stun: 0.6f));
            t.Equal(0, await CountRestarts(t, sprite, "hurt", 33), $"{name} hurt restarts");
            t.Equal("hurt", sprite.Animation.ToString(), $"{name} is still stunned");
            t.Check(!sprite.IsPlaying(), $"{name} holds the last hurt frame");

            arena.GetNode<CombatHealth>($"{name}/Health").Revive(); // clears invulnerability
            hurtbox.ReceiveHit(Hit(1, stun: 0.6f));
            t.Check(sprite.IsPlaying() && sprite.Frame == 0, $"{name} flinches again when hit during a stun");

            arena.GetNode<CombatHealth>($"{name}/Health").Revive();
            hurtbox.ReceiveHit(Hit(99));
            t.Equal(0, await CountRestarts(t, sprite, "death", 85), $"{name} death restarts");
            t.Equal("death", sprite.Animation.ToString(), $"{name} stays down");
            arena.QueueFree();
            await t.Physics(2);
        }
    }

    public static async Task EnemyLeavesDeadPlayerAlone(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        var player = arena.GetNode<CharacterBody2D>("Player");
        var health = arena.GetNode<CombatHealth>("Player/Health");
        int swings = 0;
        arena.GetNode<CombatComboController>("Enemy/Combo").AttackStarted += _ => swings++;
        await t.Physics(3);
        player.Position = new Vector2(690, 449);
        arena.GetNode<CombatHurtbox>("Player/Hurtbox").ReceiveHit(Hit(99));
        await t.Physics(80);
        t.Check(health.IsDead, "player is still dead");
        t.Equal(0, swings, "swings at a dead player");

        health.Revive();
        for (int i = 0; i < 120 && swings == 0; i++)
            await t.Physics(1);
        t.Check(swings > 0, "attacks again after the player is back");
    }

    public static async Task ClickAndKeysAttack(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        var combo = arena.GetNode<CombatComboController>("Player/Combo");
        await t.Physics(3);
        foreach (InputEvent press in new InputEvent[]
        {
            new InputEventMouseButton { ButtonIndex = MouseButton.Left, Pressed = true, Position = new Vector2(480, 300), GlobalPosition = new Vector2(480, 300) },
            new InputEventKey { PhysicalKeycode = Key.Z, Pressed = true },
            new InputEventKey { PhysicalKeycode = Key.J, Pressed = true },
            new InputEventKey { PhysicalKeycode = Key.X, Pressed = true },
        })
        {
            combo.Cancel();
            t.Tree.Root.PushInput(press);
            t.Check(combo.IsAttacking, $"attacks with {press.AsText()}");
            await t.Physics(1);
        }
        combo.Cancel();
        Vector2 toggle = arena.GetNode<CheckButton>("%Hitstop").GetGlobalRect().GetCenter();
        t.Tree.Root.PushInput(new InputEventMouseButton { ButtonIndex = MouseButton.Left, Pressed = true, Position = toggle, GlobalPosition = toggle }, true);
        t.Check(!combo.IsAttacking, "clicking a switch does not attack");
        t.Tree.Root.PushInput(new InputEventMouseButton { ButtonIndex = MouseButton.Left, Position = toggle, GlobalPosition = toggle }, true);
        t.Check(!arena.GetNode<CheckButton>("%Hitstop").ButtonPressed, "the switch was clicked");
        await t.Physics(1);
    }

    // The blade is drawn up to 124 px away, so a target it touches must be hit.
    public static async Task LightHitsReachPastTheBlade(TestContext t)
    {
        foreach (int side in new[] { 1, -1 })
        {
            var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
            arena.GetNode("Enemy").Free();
            arena.GetNode("Dummy").Free();
            var player = arena.GetNode<CharacterBody2D>("Player");
            var combo = arena.GetNode<CombatComboController>("Player/Combo");
            player.Position = new Vector2(480, 449);
            await t.Physics(3);
            await Press(t, side > 0 ? "move_right" : "move_left", 3);
            await t.Physics(15);

            int hits = 0;
            foreach (int at in new[] { side, -side })
            {
                var target = new CombatHurtbox { CollisionLayer = 4, CollisionMask = 0 };
                target.AddChild(new CollisionShape2D { Shape = new RectangleShape2D { Size = new Vector2(20, 60) } });
                target.Position = player.Position + new Vector2(at * 140, -40); // near edge 130 px away
                target.Hurt += _ => hits += at == side ? 1 : 100;
                arena.AddChild(target);
            }
            await t.Physics(3);
            combo.RequestAttack();
            await t.Physics(20);
            t.Equal(1, hits, $"hits, facing {side}");
            arena.QueueFree();
            await t.Physics(2);
        }
    }

    // Knocked into the spikes with the player far away: take a hit or two, then get out.
    public static async Task EnemyEscapesSpikes(TestContext t)
    {
        foreach (float x in new[] { 870f, 900f, 940f })
        {
            var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
            var enemy = arena.GetNode<CharacterBody2D>("Enemy");
            var health = arena.GetNode<CombatHealth>("Enemy/Health");
            int hits = 0, deaths = 0;
            health.Damaged += _ => hits++;
            health.Died += _ => deaths++;
            await t.Physics(3);
            enemy.Position = new Vector2(x, 449);
            await t.Physics(600);
            t.Check(hits is 1 or 2 && deaths == 0, $"from {x}: {hits} hits, {deaths} deaths, now at {enemy.Position.X:0}");
            arena.QueueFree();
            await t.Physics(2);
        }
    }

    public static async Task EnemyCanBeCalmed(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        var player = arena.GetNode<CharacterBody2D>("Player");
        var health = arena.GetNode<CombatHealth>("Player/Health");
        var combo = arena.GetNode<CombatComboController>("Enemy/Combo");
        player.Position = new Vector2(710, 449);
        for (int i = 0; i < 60 && !combo.IsAttacking; i++)
            await t.Physics(1);
        t.Check(combo.IsAttacking, "attacks by default");

        t.Tree.Root.PushInput(new InputEventKey { PhysicalKeycode = Key.Key4, Pressed = true });
        t.Check(!combo.IsAttacking, "stops mid-swing");
        await Shot(t, "7_calm");
        await t.Physics(300);
        t.Equal(health.MaxHealth, health.Current, "player hp");
        var enemy = arena.GetNode<CombatHurtbox>("Enemy/Hurtbox");
        t.Equal(CombatHitResult.Landed, enemy.ReceiveHit(new CombatHit { Attack = new CombatAttack(), Damage = 1 }), "can still be hit");

        t.Tree.Root.PushInput(new InputEventKey { PhysicalKeycode = Key.Key4, Pressed = true });
        for (int i = 0; i < 120 && !combo.IsAttacking; i++)
            await t.Physics(1);
        t.Check(combo.IsAttacking, "attacks again");
    }

    public static async Task PlayerCanReachCrates(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        var player = arena.GetNode<CharacterBody2D>("Player");
        player.Position = new Vector2(212, 445);
        await t.Physics(5);
        Input.ActionPress("jump");
        await t.Physics(10);
        Input.ActionPress("move_left");
        await t.Physics(50);
        Input.ActionRelease("jump");
        Input.ActionRelease("move_left");
        t.Check(player.IsOnFloor() && player.Position.Y < 340f, $"on the platform, at {player.Position}");
    }

    public static async Task Toggles(TestContext t)
    {
        var arena = t.Add(GD.Load<PackedScene>("res://demo/arena.tscn").Instantiate());
        await t.Physics(2);
        arena.GetNode<CheckButton>("%Hitstop").ButtonPressed = false;
        arena.GetNode<CheckButton>("%Knockback").ButtonPressed = false;
        arena.GetNode<CheckButton>("%Buffer").ButtonPressed = false;
        t.Check(!CombatHitstop.Enabled, "hitstop");
        t.Equal(1f, arena.GetNode<CombatKnockback>("Enemy/Knockback").Resistance, "knockback");
        t.Equal(0f, arena.GetNode<CombatComboController>("Player/Combo").BufferTime, "buffer");
        arena.QueueFree();
        await t.Physics(2);
        t.Check(CombatHitstop.Enabled, "restored on exit");
    }
}
