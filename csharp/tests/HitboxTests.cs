#nullable enable
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

public static class HitboxTests
{
    private static readonly CombatAttack One = new() { Damage = 1 };

    // Attacker at the origin whose hitbox covers it.
    private static CombatHitbox Attacker(TestContext t, int team = 0) =>
        t.Hitbox(t.Add(new CharacterBody2D()), team);

    public static async Task HitsTargetAlreadyInsideOnce(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var target = t.Target();
        int landed = 0;
        box.HitLanded += _ => landed++;
        await t.Physics(5);
        t.Equal(10, target.Health.Current, "inactive box");
        box.Activate(One);
        await t.Physics(10);
        t.Equal(9, target.Health.Current, "hp");
        t.Equal(1, landed, "HitLanded count");
        box.Deactivate();
        box.Activate(One);
        await t.Physics(5);
        t.Equal(8, target.Health.Current, "second activation");
    }

    public static async Task TargetEnteringLateIsHit(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var target = t.Target(new Vector2(200, 0));
        box.Activate(One);
        await t.Physics(4);
        t.Equal(10, target.Health.Current, "outside");
        target.Body.Position = Vector2.Zero;
        await t.Physics(4);
        t.Equal(9, target.Health.Current, "entered");
    }

    public static async Task TwoHurtboxesOneHitBestWins(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var target = t.Target();
        t.Hurtbox(target.Body).DamageMultiplier = 3f;
        t.Hurtbox(target.Body).Invulnerable = true;
        box.Activate(One);
        await t.Physics(5);
        t.Equal(7, target.Health.Current, "highest multiplier, once");
    }

    public static async Task TwoHurtboxesWithoutHealthOneHit(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var body = t.Add(new Node2D());
        int hurt = 0;
        t.Hurtbox(body).Hurt += _ => hurt++;
        t.Hurtbox(body).Hurt += _ => hurt++;
        box.Activate(One);
        await t.Physics(5);
        t.Equal(1, hurt, "Hurt count");
    }

    public static async Task ShortAndChainedWindowsAllHit(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var target = t.Target();
        await t.Physics(3);
        box.Activate(One);
        box.Deactivate();
        t.Check(!box.IsActive, "inactive");
        await t.Physics(4);
        t.Equal(9, target.Health.Current, "window shorter than a tick");
        box.Activate(One);
        box.Activate(One);
        box.Deactivate();
        await t.Physics(4);
        t.Equal(7, target.Health.Current, "two windows in one tick");
    }

    public static async Task Teams(TestContext t)
    {
        CombatHitbox box = Attacker(t, team: 1);
        var friend = t.Target(team: 1);
        var enemy = t.Target(team: 2);
        var neutral = t.Target(team: 0);
        box.Activate(One);
        await t.Physics(4);
        t.Equal(10, friend.Health.Current, "friend");
        t.Equal(9, enemy.Health.Current, "enemy");
        t.Equal(9, neutral.Health.Current, "neutral");
    }

    public static async Task NeverHitsSelf(TestContext t)
    {
        var self = t.Target();
        var flip = t.Add(new Node2D(), self.Body);
        CombatHurtbox nested = t.Hurtbox(flip);
        t.Equal(self.Health, nested.Health, "nested hurtbox finds health");
        CombatHitbox box = t.Hitbox(t.Add(new Node2D(), flip));
        box.Activate(One);
        await t.Physics(4);
        t.Equal(10, self.Health.Current, "hp");
    }

    public static async Task BlockedOnce(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var target = t.Target();
        target.Hurtbox.Invulnerable = true;
        int blocked = 0, landed = 0;
        box.HitBlocked += _ => blocked++;
        box.HitLanded += _ => landed++;
        box.Activate(One);
        await t.Physics(6);
        t.Equal(1, blocked, "HitBlocked count");
        t.Equal(0, landed, "HitLanded count");
    }

    public static async Task RehitInterval(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        box.RehitInterval = 0.1f;
        var target = t.Target();
        box.Activate(One);
        await t.Physics(1 + 1 + 6 * 3);
        t.Check(target.Health.Current is 6 or 7, $"about every 6 ticks, hp {target.Health.Current}");
    }

