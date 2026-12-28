extends Node
#Test System
var test_enable: bool = false # Enable explicitly to run the test wave.
var test_random: bool = true
var selection_T: int = 5
var test_SN: int = 20
const WaveLoader = preload("res://scripts/waves/wave_loader.gd")
const WaveSpawner = preload("res://scripts/waves/wave_spawner.gd")

#Wave System
var wave: int = 1
const max_wave: int = 50
var spawnrate: float = 0.01 # in seconds
# Enemy types must be declared before the initial value.
enum {ENEMY1 = 0, ENEMY2, ENEMY3, ENEMY4, ENEMY5, ENEMY6, ENEMY7, ENEMY8}
var enemy: int = ENEMY1
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Enemy dictionary: speed, score, reward, health, and animation.
var enemies: Dictionary = {
	ENEMY1: {"id": "enemy1", "threat": 1, "enemy_speed": 0.45, "score": 1, "reward": 1, "health": 3, "enemy_skin": "enemy1"}, 
	ENEMY2: {
		"id": "enemy2",
		"threat": 2,
		"enemy_speed": 1.8,
		"speed_multiplier": 1.5,
		"score": 2,
		"reward": 3,
		"health": 2,
		"enemy_skin": "enemy2"
	},
	ENEMY3: {
		"id": "enemy3",
		"threat": 4,
		"enemy_speed": 0.1,
		"score": 4,
		"reward": 10,
		"health": 20,
		"enemy_skin": "enemy3"
	},
	ENEMY4: {"id": "enemy4", "threat": 7, "enemy_speed": 0.2, "score": 8, "reward": 30, "health": 75, "enemy_skin": "enemy4"},
	ENEMY5: {
		"id": "enemy5",
		"threat": 9,
		"enemy_speed": 0.05,
		"score": 20,
		"reward": 40,
		"health": 100,
		"enemy_skin": "enemy5"
	},
	ENEMY6: {
		"id": "enemy6",
		"threat": 6,
		"enemy_speed": 0.1,
		"score": 25,
		"reward": 35,
		"health": 50,
		"enemy_skin": "enemy6"
	},
	ENEMY7: {
		"id": "enemy7", "threat": 10, "enemy_speed": 23.0 / 60.0,
		"score": 30, "reward": 45, "health": 200, "enemy_skin": "enemy7"
	},
	ENEMY8: {
		"id": "enemy8", "threat": 75, "enemy_speed": 35.0 / 60.0,
		"score": 150, "reward": 250, "health": 650, "enemy_skin": "enemy8"
	}
}
 
## Set the currently selected enemy type number; does not spawn an enemy.
func set_type(type_number: int):
	enemy = type_number

var total_enemy_count: int
var enemy_kc: int = 0
const WAVE_FILE_PATH: String = "res://data/waves/waves.json"
var campaign: Array[Dictionary] = []
# Remaining counts keyed by registered enemy type, not fixed columns.
var enemy_per_round: Dictionary = {}
var max_alive: int = 0
var spawned_enemy_count: int = 0
var wave_threat: int = 0
var selection: int
var spawn_in_progress: bool = false
var wave_active: bool = false
var startup_active: bool = false
var finished: bool = false
# In the sandbox, each explicitly selected wave is a standalone encounter.
var sandbox_mode: bool = false
var spawn_generation: int = 0
var prepared_wave: int = 0
# IDs exist only for outstanding enemies spawned by the active wave.
var outstanding_spawns: Dictionary[int, bool] = {}

## Invalidate old spawn sequences and reset campaign state to wave one, including current enemy totals.
func reset_run() -> void:
	spawn_generation += 1
	sandbox_mode = false
	startup_active = false
	wave = 1
	enemy = ENEMY1
	selection = ENEMY1
	spawn_in_progress = false
	wave_active = false
	finished = false
	new_enemy_totals()

## Invalidate outstanding spawn coroutines and mark the run finished/inactive.
func stop_run() -> void:
	spawn_generation += 1
	wave_active = false
	spawn_in_progress = false
	finished = true
	outstanding_spawns.clear()

## Initialize an isolated sandbox run with no automatically starting wave.
func enter_sandbox() -> void:
	reset_run()
	sandbox_mode = true
	stop_run()


## Start one selected campaign roster using the normal capacity, cadence and spawn tracking.
## Return false for an invalid number, an already active wave or a non-sandbox caller.
func start_sandbox_wave(wave_number: int) -> bool:
	if startup_active or not sandbox_mode or wave_active or spawn_in_progress or Shopcontrol.shop_open:
		return false
	if wave_number < 1 or wave_number > campaign.size():
		return false
	wave = wave_number
	new_enemy_totals()
	if total_enemy_count <= 0:
		return false
	finished = false
	spawn_enemy()
	return true


## Initialize RNG, load campaign definitions, calculate totals and connect the kill-count signal.
func _ready():
	rng.randomize()
	campaign = WaveLoader.load_campaign(WAVE_FILE_PATH, enemies, max_wave)
	new_enemy_totals()
	Signalbus.kc_point.connect(kill_count)
	# Test spawning is started by Main after its signal handlers are connected.

# Wave completion is checked only when an enemy dies, not every frame.

# Collects total number of enemies that are meant to spawn
## Reset spawn/death tracking and load the current wave's counts, capacity and threat.
## Leave the wave unprepared if its definition is absent or does not match its number.
func new_enemy_totals() -> void:
	total_enemy_count = 0
	spawned_enemy_count = 0
	enemy_kc = 0
	prepared_wave = 0
	outstanding_spawns.clear()
	max_alive = 0
	wave_threat = 0
	enemy_per_round.clear()
	if wave < 1 or campaign.is_empty():
		return
	if wave > campaign.size() and not Savecontrol.enabled():
		return
	var definition: Dictionary = (campaign[wave - 1] if wave <= campaign.size()
		else endless_definition(wave))
	if int(definition["wave"]) != wave:
		push_error("Campaign definition does not match wave %d" % wave)
		return
	prepared_wave = wave
	enemy_per_round = definition["counts"].duplicate()
	total_enemy_count = definition["total"]
	wave_threat = definition["threat"]
	spawnrate = definition["spawn_interval"]
	max_alive = definition["max_alive"]

