extends CPUParticles2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")

## Configure outward-moving purple square particles around a hull radius in world pixels.
## Emission is controlled by the enhancement lifetime; existing particles fade on expiry.
func configure(hull_radius: float) -> void:
	emitting = false
	z_index = 2
	amount = 22
	lifetime = 0.65
	local_coords = false
	emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	emission_sphere_radius = clampf(hull_radius, 12.0, 90.0)
	direction = Vector2.UP
	spread = 180.0
	gravity = Vector2.ZERO
	initial_velocity_min = 18.0
	initial_velocity_max = 48.0
	scale_amount_min = 2.0
	scale_amount_max = 4.0
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([
		Color(Pixels.SHIELD_LIGHT, 0.9),
		Color(Pixels.SHIELD_DARK, 0.65),
		Color(Pixels.SHIELD_DARK, 0.0)
	])
	color_ramp = ramp
