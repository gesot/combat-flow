#nullable enable
using CombatFlow;
using Godot;

// Shows a CombatHealth by listening to HealthChanged.
public partial class DemoHealthBar : Node2D
{
    [Export] public CombatHealth? Health { get; set; }
    [Export] public Color FillColor { get; set; } = new("3abeb2");
    [Export] public Vector2 Size { get; set; } = new(54f, 7f);

    private float _shown = 1f;
    private float _trail = 1f;

    public override void _Ready()
    {
        if (Health == null)
            return;
        Health.HealthChanged += (current, max) =>
        {
            _shown = (float)current / max;
            QueueRedraw();
        };
    }

    public override void _Process(double delta)
    {
        if (Mathf.IsEqualApprox(_trail, _shown))
            return;
        _trail = _shown > _trail ? _shown : Mathf.MoveToward(_trail, _shown, (float)delta);
        QueueRedraw();
    }

    public override void _Draw()
    {
        Vector2 corner = new(-Size.X / 2f, 0f);
        DrawRect(new Rect2(corner - Vector2.One * 2f, Size + Vector2.One * 4f), new Color("181425"));
        DrawRect(new Rect2(corner, new Vector2(Size.X * _trail, Size.Y)), Colors.White);
        DrawRect(new Rect2(corner, new Vector2(Size.X * _shown, Size.Y)), FillColor);
    }
}
