extends Node

signal changed(key: String)

const SETTINGS_PATH: String = "user://nullspace_settings.cfg"
const HOME: String = "res://scenes/start_page.tscn"
const LEGACY_SETTINGS: Dictionary = {
	"master_volume": "master",
	"music_volume": "music",
	"sfx_volume": "sfx",
	"particle_density": "particles",
	"glow_intensity": "glow",
	"shake_intensity": "shake",
}
const DEFAULTS: Dictionary = {
	"master_volume": 100, "music_volume": 100, "sfx_volume": 100,
	"fullscreen": false, "resolution": Vector2i(1920, 1080), "vsync": true, "fps_limit": 0,
	"particle_density": 100, "glow_intensity": 100, "shake_intensity": 100,
	"show_fps": false, "damage_numbers": false, "crosshair": true
}
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1700, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440)
]
const FPS_LIMITS: Array[int] = [0, 30, 60, 120, 144, 165, 240]
const LEGACY_ACTIONS: Dictionary = {
	"fire": "Fire",
	"select_primary1": "default_shooting",
	"select_primary2": "mode1_shooting",
	"select_primary3": "mode2_shooting",
}
const ACTIONS: Dictionary = {
	"move_forward": "Move up", "move_backward": "Move down",
	"strafe_left": "Move left", "strafe_right": "Move right",
	"fire": "Fire / charge", "secondary_ability": "Alternate / pulse",
	"select_primary1": Modecontrol.DISPLAY_NAMES[0], "select_primary2": Modecontrol.DISPLAY_NAMES[1],
	"select_primary3": Modecontrol.DISPLAY_NAMES[2], "next_weapon": "Next weapon",
	"previous_weapon": "Previous weapon", "shop": "Shop",
	"next_wave": "Next wave", "auto_next_wave": "Autoplay"
}

var values: Dictionary = DEFAULTS.duplicate()
var default_bindings: Dictionary = {}
var config_path: String = SETTINGS_PATH
var persist: bool = true
# Transient presentation flag; not a preference and never written to disk.
var home_reentry: bool = false
# One-shot gameplay entry flag; never persisted.
var gameplay_entry: bool = false
# One-shot ship-only opening after the prologue; consumed by the destination HUD.
var prologue_entry: bool = false
# Runtime-only quote deck shared by successive loading screens.
var loading_quotes = preload("res://scripts/visuals/loading_quotes.gd").new()

## Capture authored bindings, initialize audio buses and distance filters, then load preferences.
## Headless runs do not read or write the player's real configuration.
func _ready() -> void:
	for action: String in ACTIONS:
		default_bindings[action] = InputMap.action_get_events(action).duplicate()
	persist = DisplayServer.get_name() != "headless"
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_ensure_distance_bus("SFXMid", 4600.0)
	_ensure_distance_bus("SFXFar", 1900.0)
	if persist:
		load_preferences()
	else:
		_apply_audio()


## Get a known preference, retaining its authored default when configuration is incomplete.
func value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


## Return a percentage setting as a nonnegative multiplier; 100 preserves authored art.
func factor(key: String) -> float:
	return float(value(key)) / 100.0


## Scale an authored cosmetic particle count without changing collision or damage.
func particle_count(base: int) -> int:
	return maxi(0, roundi(float(base) * factor("particle_density")))


## Validate a scalar preference, returning its default for malformed or unsupported values.
func _validated(key: String, candidate: Variant) -> Variant:
	var fallback: Variant = DEFAULTS[key]
	if fallback is bool:
		return candidate if candidate is bool else fallback
	if key == "resolution":
		return candidate if candidate in RESOLUTIONS else fallback
	if key == "fps_limit":
		return candidate if candidate in FPS_LIMITS else fallback
	if not (candidate is int or candidate is float) or not is_finite(float(candidate)):
		return fallback
	return clampi(roundi(float(candidate)), 0, 100)


## Apply and persist a supported preference immediately; unknown keys are ignored.
func set_value(key: String, candidate: Variant) -> void:
	if not DEFAULTS.has(key):
		return
	var validated: Variant = _validated(key, candidate)
	if values[key] == validated:
		return
	values[key] = validated
	_apply(key)
	changed.emit(key)
	save_preferences()


## Create a named child of Master only if the project has not already authored that bus.
func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


## Create a shared low-pass distance bus routed through the existing SFX volume/mute control.
## Cutoff is in Hz; retain any previously configured bus rather than duplicate its effects.
func _ensure_distance_bus(bus_name: String, cutoff: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	_ensure_bus(bus_name)
	var index: int = AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_send(index, "SFX")
	var filter: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
	filter.cutoff_hz = cutoff
	filter.resonance = 0.5
	AudioServer.add_bus_effect(index, filter)


## Convert linear sliders to decibels; zero explicitly mutes the corresponding bus.
func _apply_audio() -> void:
	for key: String in ["master_volume", "music_volume", "sfx_volume"]:
		var bus_name: String = {"master_volume": "Master", "music_volume": "Music", "sfx_volume": "SFX"}[key]
		var index: int = AudioServer.get_bus_index(bus_name)
		var volume: float = factor(key)
		AudioServer.set_bus_mute(index, is_zero_approx(volume))
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, volume)))


