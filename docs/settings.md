# Game settings

The home screen's existing Settings button opens the same opaque, top-down holographic menu
as the in-game pixel gear or Escape. The gear is hidden above the upper-right corner,
slides down on cursor proximity, and only captures clicks once fully exposed. The sandbox
reserves a stable slot above its controls so the two do not overlap. During campaign and
sandbox play, the settings menu pauses the arena, including reinforcement and autoplay timers. Resume restores gameplay
after the closing animation. The upgrade shop retains its own Escape input and its live arena.
The sandbox's original Exit button and the settings Return to main menu action both require
confirmation. Confirming returns to the home page through the HUD shutdown. The result
screen's single Quit to menu action follows that same shutdown and never closes the application.
Only the home screen has an application Quit button, directly beneath the Settings gear.
Its compact hologram asks “Exit NullSpace?”; Cancel or Escape retracts it, while a second
explicit Quit closes the application after the closing animation. The launcher shares the
gear's responsive scale and appears only when home navigation is available.

Settings are stored separately at `user://nullspace_settings.cfg`, not in a campaign save.
Audio includes master, music and SFX buses with linear volume sliders and mute at 0%.
Sliders have bordered tracks, blue progress fills, square handles and percentages; toggles
use compact labeled ON/OFF pixel switches.
Authored combat effects use the SFX bus, with shared mid/far distance filters.
Procedural sound effects remain removed; there is no music or prologue soundtrack yet.
Future AudioStreamPlayers should be
routed to Music or SFX. Display settings include windowed resolution, fullscreen, VSync and
FPS limit. Resolution changes are applied in windowed mode and clamped to the available screen.
Graphics settings scale combat and dash trails, impact sparks, laser particles and destruction sparks,
the existing ship halos, and the visual-only battlefield shake. Core weapon silhouettes,
shield ripples, collision geometry, damage and other gameplay telegraphs remain intact.
Gameplay offers an FPS counter beside the hull bar with its exact proximity fading and
responsive scale, optional aggregated damage numbers (default off), and the
custom crosshair toggle (the system pointer remains visible when disabled).
The Controls tab supports the existing gameplay action bindings, including mouse buttons
and wheel directions. Conflicts are rejected; Escape is reserved. Reset settings restores
all authored values and bindings, without changing any run progression or credits.

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/settings_menu_test.gd`.
The test uses an isolated settings configuration, checks audio buses, rebinding/persistence,
responsive layouts, gear animation and hit testing, FPS proximity visibility, safe damage
readout recreation after expiration/eviction, pause/resume, visual preferences and home transition.
Fullscreen behavior, display scaling, authored audio playback, and presentation
should also be tested in a real graphical session.
