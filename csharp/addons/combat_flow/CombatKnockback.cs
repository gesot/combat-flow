#nullable disable
using System.Collections.Generic;
using Godot;

namespace CombatFlow;

/// <summary>
/// Optional. Pushes and stuns a character when it is hit. It only sets the body's
/// velocity; your script still moves the body and should skip input while IsStunned.
/// </summary>
[GlobalClass]
public partial class CombatKnockback : Node
{
    [Signal] public delegate void StunStartedEventHandler(double seconds);
    [Signal] public delegate void StunEndedEventHandler();

    /// <summary>Defaults to the parent.</summary>
    [Export] public CharacterBody2D Body { get; set; }

    /// <summary>When empty, every hurtbox under Body is used.</summary>
    [Export] public CombatHurtbox Hurtbox { get; set; }

    /// <summary>Optional. Its attack is cancelled when a hit stuns this character.</summary>
    [Export] public CombatComboController ComboController { get; set; }

    /// <summary>Reduces knockback and stun. 1 ignores both.</summary>
    [Export(PropertyHint.Range, "0,1,0.05")] public float Resistance { get; set; }

    public bool IsStunned => _stunLeft > 0.0;

    private double _stunLeft;

    public override void _Ready()
    {
        Body ??= GetParent() as CharacterBody2D;
        if (Body == null)
        {
            CombatUtil.Warn(this, "Needs a CharacterBody2D as its parent or in Body.");
            return;
        }
        CombatUtil.ConnectHurt(this, Hurtbox, Body, MethodName.OnHurt);
    }

    public override void _PhysicsProcess(double delta)
    {
        if (_stunLeft <= 0.0)
            return;
        _stunLeft -= delta;
        if (_stunLeft <= 0.0)
            EmitSignal(SignalName.StunEnded);
    }

    private void OnHurt(CombatHit hit)
    {
        float amount = 1f - Mathf.Clamp(Resistance, 0f, 1f);
        Vector2 knockback = hit.Knockback * amount;
        if (IsInstanceValid(Body) && !knockback.IsZeroApprox())
            Body.Velocity = knockback;

        double stun = (hit.Attack?.Hitstun ?? 0f) * amount;
        if (stun <= 0.0)
            return;
        _stunLeft = Mathf.Max(_stunLeft, stun);
        if (IsInstanceValid(ComboController))
            ComboController.Cancel();
        EmitSignal(SignalName.StunStarted, _stunLeft);
    }
}
