extends CanvasLayer

const PlayerShipScript = preload("res://scripts/player.gd")
const PlayerStatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
var settings_menu: SettingsMenu
const MIN_HUD_VIEWPORT := Vector2(1400.0, 700.0)
const PROLOGUE_SHIP_HOLD: float = 0.65
var status_hud: PlayerStatusHUD

var wave_tween: Tween
var energy_warning_tween: Tween
var shutdown_tween: Tween
var original_counter_text: Array[String] = []
var original_wave_alpha: float = 0.0
var power_down: bool = false
var powering_up: bool = false
var startup_tween: Tween
var shutdown_values: Array[int] = []
var sandbox_panel: CanvasLayer
var counter_values: Array[int] = [-1, -1, -1]
var gain_totals: Array[int] = [0, 0, 0]
var gain_labels: Array[Label] = []
var gain_tweens: Dictionary = {}
var gains_enabled: bool = false

@onready var player: PlayerShipScript = $"../Player"
@onready var wave_label: Label = $wave_message

## Attach the compact status display to this screen-space HUD; preserve the existing counters.
func _ready() -> void:
	wave_label.text = ""
	wave_label.modulate.a = 0.0
	status_hud = PlayerStatusHUD.new()
	add_child(status_hud)
	status_hud.shop_row_changed.connect($combat_controls.set_shop_row_y)
	status_hud.configure(
		player, [$energy_count, $money_count, $score_count], wave_label,
		[$combat_controls/play_tab, $combat_controls/autoplay_tab, $combat_controls/shop_tab]
	)
	_create_gain_labels()
	counter_values[2] = 0
	_enable_gains.call_deferred()
	get_viewport().size_changed.connect(_layout_hud)
	_layout_hud()
	settings_menu = SettingsMenu.new()
	settings_menu.name = "settings_menu"
	settings_menu.in_game = true
	add_child(settings_menu)

## Scale the HUD as one unit when a short or narrow viewport cannot fit its normal footprint.
## Recenter the wave label and keep wave controls docked to the actual visible bottom edge.
func _layout_hud() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var fit: float = minf(1.0, minf(viewport_size.x / MIN_HUD_VIEWPORT.x,
		viewport_size.y / MIN_HUD_VIEWPORT.y))
	scale = Vector2.ONE * maxf(0.01, fit)
	_center_wave_label()
	$combat_controls._reposition_wave_tabs()

## Center the current wave message within logical HUD coordinates, including two-digit waves.
func _center_wave_label() -> void:
	wave_label.size = wave_label.get_combined_minimum_size()
	wave_label.position.x = (get_viewport().get_visible_rect().size.x / scale.x
		- wave_label.size.x) * 0.5

## Show a temporary insufficient-energy message and replace any previous warning tween.
func update_energy_low(energy: int) -> void:
	if power_down or powering_up:
		return
	$energy_count.text = str(energy) + " — Not enough energy"
	if energy_warning_tween != null and energy_warning_tween.is_valid():
		energy_warning_tween.kill()
	energy_warning_tween = create_tween()
	energy_warning_tween.tween_interval(3.0)
	energy_warning_tween.tween_callback(_restore_energy_label)

## Restore normal energy text from the live player when available.
func _restore_energy_label() -> void:
	if is_instance_valid(player):
		update_energy(player.energy)

## Display only the current wave number, replacing the previous fade animation.
func update_wave(wave: int) -> void:
	if power_down or powering_up:
		return
	wave_label.text = "Wave: %d" % wave
	_center_wave_label()
	if wave_tween != null and wave_tween.is_valid():
		wave_tween.kill()
	wave_label.modulate.a = 0.0
	wave_tween = create_tween()
	wave_tween.tween_property(wave_label, "modulate:a", 1.0, 1.0)
	wave_tween.tween_interval(2.0)
	wave_tween.tween_property(wave_label, "modulate:a", 0.0, 1.0)

## Create click-through, palette-matched gain readouts parented to the actual counter rows.
## Inheriting each row's transform and opacity keeps compact layouts and proximity fades intact.
func _create_gain_labels() -> void:
	for index: int in status_hud.counters.size():
		var parent: Label = status_hud.counters[index]
		var gain: Label = Label.new()
		gain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gain.add_theme_font_override("font", PlayerStatusHUD.FONT)
		gain.add_theme_font_size_override("font_size", 25)
		gain.add_theme_color_override("font_color", PlayerStatusHUD.COUNTER_COLORS[index])
		gain.add_theme_color_override("font_outline_color", PlayerStatusHUD.INK)
		gain.add_theme_constant_override("outline_size", 4)
		parent.add_child(gain)
		gain.hide()
		gain_labels.append(gain)


## Enable reward feedback only after initial/restored campaign values have been installed.
func _enable_gains() -> void:
	gains_enabled = true


## Remember actual counter values, showing positive deltas only during ordinary gameplay.
## Accumulate quick successive rewards and restart the fade without changing counter text.
func _record_gain(index: int, value: int) -> void:
	var previous: int = counter_values[index]
	counter_values[index] = value
	if not gains_enabled or power_down or powering_up or previous < 0 or value <= previous:
		return
	var gain: Label = gain_labels[index]
	var existing: Tween = gain_tweens.get(index)
	if existing != null and existing.is_valid():
		existing.kill()
	else:
		gain_totals[index] = 0
	gain_totals[index] += value - previous
	gain.text = "+%d" % gain_totals[index]
	gain.show()
	gain.modulate.a = 1.0
	var animation: Tween = create_tween()
	animation.tween_interval(0.65)
	animation.tween_property(gain, "modulate:a", 0.0, 0.35)
	animation.tween_callback(gain.hide)
	gain_tweens[index] = animation


