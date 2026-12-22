# Combat Sandbox

From the main menu, select **Combat Sandbox** instead of Start. This loads a separate
test scene using the normal arena, player, HUD, enemy AI, projectiles and shop.
The ship starts with the stock gun and dash, zero credits, and 10,000 energy.
The other weapons, shield, and blades must be purchased using the ordinary shop. Campaign autoplay and progression are disabled, and the sandbox starts
without enemies.

## Controls

- **Spawn wave:** enter a wave number from 1 to 50. The normal campaign roster,
  randomized spawn order, spawn interval, simultaneous-enemy cap, and scheduled
  energy portals are used. Defeat the selected roster or clear the arena before
  starting another wave. Wave completion (including wave 50) never advances
  automatically or ends the sandbox.
- Select an enemy and a quantity (1–100). The list follows the registered enemy types.
  **Spawn enemies** adds those enemies independently of the selected wave and its
  cap. Select **Random / arena edges** to spawn outside random edges, or **Pick
  location** to click the arena and place a spaced group.
- **Spawn energy portals** opens the chosen quantity of the original animated
  portals at random in-arena locations or a clicked location. Each portal spawns
  a normal energy pickup on its usual timer, with randomized pickup motion.
- **Set energy** and **Set money:** type whole-number balances (0–1,000,000,000,000)
  and press the corresponding button. These change the live energy/credits shown
  in the original HUD. The editable fields are targets, not live counters.
- Use the normal HUD shop button between selected waves (or after clearing the
  arena) to buy real upgrades with the edited money. The shop leaves gameplay running,
  hides the sandbox panel, and blocks fresh combat/wave inputs until closed. Manually
  spawned enemies still move and can damage the ship.
- Right-click or press Escape to cancel a pending placement. Placement clicks do
  not fire the ship's weapons. Hide/Show collapses or restores the sandbox panel;
  it uses the same smooth player-proximity opacity as the other HUD controls.
- **Clear arena** cancels ongoing wave and automatic portal spawning and removes
  enemies, bullets, mines, open portals and secondary effects without awarding kill
  rewards. Already spawned energy pickups remain.
- **Reset ship** revives or restores health, shield, heat and attack cooldowns,
  while retaining edited energy, cash, purchased upgrades, weapon, position and enemies.
- **Reset progression** clears purchased equipment, upgrade levels, cash and multipliers,
  restores 10,000 energy and the stock gun and dash, and removes upgraded shots/secondary
  effects. Existing enemies, waves, pickups and ship position are retained; live pickup
  collection range and resource fields revert to stock.
- **Main menu** exits the sandbox. Starting the campaign afterward uses fresh run state.

## Verification

Run the integration test from the Godot project directory:

    godot --headless --path . res://tests/test_runner.tscn -- res://tests/combat_sandbox_test.gd

The test covers selected wave composition, capacity, cancellation, repeat selection,
final wave completion, manual spawning, portal release, real resource edits and shop
purchases, proximity fade, ship reset, full progression reset, and menu/campaign transitions.
Manual visual checks: verify menu placement, panel legibility and collapse/expand,
portal animations, manual/edge spawning of each enemy, proximity fade, and shop
visibility during waves. The sandbox does not change campaign difficulty, enemy tuning,
or weapon balance.
