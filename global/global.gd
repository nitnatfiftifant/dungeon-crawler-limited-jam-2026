extends Node

# Options
var mouse_sensitivity: float = 0.5
var audio_volume: float = 1.0
var music_volume: float = 1.0

var pause_menu:PauseMenu
var minimap:MiniMap

func set_audio_volume(value: float) -> void:
	audio_volume = value
	AudioServer.set_bus_volume_linear(
		AudioServer.get_bus_index("SFX"),
		value
	)


func set_music_volume(value: float) -> void:
	music_volume = value
	AudioServer.set_bus_volume_linear(
		AudioServer.get_bus_index("Music"),
		value
	)


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = value
