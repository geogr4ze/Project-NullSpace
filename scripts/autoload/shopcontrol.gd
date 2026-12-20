extends Node

# One catalogue drives validation, pricing, the overlay, and the live stat helpers.
const TABS: Array[String] = ["Ship", "Economy", "Equipment", "Shockwave", "Heavy Armament"]
const COST_FACTORS: Array[float] = [1.0, 1.8, 3.0, 4.5, 6.5]
const UPGRADES: Dictionary = {
	"unlock_shield": {"tab": "Equipment", "group": "Ship systems", "label": "Shield",
		"cost": 75, "max": 1, "effect": "Unlocks 25 HP of rechargeable protection", "requires": ""},
	"unlock_blades": {"tab": "Equipment", "group": "Ship systems", "label": "Energy blades",
		"cost": 75, "max": 1, "effect": "Adds damage to the dash", "requires": ""},
	"unlock_mode1": {"tab": "Equipment", "group": "Combat modes", "label": "Shockwave",
		"cost": 120, "max": 1, "effect": "Unlocks the wave weapon and stun pulse", "requires": ""},
	"unlock_mode2": {"tab": "Equipment", "group": "Combat modes", "label": "Heavy Armament",
		"cost": 360, "max": 1, "effect": "Unlocks the laser and gravity well", "requires": ""},
	"hull": {"tab": "Ship", "group": "Hull and mobility", "label": "Hull capacity",
		"cost": 45, "max": 5, "effect": "+10 maximum hull HP", "requires": ""},
	"move_speed": {"tab": "Ship", "group": "Hull and mobility", "label": "Movement speed",
		"cost": 85, "max": 5, "effect": "+8% base movement speed", "requires": ""},
	"acceleration": {"tab": "Ship", "group": "Hull and mobility", "label": "Acceleration",
		"cost": 65, "max": 5, "effect": "+12% base glide acceleration", "requires": ""},
	"hull_regen": {"tab": "Ship", "group": "Hull and mobility", "label": "Hull regeneration",
		"cost": 75, "max": 5, "effect": "+15% healing frequency", "requires": ""},
	"shield": {"tab": "Ship", "group": "Shield", "label": "Shield capacity",
		"cost": 65, "max": 5, "effect": "+5 maximum shield HP", "requires": "unlock_shield"},
	"shield_regen": {"tab": "Ship", "group": "Shield", "label": "Shield regeneration",
		"cost": 75, "max": 5, "effect": "+15% regeneration frequency", "requires": "unlock_shield"},
	"shield_delay": {"tab": "Ship", "group": "Shield", "label": "Shield recharge delay",
		"cost": 80, "max": 5, "effect": "-10% initial recharge delay", "requires": "unlock_shield"},
	"weapon": {"tab": "Ship", "group": "Default gun", "label": "Shot damage",
		"cost": 120, "max": 5, "effect": "+1 damage per projectile", "requires": ""},
	"fire_rate": {"tab": "Ship", "group": "Default gun", "label": "Fire rate",
		"cost": 95, "max": 5, "effect": "+10% firing frequency", "requires": ""},
	"autofire": {"tab": "Ship", "group": "Default gun", "label": "Automatic fire",
		"cost": 75, "max": 1, "effect": "Hold left-click to repeat fire", "requires": ""},
	"accuracy": {"tab": "Ship", "group": "Default gun", "label": "Accuracy",
		"cost": 40, "max": 5, "effect": "-15% base shot spread", "requires": ""},
	"bullet_speed": {"tab": "Ship", "group": "Default gun", "label": "Projectile speed",
		"cost": 70, "max": 5, "effect": "+10% projectile speed", "requires": ""},
	"bullet_range": {"tab": "Ship", "group": "Default gun", "label": "Projectile range",
		"cost": 65, "max": 5, "effect": "+12% projectile range", "requires": ""},
	"bullet_size": {"tab": "Ship", "group": "Default gun", "label": "Projectile size",
		"cost": 65, "max": 5, "effect": "+10% projectile size", "requires": ""},
	"bullet_pierce": {"tab": "Ship", "group": "Default gun", "label": "Piercing",
		"cost": 110, "max": 3, "effect": "+1 target per projectile", "requires": ""},
	"dash_distance": {"tab": "Ship", "group": "Dash", "label": "Dash distance",
		"cost": 95, "max": 5, "effect": "+10% dash range", "requires": ""},
	"dash_speed": {"tab": "Ship", "group": "Dash", "label": "Dash speed",
		"cost": 70, "max": 5, "effect": "+10% dash speed", "requires": ""},
	"dash_charge": {"tab": "Ship", "group": "Dash", "label": "Dash charge speed",
		"cost": 70, "max": 5, "effect": "+12% charging frequency", "requires": ""},
	"dash_cooldown": {"tab": "Ship", "group": "Dash", "label": "Dash cooldown",
		"cost": 90, "max": 5, "effect": "-10% cooldown", "requires": ""},
	"dash_damage": {"tab": "Ship", "group": "Dash", "label": "Blade damage",
		"cost": 100, "max": 5, "effect": "+2 damage per blade strike", "requires": "unlock_blades"},
	"blade_size": {"tab": "Ship", "group": "Dash", "label": "Blade size",
		"cost": 65, "max": 5, "effect": "+10% blade reach", "requires": "unlock_blades"},
	"energy": {"tab": "Economy", "group": "Resources", "label": "Energy multiplier",
		"cost": 25, "max": 5, "effect": "+25% energy from pickups", "requires": ""},
	"reward": {"tab": "Economy", "group": "Resources", "label": "Money multiplier",
		"cost": 240, "max": 5, "effect": "+10% credits from enemies", "requires": ""},
	"collection": {"tab": "Economy", "group": "Resources", "label": "Collection range",
		"cost": 75, "max": 5, "effect": "+20% pickup sensor range", "requires": ""},
	"wave_damage": {"tab": "Shockwave", "group": "Wave", "label": "Wave damage",
		"cost": 125, "max": 5, "effect": "+1 damage per wave", "requires": "unlock_mode1"},
	"wave_width": {"tab": "Shockwave", "group": "Wave", "label": "Wave width",
		"cost": 90, "max": 5, "effect": "+10% crest width", "requires": "unlock_mode1"},
	"wave_range": {"tab": "Shockwave", "group": "Wave", "label": "Wave range",
		"cost": 80, "max": 5, "effect": "+12% travel range", "requires": "unlock_mode1"},
	"wave_speed": {"tab": "Shockwave", "group": "Wave", "label": "Wave speed",
		"cost": 70, "max": 5, "effect": "+10% projectile speed", "requires": "unlock_mode1"},
	"wave_charge": {"tab": "Shockwave", "group": "Wave", "label": "Wave charge speed",
		"cost": 110, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_mode1"},
	"wave_pierce": {"tab": "Shockwave", "group": "Wave", "label": "Wave piercing",
		"cost": 90, "max": 5, "effect": "+2 targets per wave", "requires": "unlock_mode1"},
	"stun_radius": {"tab": "Shockwave", "group": "Stun", "label": "Stun radius",
		"cost": 100, "max": 5, "effect": "+10% pulse radius", "requires": "unlock_mode1"},
	"stun_duration": {"tab": "Shockwave", "group": "Stun", "label": "Stun duration",
		"cost": 120, "max": 5, "effect": "+10% stun duration", "requires": "unlock_mode1"},
	"stun_cooldown": {"tab": "Shockwave", "group": "Stun", "label": "Stun cooldown",
		"cost": 100, "max": 5, "effect": "-10% cooldown", "requires": "unlock_mode1"},
	"stun_force": {"tab": "Shockwave", "group": "Stun", "label": "Repulsion force",
		"cost": 70, "max": 5, "effect": "+10% outward impulse", "requires": "unlock_mode1"},
	"stun_energy": {"tab": "Shockwave", "group": "Stun", "label": "Energy efficiency",
		"cost": 80, "max": 5, "effect": "-1 energy per pulse", "requires": "unlock_mode1"},
	"laser_damage": {"tab": "Heavy Armament", "group": "Laser", "label": "Laser damage",
		"cost": 150, "max": 5, "effect": "+1 damage per projectile", "requires": "unlock_mode2"},
	"laser_range": {"tab": "Heavy Armament", "group": "Laser", "label": "Laser range",
		"cost": 85, "max": 5, "effect": "+12% beam range", "requires": "unlock_mode2"},
	"laser_width": {"tab": "Heavy Armament", "group": "Laser", "label": "Laser width",
		"cost": 100, "max": 5, "effect": "+10% beam width", "requires": "unlock_mode2"},
	"laser_charge": {"tab": "Heavy Armament", "group": "Laser", "label": "Laser charge speed",
		"cost": 95, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_mode2"},
	"laser_turn": {"tab": "Heavy Armament", "group": "Laser", "label": "Laser turning speed",
		"cost": 105, "max": 5, "effect": "+10% heavy aim speed", "requires": "unlock_mode2"},
	"heat_capacity": {"tab": "Heavy Armament", "group": "Thermal systems", "label": "Heat capacity",
		"cost": 110, "max": 5, "effect": "+10% heat capacity", "requires": "unlock_mode2"},
	"heat_generation": {"tab": "Heavy Armament", "group": "Thermal systems", "label": "Heat efficiency",
		"cost": 120, "max": 5, "effect": "-8% heat generation", "requires": "unlock_mode2"},
	"cooling": {"tab": "Heavy Armament", "group": "Thermal systems", "label": "Cooling rate",
		"cost": 120, "max": 5, "effect": "+12% cooling rate", "requires": "unlock_mode2"},
	"anchor_radius": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well radius",
		"cost": 110, "max": 5, "effect": "+10% attraction radius", "requires": "unlock_mode2"},
	"anchor_force": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Attraction strength",
		"cost": 100, "max": 5, "effect": "+10% pull speed", "requires": "unlock_mode2"},
	"anchor_duration": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well duration",
		"cost": 100, "max": 5, "effect": "+10% active duration", "requires": "unlock_mode2"},
	"anchor_distance": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Throw distance",
		"cost": 80, "max": 5, "effect": "+10% throw range", "requires": "unlock_mode2"},
	"anchor_charge": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well charge speed",
		"cost": 90, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_mode2"},
	"anchor_cooldown": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well cooldown",
		"cost": 110, "max": 5, "effect": "-10% cooldown", "requires": "unlock_mode2"},
	"anchor_energy": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well energy efficiency",
		"cost": 80, "max": 5, "effect": "-1 energy per throw", "requires": "unlock_mode2"},
	"anchor_heat": {"tab": "Heavy Armament", "group": "Gravity well", "label": "Well heat efficiency",
		"cost": 110, "max": 5, "effect": "-8% heat generated per throw", "requires": "unlock_mode2"},
}

