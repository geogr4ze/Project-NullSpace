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
		"stream": preload("res://assets/audio/enemy4_shot.wav"),
		"gain": -9.0, "priority": 2, "interval": 0.045
	},
	&"enemy5_shot": {
		"stream": preload("res://assets/audio/enemy5_shot.wav"),
		"gain": -7.0, "priority": 2, "interval": 0.045
	},
	&"impact": {
		"stream": preload("res://assets/audio/projectile_impact.wav"),
		"gain": -10.0, "priority": 1, "interval": 0.055
	},
	&"penetration": {
		"stream": preload("res://assets/audio/hull_penetration.wav"),
		"gain": -7.0, "priority": 2, "interval": 0.055
	},
	&"shield_impact": {
		"stream": preload("res://assets/audio/shield_impact.wav"),
		"gain": -8.0, "priority": 2, "interval": 0.08
	},
	&"shield_break": {
		"stream": preload("res://assets/audio/shield_break.wav"),
		"gain": -4.0, "priority": 3, "interval": 0.08
	},
	&"explosion": {
		"stream": preload("res://assets/audio/combat_explosion.wav"),
		"gain": -8.0, "priority": 3, "interval": 0.075
	},
	&"contact": {
		"stream": preload("res://assets/audio/contact_impact.wav"),
		"gain": -9.0, "priority": 1, "interval": 0.12
	},
	&"enemy6_explosion": {
		"stream": preload("res://assets/audio/enemy6_explosion.wav"),
		"gain": -8.0, "priority": 3, "interval": 0.075
	},
	&"alternate2": {
		"stream": preload("res://assets/audio/alternate2_pulse.wav"),
		"gain": -2.0, "priority": 3, "interval": 0.1
	},
	&"alternate3": {
		"stream": preload("res://assets/audio/alternate3_launch.wav"),
		"gain": -2.0, "priority": 3, "interval": 0.1
	},
	&"energy": {
		"stream": preload("res://assets/audio/energy_pickup.wav"),
		"gain": -12.0, "priority": 1, "interval": 0.13
	},
	&"credits": {
		"stream": preload("res://assets/audio/credits_gain.wav"),
		"gain": -20.0, "priority": 1, "interval": 0.18
	},
	&"upgrade": {
		"stream": preload("res://assets/audio/upgrade_confirm.wav"),
		"gain": -5.0, "priority": 3, "interval": 0.1
	},
	&"shield_recharge": {
		"stream": preload("res://assets/audio/shield_recharge.wav"),
		"gain": -12.0, "priority": 1, "interval": 0.3
	},
	&"enemy3_heal": {
		"stream": preload("res://assets/audio/enemy3_heal.wav"),
		"gain": -12.0, "priority": 1, "interval": 0.2
	},
	&"enemy6_deploy": {
		"stream": preload("res://assets/audio/enemy6_deploy.wav"),
		"gain": -7.0, "priority": 2, "interval": 0.12
	},
	&"enemy7_pull": {
		"stream": preload("res://assets/audio/enemy7_pull.wav"),
		"gain": -8.0, "priority": 2, "interval": 0.15
	},
	&"enemy7_absorb": {
		"stream": preload("res://assets/audio/enemy7_absorb.wav"),
		"gain": -10.0, "priority": 2, "interval": 0.15
	},
	&"enemy7_charge": {
		"stream": preload("res://assets/audio/enemy7_charge.wav"),
		"gain": -6.0, "priority": 3, "interval": 0.15
	},
	&"enemy7_beam": {
		"stream": preload("res://assets/audio/enemy7_beam.wav"),
		"gain": -10.0, "priority": 3, "interval": 0.01
	},
	&"enemy7_buff": {
		"stream": preload("res://assets/audio/enemy7_buff.wav"),
		"gain": -7.0, "priority": 2, "interval": 0.1
	},
	&"enemy8_tractor": {
		"stream": preload("res://assets/audio/enemy8_tractor.wav"),
		"gain": -12.0, "priority": 3, "interval": 0.01
	},
	&"enemy8_deploy": {
		"stream": preload("res://assets/audio/enemy8_deploy.wav"),
		"gain": -5.0, "priority": 3, "interval": 0.1
	},
	&"enemy8_warning": {
		"stream": preload("res://assets/audio/enemy8_warning.wav"),
		"gain": -5.0, "priority": 3, "interval": 0.05
	},
	&"enemy8_barrage": {
		"stream": preload("res://assets/audio/enemy8_barrage.wav"),
		"gain": -9.0, "priority": 3, "interval": 0.05
	},
	&"enemy8_crystal": {
		"stream": preload("res://assets/audio/enemy8_crystal.wav"),
		"gain": -8.0, "priority": 2, "interval": 0.07
	},
	&"enemy8_system_break": {
		"stream": preload("res://assets/audio/enemy8_system_break.wav"),
		"gain": -5.0, "priority": 3, "interval": 0.1
	},
	&"enemy8_repair": {
		"stream": preload("res://assets/audio/enemy8_repair.wav"),
		"gain": -9.0, "priority": 2, "interval": 0.1
	},
}
const WORLD_LOOPS: Array[StringName] = [&"enemy7_beam", &"enemy8_tractor"]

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
	var sound_id: StringName = &""

