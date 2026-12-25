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
        Input.ActionPress(action);
        await t.Physics(ticks);
        Input.ActionRelease(action);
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
