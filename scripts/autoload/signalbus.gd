extends Node

# Cosmetic, world-space combat audio; a null source leaves the effect at its origin.
@warning_ignore("unused_signal")
signal combat_sound(id: StringName, origin: Vector2, source: Node2D)

#player signals
@warning_ignore("unused_signal")
signal shot
@warning_ignore("unused_signal")
signal hit
@warning_ignore("unused_signal")
signal energy
@warning_ignore("unused_signal")
signal secondary_energy_spent
@warning_ignore("unused_signal")
signal enemy_bullet_hit
@warning_ignore("unused_signal")
signal player_shield
@warning_ignore("unused_signal")
signal dash

#UI signals
@warning_ignore("unused_signal")
signal score(points: int)
@warning_ignore("unused_signal")
signal energy_low
@warning_ignore("unused_signal")
signal next_wave(wave_number: int)
@warning_ignore("unused_signal")
signal money(amount: int)
#enemy signals
@warning_ignore("unused_signal")
signal enemy_hit(body_hit: Node2D)
@warning_ignore("unused_signal")
signal kc_point(generation: int, spawn_id: int)
@warning_ignore("unused_signal")
signal new_enemy(enemy_type: int, generation: int, spawn_id: int)
@warning_ignore("unused_signal")
signal shot_RG(bullet: RigidBody2D)
@warning_ignore("unused_signal")
signal shield(body_hit: Node2D)
@warning_ignore("unused_signal")
signal mine_dispense(mine: RigidBody2D)
@warning_ignore("unused_signal")
signal mine_hit

#game signals
@warning_ignore("unused_signal")
signal spawn_energy(energy: RigidBody2D)
@warning_ignore("unused_signal")
signal player_death
@warning_ignore("unused_signal")
signal wave_complete(completed_wave: int)
@warning_ignore("unused_signal")
signal test_mode

@warning_ignore("unused_signal")
signal game_over(won: bool)
@warning_ignore("unused_signal")
signal shop_money_changed

@warning_ignore("unused_signal")
signal ship_upgraded(id: String)

@warning_ignore("unused_signal")
signal shop_open_changed(open: bool)

@warning_ignore("unused_signal")
signal progression_reset

@warning_ignore("unused_signal")
signal upgrades_reset(ids: Array[String])

# These values are scoped to synchronous contact notifications, preserving the
# existing parameterless signals and listeners while carrying the impact location.
var contact_position: Vector2 = Vector2.INF
var contact_direction: Vector2 = Vector2.ZERO

## Emit a legacy contact signal with world-space source and travel vector.
## Restore the previous context even for nested synchronous notifications.
func emit_contact(event: Signal, point: Vector2, direction: Vector2 = Vector2.ZERO,
		enemy: Dictionary = {}) -> void:
	var previous_enemy: Dictionary = contact_enemy
	contact_enemy = enemy
	var previous_point: Vector2 = contact_position
	var previous_direction: Vector2 = contact_direction
	contact_position = point
	contact_direction = direction
	event.emit()
	contact_enemy = previous_enemy
	contact_position = previous_point
	contact_direction = previous_direction


@warning_ignore("unused_signal")
signal purchase_confirmed

# Snapshot of the enemy responsible for a synchronous contact signal.
var contact_enemy: Dictionary = {}
