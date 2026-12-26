#nullable disable
using Godot;

namespace CombatFlow;

/// <summary>
/// Plays attacks in order, remembers early button presses, and opens the hitbox
/// on the right animation frames. Call RequestAttack when the attack button is
/// pressed, and leave the animation alone while IsAttacking is true.
/// </summary>
[GlobalClass]
public partial class CombatComboController : Node
{
    [Signal] public delegate void AttackStartedEventHandler(CombatAttack attack);

    /// <summary>
    /// Interrupted is true for Cancel, PlayAttack, or an animation changed by other code.
    /// Chaining into the next attack is not an interruption.
    /// </summary>
    [Signal] public delegate void AttackFinishedEventHandler(CombatAttack attack, bool interrupted);

    /// <summary>The next press starts from the first attack again.</summary>
    [Signal] public delegate void ComboEndedEventHandler();

    [Export] public Godot.Collections.Array<CombatAttack> Attacks { get; set; } = new();
    [Export] public CombatHitbox Hitbox { get; set; }

    /// <summary>Set this or Player. Sprite is used if both are set.</summary>
    [Export] public AnimatedSprite2D Sprite { get; set; }

    [Export] public AnimationPlayer Player { get; set; }

    /// <summary>
    /// Optional. The Input Map action that attacks, so no script has to call RequestAttack.
    /// Ignored while a CombatKnockback next to this node is stunned or a CombatHealth is dead.
    /// </summary>
    [Export(PropertyHint.InputName, "loose_mode")] public StringName InputAction { get; set; } = "";

    /// <summary>Frames per second used to read attack frame numbers from an AnimationPlayer.</summary>
    [Export(PropertyHint.Range, "1,120,1")] public float PlayerFps { get; set; } = 12f;

    /// <summary>How long an early press is remembered.</summary>
    [Export(PropertyHint.Range, "0,1,0.01,or_greater,suffix:s")] public float BufferTime { get; set; } = 0.25f;

    /// <summary>How long after an attack ends the next press still continues the combo.</summary>
    [Export(PropertyHint.Range, "0,2,0.01,or_greater,suffix:s")] public float ComboResetTime { get; set; } = 0.15f;

    /// <summary>Lets the last attack chain straight back into the first.</summary>
    [Export] public bool LoopCombo { get; set; }

    public bool IsAttacking => CurrentAttack != null;
    public CombatAttack CurrentAttack { get; private set; }

    /// <summary>Position of the latest combo attack, or -1 outside a combo.</summary>
    public int ComboIndex { get; private set; } = -1;

    private double _bufferLeft;
    private double _resetLeft;
    private int _frame;
    private double _playerTime;
    private bool _animationEnded;
    private bool _windowOpened;
    private bool _warnedLoop;
    private AnimatedSprite2D _connectedSprite;
    private AnimationPlayer _connectedPlayer;

    public override void _Ready()
    {
        if (Sprite == null && Player == null)
            CombatUtil.Warn(this, "Assign Sprite or Player, or attacks cannot play.");
        if (Hitbox == null)
            CombatUtil.Warn(this, "Hitbox is not assigned, so attacks will not deal damage.");
        if (Attacks.Count == 0)
            CombatUtil.Warn(this, "Attacks is empty.");
        if (HasInputAction() && !InputMap.HasAction(InputAction))
            CombatUtil.Warn(this, $"There is no '{InputAction}' action. Add it in Project Settings > Input Map.");
    }

    // Unhandled input, so clicking a button on screen does not also attack.
    public override void _UnhandledInput(InputEvent input)
    {
        if (!HasInputAction() || !InputMap.HasAction(InputAction) || !input.IsActionPressed(InputAction))
            return;
        // A held trigger or stick sends many events. Only the first one is a press.
        if (input is InputEventJoypadMotion && !Input.IsActionJustPressed(InputAction))
            return;
        if (CanAct())
            RequestAttack();
    }

    private bool HasInputAction() => InputAction != null && !InputAction.IsEmpty;

    private bool CanAct()
    {
        Node character = GetParent();
        return CombatUtil.FindChild<CombatKnockback>(character)?.IsStunned != true
            && CombatUtil.FindChild<CombatHealth>(character)?.IsDead != true;
    }

    /// <summary>Call when the attack button is pressed. Starts now, or as soon as the current attack allows.</summary>
    public void RequestAttack()
    {
        _bufferLeft = Mathf.Max(BufferTime, 0f);
        if (!IsAttacking || CanChain())
            StartNext();
    }

