#nullable enable
using Godot;

// Plays demo sounds with a little pitch variation.
public partial class DemoSounds : Node
{
    public void Play(string name, float pitch = 1f)
    {
        var player = new AudioStreamPlayer
        {
            Stream = GD.Load<AudioStream>($"res://demo/assets/{name}.wav"),
            PitchScale = pitch * (float)GD.RandRange(0.93, 1.07),
            VolumeDb = -6f,
        };
        player.Finished += player.QueueFree;
        AddChild(player);
        player.Play();
    }
}
