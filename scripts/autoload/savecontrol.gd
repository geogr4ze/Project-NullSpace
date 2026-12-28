extends Node

const SLOT_COUNT: int = 3
const VERSION: int = 3
const EASY: String = "easy"
const NORMAL: String = "normal"
const HARD: String = "hard"
const DIFFICULTY_NAMES: Dictionary = {EASY: "Easy", NORMAL: "Normal", HARD: "Hard"}
const DIFFICULTY_DESCRIPTIONS: Dictionary = {
	EASY: "Unlimited retries from the start of the current wave.",
	NORMAL: "Restart from the last 10-wave checkpoint. Endless death is permanent.",
	HARD: "One life. Enemies deal double damage. Death permanently ends this save."
}
var directory: String = "user://campaigns"
var active_slot: int = 0
var difficulty: String = NORMAL
var record: Dictionary = {}
var stats: Dictionary = {}
var last_error: String = ""
var streak: int = 0
var streak_remaining: float = 0.0
const STAT_NAMES: Dictionary = {
	"damage_dealt": "Damage dealt",
	"damage_taken": "Damage taken",
	"hull_healed": "Hull healed",
	"shield_recovered": "Shield recovered",
	"enemies_defeated": "Enemies defeated",
	"credits_earned": "Credits earned",
	"energy_collected": "Energy collected",
	"combat_seconds": "Combat seconds",
	"credits_spent": "Credits spent",
	"energy_consumed": "Energy consumed",
	"primary1_shots": Modecontrol.DISPLAY_NAMES[0] + " shots",
	"primary2_shots": Modecontrol.DISPLAY_NAMES[1] + " shots",
	"primary3_shots": Modecontrol.DISPLAY_NAMES[2] + " shots",
	"alternate1_used": "Dashes used",
	"alternate2_used": "Stun pulses used",
	"alternate3_used": "Gravity wells used",
	"alternate1_kills": "Dash kills",
	"alternate2_kills": "Stunned kills",
	"alternate3_kills": "Gravity well kills",
	"enhanced_kills": "Enhanced kills",
	"kill_bonus_score": "Kill bonus score",
	"wave_bonus_score": "Wave bonus score",
	"flawless_waves": "Flawless waves",
	"best_kill_streak": "Best kill streak",
}
const LEGACY_STATS: Dictionary = {
	"Damage dealt": "damage_dealt",
	"Damage taken": "damage_taken",
	"Hull healed": "hull_healed",
	"Shield recovered": "shield_recovered",
	"Enemies defeated": "enemies_defeated",
	"Credits earned": "credits_earned",
	"Energy collected": "energy_collected",
	"Combat seconds": "combat_seconds",
	"Credits spent": "credits_spent",
	"Energy consumed": "energy_consumed",
	"Default shots": "primary1_shots",
	"Shockwave shots": "primary2_shots",
	"Laser shots": "primary3_shots",
	"Dashes used": "alternate1_used",
	"Stun pulses used": "alternate2_used",
	"Gravity wells used": "alternate3_used",
	"Dash kills": "alternate1_kills",
	"Stunned kills": "alternate2_kills",
	"Gravity well kills": "alternate3_kills",
	"Enhanced kills": "enhanced_kills",
	"Kill bonus score": "kill_bonus_score",
	"Wave bonus score": "wave_bonus_score",
	"Flawless waves": "flawless_waves",
	"Best kill streak": "best_kill_streak",
}
const LEGACY_UPGRADES: Dictionary = {
	"unlock_mode1": "unlock_primary2",
	"unlock_mode2": "unlock_primary3",
	"weapon": "primary1_damage",
	"fire_rate": "primary1_fire_rate",
	"autofire": "primary1_autofire",
	"accuracy": "primary1_accuracy",
	"bullet_speed": "primary1_speed",
	"bullet_range": "primary1_range",
	"bullet_pierce": "primary1_pierce",
	"blade_size": "alternate1_blade_size",
	"dash_distance": "alternate1_distance",
	"dash_speed": "alternate1_speed",
	"dash_charge": "alternate1_charge",
	"dash_cooldown": "alternate1_cooldown",
	"dash_damage": "alternate1_damage",
	"wave_damage": "primary2_damage",
	"wave_range": "primary2_range",
	"wave_speed": "primary2_speed",
	"wave_charge": "primary2_charge",
	"wave_pierce": "primary2_pierce",
	"stun_radius": "alternate2_radius",
	"stun_duration": "alternate2_duration",
	"stun_cooldown": "alternate2_cooldown",
	"stun_force": "alternate2_force",
	"stun_energy": "alternate2_energy",
	"laser_damage": "primary3_damage",
	"laser_efficiency": "primary3_efficiency",
	"laser_range": "primary3_range",
	"laser_charge": "primary3_charge",
	"laser_turn": "primary3_turn",
	"anchor_radius": "alternate3_radius",
	"anchor_force": "alternate3_force",
	"anchor_duration": "alternate3_duration",
	"anchor_distance": "alternate3_distance",
	"anchor_charge": "alternate3_charge",
	"anchor_cooldown": "alternate3_cooldown",
	"anchor_energy": "alternate3_energy",
	"anchor_heat": "alternate3_heat",
}
const PRIMARY_STATS: Array[String] = ["primary1_shots", "primary2_shots", "primary3_shots"]
const ALTERNATE_STATS: Array[String] = ["alternate1_used", "alternate2_used", "alternate3_used"]

