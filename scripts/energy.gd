extends RigidBody2D

const PlayerShipScript = preload("res://scripts/player.gd")
const Bubble = preload("res://scripts/combat/harvester_bubble.gd")

var dead: bool = false
var harvester: Node2D
var bubble: Area2D
var previous_freeze: bool = false

## Start lifetime and spawn animation; play decay if the pickup is still alive.
func _ready() -> void:
	add_to_group("energy_pickups")
	Signalbus.ship_upgraded.connect(_on_ship_upgraded)
	Signalbus.upgrades_reset.connect(_on_upgrades_reset)
	Signalbus.progression_reset.connect(_refresh_collection_range)
	_refresh_collection_range()
	$KillTimer.start()
	$AnimatedSprite2D.play("Spawn")
	var decay_delay: float = maxf(0.0, $KillTimer.wait_time - 10.0)
	await get_tree().create_timer(decay_delay).timeout
	if is_inside_tree() and not dead:
		$AnimatedSprite2D.play("Decay")

## Return whether the pickup is available to either the player or a new harvester.
func available() -> bool:
	return not dead and not is_queued_for_deletion() and not is_instance_valid(harvester)

## Reserve a live pickup exclusively, freeze its movement and lifetime, and add its shield.
## Return false if it is already collected, decaying to death, or claimed by another ship.
func claim_harvest(ship: Node2D) -> bool:
	if not available() or not is_instance_valid(ship):
		return false
	harvester = ship
	previous_freeze = freeze
	set_deferred("freeze", true)
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	$KillTimer.paused = true
	bubble = Bubble.new()
	add_child(bubble)
	return true

## Release the pickup and resume collection/decay without creating extra energy.
## A projectile-broken shield immediately notifies the former owner; exit art is independent.
func release_harvest(broken_by_projectile: bool = false) -> void:
	var previous_owner: Node2D = harvester
	harvester = null
	if is_instance_valid(bubble):
		bubble.finish(broken_by_projectile)
	bubble = null
	set_deferred("freeze", previous_freeze)
	$KillTimer.paused = false
	if broken_by_projectile and is_instance_valid(previous_owner):
		if previous_owner.has_method("notify_harvest_broken"):
			previous_owner.notify_harvest_broken(self)
	_collect_if_overlapping.call_deferred()

## Consume this reserved pickup immediately without emitting the player energy signal.
## Retract its shield cosmetically; return false if the claim was broken or reassigned.
func absorb_harvest(ship: Node2D) -> bool:
	if dead or harvester != ship:
		return false
	dead = true
	if is_instance_valid(bubble):
		bubble.finish(false)
		bubble = null
	queue_free()
	return true

## If the player was already within the pickup sensor when the shield broke, collect it.
func _collect_if_overlapping() -> void:
	if not available():
		return
	for body: Node2D in $PickupArea.get_overlapping_bodies():
		_on_pickup_area_body_entered(body)

## Consume an available pickup on player contact, emit energy and queue deletion.
func _on_pickup_area_body_entered(body: Node2D) -> void:
	if available() and body is PlayerShipScript:
		dead = true
		Signalbus.energy.emit()
		queue_free()

## Mark an unclaimed pickup dead, play its death animation and delete it after five seconds.
func _on_kill_timer_timeout() -> void:
	if is_instance_valid(harvester):
		return
	dead = true
	$AnimatedSprite2D.play("Dead")
	await get_tree().create_timer(5).timeout
	queue_free()


## Resize a private copy of the existing pickup sensor; claimed Harvester pickups remain protected.
func _refresh_collection_range() -> void:
	var collider: CollisionShape2D = $PickupArea/CollisionShape2D
	if not collider.has_meta("base_shape"):
		collider.set_meta("base_shape", collider.shape)
	var base: CapsuleShape2D = collider.get_meta("base_shape")
	var shape: CapsuleShape2D = base.duplicate()
	var factor: float = Shopcontrol.increase("collection", 0.2)
	shape.height = base.height * factor
	shape.radius = base.radius * factor
	collider.set_deferred("shape", shape)

## Apply collection upgrades to already spawned pickups without changing their availability.
func _on_ship_upgraded(id: String) -> void:
	if id == "collection":
		_refresh_collection_range()

## Restore existing pickup sensors when the sandbox collection upgrade is reset.
func _on_upgrades_reset(ids: Array[String]) -> void:
	if "collection" in ids:
		_refresh_collection_range()
