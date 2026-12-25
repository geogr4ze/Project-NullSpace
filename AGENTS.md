# Development standards

- Preserve game mechanics, public interfaces, scene references, and resource paths.
- Add a `##` specification above every named function, including helpers and
  lifecycle callbacks. Explain parameters, requirements, returns, side effects,
  failure cases and relevant invariants. Update it when behavior changes.
- Aim for 80–100 characters per line; avoid exceeding 120 except for unavoidable
  literals or generated data. Use multiline conditions, arrays and dictionaries.
- Use descriptive names, explicit GDScript types where appropriate, consistent
  tab indentation, and comments that explain design decisions.
- Keep functions cohesive; avoid compressed one-liners and unnecessary nesting.
- Keep credentials, machine-specific settings and generated editor files out of Git.
- Run the project's gameplay and automated tests before merging behavioral changes.
  Report any test or verification limitations.

## NullSpace UI design standards

- Build new menus from `scripts/visuals/ui_theme.gd`: three-pixel square borders,
  consistent padding (at least four pixels beyond the border), spacing and the
  shared Space Grotesk font/palette. Use responsive `hud_pixel_alignment.gd`.
- Use `hologram_reveal.gd` for clipped, reversible transitions; do not stretch
  artwork/text. Guard input until a transition completes.
- Preserve the existing HUD numeric font, sizes, weight, outline and formatting.
  Allocate enough height and width for the full glyph and outline.
- Keep the left HUD and sandbox controls vertically docked; leave the right side
  clear for combat. Use the shared space background.
- Animation-only values must never write to Savecontrol, Shopcontrol, player
  stats or preferences. Test both full-size and compact windows.


## Internal naming standards

- Use lowercase snake_case for paths, persistent keys, input actions, node paths
  and identifiers. Number interchangeable ships and weapons: enemy1–enemy7,
  primary1–primary3 and alternate1–alternate3. Keep the existing numeric enum
  values permanent; use descriptive names for functions, behaviors and shared
  systems. Assets use the entity prefix, purpose and zero-padded frame number.
- Keep presentation strings in the owning registry; never use display names as
  lookup keys, save fields, upgrade IDs or input actions. Use stable IDs for
  shop tabs/groups, upgrades, statistics, settings and wave rosters.
- Preserve existing resource UIDs when moving files. Update all scene references,
  import metadata, documentation, and tests together. Migrate old save and
  settings identifiers before validation; do not discard valid historical data.
