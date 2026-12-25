#nullable disable
using System.Collections.Generic;
using Godot;

namespace CombatFlow;

internal static class CombatUtil
{
    public static T FindChild<T>(Node parent) where T : Node
    {
        foreach (Node child in parent.GetChildren())
        {
            if (child is T match)
                return match;
        }
        return null;
    }

    public static void FindAll<T>(Node root, List<T> results) where T : Node
    {
        foreach (Node child in root.GetChildren())
        {
            if (child is T match)
                results.Add(match);
            FindAll(child, results);
        }
    }

    /// <summary>Listens to one hurtbox, or to every hurtbox under root when none is given.</summary>
    public static void ConnectHurt(Node listener, CombatHurtbox hurtbox, Node root, StringName method)
    {
        var hurtboxes = new List<CombatHurtbox>();
        if (hurtbox != null)
            hurtboxes.Add(hurtbox);
        else
            FindAll(root, hurtboxes);

        if (hurtboxes.Count == 0)
            Warn(listener, "Found no CombatHurtbox to listen to.");
        foreach (CombatHurtbox found in hurtboxes)
        {
            // Connect by name, so Godot disconnects it when the listener is freed.
            found.Connect(CombatHurtbox.SignalName.Hurt, new Callable(listener, method));
        }
    }

    /// <summary>Average position of an area's shapes, since the area itself often sits at the character's feet.</summary>
    public static Vector2 ShapeCenter(Area2D area)
    {
        Vector2 sum = Vector2.Zero;
        int count = 0;
        foreach (Node child in area.GetChildren())
        {
            if (child is CollisionShape2D or CollisionPolygon2D)
            {
                sum += ((Node2D)child).GlobalPosition;
                count++;
            }
        }
        return count > 0 ? sum / count : area.GlobalPosition;
    }

    /// <summary>
    /// The last physics tick whose overlaps may not include a change made right now.
    /// Outside a physics tick, the change only takes effect during the next one.
    /// </summary>
    public static ulong StaleUntil() =>
        Engine.GetPhysicsFrames() + (Engine.IsInPhysicsFrame() ? 0UL : 1UL);

    public static void Warn(Node node, string message) =>
        GD.PushWarning($"[{node.GetType().Name}] {(node.IsInsideTree() ? node.GetPath() : node.Name)}: {message}");
}
