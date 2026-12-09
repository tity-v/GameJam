extends Node

const STREAMS := [
	preload("res://assets/audio/ambience/chapter_select/morning_birds.ogg"),
	preload("res://assets/audio/ambience/chapter_select/space_white_noise.ogg"),
	preload("res://assets/audio/ambience/chapter_select/cassette_hiss.ogg"),
	preload("res://assets/audio/ambience/chapter_select/dry_grass.ogg"),
	preload("res://assets/audio/ambience/wind_loop.wav"),
]
const FACE_DB := [-15.5, -16.5, -20.5, -16.5, -23.5]
const SILENT := 0.0001

var _players: Array[AudioStreamPlayer] = []
var _weights := PackedFloat32Array()
var _targets := PackedFloat32Array()


func _ready() -> void:
	name = "TowerAmbience"
	_weights.resize(STREAMS.size())
	_targets.resize(STREAMS.size())
	for face in STREAMS.size():
		var player := AudioStreamPlayer.new()
		var stream: AudioStream = STREAMS[face]
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		player.stream = stream
		player.bus = &"Music" if face == STREAMS.size() - 1 else &"SFX"
		player.volume_db = linear_to_db(SILENT)
		add_child(player)
		_players.append(player)
	set_process(false)


func mix_faces(from: int, to: int, blend: float) -> void:
	_targets.fill(0.0)
	if from == to:
		_targets[to] = 1.0
	else:
		_targets[from] = cos(blend * PI * 0.5)
		_targets[to] = sin(blend * PI * 0.5)
	set_process(true)


func fade_out() -> void:
	_targets.fill(0.0)
	set_process(true)


func _process(delta: float) -> void:
	var amount := 1.0 - exp(-delta * 11.0)
	var moving := false
	for face in _players.size():
		var player := _players[face]
		var target := _targets[face]
		var weight := lerpf(_weights[face], target, amount)
		if absf(weight - target) < 0.001:
			weight = target
		moving = moving or weight != target
		_weights[face] = weight
		player.volume_db = FACE_DB[face] + linear_to_db(maxf(weight, SILENT))
		if weight > SILENT and not player.playing:
			player.play()
		elif is_zero_approx(weight) and player.playing:
			player.stop()
	set_process(moving)
