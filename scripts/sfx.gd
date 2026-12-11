extends Node
## Sfx — pooled sound effects + music player with simple polophony management.

const DIR := "res://audio/sfx/"

var streams: Dictionary = {}
var pool: Array[AudioStreamPlayer] = []
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var active_music: AudioStreamPlayer
var _last_played: Dictionary = {}
var master_volume: float = 0.85
var music_volume: float = 0.45


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		pool.append(p)
	music_a = AudioStreamPlayer.new()
	music_a.bus = "Master"
	music_a.volume_db = linear_to_db(music_volume)
	add_child(music_a)
	music_b = AudioStreamPlayer.new()
	music_b.bus = "Master"
	music_b.volume_db = linear_to_db(music_volume)
	add_child(music_b)
	active_music = music_a
	_preload()


func _preload() -> void:
	var dir := DirAccess.open(DIR)
	if dir == null:
		push_warning("audio dir missing")
		return
	for f in dir.get_files():
		var path := DIR + f
		var s: AudioStream = null
		if ResourceLoader.exists(path):
			s = load(path)
		if s == null:
			continue
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = f.begins_with("music_")
		elif s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
		streams[f.get_basename()] = s


func play(name: String, volume_db: float = 0.0, pitch: float = 1.0, pitch_jitter: float = 0.0) -> void:
	if not streams.has(name):
		return
	# avoid machine-gunning the exact same sound within one frame
	var now := Time.get_ticks_msec()
	if _last_played.get(name, 0) + 35 > now:
		return
	_last_played[name] = now
	for p in pool:
		if not p.playing:
			p.stream = streams[name]
			p.volume_db = volume_db + linear_to_db(master_volume)
			p.pitch_scale = maxf(0.05, pitch + randf_range(-pitch_jitter, pitch_jitter))
			p.play()
			return


func play_music(name: String, fade: float = 0.6, loop: bool = true) -> void:
	if not streams.has(name):
		return
	var s: AudioStream = streams[name]
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	if active_music.playing and active_music.stream == s:
		return
	var next_player := music_b if active_music == music_a else music_a
	next_player.stream = s
	next_player.volume_db = -40.0
	next_player.play()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(next_player, "volume_db", linear_to_db(music_volume), fade)
	if active_music.playing:
		var old := active_music
		tw.tween_property(old, "volume_db", -40.0, fade)
		tw.chain().tween_callback(old.stop)
	active_music = next_player


func stop_music(fade: float = 0.8) -> void:
	if not active_music.playing:
		return
	var old := active_music
	var tw := create_tween()
	tw.tween_property(old, "volume_db", -40.0, fade)
	tw.tween_callback(old.stop)


func set_music_enabled(on: bool) -> void:
	AudioServer.set_bus_mute(0, not on)
