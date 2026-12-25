extends RefCounted

const PATH: String = "user://nullspace_tutorial.cfg"
static var completed_this_session: bool = false

## Return whether training was completed globally, independently of the selected campaign slot.
## Headless tests never consult a player's preferences on disk.
static func completed() -> bool:
	if completed_this_session:
		return true
	if not Settingscontrol.persist:
		return false
	var config: ConfigFile = ConfigFile.new()
	return config.load(PATH) == OK and bool(config.get_value("training", "completed", false))

## Mark training complete for this session and persist independently of gameplay saves.
## Return false if storage fails, allowing the tutorial to report the problem.
static func finish() -> bool:
	completed_this_session = true
	if not Settingscontrol.persist:
		return true
	var config: ConfigFile = ConfigFile.new()
	config.set_value("training", "completed", true)
	return config.save(PATH) == OK
