#nullable enable
using System.Collections.Generic;
using CombatFlow;
using Godot;

// Sparks, sounds and screen shake for every hit, plus the on-screen switches
// that turn parts of the addon off so you can feel what each one adds.
public partial class DemoArena : Node2D
{
    private readonly List<CombatKnockback> _knockbacks = new();
    private CombatComboController _playerCombo = null!;
    private Camera2D _camera = null!;
    private DemoSounds _sounds = null!;
    private float _bufferTime;
    private float _shake;

    public override void _Ready()
    {
        _camera = GetNode<Camera2D>("Camera");
        _sounds = GetNode<DemoSounds>("Sounds");
        _playerCombo = GetNode<CombatComboController>("Player/Combo");
        _bufferTime = _playerCombo.BufferTime;

        foreach (Node node in FindChildren("*", "", true, false))
        {
            if (node is CombatHitbox hitbox)
                hitbox.HitLanded += OnHitLanded;
            else if (node is CombatKnockback knockback)
                _knockbacks.Add(knockback);
        }

        GetNode<CheckButton>("%Hitstop").Toggled += on => CombatHitstop.Enabled = on;
        GetNode<CheckButton>("%Knockback").Toggled += on =>
        {
            foreach (CombatKnockback knockback in _knockbacks)
                knockback.Resistance = on ? 0f : 1f;
        };
        GetNode<CheckButton>("%Buffer").Toggled += on => _playerCombo.BufferTime = on ? _bufferTime : 0f;
        GetNode<CheckButton>("%Enemy").Toggled += on => GetNode<DemoEnemy>("Enemy").Aggressive = on;
    }

    // Hitstop is global, so do not leave it off for whatever runs next.
    public override void _ExitTree() => CombatHitstop.Enabled = true;

    public override void _UnhandledInput(InputEvent input)
    {
        foreach (string name in new[] { "Hitstop", "Knockback", "Buffer", "Enemy" })
        {
            if (!input.IsActionPressed("toggle_" + name.ToLower()))
                continue;
            var button = GetNode<CheckButton>("%" + name);
            button.ButtonPressed = !button.ButtonPressed;
        }
    }

    public override void _Process(double delta)
    {
        _shake = Mathf.MoveToward(_shake, 0f, 40f * (float)delta);
        _camera.Offset = new Vector2((float)GD.RandRange(-1.0, 1.0), (float)GD.RandRange(-1.0, 1.0)) * _shake;
    }

    private void OnHitLanded(CombatHit hit)
    {
        bool heavy = hit.Attack.Damage > 1;
        DemoEffects.Spark(this, hit.Position, heavy);
        _sounds.Play(heavy ? "heavy" : "hit");
        _shake = Mathf.Max(_shake, heavy ? 9f : 2.5f);
    }
}
