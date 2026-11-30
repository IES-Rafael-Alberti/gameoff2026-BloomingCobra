extends Node

## Música del final (Track 3). Vive como autoload para seguir sonando aunque
## se cambie de escena: sala del boss -> final_scene -> créditos -> menú.
## El boss la arranca al ser derrotado; el menú la detiene al volver a cargar.

@export var stream: AudioStream = preload("res://assets/audio/music/Track 3 (Loop).wav")
@export var fade_in_seconds: float = 0.5
@export var fade_out_seconds: float = 0.4

const FULL_VOLUME_DB := 0.0
const SILENT_DB := -80.0

var _voice: AudioStreamPlayer
var _tween: Tween
var _playing: bool = false
var _stopping: bool = false


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.name = "EndingMusicVoice"
	_voice.bus = &"Master"
	_voice.volume_db = SILENT_DB
	_voice.finished.connect(_on_voice_finished)
	add_child(_voice)


## Empieza (o asegura) la música desde el principio. Idempotente: si ya suena,
## no la reinicia, así el pase a final_scene/creditos no corta el loop.
func play_ending(fade_sec: float = -1.0) -> void:
	if _voice == null or stream == null:
		return
	if _playing and _voice.playing and not _stopping:
		return
	var fade := fade_in_seconds if fade_sec < 0.0 else maxf(fade_sec, 0.0)
	_kill_tween()
	_stopping = false
	_voice.stream = _as_looping(stream)
	_voice.volume_db = SILENT_DB if fade > 0.0 else FULL_VOLUME_DB
	_voice.play()
	_playing = true
	if fade <= 0.0:
		return
	_tween = create_tween()
	_tween.tween_property(_voice, "volume_db", FULL_VOLUME_DB, fade)


## Se usa al llegar al menú (o al terminar los créditos) para no mezclarla con
## la música/ambiente del menú.
func stop_ending(fade_sec: float = -1.0) -> void:
	if _voice == null or not _playing or _stopping:
		return
	var fade := fade_out_seconds if fade_sec < 0.0 else maxf(fade_sec, 0.0)
	_kill_tween()
	_stopping = true
	if fade <= 0.0:
		_finish_stop()
		return
	_tween = create_tween()
	_tween.tween_property(_voice, "volume_db", SILENT_DB, fade)
	_tween.finished.connect(_on_fade_out_finished)


func is_ending_music_playing() -> bool:
	return _playing and _voice != null and _voice.playing


func _on_fade_out_finished() -> void:
	# Un play_ending() durante el fade cancela el tween y limpia _stopping.
	if _stopping:
		_finish_stop()


func _finish_stop() -> void:
	if _voice == null:
		return
	# Orden importante: si stop() emitiera finished, no queremos reanudar.
	_stopping = false
	_playing = false
	_voice.stop()
	_voice.volume_db = SILENT_DB


## Los WAV IMA-ADPCM no hacen loop internamente: en ese caso el replay lo hace
## la señal finished. Para el resto, duplicamos y activamos loop forward.
func _as_looping(source: AudioStream) -> AudioStream:
	var copy := source.duplicate()
	if copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = true
	elif copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = true
	elif copy is AudioStreamWAV:
		var wav := copy as AudioStreamWAV
		if wav.format == AudioStreamWAV.FORMAT_IMA_ADPCM:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var end_frame := wav.loop_end
			if end_frame <= wav.loop_begin:
				var rate := maxi(wav.mix_rate, 1)
				end_frame = maxi(ceili(wav.get_length() * float(rate)) - 1, 1)
			wav.loop_end = end_frame
	return copy


func _on_voice_finished() -> void:
	# Solo hace falta en el caso IMA-ADPCM (loop desactivado en el stream).
	if not _playing or _stopping or _voice == null or _voice.stream == null:
		return
	_voice.play()


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
