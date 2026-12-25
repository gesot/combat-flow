#nullable disable
using Godot;

namespace CombatFlow;

/// <summary>Hit points. Add as a child of anything that can be damaged. Never frees its owner.</summary>
[GlobalClass]
public partial class CombatHealth : Node
{
    [Signal] public delegate void HealthChangedEventHandler(int current, int max);

    /// <summary>A hit removed HP.</summary>
    [Signal] public delegate void DamagedEventHandler(CombatHit hit);

    /// <summary>HP reached 0. Fires once until Revive.</summary>
    [Signal] public delegate void DiedEventHandler(CombatHit hit);

    private int _maxHealth = 5;
    private double _invulnerableLeft;

    private ulong? _overlapsStaleUntil;

    // Right after Revive, overlaps still describe where the target was before it
    // respawned, so hitboxes wait.
    internal bool JustRevived => _overlapsStaleUntil >= Engine.GetPhysicsFrames();

    /// <summary>Lowering this at runtime also lowers current HP. Raising it does not heal.</summary>
    [Export(PropertyHint.Range, "1,100,1,or_greater")]
    public int MaxHealth
    {
        get => _maxHealth;
        set
        {
            _maxHealth = Mathf.Max(1, value);
            if (!IsNodeReady())
                return;
            Current = Mathf.Min(Current, _maxHealth);
            EmitSignal(SignalName.HealthChanged, Current, _maxHealth);
        }
    }

    /// <summary>Seconds of invulnerability after taking damage.</summary>
    [Export(PropertyHint.Range, "0,3,0.05,or_greater,suffix:s")]
    public float InvulnerabilityTime { get; set; }

    public int Current { get; private set; }
    public bool IsDead { get; private set; }
    public bool IsInvulnerable => _invulnerableLeft > 0.0;

    public override void _Ready() => Current = MaxHealth;

    public override void _PhysicsProcess(double delta)
    {
        if (_invulnerableLeft > 0.0)
            _invulnerableLeft -= delta;
    }

    public CombatHitResult ApplyHit(CombatHit hit)
    {
        if (IsDead)
            return CombatHitResult.Ignored;
        if (IsInvulnerable)
            return CombatHitResult.Blocked;

        int damage = Mathf.Max(0, hit.Damage);
        if (damage == 0)
            return CombatHitResult.Landed;

        Current = Mathf.Max(0, Current - damage);
        IsDead = Current == 0;
        _invulnerableLeft = InvulnerabilityTime;

        EmitSignal(SignalName.HealthChanged, Current, MaxHealth);
        EmitSignal(SignalName.Damaged, hit);
        // A handler above may have revived us.
        if (IsDead)
            EmitSignal(SignalName.Died, hit);
        return CombatHitResult.Landed;
    }

    /// <summary>Restores HP up to MaxHealth. Does nothing while dead; use Revive.</summary>
    public void Heal(int amount)
    {
        if (IsDead || amount <= 0 || Current == MaxHealth)
            return;
        Current += Mathf.Min(amount, MaxHealth - Current);
        EmitSignal(SignalName.HealthChanged, Current, MaxHealth);
    }

    /// <summary>Brings the target back with the given HP. 0 or less means full HP.</summary>
    public void Revive(int amount = 0)
    {
        IsDead = false;
        _overlapsStaleUntil = CombatUtil.StaleUntil();
        _invulnerableLeft = 0.0;
        Current = amount <= 0 ? MaxHealth : Mathf.Min(amount, MaxHealth);
        EmitSignal(SignalName.HealthChanged, Current, MaxHealth);
    }
}