var listener: AudioListener2D
var primary_voices: Array[Voice] = []
# Dedicated ability voices cannot interrupt primary shots or be stolen by world effects.
var dash_charge_voice: Voice
var dash_launch_voice: Voice
var laser_voice: Voice
var thruster_voice: Voice
var thrust_target: float = 0.0
var thrust_level: float = 0.0
var laser_active: bool = false
var loop_samples: Dictionary = {}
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
	laser_voice = _make_voice(true)
	thruster_voice = _make_voice(true)
	loop_samples[&"thruster"] = _loop_sample(preload("res://assets/audio/player_thruster.wav"))
	loop_samples[&"primary3"] = _loop_sample(preload("res://assets/audio/primary3_loop.wav"))
	for id: StringName in WORLD_LOOPS:
		loop_samples[id] = _loop_sample(WORLD_SOUNDS[id].stream)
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


## Play the charged wave using the reserved directional player pool.
func play_shockwave(direction: Vector2) -> void:
	var voice: Voice = _choose_voice(primary_voices, 1)
	_start_voice(voice, preload("res://assets/audio/primary2_shot.wav"),
		global_position + direction.normalized() * AIM_OFFSET, self, -3.0, 1, &"SFX")


## Copy a mono PCM sample into a seamless forward-looping stream.
## Source assets remain immutable; the loop ends at the final complete frame.
func _loop_sample(sample: AudioStreamWAV) -> AudioStreamWAV:
	var result: AudioStreamWAV = sample.duplicate()
	result.loop_mode = AudioStreamWAV.LOOP_FORWARD
	result.loop_begin = 0
	result.loop_end = result.data.size() / 2
	return result


## Start and stop the dedicated laser loop on real firing transitions; update its aim offset.
## The start and end cues use the reserved primary pool, never a new node.
func set_laser_active(active: bool, direction: Vector2 = Vector2.ZERO) -> void:
	if laser_voice == null:
		return
	var offset: Vector2 = direction.normalized() * AIM_OFFSET
	laser_voice.offset = offset
	if active == laser_active:
		return
	laser_active = active
	var voice: Voice = _choose_voice(primary_voices, 1)
	if active:
		_start_voice(voice, preload("res://assets/audio/primary3_start.wav"),
			global_position + offset, self, -5.0, 1, &"SFX")
		_start_voice(laser_voice, loop_samples[&"primary3"], global_position + offset,
			self, -11.0, 1, &"SFX", false)
	else:
		laser_voice.node.stop()
		laser_voice.source = null
		_start_voice(voice, preload("res://assets/audio/primary3_stop.wav"),
			global_position + offset, self, -7.0, 1, &"SFX")


## Set the requested propulsion intensity in [0, 1]; zero means no commanded thrust.
## This changes only the cosmetic audio target and never reads external knockback velocity.
func set_thrust_level(level: float) -> void:
	thrust_target = clampf(level, 0.0, 1.0)


## Smoothly ramp an independently pooled loop's gain and pitch with active thrust.
## Stop only after fading to zero; gliding, tractor displacement and recoil are silent.
func _update_thruster(delta: float) -> void:
	thrust_level = move_toward(thrust_level, thrust_target,
		delta * (3.0 if thrust_target > thrust_level else 5.0))
	if thrust_level <= 0.0:
		stop_thruster()
		return
	if not thruster_voice.node.playing:
		_start_voice(thruster_voice, loop_samples[&"thruster"], global_position,
			self, -48.0, 1, &"SFX", false)
	thruster_voice.node.volume_db = lerpf(-48.0, -19.0, thrust_level)
	thruster_voice.node.pitch_scale = lerpf(0.86, 1.18, thrust_level)
	_update_voice(thruster_voice, false)


## Immediately clear the propulsion loop during pause, focus loss, death or arena reset.
func stop_thruster() -> void:
	thrust_level = 0.0
	thrust_target = 0.0
	if thruster_voice != null:
		thruster_voice.node.stop()
		thruster_voice.source = null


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
	if id.ends_with("_stop"):
		var stopped_id: StringName = StringName(String(id).trim_suffix("_stop"))
		for voice: Voice in world_voices:
			if voice.sound_id == stopped_id and voice.source != null and voice.source.get_ref() == source:
				voice.node.stop()
				voice.source = null
		return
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
	var sample: AudioStream = loop_samples.get(id, sound.stream)
	_start_voice(voice, sample, origin, source, float(sound.gain),
		int(sound.priority), _distance_bus(distance, &"SFX"), not WORLD_LOOPS.has(id))
	voice.sound_id = id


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
	voice.sound_id = &""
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
	_update_voice(laser_voice, false)
	_update_thruster(delta)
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
			if WORLD_LOOPS.has(voice.sound_id):
				voice.node.stop()
	if world:
		var distance: float = listener.global_position.distance_to(voice.node.global_position)
		var bus: StringName = _distance_bus(distance, voice.node.bus)
		if voice.node.bus != bus:
			voice.node.bus = bus


## Stop primary, dash and world voices and clear cooldown/source state on death or sandbox reset.
## Reusable players remain available for the next valid shot.
func stop() -> void:
	stop_thruster()
	laser_active = false
	if laser_voice != null:
		laser_voice.node.stop()
		laser_voice.source = null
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
