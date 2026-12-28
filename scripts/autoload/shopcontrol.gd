extends Node

# One catalogue drives validation, pricing, the overlay, and the live stat helpers.
const TABS: Array[String] = ["ship", "economy", "equipment", "primary2", "primary3"]
const TAB_NAMES: Dictionary = {"ship": "Ship", "economy": "Economy",
	"equipment": "Equipment", "primary2": Modecontrol.DISPLAY_NAMES[1], "primary3": Modecontrol.DISPLAY_NAMES[2]}
const GROUP_NAMES: Dictionary = {"ship_systems": "Ship systems", "combat_modes": "Combat modes",
	"hull_mobility": "Hull and mobility", "shield": "Shield", "primary1": Modecontrol.DISPLAY_NAMES[0],
	"alternate1": "Dash", "resources": "Resources", "primary2": "Wave",
	"alternate2": "Stun", "primary3": "Laser", "thermal": "Thermal systems",
	"alternate3": "Gravity well"}
const COST_FACTORS: Array[float] = [1.0, 1.5, 2.0, 3.0, 4.5]
const REWARD_COST_FACTORS: Array[float] = [1.0, 1.8, 3.0, 4.5, 6.5]
const UPGRADES: Dictionary = {
	"unlock_shield": {"tab": "equipment", "group": "ship_systems", "label": "Shield",
		"cost": 75, "max": 1, "effect": "Unlocks 25 HP of rechargeable protection", "requires": ""},
	"unlock_blades": {"tab": "equipment", "group": "ship_systems", "label": "Energy blades",
		"cost": 75, "max": 1, "effect": "Adds damage to the dash", "requires": ""},
	"unlock_primary2": {"tab": "equipment", "group": "combat_modes", "label": Modecontrol.DISPLAY_NAMES[1],
		"cost": 120, "max": 1, "effect": "Unlocks the wave weapon and stun pulse", "requires": ""},
	"unlock_primary3": {"tab": "equipment", "group": "combat_modes", "label": Modecontrol.DISPLAY_NAMES[2],
		"cost": 360, "max": 1, "effect": "Unlocks the laser and gravity well", "requires": ""},
	"hull": {"tab": "ship", "group": "hull_mobility", "label": "Hull capacity",
		"cost": 45, "max": 5, "effect": "+10 maximum hull HP", "requires": ""},
	"move_speed": {"tab": "ship", "group": "hull_mobility", "label": "Movement speed",
		"cost": 85, "max": 5, "effect": "+8% base movement speed", "requires": ""},
	"acceleration": {"tab": "ship", "group": "hull_mobility", "label": "Acceleration",
		"cost": 65, "max": 5, "effect": "+12% base glide acceleration", "requires": ""},
	"hull_regen": {"tab": "ship", "group": "hull_mobility", "label": "Hull regeneration",
		"cost": 75, "max": 5, "effect": "+15% healing frequency", "requires": ""},
	"shield": {"tab": "ship", "group": "shield", "label": "Shield capacity",
		"cost": 65, "max": 5, "effect": "+5 maximum shield HP", "requires": "unlock_shield"},
	"shield_regen": {"tab": "ship", "group": "shield", "label": "Shield regeneration",
		"cost": 75, "max": 5, "effect": "+15% regeneration frequency", "requires": "unlock_shield"},
	"shield_delay": {"tab": "ship", "group": "shield", "label": "Shield recharge delay",
		"cost": 80, "max": 5, "effect": "-10% initial recharge delay", "requires": "unlock_shield"},
	"primary1_damage": {"tab": "ship", "group": "primary1", "label": "Shot damage",
		"cost": 120, "max": 5, "effect": "+1 damage per projectile", "requires": ""},
	"primary1_fire_rate": {"tab": "ship", "group": "primary1", "label": "Fire rate",
		"cost": 95, "max": 5, "effect": "+10% firing frequency", "requires": ""},
	"primary1_autofire": {"tab": "ship", "group": "primary1", "label": "Automatic fire",
		"cost": 75, "max": 1, "effect": "Hold left-click to repeat fire", "requires": ""},
	"primary1_accuracy": {"tab": "ship", "group": "primary1", "label": "Accuracy",
		"cost": 40, "max": 5, "effect": "-15% base shot spread", "requires": ""},
	"primary1_speed": {"tab": "ship", "group": "primary1", "label": "Projectile speed",
		"cost": 70, "max": 5, "effect": "+10% projectile speed", "requires": ""},
	"primary1_range": {"tab": "ship", "group": "primary1", "label": "Projectile range",
		"cost": 65, "max": 5, "effect": "+12% projectile range", "requires": ""},
	"primary1_pierce": {"tab": "ship", "group": "primary1", "label": "Piercing",
		"cost": 110, "max": 3, "effect": "+1 target per projectile", "requires": ""},
	"alternate1_distance": {"tab": "ship", "group": "alternate1", "label": "Dash distance",
		"cost": 95, "max": 5, "effect": "+10% dash range", "requires": ""},
	"alternate1_speed": {"tab": "ship", "group": "alternate1", "label": "Dash speed",
		"cost": 70, "max": 5, "effect": "+10% dash speed", "requires": ""},
	"alternate1_charge": {"tab": "ship", "group": "alternate1", "label": "Dash charge speed",
		"cost": 70, "max": 5, "effect": "+12% charging frequency", "requires": ""},
	"alternate1_cooldown": {"tab": "ship", "group": "alternate1", "label": "Dash cooldown",
		"cost": 90, "max": 5, "effect": "-10% cooldown", "requires": ""},
	"alternate1_damage": {"tab": "ship", "group": "alternate1", "label": "Blade damage",
		"cost": 100, "max": 5, "effect": "+2 damage per blade strike", "requires": "unlock_blades"},
	"alternate1_blade_size": {"tab": "ship", "group": "alternate1", "label": "Blade size",
		"cost": 65, "max": 5, "effect": "+10% blade reach", "requires": "unlock_blades"},
	"energy": {"tab": "economy", "group": "resources", "label": "Energy multiplier",
		"cost": 25, "max": 5, "effect": "+25% energy from pickups", "requires": ""},
	"reward": {"tab": "economy", "group": "resources", "label": "Money multiplier",
		"cost": 240, "max": 5, "effect": "+10% credits from enemies", "requires": ""},
	"collection": {"tab": "economy", "group": "resources", "label": "Collection range",
		"cost": 75, "max": 5, "effect": "+20% pickup sensor range", "requires": ""},
	"primary2_damage": {"tab": "primary2", "group": "primary2", "label": "Wave damage",
		"cost": 125, "max": 5, "effect": "+1 damage per wave", "requires": "unlock_primary2"},
	"primary2_range": {"tab": "primary2", "group": "primary2", "label": "Wave range",
		"cost": 80, "max": 5, "effect": "+12% travel range", "requires": "unlock_primary2"},
	"primary2_speed": {"tab": "primary2", "group": "primary2", "label": "Wave speed",
		"cost": 70, "max": 5, "effect": "+10% projectile speed", "requires": "unlock_primary2"},
	"primary2_charge": {"tab": "primary2", "group": "primary2", "label": "Wave charge speed",
		"cost": 110, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_primary2"},
	"primary2_pierce": {"tab": "primary2", "group": "primary2", "label": "Wave piercing",
		"cost": 90, "max": 5, "effect": "+2 targets per wave", "requires": "unlock_primary2"},
	"alternate2_radius": {"tab": "primary2", "group": "alternate2", "label": "Stun radius",
		"cost": 100, "max": 5, "effect": "+10% pulse radius", "requires": "unlock_primary2"},
	"alternate2_duration": {"tab": "primary2", "group": "alternate2", "label": "Stun duration",
		"cost": 120, "max": 5, "effect": "+10% stun duration", "requires": "unlock_primary2"},
	"alternate2_cooldown": {"tab": "primary2", "group": "alternate2", "label": "Stun cooldown",
		"cost": 100, "max": 5, "effect": "-10% cooldown", "requires": "unlock_primary2"},
	"alternate2_force": {"tab": "primary2", "group": "alternate2", "label": "Repulsion force",
		"cost": 70, "max": 5, "effect": "+10% outward impulse", "requires": "unlock_primary2"},
	"alternate2_energy": {"tab": "primary2", "group": "alternate2", "label": "Energy efficiency",
		"cost": 80, "max": 5, "effect": "-1 energy per pulse", "requires": "unlock_primary2"},
	"primary3_damage": {"tab": "primary3", "group": "primary3", "label": "Laser damage",
		"cost": 150, "max": 5, "effect": "+1 damage per projectile", "requires": "unlock_primary3"},
	"primary3_efficiency": {"tab": "primary3", "group": "primary3", "label": "Laser efficiency",
		"cost": 120, "max": 5, "effect": "-10% base energy per projectile", "requires": "unlock_primary3"},
	"primary3_range": {"tab": "primary3", "group": "primary3", "label": "Laser range",
		"cost": 85, "max": 5, "effect": "+12% beam range", "requires": "unlock_primary3"},
	"primary3_charge": {"tab": "primary3", "group": "primary3", "label": "Laser charge speed",
		"cost": 95, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_primary3"},
	"primary3_turn": {"tab": "primary3", "group": "primary3", "label": "Laser turning speed",
		"cost": 105, "max": 5, "effect": "+10% heavy aim speed", "requires": "unlock_primary3"},
	"heat_capacity": {"tab": "primary3", "group": "thermal", "label": "Heat capacity",
		"cost": 110, "max": 5, "effect": "+10% heat capacity", "requires": "unlock_primary3"},
	"heat_generation": {"tab": "primary3", "group": "thermal", "label": "Heat efficiency",
		"cost": 120, "max": 5, "effect": "-8% heat generation", "requires": "unlock_primary3"},
	"cooling": {"tab": "primary3", "group": "thermal", "label": "Cooling rate",
		"cost": 120, "max": 5, "effect": "+12% cooling rate", "requires": "unlock_primary3"},
	"alternate3_radius": {"tab": "primary3", "group": "alternate3", "label": "Well radius",
		"cost": 110, "max": 5, "effect": "+10% attraction radius", "requires": "unlock_primary3"},
	"alternate3_force": {"tab": "primary3", "group": "alternate3", "label": "Attraction strength",
		"cost": 100, "max": 5, "effect": "+10% pull speed", "requires": "unlock_primary3"},
	"alternate3_duration": {"tab": "primary3", "group": "alternate3", "label": "Well duration",
		"cost": 100, "max": 5, "effect": "+10% active duration", "requires": "unlock_primary3"},
	"alternate3_distance": {"tab": "primary3", "group": "alternate3", "label": "Throw distance",
		"cost": 80, "max": 5, "effect": "+10% throw range", "requires": "unlock_primary3"},
	"alternate3_charge": {"tab": "primary3", "group": "alternate3", "label": "Well charge speed",
		"cost": 90, "max": 5, "effect": "+12% charging frequency", "requires": "unlock_primary3"},
	"alternate3_cooldown": {"tab": "primary3", "group": "alternate3", "label": "Well cooldown",
		"cost": 110, "max": 5, "effect": "-10% cooldown", "requires": "unlock_primary3"},
	"alternate3_energy": {"tab": "primary3", "group": "alternate3", "label": "Well energy efficiency",
		"cost": 80, "max": 5, "effect": "-1 energy per throw", "requires": "unlock_primary3"},
	"alternate3_heat": {"tab": "primary3", "group": "alternate3", "label": "Well heat efficiency",
		"cost": 110, "max": 5, "effect": "-8% heat generated per throw", "requires": "unlock_primary3"},
}

var shop_open: bool = false
var shopmoney: int = 0
var money_multi: float = 1.0
var spread: float = 0.05
var energy_multi: float = 1.0
var bought_primary2: bool = false
var bought_primary3: bool = false
var bought_shield: bool = false
var bought_blades: bool = false
var upgrade_levels: Dictionary = {}
# Navigation is run-local, not a saved-game purchase or global preference.
var shop_tab: String = "ship"
var shop_scroll_positions: Dictionary[String, int] = {}

## Change shop visibility and notify live controls without changing scene-tree pause state.
func set_shop_open(open: bool) -> void:
	if shop_open == open:
		return
	shop_open = open
	Signalbus.shop_open_changed.emit(open)

## Restore the stock gun and dash, zero credits, and clear purchased equipment and levels.
func reset_run() -> void:
	shop_open = false
	shopmoney = 0
	money_multi = 1.0
	spread = 0.05
	energy_multi = 1.0
	bought_primary2 = false
	bought_primary3 = false
	bought_shield = false
	bought_blades = false
	upgrade_levels.clear()
	shop_tab = "ship"
	shop_scroll_positions.clear()

## Remember a visible category and its clamped vertical scroll offset for this run.
func remember_shop_navigation(tab: String, offset: int) -> void:
	if tab_available(tab):
		shop_tab = tab
		shop_scroll_positions[tab] = maxi(0, offset)

## Return the stored category offset, or the top of a previously unvisited category.
func shop_scroll_position(tab: String) -> int:
	return shop_scroll_positions.get(tab, 0)

## Discard navigation for refunded equipment; keep a valid category selected.
func reconcile_shop_navigation() -> void:
	for tab: String in shop_scroll_positions.keys():
		if not tab_available(tab):
			shop_scroll_positions.erase(tab)
	if not tab_available(shop_tab):
		shop_tab = "equipment"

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
		"unlock_primary2":
			return bought_primary2
		"unlock_primary3":
			return bought_primary3
		"unlock_shield":
			return bought_shield
		"unlock_blades":
			return bought_blades
	return false

## Return whether the specified shop tab should be displayed at the current ownership state.
func tab_available(tab: String) -> bool:
	match tab:
		"primary2":
			return bought_primary2
		"primary3":
			return bought_primary3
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
	return tier_cost(id, level)

## Return the original rounded price of a zero-based tier, independent of current ownership.
## Unknown IDs and out-of-range tiers return zero; this is also the sandbox refund price.
func tier_cost(id: String, level: int) -> int:
	if not UPGRADES.has(id) or level < 0 or level >= int(UPGRADES[id]["max"]):
		return 0
	var factors: Array[float] = REWARD_COST_FACTORS if id == "reward" else COST_FACTORS
	return roundi(float(UPGRADES[id]["cost"]) * factors[level])

## Return the per-projectile energy cost at the current heat fraction, including efficiency.
## The four stock bands are capped at 14 energy; efficiency rounds to whole energy units.
func laser_energy_cost(heat_fraction: float) -> int:
	var base: int = 3
	if heat_fraction >= 0.75:
		base = 14
	elif heat_fraction >= 0.5:
		base = 10
	elif heat_fraction >= 0.375:
		base = 6
	return maxi(1, roundi(base * reduction("primary3_efficiency", 0.1)))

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
	var cost: int = upgrade_cost(id)
	shopmoney -= cost
	Savecontrol.add_stat("credits_spent", cost)
	upgrade_levels[id] = upgrade_level(id) + 1
	match id:
		"unlock_primary2":
			bought_primary2 = true
		"unlock_primary3":
			bought_primary3 = true
		"unlock_shield":
			bought_shield = true
		"unlock_blades":
			bought_blades = true
		"energy":
			energy_multi = increase(id, 0.25)
		"primary1_accuracy":
			spread = 0.05 * reduction(id, 0.15)
		"reward":
			money_multi = increase(id, 0.1)
	Signalbus.shop_money_changed.emit()
	Signalbus.ship_upgraded.emit(id)
	return true

## Check whether an owned upgrade may be reset in the open sandbox shop.
func can_reset_upgrade(id: String) -> bool:
	return Wavecontrol.sandbox_mode and shop_open and UPGRADES.has(id) and upgrade_level(id) > 0

## Reset one purchased track or equipment and its dependent tracks in the sandbox only.
## Refund each originally purchased tier, then notify the live ship and HUD once.
func reset_upgrade(id: String) -> bool:
	if not can_reset_upgrade(id):
		return false
	var reset_ids: Array[String] = [id]
	for dependent: String in UPGRADES:
		if UPGRADES[dependent]["requires"] == id and upgrade_level(dependent) > 0:
			reset_ids.append(dependent)
	for reset_id: String in reset_ids:
		for level: int in upgrade_level(reset_id):
			shopmoney += tier_cost(reset_id, level)
		upgrade_levels.erase(reset_id)
	match id:
		"unlock_primary2":
			bought_primary2 = false
			if Modecontrol.mode == Modecontrol.PRIMARY2:
				Modecontrol.set_mode(Modecontrol.PRIMARY1)
		"unlock_primary3":
			bought_primary3 = false
			if Modecontrol.mode == Modecontrol.PRIMARY3:
				Modecontrol.set_mode(Modecontrol.PRIMARY1)
		"unlock_shield":
			bought_shield = false
		"unlock_blades":
			bought_blades = false
	energy_multi = increase("energy", 0.25)
	money_multi = increase("reward", 0.1)
	spread = 0.05 * reduction("primary1_accuracy", 0.15)
	reconcile_shop_navigation()
	Signalbus.upgrades_reset.emit(reset_ids)
	Signalbus.shop_money_changed.emit()
	return true

## Return the finite base travel range for a player projectile, scaled by its upgrade track.
func projectile_range(mode: int) -> float:
	match mode:
		Modecontrol.PRIMARY1:
			return 1000.0 * increase("primary1_range", 0.12)
		Modecontrol.PRIMARY2:
			return 1200.0 * increase("primary2_range", 0.12)
		Modecontrol.PRIMARY3:
			return 1400.0 * increase("primary3_range", 0.12)
	return 0.0


## Rehydrate purchased levels and derived economy flags from a validated save before ship creation.
func restore_levels(levels: Dictionary, money: float) -> void:
	reset_run()
	upgrade_levels = levels.duplicate(true)
	shopmoney = roundi(money)
	bought_primary2 = upgrade_level("unlock_primary2") > 0
	bought_primary3 = upgrade_level("unlock_primary3") > 0
	bought_shield = upgrade_level("unlock_shield") > 0
	bought_blades = upgrade_level("unlock_blades") > 0
	money_multi = increase("reward", 0.1)
	energy_multi = increase("energy", 0.25)
	spread = 0.05 * reduction("primary1_accuracy", 0.15)

## Validate and commit a batch in catalogue prerequisite order, returning false without mutation
## for a missing prerequisite, invalid quantity or unaffordable total.
func buy_batch(selection: Dictionary) -> bool:
	if not shop_open or selection.is_empty():
		return false
	var total: int = 0
	for id: String in selection:
		if not UPGRADES.has(id) or not selection[id] is int or selection[id] <= 0:
			return false
		var requirement: String = UPGRADES[id].requires
		if not owns(requirement) and int(selection.get(requirement, 0)) != 1:
			return false
		for offset: int in selection[id]:
			var cost: int = tier_cost(id, upgrade_level(id) + offset)
			if cost <= 0:
				return false
			total += cost
	if shopmoney < total:
		return false
	for id: String in UPGRADES:
		for offset: int in int(selection.get(id, 0)):
			buy(id)
	Signalbus.purchase_confirmed.emit()
	return true
