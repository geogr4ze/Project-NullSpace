extends Node

const EnergyPortal = preload("res://scripts/portal.gd")
var spawned: Array[RigidBody2D] = []
var failures: int = 0

## Defer tests until autoload signals and the scene tree are available.
func _ready() -> void:
	call_deferred("_run")

## Record the original spawn marker and verify visual animation cannot alter the spawn lifecycle.
func _run() -> void:
	var portal: EnergyPortal = (load("res://scenes/portal.tscn") as PackedScene).instantiate()
	portal.position = Vector2(320, 180)
	add_child(portal)
	portal.set_process(false)
	Signalbus.spawn_energy.connect(_record_pickup)
	var marker: Vector2 = portal.spawn_marker.global_position
	var before: Vector2 = portal.sprite.scale
	portal._process(0.15)
	_check(not portal.sprite.scale.is_equal_approx(before), "Portal sprite pulses")
	_check(portal.spawn_marker.global_position == marker, "Animation leaves spawn marker fixed")
	portal._on_energy_timer_timeout()
	portal._on_energy_timer_timeout()
	_check(spawned.size() == 1 and spawned[0].position == marker, "Exactly one pickup spawns")
	_check(portal.closing and portal.sprite.animation == &"Disappearing", "Portal closes on spawn")
	portal._process(0.1)
	_check(portal.closing_elapsed > 0.0, "Closing surge animates")
	await get_tree().create_timer(0.9).timeout
	_check(not is_instance_valid(portal), "Portal frees after its original closing interval")
	Signalbus.spawn_energy.disconnect(_record_pickup)
	for pickup: RigidBody2D in spawned:
		pickup.free()
	get_tree().quit(1 if failures else 0)

## Capture spawned energy without inserting it into gameplay.
func _record_pickup(pickup: RigidBody2D) -> void:
	spawned.append(pickup)

## Record a failed assertion.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
