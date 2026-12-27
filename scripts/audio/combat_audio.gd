extends Node2D

# Keep the player's own firing voices separate from battle effects so a crowded
# arena cannot steal the player's feedback. All positions use arena/world pixels.
const WORLD_POLYPHONY: int = 16
const AIM_OFFSET: float = 420.0
const PRIMARY_RANGE: float = 4000.0
const WORLD_RANGE: float = 1700.0
const MIDDLE_DISTANCE: float = 550.0
const FAR_DISTANCE: float = 1050.0
const DISTANCE_HYSTERESIS: float = 60.0
const PRIMARY_PAN_STRENGTH: float = 1.7
const WORLD_PAN_STRENGTH: float = 1.25
const PITCH_VARIATION: float = 0.035
const GAIN_VARIATION_DB: float = 1.0
const DASH_CHARGE_GAIN_DB: float = -3.0
const DASH_LAUNCH_MIN_GAIN_DB: float = -4.0
const DASH_LAUNCH_MAX_GAIN_DB: float = -1.0
const DASH_CHARGE_SAMPLE: AudioStream = preload("res://assets/audio/alternate1_charge.wav")
const DASH_LAUNCH_SAMPLE: AudioStream = preload("res://assets/audio/alternate1_launch.wav")
const WORLD_SOUNDS: Dictionary = {
	&"enemy4_shot": {
		"stream": preload("res://assets/audio/primary1_shot.wav"),
		"gain": -9.0, "priority": 2, "interval": 0.045
	},
	&"enemy5_shot": {
		"stream": preload("res://assets/audio/enemy5_shot.wav"),
		"gain": -7.0, "priority": 2, "interval": 0.045
	},
	&"impact": {
		"stream": preload("res://assets/audio/projectile_impact.wav"),
		"gain": -6.0, "priority": 1, "interval": 0.055
	},
	&"explosion": {
		"stream": preload("res://assets/audio/combat_explosion.wav"),
		"gain": -8.0, "priority": 3, "interval": 0.075
	}
}

@export var stream: AudioStream
# Restore the small level loss from importing the stereo source as spatial mono.
@export var volume_db: float = -1.0
@export_range(1, 8) var max_polyphony: int = 4

class Voice:
	var node: AudioStreamPlayer2D
	var source: WeakRef
	var offset: Vector2 = Vector2.ZERO
	var priority: int = 0
	var sequence: int = 0

var listener: AudioListener2D
var primary_voices: Array[Voice] = []
# Dedicated ability voices cannot interrupt primary shots or be stolen by world effects.
var dash_charge_voice: Voice
var dash_launch_voice: Voice
var world_voices: Array[Voice] = []
var cooldowns: Dictionary = {}
var random: RandomNumberGenerator = RandomNumberGenerator.new()
var sequence: int = 0
var playing: bool:
	get:
		for voice: Voice in primary_voices:
			if voice.node.playing:
				return true
		return false


## Create a screen-aligned player listener, bounded voice pools and dedicated dash voices.
## This node belongs to the live player scene and never outlives its arena.
func _ready() -> void:
	random.randomize()
	listener = AudioListener2D.new()
	listener.name = "audio_listener"
	add_child(listener)
	listener.top_level = true
	_sync_listener()
	listener.make_current()
	for index: int in max_polyphony:
		primary_voices.append(_make_voice(true))
	dash_charge_voice = _make_voice(true)
	dash_launch_voice = _make_voice(true)
	for index: int in WORLD_POLYPHONY:
		world_voices.append(_make_voice(false))
	Signalbus.combat_sound.connect(_on_combat_sound)


## Construct one reusable, non-autoplaying spatial voice with its own playback settings.
## Primary voices use shallow attenuation; world voices fade out across the arena.
func _make_voice(primary: bool) -> Voice:
	var voice: Voice = Voice.new()
	voice.node = AudioStreamPlayer2D.new()
	voice.node.max_distance = PRIMARY_RANGE if primary else WORLD_RANGE
	voice.node.attenuation = 0.35 if primary else 1.5
	voice.node.panning_strength = PRIMARY_PAN_STRENGTH if primary else WORLD_PAN_STRENGTH
	voice.node.bus = &"SFX"
	add_child(voice.node)
	voice.node.top_level = true
	return voice


## Keep the listener on the ship without rotating its ears with the mouse-facing hull.
func _sync_listener() -> void:
	listener.global_position = global_position
	listener.global_rotation = 0.0


## Play the unchanged primary shot with independent pitch, level, and a world-axis aim offset.
## Direction is the shot's normalized world heading; a zero vector plays centered.
## The offset follows ship translation but never changes when the ship turns after firing.
func play(direction: Vector2 = Vector2.ZERO) -> void:
	if stream == null or primary_voices.is_empty():
		return
	_sync_listener()
	var voice: Voice = _choose_voice(primary_voices, 1)
	var offset: Vector2 = direction.normalized() * AIM_OFFSET
	_start_voice(voice, stream, global_position + offset, self, volume_db, 1, &"SFX")


## Start the approved dash charge cue at the player, retaining pitch with a fixed gain.
## Plays once on a valid charge; the player ends it at full charge, early release or cancellation.
func start_dash_charge() -> void:
	_sync_listener()
	_start_voice(dash_charge_voice, DASH_CHARGE_SAMPLE, global_position, self,
		DASH_CHARGE_GAIN_DB, 1, &"SFX", false)


## Stop charge playback and release its source reference. Safe to call repeatedly.
## Never stops the launch tail, primary sound, or world cues.
func stop_dash_charge() -> void:
	if dash_charge_voice != null and dash_charge_voice.source != null:
		dash_charge_voice.node.stop()
		dash_charge_voice.source = null


