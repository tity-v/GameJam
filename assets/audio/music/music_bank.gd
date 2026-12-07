extends Resource
## 配乐曲库。主菜单、四首章节曲，另有四首用于指定关卡。
## 素材授权与署名见 credits 与 ATTRIBUTION.txt。

@export var menu: AudioStream
@export var chapter_1: AudioStream
@export var chapter_2: AudioStream
@export var chapter_3: AudioStream
@export var chapter_4: AudioStream
@export var level_3_5: AudioStream
@export var level_6_7: AudioStream
@export var level_13_15: AudioStream
@export var level_16_17: AudioStream
@export var final_stairs_loop: AudioStream
@export var final_original: AudioStream
## 每首相对基准音量的微调（dB）。成品母带响度不同，这里留一处可调的配平点。
@export var track_db: Dictionary = {}
## 法律要求的逐曲署名，工程内留档（与 ATTRIBUTION.txt 一致）。
@export var credits: Array[String] = []
## 设置页显示的紧凑署名：两行，避免四条长英文撑开面板。
@export var short_credit := ""

func stream_for(key: String) -> AudioStream:
	match key:
		"menu": return menu
		"chapter_1": return chapter_1
		"chapter_2": return chapter_2
		"chapter_3": return chapter_3
		"chapter_4": return chapter_4
		"level_3_5": return level_3_5
		"level_6_7": return level_6_7
		"level_13_15": return level_13_15
		"level_16_17": return level_16_17
		"final_stairs_loop": return final_stairs_loop
		"final_original": return final_original
	return null

func db_for(key: String) -> float:
	return float(track_db.get(key, 0.0))
