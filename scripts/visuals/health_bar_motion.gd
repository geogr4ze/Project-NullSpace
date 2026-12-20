extends RefCounted

# Reach the new fill in roughly 0.2 seconds, without starting a tween per hit.
const RESPONSE: float = 24.0
const SNAP_FRACTION: float = 0.005


## Return the next display-only fill fraction for nonnegative elapsed seconds.
## Actual and maximum HP belong to gameplay; frequent changes simply retarget the same
## exponential response. Clamp both fractions and snap subpixel residuals to the target.
static func advance(current: float, health: float, maximum: float, delta: float) -> float:
	var target: float = clampf(health / maxf(maximum, 1.0), 0.0, 1.0)
	var shown: float = clampf(current, 0.0, 1.0)
	if is_equal_approx(shown, target):
		return target
	var next: float = lerpf(shown, target, 1.0 - exp(-RESPONSE * maxf(delta, 0.0)))
	return target if absf(next - target) <= SNAP_FRACTION else next