## Keep gain labels next to their formatted totals when text widths or HUD layout change.
func _process(_delta: float) -> void:
	for index: int in gain_labels.size():
		var parent: Label = status_hud.counters[index]
		var gain: Label = gain_labels[index]
		gain.position = Vector2(parent.get_combined_minimum_size().x + 10.0,
			(parent.size.y - gain.get_combined_minimum_size().y) * 0.5)


## Clear cosmetic gains during shutdown and startup without altering underlying totals.
func _clear_gains() -> void:
	for index: int in gain_labels.size():
		var animation: Tween = gain_tweens.get(index)
		if animation != null and animation.is_valid():
			animation.kill()
		gain_labels[index].hide()
		gain_totals[index] = 0


## Format the supplied balance as whole-dollar HUD text beside the money icon.
func update_money(money: float) -> void:
	var credits: int = roundi(money)
	_record_gain(1, credits)
	if power_down or powering_up:
		return
	$money_count.text = "$%d" % credits

## Display energy remaining, or an out-of-energy message for nonpositive values.
func update_energy(energy: int) -> void:
	_record_gain(0, energy)
	if power_down or powering_up:
		return
	if energy <= 0:
		$energy_count.text = "0 — Out of energy"
	else:
		$energy_count.text = str(energy)

## Replace HUD score text with the supplied total.
func update_score(score: int) -> void:
	_record_gain(2, score)
	if power_down or powering_up:
		return
	$score_count.text = str(score)


## Animate a display-only systems shutdown while the arena remains paused.
## No resource, save or score writes occur; the real scene is released by the caller.
func shutdown() -> void:
	if power_down or powering_up:
		return
	power_down = true
	_clear_gains()
	original_counter_text.assign([$energy_count.text, $money_count.text, $score_count.text])
	original_wave_alpha = wave_label.modulate.a
	shutdown_values.assign([player.energy, Shopcontrol.shopmoney,
		int($score_count.text)])
	if wave_tween != null and wave_tween.is_valid():
		wave_tween.kill()
	if energy_warning_tween != null and energy_warning_tween.is_valid():
		energy_warning_tween.kill()
	$combat_controls.retract_for_shutdown()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.retract_for_shutdown()
	shutdown_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	shutdown_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	shutdown_tween.tween_method(_set_shutdown, 1.0, 0.0, 0.48)
	await shutdown_tween.finished

## Update only rendered values during either direction of the power transition.
func _set_shutdown(remaining: float) -> void:
	$energy_count.text = str(roundi(shutdown_values[0] * remaining))
	$money_count.text = "$%d" % roundi(shutdown_values[1] * remaining)
	$score_count.text = str(roundi(shutdown_values[2] * remaining))
	wave_label.modulate.a = minf(wave_label.modulate.a, remaining)
	status_hud.set_shutdown_fraction(remaining)

## Recover the pre-shutdown visual state if loading the main menu fails.
func recover_shutdown() -> void:
	if not power_down:
		return
	power_down = false
	for index: int in original_counter_text.size():
		status_hud.counters[index].text = original_counter_text[index]
	status_hud.set_shutdown_fraction(1.0)
	wave_label.modulate.a = original_wave_alpha
	$combat_controls.recover_shutdown()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.recover_shutdown()


## Reveal restored HUD values while the arena is paused, without modifying resources or saves.
## A prologue entry begins with just the live ship; an optional overlay callback returns a
## pause-processing Tween that must finish before gameplay resumes. Other entries retain timing.
func power_up(score: int, reveal_overlay: Callable = Callable()) -> void:
	var from_prologue: bool = Settingscontrol.prologue_entry
	Settingscontrol.gameplay_entry = false
	Settingscontrol.prologue_entry = false
	powering_up = true
	_clear_gains()
	Wavecontrol.startup_active = true
	get_tree().paused = true
	shutdown_values.assign([player.energy, Shopcontrol.shopmoney, score])
	status_hud.prepare_power_up()
	_set_shutdown(0.0)
	$combat_controls.prepare_power_up()
	settings_menu.blocked = true
	settings_menu.entry_revealing = true
	settings_menu.gear_requested = true
	settings_menu.gear_fraction = 0.0
	settings_menu._layout_gear()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.retract_for_shutdown()
		sandbox_panel.transition.kill()
		sandbox_panel._set_reveal(0.0)
	startup_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	startup_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if from_prologue:
		startup_tween.tween_interval(PROLOGUE_SHIP_HOLD)
	startup_tween.tween_method(_set_shutdown, 0.0, 1.0, 0.48)
	await startup_tween.finished
	await $combat_controls.reveal_for_power_up()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.recover_shutdown()
		await sandbox_panel.transition.finished
	startup_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	startup_tween.tween_method(_set_startup_gear, 0.0, 1.0, 0.20)
	await startup_tween.finished
	if reveal_overlay.is_valid():
		var overlay: Tween = reveal_overlay.call()
		await overlay.finished
	# Ignore cursor movement during the locked cinematic handoff, retaining the spawn heading.
	if from_prologue:
		player.start(player.position)
	settings_menu.entry_revealing = false
	settings_menu.blocked = false
	settings_menu._layout_gear()
	powering_up = false
	Wavecontrol.startup_active = false
	get_tree().paused = false
	update_energy(player.energy)
	update_money(Shopcontrol.shopmoney)
	update_score(score)

## Slide the settings launcher into view while its input remains disabled.
func _set_startup_gear(value: float) -> void:
	settings_menu.gear_fraction = value
	settings_menu._layout_gear()
