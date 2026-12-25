#nullable enable
using Godot;

// Small throwaway visuals for the demo.
public static class DemoEffects
{
    private static readonly Texture2D SparkTexture = GD.Load<Texture2D>("res://demo/assets/spark.png");

    public static void Spark(Node parent, Vector2 position, bool heavy)
    {
        float size = heavy ? 1.7f : 0.9f;
        var spark = new Sprite2D
        {
            Texture = SparkTexture,
            Rotation = (float)GD.RandRange(0.0, Mathf.Tau),
            Scale = Vector2.One * size * 0.5f,
            ZIndex = 10,
        };
        parent.AddChild(spark);
        spark.GlobalPosition = position;
        Tween tween = spark.CreateTween();
        tween.TweenProperty(spark, "scale", Vector2.One * size, 0.04);
        tween.TweenProperty(spark, "scale", Vector2.Zero, 0.12);
        tween.TweenCallback(Callable.From(spark.QueueFree));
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
