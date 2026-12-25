#nullable disable
using System.Collections.Generic;
using Godot;

namespace CombatFlow;

/// <summary>The area that deals hits. Overlaps only count while an attack is active.</summary>
[GlobalClass]
public partial class CombatHitbox : Area2D
{
    [Signal] public delegate void HitLandedEventHandler(CombatHit hit);

    /// <summary>The target was invulnerable.</summary>
    [Signal] public delegate void HitBlockedEventHandler(CombatHit hit);

    /// <summary>The same non-zero team cannot hurt itself. 0 hits and is hit by everyone.</summary>
    [Export] public int Team { get; set; }

    /// <summary>
    /// Who is attacking. It is never hit by this box, and knockback points away from it.
    /// When empty: the nearest parent that is a physics body or has a CombatHealth, else this box.
    /// Set it yourself for projectiles.
    /// </summary>
    [Export] public Node Attacker { get; set; }

    /// <summary>Used by StartActive and by Activate() without an attack.</summary>
    [Export] public CombatAttack DefaultAttack { get; set; }

    /// <summary>Always dangerous from the start, for spikes and contact damage. Usually paired with RehitInterval.</summary>
    [Export] public bool StartActive { get; set; }

    /// <summary>Seconds before the same target can be hit again. 0 means once per activation.</summary>
    [Export(PropertyHint.Range, "0,5,0.05,or_greater,suffix:s")] public float RehitInterval { get; set; }

    public bool IsActive => _current != null;

    private sealed class Activation
    {
        public CombatAttack Attack;
        public ulong StaleUntil;
        public bool Checked;
        public bool Closed;
        public double Time;
        public readonly Dictionary<ulong, double> HitAt = new();
    }

    // Usually one entry. A closed window stays queued until it has been checked
    // once, so even a window shorter than a physics tick can hit.
    private readonly List<Activation> _activations = new();
    private Activation _current;
    private bool _warnedMonitoring;

    public override void _Ready()
    {
        if (StartActive)
            Activate();
    }

    public override void _ExitTree()
    {
        _activations.Clear();
        _current = null;
    }

    public override void _EnterTree()
    {
        if (StartActive && IsNodeReady())
            Activate();
    }

    /// <summary>Starts dealing damage. Every call is a fresh activation that can hit each target again.</summary>
    public void Activate(CombatAttack attack = null)
    {
        Deactivate();
        attack ??= DefaultAttack;
        if (attack == null)
        {
            CombatUtil.Warn(this, "Activate was called without an attack and DefaultAttack is empty.");
            return;
        }

        _current = new Activation { Attack = attack, StaleUntil = CombatUtil.StaleUntil() };
        _activations.Add(_current);
    }

    public void Deactivate()
    {
        if (_current == null)
            return;
        _current.Closed = true;
        _current = null;
    }

    public override void _PhysicsProcess(double delta)
    {
        if (_activations.Count == 0)
            return;

        // Copied because signal handlers may activate or deactivate this box.
        foreach (Activation activation in _activations.ToArray())
        {
            // Overlaps are only up to date from the tick after the activation.
            if (Engine.GetPhysicsFrames() <= activation.StaleUntil)
                continue;
            if (!activation.Closed || !activation.Checked)
            {
                activation.Checked = true;
                activation.Time += delta;
                Check(activation);
            }
        }
        _activations.RemoveAll(a => a.Closed && a.Checked);
    }

    private void Check(Activation activation)
    {
        if (!Monitoring)
        {
            if (!_warnedMonitoring)
                CombatUtil.Warn(this, "Monitoring is off, so nothing can be hit. Use Activate and Deactivate instead.");
            _warnedMonitoring = true;
            return;
        }

        Node attacker = ResolveAttacker();
        foreach ((ulong target, CombatHurtbox hurtbox) in FindTargets(attacker))
        {
            // An earlier hit this tick may have freed this one.
            if (!IsInstanceValid(hurtbox) || !hurtbox.IsInsideTree())
                continue;
            if (activation.HitAt.TryGetValue(target, out double hitAt)
                && (RehitInterval <= 0f || activation.Time - hitAt < RehitInterval - 0.0001))
                continue;

            CombatHit hit = CreateHit(activation.Attack, attacker, hurtbox);
            CombatHitResult result = hurtbox.ReceiveHit(hit);
            // A handler may have freed the attacker, and this box with it.
            if (!IsInstanceValid(this) || !IsInstanceValid(attacker))
                return;
            if (result == CombatHitResult.Ignored)
                continue;

            activation.HitAt[target] = activation.Time;
            if (result == CombatHitResult.Blocked)
            {
                EmitSignal(SignalName.HitBlocked, hit);
                continue;
            }

            EmitSignal(SignalName.HitLanded, hit);
            CombatHitstop.Request(activation.Attack.Hitstop);
        }
    }

    // One hurtbox per target. When several overlap, a vulnerable one wins, then
    // the one with the highest multiplier, so results never depend on node order.
    private Dictionary<ulong, CombatHurtbox> FindTargets(Node attacker)
    {
        var targets = new Dictionary<ulong, CombatHurtbox>();
        foreach (Area2D area in GetOverlappingAreas())
        {
            if (area is not CombatHurtbox hurtbox || attacker == hurtbox || attacker.IsAncestorOf(hurtbox))
                continue;
            if (Team != 0 && Team == hurtbox.Team)
                continue;

            CombatHealth health = hurtbox.ResolveHealth();
            if (health != null && health.JustRevived)
                continue;
            ulong id = health != null ? health.GetInstanceId() : hurtbox.Entity.GetInstanceId();
            if (!targets.TryGetValue(id, out CombatHurtbox best) || IsBetter(hurtbox, best))
                targets[id] = hurtbox;
        }
        return targets;
    }

    private static bool IsBetter(CombatHurtbox a, CombatHurtbox b) =>
        a.Invulnerable != b.Invulnerable ? b.Invulnerable : a.DamageMultiplier > b.DamageMultiplier;

    private CombatHit CreateHit(CombatAttack attack, Node attacker, CombatHurtbox hurtbox)
    {
        Vector2 boxCenter = CombatUtil.ShapeCenter(this);
        Vector2 targetCenter = CombatUtil.ShapeCenter(hurtbox);
        Vector2 from = attacker is Node2D a && attacker != this ? a.GlobalPosition : boxCenter;
        Vector2 to = hurtbox.Entity is Node2D e && attacker != this ? e.GlobalPosition : targetCenter;

        return new CombatHit
        {
            Attack = attack,
            Damage = attack.Damage,
            Attacker = attacker,
            Target = hurtbox,
            Team = Team,
            Position = (boxCenter + targetCenter) / 2f,
            Knockback = CombatHit.ResolveKnockback(attack, from, to, boxCenter - from),
        };
    }

    private Node ResolveAttacker()
    {
        if (IsInstanceValid(Attacker))
            return Attacker;
        for (Node node = GetParent(); node != null; node = node.GetParent())
        {
            if (node is PhysicsBody2D || CombatUtil.FindChild<CombatHealth>(node) != null)
                return node;
        }
        return this;
    }
}