var shop_open: bool = false
var shopmoney: float = 0.0
var money_multi: float = 1.0
var spread: float = 0.05
var energy_multi: float = 1.0
var bought_mode1: bool = false
var bought_mode2: bool = false
var bought_shield: bool = false
var bought_blades: bool = false
var upgrade_levels: Dictionary = {}

## Restore the stock gun and dash, zero credits, and clear purchased equipment and levels.
func reset_run() -> void:
	shop_open = false
	shopmoney = 0.0
	money_multi = 1.0
	spread = 0.05
	energy_multi = 1.0
	bought_mode1 = false
	bought_mode2 = false
	bought_shield = false
	bought_blades = false
	upgrade_levels.clear()

## Return the purchased level of id, or zero for unknown and unpurchased IDs.
func upgrade_level(id: String) -> int:
	return int(upgrade_levels.get(id, 0))

## Return a linear positive stat multiplier, with the base value unchanged at level zero.
func increase(id: String, step: float) -> float:
	return 1.0 + float(upgrade_level(id)) * step

## Return a linear reduction multiplier with a positive floor; preserves the stock stat at zero.
func reduction(id: String, step: float) -> float:
	return maxf(0.1, 1.0 - float(upgrade_level(id)) * step)

## Return whether equipment is owned, using the same flags as combat mode selection.
func owns(id: String) -> bool:
	match id:
		"":
			return true
		"unlock_mode1":
			return bought_mode1
		"unlock_mode2":
			return bought_mode2
		"unlock_shield":
			return bought_shield
		"unlock_blades":
			return bought_blades
	return false

