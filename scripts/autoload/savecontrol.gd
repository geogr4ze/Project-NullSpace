extends Node

const SLOT_COUNT: int = 3
const VERSION: int = 1
var directory: String = "user://campaigns"
var active_slot: int = 0
var record: Dictionary = {}
var stats: Dictionary = {}
var last_error: String = ""
var streak: int = 0
var streak_remaining: float = 0.0
const PRIMARY_STATS: Array[String] = ["Default shots", "Shockwave shots", "Laser shots"]
const ALTERNATE_STATS: Array[String] = ["Dashes used", "Stun pulses used", "Gravity wells used"]

## Return the path for an individual slot; callers must validate the slot first.
func slot_path(slot: int) -> String:
	return "%s/slot_%d.save" % [directory, slot]

## Return a fresh set of run counters (actual damage and recovered points).
func new_stats() -> Dictionary:
	return {"Damage dealt": 0, "Damage taken": 0, "Hull healed": 0,
		"Shield recovered": 0, "Enemies defeated": 0, "Credits earned": 0.0,
		"Energy collected": 0, "Combat seconds": 0.0, "Credits spent": 0.0,
		"Energy consumed": 0, "Default shots": 0, "Shockwave shots": 0, "Laser shots": 0,
		"Dashes used": 0, "Stun pulses used": 0, "Gravity wells used": 0,
		"Dash kills": 0, "Stunned kills": 0, "Gravity well kills": 0, "Enhanced kills": 0,
		"Kill bonus score": 0, "Wave bonus score": 0, "Flawless waves": 0,
		"Best kill streak": 0}

## Return true only for a selected, non-sandbox campaign.
func enabled() -> bool:
	return active_slot >= 1 and active_slot <= SLOT_COUNT and not Wavecontrol.sandbox_mode

## Add a positive actual amount to a run statistic; sandbox and unsaved tests are isolated.
func add_stat(key: String, amount: float) -> void:
	if enabled() and stats.has(key) and amount > 0.0:
		stats[key] += amount

## Clear session references without deleting or changing any slot on disk.
func clear_session() -> void:
	active_slot = 0
	record = {}
	stats = new_stats()
	reset_streak()

## Validate a snapshot's required types, bounds and known purchased upgrade IDs.
func valid_snapshot(value: Variant) -> bool:
	if not value is Dictionary:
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
	for key: String in ["Damage dealt", "Damage taken", "Hull healed", "Shield recovered",
		"Enemies defeated", "Credits earned", "Energy collected", "Combat seconds"]:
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
	if file.get_error() != OK or not data is Dictionary or data.get("version") != VERSION:
		return {}
	if not data.get("ended") is bool or not valid_snapshot(data.get("auto")):
		return {}
	if not valid_snapshot(data.get("checkpoint")):
		return {}
	data.auto.stats = normalized_stats(data.auto.stats)
	data.checkpoint.stats = normalized_stats(data.checkpoint.stats)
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

## Select a new or existing campaign; refuse corrupt existing files or ended runs.
func select_slot(slot: int) -> bool:
	if slot < 1 or slot > SLOT_COUNT:
		return false
	var data: Dictionary = read_slot(slot)
	if FileAccess.file_exists(slot_path(slot)) and (data.is_empty() or data.ended):
		return false
	active_slot = slot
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
	next["ended"] = false
	next["auto"] = snapshot.duplicate(true)
	if checkpoint or not next.has("checkpoint"):
		next["checkpoint"] = snapshot.duplicate(true)
	if not write_slot(active_slot, next):
		return false
	var first_save: bool = record.is_empty()
	record = next
	if first_save:
		_remember_opened_slot(active_slot)
	return true

## Record death before displaying UI; campaign deaths replace autosave with the last checkpoint.
## Endless deaths preserve the final result metadata and block all subsequent resume attempts.
func record_death(wave: int, result: Dictionary) -> bool:
	if not enabled() or record.is_empty():
		return false
	var next: Dictionary = record.duplicate(true)
	next["ended"] = wave > Wavecontrol.max_wave
	next["final_result"] = result.duplicate(true)
	if not next.ended:
		next["auto"] = next.checkpoint.duplicate(true)
	if not write_slot(active_slot, next):
		return false
	record = next
	return true

	
## Upgrade version-one statistics in memory without invalidating existing save slots.
func normalized_stats(previous: Dictionary) -> Dictionary:
	var result: Dictionary = new_stats()
	for key: String in result:
		if previous.has(key):
			result[key] = previous[key]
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
	stats["Best kill streak"] = maxi(int(stats.get("Best kill streak", 0)), streak)
	var bonus: float = 0.0
	for pair: Array in [[dash, "Dash kills"], [stunned, "Stunned kills"],
		[gravity, "Gravity well kills"], [enhanced, "Enhanced kills"]]:
		if pair[0]:
			add_stat(pair[1], 1)
			bonus += 1.0 if pair[1] == "Enhanced kills" else 0.5
	bonus += 0.5 if streak >= 6 else (0.25 if streak >= 3 else 0.0)
	var points: int = roundi(base * minf(3.0, 1.0 + bonus))
	add_stat("Kill bonus score", points - base)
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
		add_stat("Flawless waves", 1)
	var points: int = completion + avoidance + flawless + (500 if number == 50 else 0)
	add_stat("Wave bonus score", points)
	reset_streak()
	return points
