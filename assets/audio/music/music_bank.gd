extends Resource
## 配乐曲库。四首对应四章；主菜单借用第一章（低音量、不重启），作为「进入世界」的引子。
## 素材：Scott Buckley Creative Commons Music Library，CC BY 4.0，署名见 credits 与 ATTRIBUTION.txt。

@export var chapter_1: AudioStream
@export var chapter_2: AudioStream
@export var chapter_3: AudioStream
@export var chapter_4: AudioStream
## 每首相对基准音量的微调（dB）。成品母带响度不同，这里留一处可调的配平点。
@export var track_db: Dictionary = {}
## 法律要求的逐曲署名，工程内留档（与 ATTRIBUTION.txt 一致）。
@export var credits: Array[String] = []
## 设置页显示的紧凑署名：两行，避免四条长英文撑开面板。
@export var short_credit := ""

func stream_for(key: String) -> AudioStream:
	match key:
		"chapter_1": return chapter_1
		"chapter_2": return chapter_2
		"chapter_3": return chapter_3
		"chapter_4": return chapter_4
	return null

func db_for(key: String) -> float:
	return float(track_db.get(key, 0.0))
