#nullable enable
using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Threading.Tasks;
using Godot;

namespace CombatFlow.Tests;

// Runs every public static async Task method in classes ending with "Tests".
// Exit code is the number of failed tests. Optional name filter after "--".
public partial class TestRunner : Node
{
    public override async void _Ready()
    {
        string[] filter = OS.GetCmdlineUserArgs();
        int failed = 0, passed = 0;
        IEnumerable<MethodInfo> tests = Assembly.GetExecutingAssembly().GetTypes()
            .Where(t => t.Namespace == "CombatFlow.Tests" && t.Name.EndsWith("Tests"))
            .OrderBy(t => t.Name)
            .SelectMany(t => t.GetMethods(BindingFlags.Public | BindingFlags.Static | BindingFlags.DeclaredOnly))
            .Where(m => m.ReturnType == typeof(Task));

        await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);
        foreach (MethodInfo test in tests)
        {
            string name = $"{test.DeclaringType!.Name}.{test.Name}";
            if (filter.Length > 0 && !filter.Any(name.Contains))
                continue;

            var context = new TestContext(GetTree());
            AddChild(context.World);
            try
            {
                await (Task)test.Invoke(null, new object[] { context })!;
            }
            catch (Exception e)
            {
                context.Failures.Add((e is TargetInvocationException ? e.InnerException : e)!.ToString());
            }

            GetTree().Paused = false;
            CombatHitstop.Enabled = true;
            CombatHitstop.Stop();
            Engine.TimeScale = 1.0;
            if (IsInstanceValid(context.World))
                context.World.QueueFree();
            await ToSignal(GetTree(), SceneTree.SignalName.PhysicsFrame);
            await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);

            if (context.Failures.Count == 0)
                passed++;
            else
                failed++;
            GD.Print(context.Failures.Count == 0 ? $"PASS {name}" : $"FAIL {name}");
            foreach (string failure in context.Failures)
                GD.Print($"     {failure}");
        }

        GD.Print($"\n{passed} passed, {failed} failed");
        GetTree().Quit(passed == 0 ? 1 : Math.Min(failed, 100));
    }
}

public class TestContext
{
    public readonly SceneTree Tree;
    public readonly Node2D World = new() { Name = "World" };
    public readonly List<string> Failures = new();

    public TestContext(SceneTree tree) => Tree = tree;

    public void Check(bool condition, string message)
    {
        if (!condition)
            Failures.Add(message);
    }

    public void Equal<T>(T expected, T actual, string what)
    {
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
            Failures.Add($"{what}: expected {expected}, got {actual}");
    }

    public async Task Physics(int ticks)
    {
        for (int i = 0; i < ticks; i++)
            await Tree.ToSignal(Tree, SceneTree.SignalName.PhysicsFrame);
    }

    public async Task Frames(int frames)
    {
        for (int i = 0; i < frames; i++)
            await Tree.ToSignal(Tree, SceneTree.SignalName.ProcessFrame);
    }

    public T Add<T>(T node, Node? parent = null) where T : Node
    {
        (parent ?? World).AddChild(node);
        return node;
    }

    public static CollisionShape2D Box(float size = 20f) =>
        new() { Shape = new RectangleShape2D { Size = new Vector2(size, size) } };

    public CombatHurtbox Hurtbox(Node parent, int team = 0)
    {
        var box = new CombatHurtbox { Team = team };
        box.AddChild(Box());
        return Add(box, parent);
    }

    public CombatHitbox Hitbox(Node parent, int team = 0)
    {
        var box = new CombatHitbox { Team = team };
        box.AddChild(Box());
        return Add(box, parent);
    }

    // A body with health and a hurtbox.
    public (CharacterBody2D Body, CombatHealth Health, CombatHurtbox Hurtbox) Target(Vector2 position = default, int hp = 10, int team = 0)
    {
        var body = Add(new CharacterBody2D { Position = position });
        var health = Add(new CombatHealth { MaxHealth = hp }, body);
        return (body, health, Hurtbox(body, team));
    }
}