## Return the path for an individual slot; callers must validate the slot first.
func slot_path(slot: int) -> String:
	return "%s/slot_%d.save" % [directory, slot]

## Return a fresh set of run counters (actual damage and recovered points).
func new_stats() -> Dictionary:
	return {"damage_dealt": 0, "damage_taken": 0, "hull_healed": 0,
		"shield_recovered": 0, "enemies_defeated": 0, "credits_earned": 0,
		"energy_collected": 0, "combat_seconds": 0.0, "credits_spent": 0,
		"energy_consumed": 0, "primary1_shots": 0, "primary2_shots": 0, "primary3_shots": 0,
		"alternate1_used": 0, "alternate2_used": 0, "alternate3_used": 0,
		"alternate1_kills": 0, "alternate2_kills": 0, "alternate3_kills": 0, "enhanced_kills": 0,
		"kill_bonus_score": 0, "wave_bonus_score": 0, "flawless_waves": 0,
		"best_kill_streak": 0}

## Return true only for a selected, non-sandbox campaign.
func enabled() -> bool:
	return active_slot >= 1 and active_slot <= SLOT_COUNT and not Wavecontrol.sandbox_mode

## Add a positive actual amount to a run statistic; sandbox and unsaved tests are isolated.
func add_stat(key: String, amount: float) -> void:
	if enabled() and stats.has(key) and amount > 0.0:
		if key in ["credits_earned", "credits_spent"]:
			stats[key] = roundi(stats[key]) + roundi(amount)
		else:
			stats[key] += amount

## Clear session references without deleting or changing any slot on disk.
func clear_session() -> void:
	active_slot = 0
	difficulty = NORMAL
	record = {}
	stats = new_stats()
	reset_streak()

## Translate old display-text statistics and upgrade IDs without dropping unknown keys.
## Reject ambiguous duplicate identifiers; no disk writes occur during migration.
func _canonical_snapshot(snapshot: Variant) -> Dictionary:
	if not snapshot is Dictionary:
		return {}
	var result: Dictionary = snapshot.duplicate(true)
	for section: String in ["levels", "stats"]:
		if not result.get(section) is Dictionary:
			return {}
		var aliases: Dictionary = LEGACY_UPGRADES if section == "levels" else LEGACY_STATS
		var translated: Dictionary = {}
		for key: Variant in result[section]:
			var canonical: Variant = aliases.get(key, key)
			if translated.has(canonical):
				return {}
			translated[canonical] = result[section][key]
		result[section] = translated
	# Legacy balances use floats; reject invalid values before converting.
	var money: Variant = result.get("money")
	if (money is int or money is float) and is_finite(float(money)) and money >= 0:
		result.money = roundi(money)
	return result

## Validate a snapshot's required types, bounds and known purchased upgrade IDs.
func valid_snapshot(value: Variant) -> bool:
	value = _canonical_snapshot(value)
	if value.is_empty():
		return false
	for key: String in ["wave", "health", "shield", "energy", "score", "mode"]:
		if not value.get(key) is int or value[key] < 0:
			return false
	if value.wave < 1 or value.health <= 0 or value.mode > 2:
		return false
	if not (value.get("money") is float or value.get("money") is int):
		return false
	if not is_finite(float(value.money)) or value.money < 0:
		return false
	for key: String in ["hit_delay", "hull_wait", "shield_wait"]:
		var amount: Variant = value.get(key, 0.0)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or amount < 0:
			return false
	if not value.get("levels") is Dictionary or not value.get("stats") is Dictionary:
		return false
	for id: Variant in value.levels:
		if not Shopcontrol.UPGRADES.has(id) or not value.levels[id] is int:
			return false
		if value.levels[id] < 0 or value.levels[id] > Shopcontrol.UPGRADES[id].max:
			return false
		var requirement: String = Shopcontrol.UPGRADES[id].requires
		if not requirement.is_empty() and value.levels.get(requirement, 0) == 0:
			return false
	for key: String in ["damage_dealt", "damage_taken", "hull_healed", "shield_recovered",
		"enemies_defeated", "credits_earned", "energy_collected", "combat_seconds"]:
		if not value.stats.has(key):
			return false
	for key: String in new_stats():
		var amount: Variant = value.stats.get(key, 0)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or amount < 0:
			return false
	return true

