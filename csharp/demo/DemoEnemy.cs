#nullable enable
using CombatFlow;
using Godot;

// Walks to the player and swings. Uses the same addon nodes as the player.
public partial class DemoEnemy : CharacterBody2D
{
    [Export] public Node2D? Target { get; set; }
    [Export] public float Speed { get; set; } = 105f;
    [Export] public float SightRange { get; set; } = 400f;
    [Export] public float AttackRange { get; set; } = 92f;
    [Export] public float AttackPause { get; set; } = 1.1f;

    /// <summary>When off, he stands still and can be used as a second training dummy.</summary>
    public bool Aggressive
    {
        get => _aggressive;
        set
        {
            _aggressive = value;
            if (!value)
                _combo.Cancel();
        }
    }

    private bool _aggressive = true;
    private AnimatedSprite2D _sprite = null!;
    private CombatHitbox _hitbox = null!;
    private CombatHealth _health = null!;
    private CombatComboController _combo = null!;
    private CombatKnockback _knockback = null!;
    private Vector2 _spawn;
    private double _pause;

    public override void _Ready()
    {
        _sprite = GetNode<AnimatedSprite2D>("Sprite");
        _hitbox = GetNode<CombatHitbox>("Hitbox");
        _health = GetNode<CombatHealth>("Health");
        _combo = GetNode<CombatComboController>("Combo");
        _knockback = GetNode<CombatKnockback>("Knockback");
        _spawn = Position;
        _combo.AttackFinished += (_, _) => _pause = AttackPause;
        _combo.AttackStarted += _ => _pause = AttackPause;
        _health.Died += _ => Respawn();
        // Flinch again when hit during a stun.
        _knockback.StunStarted += _ => _sprite.Play("hurt");
    }

    public override void _PhysicsProcess(double delta)
    {
        Vector2 velocity = Velocity;
        velocity.Y += 1500f * (float)delta;
        _pause -= delta;

        bool canAct = !_knockback.IsStunned && !_health.IsDead;
        float move = 0f;
        if (Aggressive && canAct && !_combo.IsAttacking && Target != null && !TargetIsDead())
        {
            Vector2 gap = Target.GlobalPosition - GlobalPosition;
            if (gap.Length() < SightRange)
            {
                Face(gap.X);
                if (Mathf.Abs(gap.X) > AttackRange)
                    move = Mathf.Sign(gap.X);
                else if (_pause <= 0.0 && Mathf.Abs(gap.Y) < 60f)
                    _combo.RequestAttack();
            }
        }

        velocity.X = Mathf.MoveToward(velocity.X, move * Speed, (canAct ? 1400f : 500f) * (float)delta);
        Velocity = velocity;
        MoveAndSlide();

        if (!_combo.IsAttacking)
            Animate(_health.IsDead ? "death" : !canAct ? "hurt" : move != 0f ? "run" : "idle");
    }

    private bool TargetIsDead() => Target?.GetNodeOrNull<CombatHealth>("Health")?.IsDead == true;

    private void Face(float direction)
    {
        bool left = direction < 0f;
        if (_sprite.FlipH == left)
            return;
        _sprite.FlipH = left;
        // Mirror the hitbox and the shapes inside it, so they can be placed anywhere in the editor.
        _hitbox.Position *= new Vector2(-1f, 1f);
        foreach (Node child in _hitbox.GetChildren())
        {
            if (child is CollisionShape2D shape)
                shape.Position *= new Vector2(-1f, 1f);
        }
    }

    // Play would restart a finished animation, so the character would die or flinch twice.
    private void Animate(string name)
    {
        if (_sprite.Animation != name)
            _sprite.Play(name);
    }

    private async void Respawn()
    {
        _combo.Cancel();
        Tween tween = CreateTween();
        tween.TweenInterval(0.9);
        tween.TweenProperty(this, "modulate:a", 0f, 0.4);
        tween.TweenInterval(0.6);
        await ToSignal(tween, Tween.SignalName.Finished);
        Position = _spawn;
        Velocity = Vector2.Zero;
        Modulate = Colors.White;
        _health.Revive();
    }
}
