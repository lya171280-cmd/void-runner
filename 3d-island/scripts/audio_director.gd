extends Node
## AudioDirector — autoload (singleton) owning every sound in the game.
##
## One looping music player + a small pool of SFX players (round-robin, so
## overlapping sounds never cut each other). Volumes come from GameSettings
## via the Master / Music / SFX buses, so sliders work instantly.
## A few sounds are synthesised at startup (jump, dash, click, water) so the
## game still has audio even if a file is missing from the build.

const SFX_POOL := 10
const MUSIC_FADE := 0.45

const SOUND_FILES := {
	"pickup": "res://assets/audio/pickup.wav",
	"coin": "res://assets/audio/pickup.wav",
	"hit": "res://assets/audio/hit_metal.ogg",
	"crate": "res://assets/audio/hit_metal.ogg",
	"jump": "res://assets/audio/shield_on.ogg",
	"dash": "res://assets/audio/hit_metal.ogg",
	"land": "res://assets/audio/pickup.wav",
	"water": "res://assets/audio/hit_metal.ogg",
}

## Extra one-shots are synthesised in code so the game never ships a silent
## "collect every shell" moment: the win chime and the countdown tick.
const TONE := {
	"tick": [[1180.0, 0.05]],
	"ready": [[660.0, 0.07], [880.0, 0.09]],
	"win": [[523.25, 0.12], [659.25, 0.12], [783.99, 0.12], [1046.5, 0.28]],
	"gasp": [[420.0, 0.09], [300.0, 0.14]],
}

const MUSIC_FILES := {
	"menu": "res://assets/audio/music_menu.ogg",
	"game": "res://assets/audio/music_game.ogg",
	"win": "res://assets/audio/music_gameover.ogg",
	"over": "res://assets/audio/music_gameover.ogg",
}

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _music_name := ""
var _streams: Dictionary = {}
var _tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in SFX_POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.max_polyphony = 3
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_preload()


## Builds a small mono PCM stream by concatenating [frequency, duration] notes.
## No assets, no import step, no extra APK weight.
func _synth(notes: Array) -> AudioStreamWAV:
	var rate := 22050
	var samples := PackedByteArray()
	var total := 0
	for n in notes:
		total += int(rate * float(n[1]))
	samples.resize(total * 2)
	var idx := 0
	for n in notes:
		var freq: float = n[0]
		var dur: float = n[1]
		var count := int(rate * dur)
		for i in count:
			var t := float(i) / float(rate)
			var env := pow(1.0 - float(i) / float(count), 2.2)  # percussive decay
			var v := sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.0 * t) * 0.18
			var s16 := int(clampf(v * env, -1.0, 1.0) * 32000.0)
			samples.encode_s16(idx * 2, s16)
			idx += 1
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav


func _preload() -> void:
	for key: String in SOUND_FILES:
		var path: String = SOUND_FILES[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)
	for key: String in MUSIC_FILES:
		var path: String = MUSIC_FILES[key]
		if ResourceLoader.exists(path):
			_streams["music_" + key] = load(path)
	for key: String in TONE:
		_streams[key] = _synth(TONE[key])
	# UI bus-click: the pause/settings buttons call play("click") but the table
	# never had a "click" entry, so every tap was silent (silent regression that
	# no test caught because the sfx pool just ignores unknown keys).
	_streams["click"] = _synth([[1560.0, 0.035]])
	_streams["ready"] = _synth(TONE["ready"])


## Play a one-shot sound by key. `pitch_var` adds a little variation so repeat
## hits do not sound robotic.
func play(key: String, volume_db := -6.0, pitch_var := 0.08) -> void:
	if not _streams.has(key):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[key]
	p.pitch_scale = clampf(1.0 + randf_range(-pitch_var, pitch_var), 0.5, 2.0)
	p.volume_db = volume_db
	p.play()


func stop_all_sfx() -> void:
	for p in _players:
		p.stop()


## Cross-fade to a looping track. Passing the same name twice does nothing.
func play_music(name: String, volume_db := -12.0) -> void:
	if _music_name == name and _music.playing:
		return
	_music_name = name
	var key := "music_" + name
	if not _streams.has(key):
		_music.stop()
		return
	var stream: AudioStream = _streams[key]
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	if _tween and _tween.is_valid():
		_tween.kill()
	if _music.playing:
		_tween = create_tween()
		_tween.tween_property(_music, "volume_db", -40.0, MUSIC_FADE * 0.5)
		_tween.tween_callback(
			func() -> void:
				_music.stream = stream
				_music.volume_db = -40.0
				_music.play()
		)
		_tween.tween_property(_music, "volume_db", volume_db, MUSIC_FADE)
	else:
		_music.stream = stream
		_music.volume_db = volume_db
		_music.play()


func stop_music(fade := MUSIC_FADE) -> void:
	_music_name = ""
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_music, "volume_db", -40.0, fade)
	_tween.tween_callback(_music.stop)