## Read a versioned slot without deserializing objects; invalid or missing saves return empty.
func read_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return {}
	var file: FileAccess = FileAccess.open(slot_path(slot), FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = file.get_var(false)
	if file.get_error() != OK or not data is Dictionary or data.get("version") not in [1, 2, VERSION]:
		return {}
	if not data.get("ended") is bool:
		return {}
	var mode: Variant = data.get("difficulty", NORMAL)
	if not mode is String or not DIFFICULTY_NAMES.has(mode):
		return {}
	data.difficulty = mode
	for section: String in ["auto", "checkpoint"]:
		var snapshot: Dictionary = _canonical_snapshot(data.get(section))
		if not valid_snapshot(snapshot):
			return {}
		snapshot.stats = normalized_stats(snapshot.stats)
		data[section] = snapshot
	data["version"] = VERSION
	if data.get("final_result") is Dictionary:
		if data.final_result.get("stats") is Dictionary:
			data.final_result.stats = normalized_stats(data.final_result.stats)
		var old_name: String = str(data.final_result.get("killer", ""))
		var type: int = Wavecontrol.DISPLAY_NAMES.find(old_name)
		if type >= 0:
			data.final_result.killer = Wavecontrol.enemies[type].id
	return data

## Persist an entire slot atomically through a sibling temporary file.
## Never overwrite the previous slot if opening or writing the temporary file fails.
func write_slot(slot: int, data: Dictionary) -> bool:
	if slot < 1 or slot > SLOT_COUNT:
		return false
	last_error = ""
	var error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		last_error = "Unable to create save directory."
		return false
	var path: String = slot_path(slot)
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		last_error = "Unable to write save file."
		return false
	data["updated"] = Time.get_datetime_string_from_system()
	file.store_var(data, false)
	file.flush()
	error = file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		last_error = "Unable to replace save file."
		DirAccess.remove_absolute(temporary)
		return false
	return true

## Return the most recently opened valid campaign, or zero for a missing/ended/corrupt slot.
## The pointer is independent of preferences and is validated against the actual save record.
func last_opened_slot() -> int:
	var file: FileAccess = FileAccess.open(directory.path_join("last_slot"), FileAccess.READ)
	if file == null:
		return 0
	var slot: int = int(file.get_8())
	if file.get_error() != OK or slot < 1 or slot > SLOT_COUNT:
		return 0
	var data: Dictionary = read_slot(slot)
	return slot if not data.is_empty() and not data.ended else 0

## Remember a valid opened slot with an atomic, optional metadata write.
## Failure does not invalidate or change the underlying campaign save.
func _remember_opened_slot(slot: int) -> void:
	var path: String = directory.path_join("last_slot")
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_8(slot)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)

## Select a campaign; use the requested difficulty only for a new slot.
## Existing slots retain their persisted mode. Refuse corrupt or ended saves.
func select_slot(slot: int, new_difficulty: String = NORMAL) -> bool:
	if slot < 1 or slot > SLOT_COUNT or not DIFFICULTY_NAMES.has(new_difficulty):
		return false
	var data: Dictionary = read_slot(slot)
	if FileAccess.file_exists(slot_path(slot)) and (data.is_empty() or data.ended):
		return false
	active_slot = slot
	difficulty = new_difficulty if data.is_empty() else data.difficulty
	record = data
	stats = new_stats() if data.is_empty() else normalized_stats(data.auto.stats)
	if not data.is_empty():
		_remember_opened_slot(slot)
	reset_streak()
	return true

## Delete a selected slot explicitly; return success if already empty.
func delete_slot(slot: int) -> bool:
	if slot < 1 or slot > SLOT_COUNT:
		return false
	if not FileAccess.file_exists(slot_path(slot)):
		return true
	return DirAccess.remove_absolute(slot_path(slot)) == OK

