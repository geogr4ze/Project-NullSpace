# Game settings

The home screen's existing Settings button opens the same opaque, top-down holographic menu
as the in-game HUD Settings button or Escape. During campaign and sandbox play the settings
menu pauses the arena, including reinforcement and autoplay timers. Resume restores gameplay
after the closing animation. The upgrade shop retains its own Escape input and its live arena.
The sandbox's original Exit button and the settings Return to main menu action both require
confirmation. Confirming ends the current run; game-over also offers Return to main menu.
The home Saves button remains disabled until actual save/resume functionality is implemented.

Settings are stored separately at `user://nullspace_settings.cfg`, not in a campaign save.
Audio includes master, music and SFX buses with linear volume sliders and mute at 0%.
There are currently no authored music or SFX assets; future AudioStreamPlayers should be
routed to Music or SFX. Display settings include windowed resolution, fullscreen, VSync and
FPS limit. Resolution changes are applied in windowed mode and clamped to the available screen.
Graphics settings scale combat and dash trails, impact sparks, laser particles and destruction sparks,
the existing ship halos, and the visual-only battlefield shake. Core weapon silhouettes,
shield ripples, collision geometry, damage and other gameplay telegraphs remain intact.
Gameplay offers an FPS counter, optional aggregated damage numbers (default off), and the
custom crosshair toggle (the system pointer remains visible when disabled).
The Controls tab supports the existing gameplay action bindings, including mouse buttons
and wheel directions. Conflicts are rejected; Escape is reserved. Reset settings restores
all authored values and bindings, without changing any run progression or credits.

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/settings_menu_test.gd`.
The test uses an isolated settings configuration, checks audio buses, rebinding/persistence,
responsive layouts, pause/resume, real visual preferences and the home transition.
Fullscreen behavior, display scaling, audio playback once assets exist, and presentation
should also be tested in a real graphical session.
