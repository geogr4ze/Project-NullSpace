extends Node

const Heartbeat = preload("res://scripts/audio/heartbeat.gd")

## Verify the threshold, increasing cadence, recovery boundary and reusable PCM format.
func _ready() -> void:
	var passed: bool = Heartbeat.beats_per_minute(1.0) == 0.0
	passed = passed and Heartbeat.beats_per_minute(0.8) == 0.0
	passed = passed and Heartbeat.beats_per_minute(0.79) > 0.0
	passed = passed and Heartbeat.beats_per_minute(0.2) > Heartbeat.beats_per_minute(0.5)
	passed = passed and Heartbeat.beats_per_minute(0.5) > Heartbeat.beats_per_minute(0.79)
	passed = passed and Heartbeat.beats_per_minute(0.0) == 0.0
	var stream: AudioStreamWAV = Heartbeat._make_beat()
	passed = passed and stream.data.size() > 0
	passed = passed and stream.get_length() < 60.0 / Heartbeat.CRITICAL_BPM
	if not passed:
		printerr("FAIL: heartbeat thresholds, cadence or duration")
	get_tree().quit(0 if passed else 1)