## Apply only the affected engine setting. Window operations are skipped in headless tests.
func _apply(key: String) -> void:
	if key in ["master_volume", "music_volume", "sfx_volume"]:
		_apply_audio()
	elif key == "fps_limit":
		Engine.max_fps = int(value(key))
	elif DisplayServer.get_name() != "headless":
		if key == "vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED
				if value("vsync") else DisplayServer.VSYNC_DISABLED)
		elif key in ["fullscreen", "resolution"]:
			var fullscreen: bool = value("fullscreen")
			var window: Window = get_window()
			window.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
			if not fullscreen:
				var usable: Vector2i = DisplayServer.screen_get_usable_rect(window.current_screen).size
				var target: Vector2i = value("resolution")
				window.size = target.min(usable) if usable.x > 0 else target


## Save only scalar preferences and primitive binding descriptions, never run state.
## Return false if writing fails; retain the live values for the current session.
func save_preferences() -> bool:
	if not persist:
		return true
	var config: ConfigFile = ConfigFile.new()
	for key: String in DEFAULTS:
		config.set_value("settings", key, values[key])
	for action: String in ACTIONS:
		var events: Array[InputEvent] = InputMap.action_get_events(action)
		if not events.is_empty():
			config.set_value("bindings", action, _encode_binding(events[0]))
	var error: Error = config.save(config_path)
	if error != OK:
		push_warning("Could not save settings: %s" % error)
	return error == OK


## Read and validate stored preferences; missing or invalid files leave stock defaults.
## Restore bindings atomically only when all saved actions are valid and unique.
func load_preferences() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(config_path) != OK:
		return
	var restored: Dictionary = {}
	var valid: bool = true
	var occupied: Array[Dictionary] = []
	for action: String in ACTIONS:
		var stored_action: String = action if config.has_section_key("bindings", action) else LEGACY_ACTIONS.get(action, action)
		if not config.has_section_key("bindings", stored_action):
			valid = false
			break
		var data: Variant = config.get_value("bindings", stored_action)
		var event: InputEvent = _decode_binding(data)
		if event == null or _encode_binding(event) in occupied:
			valid = false
			break
		occupied.append(_encode_binding(event))
		restored[action] = event
	if valid:
		for action: String in restored:
			InputMap.action_erase_events(action)
			InputMap.action_add_event(action, restored[action])
	for key: String in DEFAULTS:
		var stored_key: String = key if config.has_section_key("settings", key) else (
			LEGACY_SETTINGS.get(key, key))
		values[key] = _validated(key, config.get_value("settings", stored_key, DEFAULTS[key]))
	for key: String in DEFAULTS:
		_apply(key)
	changed.emit("all")


## Serialize a keyboard or mouse button without raw InputEvent objects or device-specific state.
func _encode_binding(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		return {"kind": "key", "code": code}
	if event is InputEventMouseButton:
		return {"kind": "mouse", "code": int(event.button_index)}
	return {}


## Restore an unmodified keyboard or mouse button; Escape is reserved for menu navigation.
func _decode_binding(data: Variant) -> InputEvent:
	if not data is Dictionary or not data.get("code") is int:
		return null
	var code: int = data["code"]
	if data.get("kind") == "key" and code > 0 and code != KEY_ESCAPE:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = code as Key
		return event
	if data.get("kind") == "mouse" and code >= MOUSE_BUTTON_LEFT and code <= MOUSE_BUTTON_XBUTTON2:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = code as MouseButton
		return event
	return null


## Replace an action with a unique supported binding. Return an explanation if rejected.
## Only unmodified keys/buttons are accepted so accidental combinations cannot lock out controls.
func rebind(action: String, source: InputEvent) -> String:
	if not ACTIONS.has(action):
		return "Unknown action"
	if source is InputEventWithModifiers and (source.alt_pressed or source.ctrl_pressed
			or source.shift_pressed or source.meta_pressed):
		return "Use a single key or mouse button"
	var data: Dictionary = _encode_binding(source)
	var event: InputEvent = _decode_binding(data)
	if event == null:
		return "Choose a key or mouse button other than Escape"
	for other: String in ACTIONS:
		if other == action:
			continue
		for existing: InputEvent in InputMap.action_get_events(other):
			if _encode_binding(existing) == data:
				return "Already assigned to " + ACTIONS[other]
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)
	changed.emit("bindings")
	save_preferences()
	return ""


## Return a readable name for an action's current event, including wheel and mouse buttons.
func binding_name(action: String) -> String:
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	if events.is_empty():
		return "Unbound"
	var event: InputEvent = events[0]
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode if event.physical_keycode else event.keycode)
	return event.as_text()


## Restore every preference and the authored controls, then persist the new defaults.
func reset_defaults() -> void:
	values = DEFAULTS.duplicate()
	for action: String in default_bindings:
		InputMap.action_erase_events(action)
		for event: InputEvent in default_bindings[action]:
			InputMap.action_add_event(action, event)
	for key: String in DEFAULTS:
		_apply(key)
	changed.emit("all")
	save_preferences()


## Return to the existing home scene, discarding only ephemeral run state on success.
## Called deferred from menu controls; cancel stale spawns and unpause before home initializes.
func return_home(tree: SceneTree) -> Error:
	var error: Error = tree.change_scene_to_file(HOME)
	if error == OK:
		home_reentry = true
		Savecontrol.clear_session()
		Wavecontrol.reset_run()
		Modecontrol.reset_run()
		Shopcontrol.reset_run()
		tree.paused = false
	return error
