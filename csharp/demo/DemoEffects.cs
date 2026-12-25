#nullable enable
using Godot;

// Small throwaway visuals for the demo.
public static class DemoEffects
{
    public static void Spark(Node parent, Vector2 position, bool heavy)
    {
        int count = heavy ? 14 : 7;
        for (int i = 0; i < count; i++)
        {
            float size = GD.Randf() < 0.4f ? 6f : 4f;
            var pixel = new Polygon2D
            {
                Color = i % 3 == 0 ? new Color("ffb873") : new Color("fafaff"),
                Polygon = new[] { new Vector2(-size, -size) / 2f, new Vector2(size, -size) / 2f, new Vector2(size, size) / 2f, new Vector2(-size, size) / 2f },
                ZIndex = 10,
            };
            parent.AddChild(pixel);
            pixel.GlobalPosition = position;
            Vector2 fly = Vector2.FromAngle((float)GD.RandRange(0.0, Mathf.Tau)) * (float)GD.RandRange(20.0, heavy ? 95.0 : 55.0);
            Tween tween = pixel.CreateTween();
            tween.TweenProperty(pixel, "position", pixel.Position + fly, 0.22).SetEase(Tween.EaseType.Out).SetTrans(Tween.TransitionType.Quad);
            tween.TweenProperty(pixel, "scale", Vector2.Zero, 0.1);
            tween.TweenCallback(Callable.From(pixel.QueueFree));
        }
    }

    public static void Debris(Node parent, Vector2 position, Vector2 push, Color color)
    {
        for (int i = 0; i < 9; i++)
        {
            float size = (float)GD.RandRange(4.0, 10.0);
            var piece = new Polygon2D
            {
                Color = color,
                Polygon = new[] { new Vector2(-size, -size / 2), new Vector2(size, -size / 2), new Vector2(size, size / 2), new Vector2(-size, size / 2) },
                Rotation = (float)GD.RandRange(0.0, Mathf.Tau),
            };
            parent.AddChild(piece);
            piece.GlobalPosition = position;
            Vector2 throwTo = push * 0.25f + new Vector2((float)GD.RandRange(-70.0, 70.0), (float)GD.RandRange(-60.0, 10.0));
            Tween tween = piece.CreateTween().SetParallel();
            tween.TweenProperty(piece, "position", piece.Position + throwTo, 0.5).SetEase(Tween.EaseType.Out).SetTrans(Tween.TransitionType.Quad);
            tween.TweenProperty(piece, "rotation", piece.Rotation + (float)GD.RandRange(-6.0, 6.0), 0.5);
            tween.TweenProperty(piece, "modulate:a", 0f, 0.5);
            tween.Chain().TweenCallback(Callable.From(piece.QueueFree));
        }
    }
}
