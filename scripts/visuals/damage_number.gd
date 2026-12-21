extends Node2D

const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")
const DURATION: float = 0.65
const MAX_ACTIVE: int = 48
var amount: int = 0
var shield: bool = false
var age: float = 0.0

## Show actual damage above a target only when enabled, aggregating rapid same-surface
## hits into one readout. The weak reference safely becomes empty after expiration, eviction,
## or arena cleanup, so a previously freed Node never crosses a typed function boundary.
## Return the reused or new weak reference. No physics or damage is created.
static func record(target: Node2D, current: WeakRef, damage: int, on_shield: bool) -> WeakRef:
	if damage <= 0:
		return current
	if not Settingscontrol.value("damage_numbers"):
		return null
	var effect: Node2D = current.get_ref() as Node2D if current != null else null
	if not is_instance_valid(effect) or effect.is_queued_for_deletion() or effect.shield != on_shield:
		var active: Array[Node] = target.get_tree().get_nodes_in_group("damage_readouts")
		if active.size() >= MAX_ACTIVE:
			for oldest: Node in active:
				if oldest.is_queued_for_deletion():
					continue
				oldest.remove_from_group("damage_readouts")
				oldest.hide()
				oldest.queue_free()
				break
		effect = load("res://scripts/visuals/damage_number.gd").new()
		target.get_parent().add_child(effect)
		effect.add_to_group("damage_readouts")
		effect.z_index = 8
		effect.shield = on_shield
		current = weakref(effect)
	effect.amount += damage
	effect.age = 0.0
	effect.global_position = target.global_position + Vector2(0, -45)
	effect.queue_redraw()
	return current


## Drift upward and fade independently of the target; remove disabled or expired readouts.
func _process(delta: float) -> void:
	age += delta
	position.y -= 32.0 * delta
	if age >= DURATION or not Settingscontrol.value("damage_numbers"):
		queue_free()
	else:
		queue_redraw()


## Draw a centered outlined number using the HUD's font and shield/hull palette.
func _draw() -> void:
	var caption: String = str(amount)
	var size: int = 24
	var width: float = FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := Vector2(-width * 0.5, 0)
	var alpha: float = 1.0 - smoothstep(0.25, DURATION, age)
	var color: Color = Color("#75c9ff") if shield else Color("#e9edf3")
	draw_string_outline(FONT, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4,
		Color("#101318", alpha))
	draw_string(FONT, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(color, alpha))