    // Spikes dropped straight into a level: the level must not count as the attacker.
    public static async Task StartActiveDirectlyInLevel(TestContext t)
    {
        var target = t.Target(new Vector2(-8, 0));
        var spikes = new CombatHitbox { StartActive = true, DefaultAttack = new CombatAttack { Knockback = new Vector2(50, 0) } };
        spikes.AddChild(TestContext.Box());
        CombatHit? hit = null;
        spikes.HitLanded += h => hit = h;
        t.Add(spikes);
        spikes.Owner = t.World;
        await t.Physics(4);
        t.Equal(9, target.Health.Current, "hp");
        t.Check(hit != null && hit.Attacker == spikes, "attacker is the spikes");
        t.Check(hit != null && hit.Knockback.X < 0, "pushed away from the spikes");
    }

    // Turning around and attacking in the same tick must not hit behind.
    public static async Task FlippedBoxIgnoresOldSide(TestContext t)
    {
        await FlipAndAttack(t, fromProcess: false);
        await FlipAndAttack(t, fromProcess: true);
    }

    private static async Task FlipAndAttack(TestContext t, bool fromProcess)
    {
        var body = t.Add(new CharacterBody2D());
        CombatHitbox box = t.Hitbox(body);
        box.Position = new Vector2(40, 0);
        var right = t.Target(new Vector2(40, 0));
        var left = t.Target(new Vector2(-40, 0));
        await t.Physics(4);
        if (fromProcess)
            await t.Frames(1);
        box.Position = new Vector2(-40, 0);
        box.Activate(One);
        box.Deactivate();
        await t.Physics(4);
        t.Equal(10, right.Health.Current, "behind");
        t.Equal(9, left.Health.Current, "in front");
        body.Free();
        right.Body.Free();
        left.Body.Free();
    }

    public static async Task FreeingInsideSignalsIsSafe(TestContext t)
    {
        CombatHitbox box = Attacker(t);
        var a = t.Target();
        var b = t.Target();
        // Whichever is hit first removes the other immediately.
        int freed = 0;
        void Remove(Node node)
        {
            if (!GodotObject.IsInstanceValid(node))
                return;
            node.Free();
            freed++;
        }
        a.Hurtbox.Hurt += _ => Remove(b.Body);
        b.Hurtbox.Hurt += _ => Remove(a.Body);
        box.Activate(One);
        await t.Physics(4);
        t.Equal(1, freed, "only the first target was hit");

        var c = t.Target();
        c.Hurtbox.Hurt += hit => hit.Attacker.QueueFree();
        box.Activate(One);
        await t.Physics(4);
        t.Equal(9, c.Health.Current, "hit before attacker was freed");
        t.Check(!GodotObject.IsInstanceValid(box), "attacker freed");
    }

    // Dying on spikes and respawning elsewhere must not cost a hit at the spawn point.
    public static async Task RespawnAwayFromSpikesIsNotHit(TestContext t)
    {
        CombatHitbox spikes = t.Hitbox(t.World);
        spikes.RehitInterval = 0.01f;
        var target = t.Target(hp: 1);
        spikes.Activate(One);
        await t.Physics(4);
        t.Check(target.Health.IsDead, "died on the spikes");
        foreach (bool fromProcess in new[] { false, true })
        {
            target.Body.Position = Vector2.Zero;
            target.Health.Revive();
            await t.Physics(4);
            t.Check(target.Health.IsDead, "reviving on the spikes still hurts");
            if (fromProcess)
                await t.Frames(1);
            target.Body.Position = new Vector2(300, 0);
            target.Health.Revive();
            await t.Physics(5);
            t.Equal(1, target.Health.Current, $"hp at the spawn point, from process: {fromProcess}");
        }
    }

    public static async Task FreedProjectileOwnerIsSafe(TestContext t)
    {
        var shooter = t.Add(new Node2D());
        CombatHitbox bullet = t.Hitbox(t.World);
        bullet.Attacker = shooter;
        var target = t.Target();
        shooter.Free();
        bullet.Activate(One);
        await t.Physics(4);
        t.Equal(9, target.Health.Current, "hp");
    }

    // A hitbox in front of an attacker at the origin, a target on each side.
    private static (CombatHitbox Box, Sprite2D Sprite, CombatHealth Right, CombatHealth Left) Turning(TestContext t, bool flipped = false)
    {
        var body = t.Add(new CharacterBody2D());
        var sprite = t.Add(new Sprite2D { FlipH = flipped }, body);
        var box = new CombatHitbox { Position = new Vector2(40, 0), FlipWith = sprite };
        box.AddChild(new CollisionShape2D { Position = new Vector2(10, 0), Shape = new RectangleShape2D { Size = new Vector2(20, 20) } });
        t.Add(box, body);
        return (box, sprite, t.Target(new Vector2(50, 0)).Health, t.Target(new Vector2(-50, 0)).Health);
    }

