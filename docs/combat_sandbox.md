# Combat Sandbox

From the main menu, select **Combat Sandbox** instead of Start. This loads a separate
test scene using the normal arena, player, HUD, enemy AI and projectiles. All weapons,
the shield and dash blades are unlocked and the ship begins with 10,000 energy.
Campaign waves, autoplay, and the shop are disabled. Spawned enemies do not count
toward campaign completion.

## Controls

- Select an enemy and a quantity (1–100). The list follows the registered enemy types.
- Select **Arena edges** and press **Spawn enemies** to spawn outside random edges.
  Alternatively, select **Pick location**, press **Spawn enemies**, and click the arena.
  Batches appear in a spaced formation near the click.
- **Spawn energy** places the chosen quantity of ordinary energy pickups at an arena click.
- Right-click or press Escape to cancel a pending placement. Placement clicks do not fire
  the ship's weapons. Hide/Show collapses or restores the sandbox panel.
- **Clear enemies / shots** removes enemies, bullets, mines and active secondary effects
  without awarding kill rewards. Existing energy pickups remain.
- **Reset ship** revives or restores health, shield, energy, heat and attack cooldowns,
  without changing the chosen weapon, player location or enemies.
- **Main menu** exits the sandbox. Starting the campaign afterward uses fresh run state.

## Verification

Run the integration test from the Godot project directory:

    godot --headless --path . res://tests/test_runner.tscn -- res://tests/combat_sandbox_test.gd

Manual visual checks: verify menu placement, panel legibility and collapse/expand,
manual and edge spawning of each enemy, normal combat input when the panel is idle,
and smooth return to the main menu. The sandbox does not change campaign difficulty,
enemy tuning, or weapon balance.