    /// <summary>
    /// Plays a one-off attack, such as a dash attack, replacing the current one
    /// and ending the combo. Returns false if it cannot be played.
    /// </summary>
    public bool PlayAttack(CombatAttack attack)
    {
        if (!CanPlay(attack))
            return false;
        Cancel();
        // A signal handler may already have started something else.
        if (IsAttacking)
            return false;
        Begin(attack);
        return true;
    }

    /// <summary>Stops the attack, forgets any buffered press and ends the combo. The animation is left as it is.</summary>
    public void Cancel()
    {
        _bufferLeft = 0.0;
        if (IsAttacking)
            Finish(interrupted: true);
        else
            EndCombo();
    }

    public override void _Process(double delta)
    {
        if (IsAttacking)
            UpdateAttack();
        else if (_resetLeft > 0.0)
        {
            _resetLeft -= delta;
            if (_resetLeft <= 0.0)
                EndCombo();
        }

        if (_bufferLeft > 0.0)
            _bufferLeft -= delta;
    }

    private void UpdateAttack()
    {
        CombatAttack attack = CurrentAttack;
        if (_animationEnded || PlayerLooped())
        {
            int lastFrame = LastFrame();
            AdvanceTo(lastFrame);
            if (attack.ActiveStart > lastFrame)
                CombatUtil.Warn(this, $"'{attack.Animation}' ends on frame {lastFrame}, before ActiveStart {attack.ActiveStart}, so it cannot hit.");
            Finish(interrupted: false);
        }
        else if (!IsStillPlaying())
        {
            Finish(interrupted: true);
            return;
        }
        else
        {
            AdvanceTo(CurrentFrame());
        }

        // Signal handlers may have changed what is going on.
        bool sameAttack = CurrentAttack == attack && CanChain();
        if (_bufferLeft > 0.0 && (!IsAttacking || sameAttack))
            StartNext();
    }

    private bool CanChain()
    {
        if (CurrentAttack.ChainFrom < 0 || _frame < CurrentAttack.ChainFrom)
            return false;
        bool isLastOfCombo = ComboIndex >= 0 && ComboIndex >= Attacks.Count - 1;
        return !isLastOfCombo || LoopCombo;
    }

    private void StartNext()
    {
        _bufferLeft = 0.0;
        int index = ComboIndex + 1;
        if (index >= Attacks.Count)
            index = 0;

        CombatAttack next = index < Attacks.Count ? Attacks[index] : null;
        if (!CanPlay(next))
        {
            if (!IsAttacking)
                EndCombo();
            return;
        }

        if (IsAttacking)
        {
            CloseCurrent(out CombatAttack finished);
            EmitSignal(SignalName.AttackFinished, finished, false);
            if (IsAttacking)
                return;
        }
        ComboIndex = index;
        Begin(next);
    }

    private void Begin(CombatAttack attack)
    {
        CurrentAttack = attack;
        _resetLeft = 0.0;
        _frame = -1;
        _playerTime = 0.0;
        _animationEnded = false;
        _windowOpened = false;
        ConnectAnimation();

        // Stop first so the same animation twice in a row restarts.
        if (Sprite != null)
        {
            Sprite.Stop();
            Sprite.Play(attack.Animation);
        }
        else
        {
            Player.Stop();
            Player.Play(attack.Animation);
        }

        AdvanceTo(0);
        EmitSignal(SignalName.AttackStarted, attack);
    }

    private void Finish(bool interrupted)
    {
        CloseCurrent(out CombatAttack attack);
        bool comboContinues = !interrupted && ComboIndex >= 0
            && (LoopCombo || ComboIndex < Attacks.Count - 1);
        _resetLeft = comboContinues ? ComboResetTime : 0.0;
        if (interrupted)
            _bufferLeft = 0.0;

        EmitSignal(SignalName.AttackFinished, attack, interrupted);
        if (!IsAttacking && _resetLeft <= 0.0 && !(comboContinues && _bufferLeft > 0.0))
            EndCombo();
    }

    private void CloseCurrent(out CombatAttack attack)
    {
        attack = CurrentAttack;
        CurrentAttack = null;
        if (_windowOpened && IsInstanceValid(Hitbox))
            Hitbox.Deactivate();
    }

    private void EndCombo()
    {
        _resetLeft = 0.0;
        if (ComboIndex < 0)
            return;
        ComboIndex = -1;
        EmitSignal(SignalName.ComboEnded);
    }

