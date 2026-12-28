shader_type canvas_item;
render_mode unshaded, blend_disabled;

const int MAX_LENSES = 8;
const float PIXEL_GRID = 3.0;
const float SHOCK_TIME = 0.22;
const float MAX_WARP = 72.0;

uniform sampler2D battlefield : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 viewport_size = vec2(1920.0, 1080.0);
uniform vec2 shake_pixels = vec2(0.0);
uniform int lens_count = 0;
// Each lens contains its logical screen center, exact blast radius and elapsed time.
uniform vec4 lenses[8];

void fragment() {
	// Sampling the shifted battlefield moves only its rendered image, not the camera.
	vec2 point = SCREEN_UV * viewport_size + shake_pixels;
	vec2 warp = vec2(0.0);
	float aberration = 0.0;
	float violet = 0.0;
	for (int i = 0; i < MAX_LENSES; i++) {
		if (i >= lens_count) {
			break;
		}
		vec4 lens = lenses[i];
		vec2 offset = point - lens.xy;
		float radius = max(lens.z, 0.001);
		float distance_sq = dot(offset, offset);
		if (distance_sq >= radius * radius) {
			continue;
		}
		float r = sqrt(distance_sq) / radius;
		// Quantize the displacement, not the sampled texture, for stepped pixel lensing.
		vec2 cell = floor(offset / PIXEL_GRID + 0.5) * PIXEL_GRID;
		vec2 radial = cell / max(length(cell), PIXEL_GRID);
		vec2 tangent = vec2(-radial.y, radial.x);
		float edge = 1.0 - smoothstep(0.78, 1.0, r);
		float envelope = smoothstep(0.0, 0.18, r) * edge;
		float implode = smoothstep(1.0, 1.97, lens.w);
		float shock = clamp(lens.w / SHOCK_TIME, 0.0, 1.0);
		float front = mix(0.12, 1.0, shock);
		float band = 1.0 - smoothstep(0.015, 0.18, abs(r - front));
		float shock_force = band * (1.0 - shock) * edge;

		// Sampling outward folds the apparent image toward the singularity. A
		// tangential component bends nearby stars and silhouettes around its core.
		float radial_strength = radius * (0.22 + 0.17 * implode) * envelope;
		float tangent_strength = radius * (0.16 + 0.07 * implode) * envelope * (1.0 - r);
		warp += radial * (radial_strength + radius * 0.29 * shock_force);
		warp += tangent * tangent_strength;
		aberration = max(aberration, envelope * 0.65 + shock_force);
		violet = max(violet, shock_force * 0.15 + envelope * 0.035);
	}
	// Overlapping explosions cannot multiply the displacement without bound.
	float magnitude = length(warp);
	warp *= min(1.0, MAX_WARP / max(magnitude, 0.001));
	vec2 half_texel = SCREEN_PIXEL_SIZE * 0.5;
	vec2 sample_uv = clamp((point + warp) / viewport_size, half_texel, 1.0 - half_texel);
	vec3 color = texture(battlefield, sample_uv).rgb;
	if (magnitude > 0.5 && aberration > 0.01) {
		vec2 split = warp / max(length(warp), 0.001) * min(3.0, aberration * 4.0);
		vec2 split_uv = split / viewport_size;
		color.r = texture(battlefield, clamp(sample_uv + split_uv,
			half_texel, 1.0 - half_texel)).r;
		color.b = texture(battlefield, clamp(sample_uv - split_uv,
			half_texel, 1.0 - half_texel)).b;
	}
	color = mix(color, vec3(0.59, 0.28, 1.0), violet);
	COLOR = vec4(color, 1.0);
}