    public static async Task FlipWithTurnsTheBox(TestContext t)
    {
        var rig = Turning(t);
        await t.Physics(4);
        rig.Sprite.FlipH = true;
        await t.Physics(4);
        t.Equal(new Vector2(-40, 0), rig.Box.Position, "box");
        rig.Box.Activate(One);
        await t.Physics(5);
        t.Equal((10, 9), (rig.Right.Current, rig.Left.Current), "hits the left");
        rig.Box.Deactivate();
        rig.Sprite.FlipH = false;
        rig.Box.Activate(One);
        await t.Physics(5);
        t.Equal((9, 9), (rig.Right.Current, rig.Left.Current), "turning and attacking at once hits only the right");
        t.Equal(new Vector2(40, 0), rig.Box.Position, "back");
    }

    public static async Task TurningDuringAnAttackNeverHitsTheOldSide(TestContext t)
    {
        var rig = Turning(t);
        rig.Right.GetParent<Node2D>().Position = new Vector2(50, 300);
        await t.Physics(4);
        rig.Box.Activate(One);
        await t.Physics(4);
        // Arrives on the right, and is noticed in the same tick as the attacker turns left.
        rig.Right.GetParent<Node2D>().Position = new Vector2(50, 0);
        await t.Physics(1);
        rig.Sprite.FlipH = true;
        await t.Physics(5);
        t.Equal((10, 9), (rig.Right.Current, rig.Left.Current), "only the new side");
    }

    // Art drawn facing left is often flipped in the editor, with the box placed to match.
    public static async Task FlipWithKeepsTheScenesPlacement(TestContext t)
    {
        var rig = Turning(t, flipped: true);
        await t.Physics(4);
        t.Equal(new Vector2(40, 0), rig.Box.Position, "as placed");
        rig.Sprite.FlipH = false;
        await t.Physics(2);
        t.Equal(new Vector2(-40, 0), rig.Box.Position, "turned");
    }

    public static async Task FlipMirrorsRotationAndPolygons(TestContext t)
    {
        var body = t.Add(new Node2D());
        var sprite = t.Add(new AnimatedSprite2D(), body);
        var box = new CombatHitbox { Position = new Vector2(10, 5), Rotation = 0.5f, FlipWith = sprite };
        var polygon = new CollisionPolygon2D { Position = new Vector2(3, 0), Rotation = 0.2f, Polygon = new[] { Vector2.Zero, new Vector2(30, 0), new Vector2(0, 9) } };
        box.AddChild(polygon);
        t.Add(box, body);
        await t.Physics(2);
        Vector2 tip = polygon.GlobalTransform * polygon.Polygon[1];
        sprite.FlipH = true;
        await t.Physics(2);
        Vector2 turned = polygon.GlobalTransform * polygon.Polygon[1];
        t.Check(turned.DistanceTo(new Vector2(-tip.X, tip.Y)) < 0.01f, $"{tip} became {turned}");
    }

    public static async Task AttackChoosesItsShape(TestContext t)
    {
        var body = t.Add(new CharacterBody2D());
        var box = new CombatHitbox();
        CollisionShape2D near = TestContext.Box(), far = TestContext.Box();
        near.Name = "Near";
        far.Name = "Far";
        far.Position = new Vector2(100, 0);
        far.Disabled = true;
        box.AddChild(near);
        box.AddChild(far);
        t.Add(box, body);
        CombatHealth atNear = t.Target().Health, atFar = t.Target(new Vector2(100, 0)).Health;
        Vector2 position = default;
        box.HitLanded += hit => position = hit.Position;
        await t.Physics(4);

        async Task Hit(StringName shape, int nearHp, int farHp, string what)
        {
            box.Activate(new CombatAttack { HitboxShape = shape });
            await t.Physics(4);
            box.Deactivate();
            t.Equal((nearHp, farHp), (atNear.Current, atFar.Current), what);
        }

        await Hit("", 9, 10, "as in the scene");
        await Hit("Far", 9, 9, "only far");
        t.Equal(new Vector2(100, 0), position, "the hit is where the shape is");
        await Hit("Near", 8, 9, "only near");
        await Hit("Far", 8, 8, "far again");
        await Hit("", 7, 8, "back to the scene");
        await Hit("Typo", 6, 8, "an unknown name uses the scene");

        // A script that switches shapes itself is left alone.
        near.Disabled = true;
        far.Disabled = false;
        await t.Physics(2);
        await Hit("", 6, 7, "switched by a script");
    }
}