    // Handles every frame up to this one, so a slow computer that skips
    // animation frames still opens the damage window.
    private void AdvanceTo(int frame)
    {
        if (frame <= _frame)
            return;
        _frame = frame;

        CombatAttack attack = CurrentAttack;
        if (!IsInstanceValid(Hitbox) || attack.ActiveEnd < attack.ActiveStart)
            return;
        if (!_windowOpened && frame >= attack.ActiveStart)
        {
            _windowOpened = true;
            Hitbox.Activate(attack);
        }
        if (_windowOpened && frame > attack.ActiveEnd)
            Hitbox.Deactivate();
    }

    private int CurrentFrame() => Sprite != null
        ? Sprite.Frame
        : Mathf.FloorToInt(Player.CurrentAnimationPosition * PlayerFps + 0.001);

    private int LastFrame()
    {
        if (Sprite != null)
            return IsInstanceValid(Sprite) && Sprite.SpriteFrames != null && Sprite.SpriteFrames.HasAnimation(CurrentAttack.Animation)
                ? Sprite.SpriteFrames.GetFrameCount(CurrentAttack.Animation) - 1
                : _frame;
        return IsInstanceValid(Player) && Player.HasAnimation(CurrentAttack.Animation)
            ? Mathf.FloorToInt(Player.GetAnimation(CurrentAttack.Animation).Length * PlayerFps + 0.001)
            : _frame;
    }

    private bool IsStillPlaying()
    {
        if (Sprite != null)
            return IsInstanceValid(Sprite) && Sprite.IsPlaying() && Sprite.Animation == CurrentAttack.Animation;
        return IsInstanceValid(Player) && Player.IsPlaying() && Player.CurrentAnimation == CurrentAttack.Animation;
    }

    // AnimationPlayer has no loop signal, so watch for its time jumping back.
    private bool PlayerLooped()
    {
        if (Sprite != null || !IsStillPlaying())
            return false;
        double time = Player.CurrentAnimationPosition;
        bool jumpedBack = time < _playerTime;
        _playerTime = time;
        if (!jumpedBack || Player.GetAnimation(CurrentAttack.Animation).LoopMode == Animation.LoopModeEnum.None)
            return false;
        WarnLoop();
        return true;
    }

    private bool CanPlay(CombatAttack attack)
    {
        if (attack == null)
        {
            CombatUtil.Warn(this, "There is no attack to play. Check Attacks for empty slots.");
            return false;
        }

        if (Sprite != null)
        {
            SpriteFrames frames = IsInstanceValid(Sprite) ? Sprite.SpriteFrames : null;
            if (frames == null || !frames.HasAnimation(attack.Animation)
                || frames.GetFrameCount(attack.Animation) == 0 || frames.GetAnimationSpeed(attack.Animation) <= 0.0)
            {
                CombatUtil.Warn(this, $"Sprite has no playable animation '{attack.Animation}'.");
                return false;
            }
            return true;
        }

        if (!IsInstanceValid(Player) || !Player.HasAnimation(attack.Animation))
        {
            CombatUtil.Warn(this, $"Player is missing or has no animation '{attack.Animation}'.");
            return false;
        }
        return true;
    }

    private void ConnectAnimation()
    {
        if (Sprite != null && Sprite != _connectedSprite)
        {
            _connectedSprite = Sprite;
            ConnectOnce(Sprite, AnimatedSprite2D.SignalName.AnimationFinished, MethodName.OnSpriteFinished);
            ConnectOnce(Sprite, AnimatedSprite2D.SignalName.AnimationLooped, MethodName.OnSpriteLooped);
        }
        else if (Sprite == null && Player != _connectedPlayer)
        {
            _connectedPlayer = Player;
            ConnectOnce(Player, AnimationMixer.SignalName.AnimationFinished, MethodName.OnPlayerFinished);
        }
    }

    private void ConnectOnce(Node source, StringName signal, StringName method)
    {
        var callable = new Callable(this, method);
        if (!source.IsConnected(signal, callable))
            source.Connect(signal, callable);
    }

    // These only take note. The attack ends in _Process, after the animation
    // node has finished its own update.
    // They do not look at the sprite's animation, because another handler of the
    // same signal may already have switched it back to idle.
    private void OnSpriteFinished()
    {
        if (IsAttacking)
            _animationEnded = true;
    }

    private void OnSpriteLooped()
    {
        if (!IsAttacking)
            return;
        WarnLoop();
        _animationEnded = true;
    }

    private void OnPlayerFinished(StringName animation)
    {
        if (IsAttacking && animation == CurrentAttack.Animation)
            _animationEnded = true;
    }

    private void WarnLoop()
    {
        if (!_warnedLoop)
            CombatUtil.Warn(this, $"Attack animation '{CurrentAttack.Animation}' loops. It is ended after one pass; turn looping off.");
        _warnedLoop = true;
    }
}
