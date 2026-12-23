extends CanvasLayer

const PlayerShipScript = preload("res://scripts/player.gd")
const PlayerStatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
var settings_menu: SettingsMenu
const MIN_HUD_VIEWPORT := Vector2(1400.0, 700.0)
var status_hud: PlayerStatusHUD

var wave_tween: Tween
var energy_warning_tween: Tween
var shutdown_tween: Tween
var original_counter_text: Array[String] = []
var original_wave_alpha: float = 0.0
var power_down: bool = false
var shutdown_values: Array[int] = []
var sandbox_panel: CanvasLayer

@onready var player: PlayerShipScript = $"../Player"
@onready var wave_label: Label = $NextWaveMessage

## Attach the compact status display to this screen-space HUD; preserve the existing counters.
func _ready() -> void:
	wave_label.text = ""
	wave_label.modulate.a = 0.0
	status_hud = PlayerStatusHUD.new()
	add_child(status_hud)
	status_hud.shop_row_changed.connect($Buttons.set_shop_row_y)
	status_hud.configure(
		player, [$EnergyCount, $MoneyCount, $ScoreCount], wave_label,
		[$Buttons/Play_PauseTab, $Buttons/AutoPlayTab, $Buttons/ShopTab]
	)
	get_viewport().size_changed.connect(_layout_hud)
	_layout_hud()
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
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
	$Buttons._reposition_wave_tabs()

## Center the current wave message within logical HUD coordinates, including two-digit waves.
func _center_wave_label() -> void:
	wave_label.size = wave_label.get_combined_minimum_size()
	wave_label.position.x = (get_viewport().get_visible_rect().size.x / scale.x
		- wave_label.size.x) * 0.5

## Show a temporary insufficient-energy message and replace any previous warning tween.
func update_energy_low(energy: int) -> void:
	if power_down:
		return
	$EnergyCount.text = str(energy) + " — Not enough energy"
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
	if power_down:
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

## Format the supplied balance as whole-dollar HUD text beside the money icon.
func update_money(money: float) -> void:
	if power_down:
		return
	$MoneyCount.text = "$%d" % int(money)

## Display energy remaining, or an out-of-energy message for nonpositive values.
func update_energy(energy: int) -> void:
	if power_down:
		return
	if energy <= 0:
		$EnergyCount.text = "0 — Out of energy"
	else:
		$EnergyCount.text = str(energy)

## Replace HUD score text with the supplied total.
func update_score(score: int) -> void:
	if power_down:
		return
	$ScoreCount.text = str(score)


## Animate a display-only systems shutdown while the arena remains paused.
## No resource, save or score writes occur; the real scene is released by the caller.
func shutdown() -> void:
	if power_down:
		return
	power_down = true
	original_counter_text.assign([$EnergyCount.text, $MoneyCount.text, $ScoreCount.text])
	original_wave_alpha = wave_label.modulate.a
	shutdown_values.assign([player.energy, int(Shopcontrol.shopmoney),
		int($ScoreCount.text)])
	if wave_tween != null and wave_tween.is_valid():
		wave_tween.kill()
	if energy_warning_tween != null and energy_warning_tween.is_valid():
		energy_warning_tween.kill()
	$Buttons.retract_for_shutdown()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.retract_for_shutdown()
	shutdown_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	shutdown_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	shutdown_tween.tween_method(_set_shutdown, 1.0, 0.0, 0.48)
	await shutdown_tween.finished

## Update only rendered values, preserving their existing formatting, font and color.
func _set_shutdown(remaining: float) -> void:
	$EnergyCount.text = str(roundi(shutdown_values[0] * remaining))
	$MoneyCount.text = "$%d" % roundi(shutdown_values[1] * remaining)
	$ScoreCount.text = str(roundi(shutdown_values[2] * remaining))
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
	$Buttons.recover_shutdown()
	if is_instance_valid(sandbox_panel):
		sandbox_panel.recover_shutdown()
