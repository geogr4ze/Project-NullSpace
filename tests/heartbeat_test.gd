extends Node

const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const PlayerShip = preload("res://scripts/player.gd")

## Verify the visual heartbeat's threshold, cadence, visible pulse and recovery.
func _ready() -> void:
	var passed: bool = StatusHUD.heartbeat_bpm(1.0) == 0.0
	passed = passed and StatusHUD.heartbeat_bpm(0.8) == 0.0
	passed = passed and StatusHUD.heartbeat_bpm(0.79) > 0.0
	passed = passed and StatusHUD.heartbeat_bpm(0.2) > StatusHUD.heartbeat_bpm(0.5)
	passed = passed and StatusHUD.heartbeat_bpm(0.5) > StatusHUD.heartbeat_bpm(0.79)
	passed = passed and StatusHUD.heartbeat_bpm(0.0) == 0.0
	var hud: StatusHUD = StatusHUD.new()
	var ship: PlayerShip = PlayerShip.new()
	hud.player = ship
	ship.max_health = 100
	ship.health = 20
	hud._advance_heartbeat(0.05)
	passed = passed and hud.heart_scale > 1.1
	var critical_phase: float = hud.heart_phase
	hud.heart_phase = 0.0
	ship.health = 79
	hud._advance_heartbeat(0.05)
	passed = passed and hud.heart_phase < critical_phase and hud.heart_scale > 1.0
	ship.health = 80
	hud._advance_heartbeat(0.05)
	passed = passed and hud.heart_scale == 1.0 and hud.heart_phase == 0.0
	hud.free()
	ship.free()
	if not passed:
		printerr("FAIL: visual heartbeat thresholds, cadence or pulse")
	get_tree().quit(0 if passed else 1)
