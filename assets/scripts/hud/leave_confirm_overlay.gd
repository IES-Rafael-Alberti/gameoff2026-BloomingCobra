extends "res://assets/scripts/hud/confirm_overlay.gd"

## Pause-menu warning. YES returns to the main menu; it does NOT quit the game.


func _ready() -> void:
	prompt_text = "Are you sure you wanna leave? You'll lose all your progress"
	options = PackedStringArray(["YES", "NO"])
	default_index = 1
	quit_on_confirm = false
	super._ready()
