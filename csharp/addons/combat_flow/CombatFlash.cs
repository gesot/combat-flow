#nullable disable
using Godot;

namespace CombatFlow;

/// <summary>Optional. Tints something for a moment when it is hit.</summary>
[GlobalClass]
public partial class CombatFlash : Node
{
    /// <summary>What to tint. Defaults to the parent.</summary>
    [Export] public CanvasItem Target { get; set; }

    /// <summary>When empty, every hurtbox under the parent is used.</summary>
    [Export] public CombatHurtbox Hurtbox { get; set; }

    [Export] public Color Color { get; set; } = new(1f, 0.35f, 0.35f);

    [Export(PropertyHint.Range, "0.01,1,0.01,suffix:s")] public float Duration { get; set; } = 0.1f;

    private CanvasItem _tinted;
    private Color _original;
    private double _left;

    public override void _Ready()
    {
        Target ??= GetParent() as CanvasItem;
        CombatUtil.ConnectHurt(this, Hurtbox, GetParent(), MethodName.OnHurt);
    }

    public override void _ExitTree() => Restore();

    private void OnHurt(CombatHit hit) => Flash();

    public void Flash()
    {
        if (!IsInstanceValid(Target))
            return;
        if (_tinted != Target)
        {
            Restore();
            _tinted = Target;
            _original = Target.Modulate;
            Target.Modulate = Color;
        }
        _left = Duration;
    }

    public override void _Process(double delta)
    {
        if (_tinted == null)
            return;
        _left -= delta;
        if (_left <= 0.0)
            Restore();
    }

    private void Restore()
    {
        // If something else changed the colour meanwhile, keep that.
        if (IsInstanceValid(_tinted) && _tinted.Modulate == Color)
            _tinted.Modulate = _original;
        _tinted = null;
    }
}
