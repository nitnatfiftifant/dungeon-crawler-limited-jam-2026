extends Control
class_name PauseMenu

@onready var continue_button: Button = $ContinueButton

@onready var mouse_slider: HSlider = $VBoxContainer/MouseControl/MouseSlider
@onready var audio_slider: HSlider = $VBoxContainer/AudioControl/AudioSlider
@onready var music_slider: HSlider = $VBoxContainer/MusicControl/MusicSlider


func _ready() -> void:
	Global.pause_menu = self
	
	# Настройки ползунков
	mouse_slider.min_value = 0.1
	mouse_slider.max_value = 2.0
	mouse_slider.step = 0.05

	audio_slider.min_value = 0.0
	audio_slider.max_value = 1.0
	audio_slider.step = 0.01

	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.01

	# Загружаем текущие значения
	mouse_slider.value = Global.mouse_sensitivity
	audio_slider.value = Global.audio_volume
	music_slider.value = Global.music_volume

	# Подключаем сигналы
	mouse_slider.value_changed.connect(_on_mouse_slider_changed)
	audio_slider.value_changed.connect(_on_audio_slider_changed)
	music_slider.value_changed.connect(_on_music_slider_changed)


func _on_mouse_slider_changed(value: float) -> void:
	Global.set_mouse_sensitivity(value)


func _on_audio_slider_changed(value: float) -> void:
	Global.set_audio_volume(value)


func _on_music_slider_changed(value: float) -> void:
	Global.set_music_volume(value)


func _on_continue_button_pressed() -> void:
	self.hide()
	get_tree().paused = false