## Return whether the specified shop tab should be displayed at the current ownership state.
func tab_available(tab: String) -> bool:
	match tab:
		"Shockwave":
			return bought_mode1
		"Heavy Armament":
			return bought_mode2
	return tab in TABS

## Return whether a registered item is visible; hide upgrade tracks for unowned equipment.
func item_available(id: String) -> bool:
	return UPGRADES.has(id) and owns(UPGRADES[id]["requires"])

## Return next tier's rounded credit cost, or zero for an invalid or completed upgrade.
func upgrade_cost(id: String) -> int:
	if not UPGRADES.has(id):
		return 0
	var level: int = upgrade_level(id)
	if level >= int(UPGRADES[id]["max"]) or (id.begins_with("unlock_") and owns(id)):
		return 0
	return roundi(float(UPGRADES[id]["cost"]) * COST_FACTORS[level])

## Check shop state, equipment prerequisites, level cap, and exact available balance.
func can_buy(id: String) -> bool:
	if not shop_open or not item_available(id):
		return false
	var cost: int = upgrade_cost(id)
	return cost > 0 and shopmoney >= cost

## Commit an eligible purchase exactly once; notify HUD and the live ship after updating state.
## Invalid, locked, unaffordable, or maxed purchases have no side effects and return false.
func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	shopmoney -= upgrade_cost(id)
	upgrade_levels[id] = upgrade_level(id) + 1
	match id:
		"unlock_mode1":
			bought_mode1 = true
		"unlock_mode2":
			bought_mode2 = true
		"unlock_shield":
			bought_shield = true
		"unlock_blades":
			bought_blades = true
		"energy":
			energy_multi = increase(id, 0.25)
		"accuracy":
			spread = 0.05 * reduction(id, 0.15)
		"reward":
			money_multi = increase(id, 0.1)
	Signalbus.shop_money_changed.emit()
	Signalbus.ship_upgraded.emit(id)
	return true

## Return the finite base travel range for a player projectile, scaled by its upgrade track.
func projectile_range(mode: int) -> float:
	match mode:
		Modecontrol.DEFAULT:
			return 1000.0 * increase("bullet_range", 0.12)
		Modecontrol.MODE1:
			return 1200.0 * increase("wave_range", 0.12)
		Modecontrol.MODE2:
			return 1400.0 * increase("laser_range", 0.12)
	return 0.0

## Return the horizontal size multiplier for a configured player projectile's current mode.
func projectile_width(mode: int) -> float:
	match mode:
		Modecontrol.DEFAULT:
			return increase("bullet_size", 0.1)
		Modecontrol.MODE1:
			return increase("wave_width", 0.1)
		Modecontrol.MODE2:
			return increase("laser_width", 0.1)
	return 1.0
