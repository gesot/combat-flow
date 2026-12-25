#nullable disable
using Godot;

namespace CombatFlow;

/// <summary>
/// Briefly slows the whole game when a hit lands. Hitboxes call this for attacks
/// with Hitstop above 0. Set Enabled to false to turn it off everywhere.
/// </summary>
public static class CombatHitstop
{
    /// <summary>Game speed during hitstop.</summary>
    public static double Scale { get; set; } = 0.05;

    public static bool IsActive { get; private set; }

    private static bool _enabled = true;
    private static double _originalScale;
    private static double _appliedScale;
    private static SceneTreeTimer _timer;

    public static bool Enabled
    {
        get => _enabled;
        set
        {
            _enabled = value;
            if (!value)
                Stop();
        }
    }

    /// <summary>Slows the game for this many real seconds. Overlapping requests last until the latest end.</summary>
    public static void Request(double seconds)
    {
        if (!Enabled || seconds <= 0.0 || Engine.GetMainLoop() is not SceneTree tree)
            return;

        if (!IsActive)
        {
            if (Engine.TimeScale <= Scale)
                return;
            _originalScale = Engine.TimeScale;
            _appliedScale = Scale;
            Engine.TimeScale = Scale;
            IsActive = true;
        }
        else if (_timer.TimeLeft >= seconds)
        {
            return;
        }

        // Real time, and keeps running while the game is paused.
        SceneTreeTimer timer = tree.CreateTimer(seconds, processAlways: true, processInPhysics: false, ignoreTimeScale: true);
        _timer = timer;
        timer.Timeout += () =>
        {
            if (_timer == timer)
                Stop();
        };
    }

    /// <summary>Ends hitstop now and restores the game's speed.</summary>
    public static void Stop()
    {
        if (!IsActive)
            return;
        IsActive = false;
        _timer = null;
        // If the game changed its own speed meanwhile, keep the game's choice.
        if (Mathf.IsEqualApprox(Engine.TimeScale, _appliedScale))
            Engine.TimeScale = _originalScale;
    }
}
