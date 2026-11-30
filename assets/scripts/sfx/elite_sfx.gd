extends SfxPlayer

## Elite: proximity ambient loop only.

@export_group("Elite SFX")
@export var standard: AudioStream ## (P)
## (UI) hit landed on the Elite's blocking zone (shield / no-damage area).
@export var block_sfx: AudioStream


func play_block() -> void:
	play_global(block_sfx, &"elite_block", 0.08)


func set_active(active: bool) -> void:
	if active:
		start_standard(standard)
	else:
		stop_standard()
		stop_all()
