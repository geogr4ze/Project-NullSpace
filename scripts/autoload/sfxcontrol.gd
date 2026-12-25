extends Node

const SAMPLE_RATE: int = 22050
# duration, start Hz, end Hz, noise blend, level dB, minimum interval in seconds
const CUES: Dictionary = {
	"primary1": [0.12, 880.0, 180.0, 0.26, -15.0, 0.06],
	"primary2": [0.28, 230.0, 70.0, 0.34, -13.0, 0.12],
	"primary3": [0.14, 460.0, 340.0, 0.20, -19.0, 0.11],
	"charge": [0.42, 90.0, 520.0, 0.10, -20.0, 0.20],
	"alternate1": [0.30, 110.0, 380.0, 0.65, -14.0, 0.15],
	"alternate2": [0.33, 210.0, 55.0, 0.42, -12.0, 0.15],
	"alternate3": [0.48, 150.0, 35.0, 0.34, -12.0, 0.20],
	"enemy5": [0.27, 350.0, 85.0, 0.42, -15.0, 0.07],
	"enemy6_deploy": [0.16, 210.0, 140.0, 0.25, -20.0, 0.12],
	"enemy6_explode": [0.55, 94.0, 24.0, 0.68, -11.0, 0.15],
	"enemy7": [0.44, 160.0, 290.0, 0.35, -14.0, 0.25],
	"destroy": [0.24, 180.0, 45.0, 0.70, -19.0, 0.09],
	"impact": [0.10, 150.0, 65.0, 0.60, -20.0, 0.07],
	"shield_break": [0.30, 650.0, 95.0, 0.54, -12.0, 0.15],
	"shield_regen": [0.22, 220.0, 750.0, 0.08, -21.0, 0.35],
	"pickup": [0.19, 420.0, 950.0, 0.04, -16.0, 0.08],
	"purchase": [0.21, 260.0, 680.0, 0.06, -16.0, 0.08],
	"button": [0.065, 440.0, 260.0, 0.08, -22.0, 0.05]
}
var players: Dictionary = {}
var last_played: Dictionary = {}

## Install a bounded set of original procedural SFX using the existing settings-controlled bus.
## Use always-processing playback for menu clicks; all sounds are finite one-shots.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id: String in CUES:
		var output: AudioStreamPlayer = AudioStreamPlayer.new()
		output.bus = &"SFX"
		output.stream = make_stream(CUES[id])
		output.volume_db = CUES[id][4]
		output.max_polyphony = 2
		add_child(output)
		players[id] = output
	Signalbus.shot.connect(_on_shot)
	Signalbus.secondary_energy_spent.connect(_on_alternate)
	Signalbus.shot_RG.connect(_on_railgun)
	Signalbus.mine_dispense.connect(_on_mine)
	Signalbus.kc_point.connect(_on_enemy_destroyed)
	Signalbus.energy.connect(_on_pickup)
	Signalbus.purchase_confirmed.connect(_on_purchase)
	get_tree().node_added.connect(_on_node_added)

## Produce one nonmusical sound cue with a frequency sweep and filtered, seeded noise.
## Never consume the global gameplay RNG; taper both ends to avoid clicks.
static func make_stream(spec: Array) -> AudioStreamWAV:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	var duration: float = spec[0]
	var sample_count: int = maxi(1, roundi(duration * SAMPLE_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var noise_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	noise_rng.seed = 81722
	var phase: float = 0.0
	var filtered_noise: float = 0.0
	for index: int in sample_count:
		var progress: float = float(index) / sample_count
		var frequency: float = lerpf(spec[1], spec[2], progress)
		phase += TAU * frequency / SAMPLE_RATE
		filtered_noise = lerpf(filtered_noise, noise_rng.randf_range(-1.0, 1.0), 0.23)
		var attack: float = smoothstep(0.0, 0.05, progress)
		var decay: float = pow(1.0 - progress, 2.0)
		var tone: float = 0.75 * sin(phase) + 0.18 * sin(phase * 1.98)
		var sample: float = lerpf(tone, filtered_noise, spec[3]) * attack * decay
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 32767.0))
	stream.data = data
	return stream

## Play one registered cue with a per-cue voice limit and cooldown, returning whether accepted.
## Repeated rapid projectiles or dense crowds cannot continuously stack sounds.
func play_cue(id: String) -> bool:
	if not players.has(id):
		return false
	var now: float = Time.get_ticks_msec() / 1000.0
	if last_played.has(id) and now - float(last_played[id]) < float(CUES[id][5]):
		return false
	last_played[id] = now
	if DisplayServer.get_name() != "headless":
		players[id].play()
	return true

## Map a committed primary attack to its actual selected weapon.
func _on_shot() -> void:
	play_cue("primary%d" % (Modecontrol.mode + 1))

## Play the committed alternate activation without duplicating the dash signal.
func _on_alternate() -> void:
	play_cue("alternate%d" % (Modecontrol.mode + 1))

## Play an enemy railgun launch once for each actual projectile, subject to sound limits.
func _on_railgun(_projectile: RigidBody2D) -> void:
	play_cue("enemy5")

## Play a mine deployment cue, independent of whether the mine later damages the player.
func _on_mine(_mine: RigidBody2D) -> void:
	play_cue("enemy6_deploy")

## Play a short enemy destruction cue on actual enemy death.
func _on_enemy_destroyed(_generation: int, _spawn_id: int) -> void:
	play_cue("destroy")

## Play energy collection only for actual pickups.
func _on_pickup() -> void:
	play_cue("pickup")

## Give one confirmation sound for a purchased batch, not for every queued item.
func _on_purchase() -> void:
	play_cue("purchase")

## Register ordinary button clicks across home, settings, shop and HUD scenes.
func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_on_button_pressed):
		node.pressed.connect(_on_button_pressed)

## Play an unobtrusive ordinary interface click using the same SFX volume control.
func _on_button_pressed() -> void:
	play_cue("button")