## Play the immediate-attack spring release once on successful dash activation.
## The committed world direction sets the spatial offset, and charge fraction scales gain by 3 dB.
## Keep the tail moving with the ship independently of its later aim and normal movement.
func play_dash_launch(direction: Vector2, fraction: float) -> void:
	stop_dash_charge()
	_sync_listener()
	var offset: Vector2 = direction.normalized() * AIM_OFFSET
	var gain: float = lerpf(DASH_LAUNCH_MIN_GAIN_DB, DASH_LAUNCH_MAX_GAIN_DB,
		clampf(fraction, 0.0, 1.0))
	_start_voice(dash_launch_voice, DASH_LAUNCH_SAMPLE, global_position + offset, self,
		gain, 1, &"SFX")


## Accept a registered world effect at its world position, optionally following a live source.
## Reject unknown/out-of-range or rate-limited effects; never allocate additional voices.
func _on_combat_sound(id: StringName, origin: Vector2, source: Node2D) -> void:
	if not WORLD_SOUNDS.has(id) or not origin.is_finite():
		return
	_sync_listener()
	var distance: float = listener.global_position.distance_to(origin)
	if distance >= WORLD_RANGE or float(cooldowns.get(id, 0.0)) > 0.0:
		return
	var sound: Dictionary = WORLD_SOUNDS[id]
	var voice: Voice = _choose_voice(world_voices, int(sound.priority))
	if voice == null:
		return
	cooldowns[id] = float(sound.interval)
	_start_voice(voice, sound.stream, origin, source, float(sound.gain),
		int(sound.priority), _distance_bus(distance, &"SFX"))


## Prefer an idle voice; otherwise replace the oldest lowest-priority voice when permitted.
## Never interrupt a higher-priority world sound for an ordinary impact.
func _choose_voice(pool: Array[Voice], priority: int) -> Voice:
	var candidate: Voice
	for voice: Voice in pool:
		if not voice.node.playing:
			return voice
		if candidate == null or voice.priority < candidate.priority or (
				voice.priority == candidate.priority and voice.sequence < candidate.sequence):
			candidate = voice
	return candidate if candidate != null and candidate.priority <= priority else null


## Start a voice with optional bounded variation using a separate cosmetic RNG.
## An optional weak source keeps a moving tail attached, without extending the source lifetime.
func _start_voice(voice: Voice, sample: AudioStream, origin: Vector2, source: Node2D,
		gain: float, priority: int, bus: StringName, vary: bool = true) -> void:
	voice.node.stop()
	voice.source = weakref(source) if is_instance_valid(source) else null
	voice.offset = origin - source.global_position if is_instance_valid(source) else Vector2.ZERO
	sequence += 1
	voice.sequence = sequence
	voice.priority = priority
	voice.node.stream = sample
	voice.node.global_position = origin
	voice.node.bus = bus
	voice.node.pitch_scale = random.randf_range(
		1.0 - PITCH_VARIATION, 1.0 + PITCH_VARIATION
	) if vary else 1.0
	voice.node.volume_db = gain + (
		random.randf_range(-GAIN_VARIATION_DB, GAIN_VARIATION_DB) if vary else 0.0
	)
	voice.node.play()


## Return the appropriate SFX child bus based on distance, with hysteresis for moving voices.
## Low-pass filters are shared per band, never duplicated per playback instance.
func _distance_bus(distance: float, previous: StringName) -> StringName:
	if distance >= FAR_DISTANCE or (
			previous == &"SFXFar" and distance >= FAR_DISTANCE - DISTANCE_HYSTERESIS):
		return &"SFXFar"
	if distance >= MIDDLE_DISTANCE or (
			previous != &"SFX" and distance >= MIDDLE_DISTANCE - DISTANCE_HYSTERESIS):
		return &"SFXMid"
	return &"SFX"


## Update active playback positions; a freed emitter leaves its remaining tail at the last point.
## Distance changes update muffling while the engine continuously handles panning and attenuation.
func _process(delta: float) -> void:
	_sync_listener()
	for id: StringName in cooldowns:
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta)
	for voice: Voice in primary_voices:
		_update_voice(voice, false)
	_update_voice(dash_charge_voice, false)
	_update_voice(dash_launch_voice, false)
	for voice: Voice in world_voices:
		_update_voice(voice, true)


## Follow a live source in world coordinates without ever dereferencing a freed node.
## Primary voices stay on the clear SFX bus; remote voices use distance-sensitive filters.
func _update_voice(voice: Voice, world: bool) -> void:
	if not voice.node.playing:
		voice.source = null
		return
	if voice.source != null:
		var source: Node2D = voice.source.get_ref() as Node2D
		if is_instance_valid(source) and source.is_inside_tree():
			voice.node.global_position = source.global_position + voice.offset
		else:
			voice.source = null
	if world:
		var distance: float = listener.global_position.distance_to(voice.node.global_position)
		var bus: StringName = _distance_bus(distance, voice.node.bus)
		if voice.node.bus != bus:
			voice.node.bus = bus


## Stop primary, dash and world voices and clear cooldown/source state on death or sandbox reset.
## Reusable players remain available for the next valid shot.
func stop() -> void:
	stop_dash_charge()
	if dash_launch_voice != null:
		dash_launch_voice.node.stop()
		dash_launch_voice.source = null
	for voice: Voice in primary_voices:
		voice.node.stop()
		voice.source = null
	for voice: Voice in world_voices:
		voice.node.stop()
		voice.source = null
	cooldowns.clear()
