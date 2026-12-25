extends Node

const THRESHOLD: float = 0.8
const RESTING_BPM: float = 72.0
const CRITICAL_BPM: float = 172.0
const SAMPLE_RATE: int = 22050
static var beat_stream: AudioStreamWAV
var ship: Node
var output: AudioStreamPlayer
var phase: float = 0.0
var active: bool = false

## Attach a pausable heartbeat to a live ship; use the shared SFX bus and cached PCM sample.
## The sound is purely cosmetic and never changes health or game timing.
func _ready() -> void:
	if beat_stream == null:
		beat_stream = _make_beat()
	output = AudioStreamPlayer.new()
	output.bus = &"SFX"
	output.stream = beat_stream
	output.volume_db = -10.0
	add_child(output)

## Return zero outside the living critical-health range; otherwise interpolate 72–172 BPM.
static func beats_per_minute(fraction: float) -> float:
	if fraction <= 0.0 or fraction >= THRESHOLD:
		return 0.0
	return lerpf(RESTING_BPM, CRITICAL_BPM, 1.0 - fraction / THRESHOLD)

## Generate a short two-thud nonmusical heartbeat with tapered low-frequency transients.
## The sample is immutable and reused across ships; it fits even the fastest cadence.
static func _make_beat() -> AudioStreamWAV:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	var pcm: PackedByteArray = PackedByteArray()
	var length: int = roundi(0.27 * SAMPLE_RATE)
	pcm.resize(length * 2)
	for index: int in length:
		var time: float = float(index) / SAMPLE_RATE
		var sample: float = _thud(time, 56.0, 1.0) + _thud(time - 0.13, 47.0, 0.72)
		pcm.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	stream.data = pcm
	return stream

## Evaluate a bounded, smoothly attacked and decaying percussive pressure pulse.
static func _thud(time: float, frequency: float, strength: float) -> float:
	if time < 0.0 or time > 0.14:
		return 0.0
	var envelope: float = smoothstep(0.0, 0.012, time) * exp(-time * 37.0)
	envelope *= 1.0 - smoothstep(0.10, 0.14, time)
	return strength * envelope * (sin(TAU * frequency * time)
		+ 0.15 * sin(TAU * frequency * 1.7 * time))

## Start promptly below 80% hull, scale cadence continuously, and stop above threshold or on death.
## Timing is based on current health, not the HUD's animated health value.
func _process(delta: float) -> void:
	if not is_instance_valid(ship) or ship.death:
		_stop()
		return
	var bpm: float = beats_per_minute(float(ship.health) / maxf(1.0, ship.max_health))
	if bpm <= 0.0:
		_stop()
		return
	if not active:
		active = true
		phase = 1.0
	else:
		phase += delta * bpm / 60.0
	if phase >= 1.0:
		phase = fmod(phase, 1.0)
		if DisplayServer.get_name() != "headless":
			output.play()

## Stop any remaining pulse and reset phase so fresh damage starts a new beat immediately.
func _stop() -> void:
	if active:
		output.stop()
	active = false
	phase = 0.0