## Record a death once, only for a spawn belonging to the active campaign generation.
## Complete a selected sandbox wave in place; otherwise advance the campaign or emit victory.
func kill_count(generation: int, spawn_id: int) -> void:
	if ((test_enable and not sandbox_mode) or finished or not wave_active
			or generation != spawn_generation):
		return
	if not outstanding_spawns.erase(spawn_id):
		return
	enemy_kc += 1
	if spawned_enemy_count != total_enemy_count or enemy_kc != total_enemy_count:
		return
	var completed_wave: int = wave
	if sandbox_mode:
		stop_run()
		Signalbus.wave_complete.emit(completed_wave)
		return
	spawn_generation += 1
	spawn_in_progress = false
	wave_active = false
	if completed_wave == max_wave:
		stop_run()
		Signalbus.game_over.emit(true)
		return
	wave = completed_wave + 1
	new_enemy_totals()
	Signalbus.wave_complete.emit(completed_wave)

# Choose only from enemy types that still have spawns remaining.
## Return a random registered enemy type using the manager RNG.
func get_enemy() -> int:
	var types: Array = enemies.keys()
	return int(types[rng.randi_range(0, types.size() - 1)])

## Choose a remaining enemy type from the current wave via WaveSpawner.
func get_next_wave_enemy() -> int:
	return WaveSpawner.choose_enemy(enemy_per_round, rng)

## Return whether spawned enemies minus recorded kills leave room under max_alive.
func has_spawn_capacity() -> bool:
	return WaveSpawner.has_capacity(spawned_enemy_count, enemy_kc, max_alive)

## Return whether an unfinished, inactive wave has a valid index and positive enemy count.
## Legacy test mode disables normal waves, but not explicitly selected sandbox encounters.
func can_start_wave() -> bool:
	return (
		not finished
		and not startup_active
		and (not test_enable or sandbox_mode)
		and not wave_active
		and not Shopcontrol.shop_open
		and not spawn_in_progress
		and wave >= 1
		and (wave <= max_wave or Savecontrol.enabled())
		and prepared_wave == wave
		and total_enemy_count > 0
	)

## Start an eligible wave, emit its number and spawn its exact roster at configured intervals.
## Each spawn has a generation and ID; capacity and cancellation apply throughout.
func spawn_enemy() -> void:
	if not can_start_wave():
		return
	wave_active = true
	spawn_in_progress = true
	spawn_generation += 1
	var generation: int = spawn_generation
	Signalbus.next_wave.emit(wave)
	while (
		generation == spawn_generation and wave_active and not finished
		and spawned_enemy_count < total_enemy_count
	):
		await get_tree().create_timer(spawnrate, false).timeout
		if generation != spawn_generation or finished or not wave_active:
			return
		if not has_spawn_capacity():
			continue
		var enemy_type: int = get_next_wave_enemy()
		if enemy_type < 0:
			push_error("Wave roster exhausted before expected spawn count")
			break
		enemy_per_round[enemy_type] -= 1
		spawned_enemy_count += 1
		var spawn_id: int = spawned_enemy_count
		outstanding_spawns[spawn_id] = true
		# Mark the final spawn before emitting, in case a listener defeats it immediately.
		if spawned_enemy_count == total_enemy_count:
			spawn_in_progress = false
		Signalbus.new_enemy.emit(enemy_type, generation, spawn_id)
	if generation == spawn_generation:
		spawn_in_progress = false

# Test enemy spawns retain their explicitly selected type.
## Asynchronously spawn configured test enemies, optionally randomized; stop when the spawn generation changes or run finishes.
func test_spawn() -> void:
	spawn_generation += 1
	var generation: int = spawn_generation
	for i: int in test_SN:
		var enemy_type: int = selection_T
		if test_random:
			enemy_type = get_enemy()
		await get_tree().create_timer(0.01, false).timeout
		if generation != spawn_generation or finished:
			return
		Signalbus.new_enemy.emit(enemy_type, -1, -1)


const DISPLAY_NAMES: Array[String] = [
	"Sentinel", "Razor Wing", "Conduit", "Bastion", "S.P.E.A.R.", "O.R.B.", "R.U.I.N.", "DREADNAUGHT"
]

## Resolve a stable enemy ID to its current display name; unknown IDs use the provided fallback.
func enemy_display_name(id: String, fallback: String = "Unknown") -> String:
	for type: int in enemies:
		if enemies[type].id == id:
			return DISPLAY_NAMES[type]
	return fallback

## Build a deterministic post-campaign roster; bound concurrent and total enemies for performance.
## Hull scaling is applied separately to tracked endless enemies.
func endless_definition(number: int) -> Dictionary:
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.seed = number
	var stage: int = mini(number - max_wave, 100)
	var counts: Dictionary = campaign[-1].counts.duplicate()
	var additions: int = mini(100, stage * 4)
	for index: int in additions:
		var id: int = generator.randi_range(ENEMY1, ENEMY7)
		counts[id] += 1
	var total: int = 0
	var threat: int = 0
	for id: int in counts:
		total += counts[id]
		threat += counts[id] * int(enemies[id].threat)
	return {"wave": number, "counts": counts, "total": total, "threat": threat,
		"spawn_interval": 0.1, "max_alive": 40}