## Save a stable between-wave snapshot; initialize or advance the separate death checkpoint.
func save_snapshot(snapshot: Dictionary, checkpoint: bool = false) -> bool:
	if not enabled() or record.get("ended", false) or not valid_snapshot(snapshot):
		return false
	var next: Dictionary = record.duplicate(true)
	next["version"] = VERSION
	next["difficulty"] = difficulty
	next["ended"] = false
	next["auto"] = _canonical_snapshot(snapshot)
	if checkpoint or not next.has("checkpoint"):
		next["checkpoint"] = next.auto.duplicate(true)
	if not write_slot(active_slot, next):
		return false
	var first_save: bool = record.is_empty()
	record = next
	if first_save:
		_remember_opened_slot(active_slot)
	return true

## Persist death before displaying results. Easy retains the exact start-of-wave autosave;
## Normal restores its ten-wave checkpoint until endless; Hard always ends the slot.
## All modes preserve final result statistics; ended slots cannot be resumed.
func record_death(wave: int, result: Dictionary) -> bool:
	if not enabled() or record.is_empty():
		return false
	var next: Dictionary = record.duplicate(true)
	next["ended"] = difficulty == HARD or (difficulty == NORMAL and wave > Wavecontrol.max_wave)
	next["final_result"] = result.duplicate(true)
	if not next.ended and difficulty == NORMAL:
		next["auto"] = next.checkpoint.duplicate(true)
	if not write_slot(active_slot, next):
		return false
	record = next
	return true

	
## Return the incoming damage multiplier only for an active Hard campaign.
## Tutorial, sandbox and unsaved test runs always retain ordinary damage.
func damage_multiplier() -> int:
	return 2 if enabled() and not Wavecontrol.test_enable and difficulty == HARD else 1

## Return canonical counters, translating prior display keys and initializing missing counters.
func normalized_stats(previous: Dictionary) -> Dictionary:
	var result: Dictionary = new_stats()
	for legacy: String in LEGACY_STATS:
		var key: String = LEGACY_STATS[legacy]
		if previous.has(key):
			result[key] = previous[key]
		elif previous.has(legacy):
			result[key] = previous[legacy]
	for key: String in ["credits_earned", "credits_spent"]:
		var amount: Variant = result[key]
		if (amount is int or amount is float) and is_finite(float(amount)) and amount >= 0:
			result[key] = roundi(amount)
		else:
			result[key] = 0
	return result

## Clear the transient kill streak at wave boundaries; best streak is persisted separately.
func reset_streak() -> void:
	streak = 0
	streak_remaining = 0.0

## Elapse the three-second kill window in active combat only.
func tick_streak(delta: float) -> void:
	streak_remaining = maxf(0.0, streak_remaining - delta)
	if streak_remaining == 0.0:
		streak = 0

## Score one tracked kill using additive ability, enhancement and short streak bonuses.
## Noncampaign or untracked encounters retain the legacy base score.
func score_kill(base: int, dash: bool, stunned: bool, gravity: bool, enhanced: bool) -> int:
	if not enabled() or not Wavecontrol.wave_active:
		return base
	streak += 1
	streak_remaining = 3.0
	stats["best_kill_streak"] = maxi(int(stats.get("best_kill_streak", 0)), streak)
	var bonus: float = 0.0
	for pair: Array in [[dash, "alternate1_kills"], [stunned, "alternate2_kills"],
		[gravity, "alternate3_kills"], [enhanced, "enhanced_kills"]]:
		if pair[0]:
			add_stat(pair[1], 1)
			bonus += 1.0 if pair[1] == "enhanced_kills" else 0.5
	bonus += 0.5 if streak >= 6 else (0.25 if streak >= 3 else 0.0)
	var points: int = roundi(base * minf(3.0, 1.0 + bonus))
	add_stat("kill_bonus_score", points - base)
	return points

## Return wave completion, damage avoidance, flawless and one-time campaign victory points.
## Damage is measured in actual hull/shield points against the ship's starting total capacity.
func score_wave(number: int, damage: float, capacity: int) -> int:
	if not enabled():
		return 0
	var completion: int = number * 5
	var avoidance: int = roundi(completion * (1.0 - clampf(damage / maxf(1.0, capacity), 0.0, 1.0)))
	var flawless: int = 0
	if damage == 0.0:
		flawless = roundi(completion * 0.5)
		add_stat("flawless_waves", 1)
	var points: int = completion + avoidance + flawless + (500 if number == 50 else 0)
	add_stat("wave_bonus_score", points)
	reset_streak()
	return points
