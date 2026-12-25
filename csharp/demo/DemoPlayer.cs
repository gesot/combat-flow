#nullable enable
using CombatFlow;
using Godot;

// An ordinary character script that uses the addon. This is the file to read
// when adding Combat Flow to your own character: the parts that matter are
// marked with "Combat Flow".
public partial class DemoPlayer : CharacterBody2D
{
    [Export] public float Speed { get; set; } = 260f;
    [Export] public float JumpVelocity { get; set; } = -640f;
    [Export] public float Gravity { get; set; } = 1500f;

    private AnimatedSprite2D _sprite = null!;
    private CombatHitbox _hitbox = null!;
    private CombatHealth _health = null!;
    private CombatComboController _combo = null!;
    private CombatKnockback _knockback = null!;
    private DemoSounds _sounds = null!;
    private Vector2 _spawn;
    private float _hitboxX;
    private int _facing = 1;

    public override void _Ready()
    {
        _sprite = GetNode<AnimatedSprite2D>("Sprite");
        _hitbox = GetNode<CombatHitbox>("Hitbox");
        _health = GetNode<CombatHealth>("Health");
        _combo = GetNode<CombatComboController>("Combo");
        _knockback = GetNode<CombatKnockback>("Knockback");
        _sounds = GetNode<DemoSounds>("Sounds");
        _spawn = Position;
        _hitboxX = _hitbox.Position.X;

        // Combat Flow: react to what happens.
        _combo.AttackStarted += OnAttackStarted;
        _health.Damaged += _ => _sounds.Play("hurt");
        _health.Died += _ => Respawn();
    }

    public override void _PhysicsProcess(double delta)
    {
        Vector2 velocity = Velocity;
        velocity.Y += Gravity * (float)delta;

        // Combat Flow: skip input while stunned, so knockback can play out.
        bool canAct = !_knockback.IsStunned && !_health.IsDead;
        float direction = canAct ? Input.GetAxis("move_left", "move_right") : 0f;

        if (canAct)
        {
            if (Input.IsActionJustPressed("jump") && IsOnFloor() && !_combo.IsAttacking)
            {
                velocity.Y = JumpVelocity;
                _sounds.Play("jump");
            }

            if (direction != 0f && !_combo.IsAttacking)
                Face(direction);
        }

        // Attacks slow you down on the ground, but not in the air.
        if (_combo.IsAttacking && IsOnFloor())
            direction = 0f;
        float acceleration = canAct ? 2200f : 500f;
        velocity.X = Mathf.MoveToward(velocity.X, direction * Speed, acceleration * (float)delta);

        Velocity = velocity;
        MoveAndSlide();
        UpdateAnimation(direction);
    }

    // Unhandled input, so clicking an on-screen button does not also attack.
    public override void _UnhandledInput(InputEvent input)
    {
        // Combat Flow: press at any time. Early presses are remembered.
        if (input.IsActionPressed("attack") && !_knockback.IsStunned && !_health.IsDead)
            _combo.RequestAttack();
    }

    private void OnAttackStarted(CombatAttack attack)
    {
        // Allow turning between combo hits, and step into each swing.
        float direction = Input.GetAxis("move_left", "move_right");
        if (direction != 0f)
            Face(direction);
        if (IsOnFloor())
            Velocity = new Vector2(_facing * (attack.Damage > 1 ? 260f : 130f), Velocity.Y);
        _sounds.Play("swing", attack.Damage > 1 ? 0.75f : 1f);
    }

    private void Face(float direction)
    {
        _facing = direction < 0f ? -1 : 1;
        _sprite.FlipH = _facing < 0;
        _hitbox.Position = new Vector2(_hitboxX * _facing, _hitbox.Position.Y);
    }

    private void UpdateAnimation(float direction)
    {
        // Blink while invulnerable after being hurt.
        bool blink = !_health.IsDead && _health.IsInvulnerable && Time.GetTicksMsec() / 70 % 2 == 0;
        _sprite.SelfModulate = new Color(1f, 1f, 1f, blink ? 0.35f : 1f);

        // Combat Flow: the combo owns the animation during an attack.
        if (_combo.IsAttacking)
            return;
        if (_health.IsDead)
            _sprite.Play("death");
        else if (_knockback.IsStunned)
            _sprite.Play("hurt");
        else if (!IsOnFloor())
            _sprite.Play(Velocity.Y < 0f ? "jump" : "fall");
        else
            _sprite.Play(direction != 0f ? "run" : "idle");
    }

    private async void Respawn()
    {
        _combo.Cancel();
        await ToSignal(GetTree().CreateTimer(1.5), SceneTreeTimer.SignalName.Timeout);
        if (!IsInsideTree())
            return;
        Position = _spawn;
        Velocity = Vector2.Zero;
        _health.Revive();
    }
}
