#nullable enable
using CombatFlow;
using Godot;

// The training dummy and the crates: only health and a hurtbox are needed.
public partial class DemoProp : StaticBody2D
{
    [Export] public float RespawnTime { get; set; } = 1.5f;
    [Export] public bool Wobble { get; set; }
    [Export] public Color DebrisColor { get; set; } = new("ce9c68");

    private Node2D _visual = null!;
    private CombatHealth _health = null!;
    private CollisionShape2D _shape = null!;
    private Tween? _wobble;

    public override void _Ready()
    {
        _visual = GetNode<Node2D>("Visual");
        _health = GetNode<CombatHealth>("Health");
        _shape = GetNode<CollisionShape2D>("Shape");
        GetNode<CombatHurtbox>("Hurtbox").Hurt += OnHurt;
        _health.Died += OnDied;
    }

    private void OnHurt(CombatHit hit)
    {
        if (!Wobble)
            return;
        float push = Mathf.Sign(hit.Knockback.X) * (hit.Damage > 1 ? 0.6f : 0.25f);
        _wobble?.Kill();
        _wobble = CreateTween();
        _visual.Rotation = push;
        _wobble.TweenProperty(_visual, "rotation", 0f, 0.7)
            .SetTrans(Tween.TransitionType.Elastic).SetEase(Tween.EaseType.Out);
    }

    private async void OnDied(CombatHit hit)
    {
        GetNode<DemoSounds>("Sounds").Play("break");
        Visible = false;
        _shape.SetDeferred(CollisionShape2D.PropertyName.Disabled, true);
        DemoEffects.Debris(GetParent(), GetNode<Node2D>("Hurtbox/Shape").GlobalPosition, hit.Knockback, DebrisColor);

        // Come back once nobody is standing here.
        do
            await ToSignal(GetTree().CreateTimer(RespawnTime), SceneTreeTimer.SignalName.Timeout);
        while (IsInsideTree() && Occupied());
        if (!IsInsideTree())
            return;
        Visible = true;
        _shape.Disabled = false;
        _health.Revive();
    }

    private bool Occupied()
    {
        foreach (Node node in GetTree().GetNodesInGroup("character"))
        {
            if (node is Node2D character && character.GlobalPosition.DistanceTo(GlobalPosition) < 70f)
                return true;
        }
        return false;
    }
}
