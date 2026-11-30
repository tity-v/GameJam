extends SceneTree
## 配乐状态机回归：曲库、章节选曲、同曲不重启、跨章切轨、暂停闷音、独立音量。

const BANK = preload("res://assets/audio/music/music_bank.tres")

func expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
		assert(condition, message)

func frames(count := 4) -> void:
	for index in count:
		await process_frame

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var music := root.get_node_or_null("GameMusic")
	expect(music != null, "GameMusic 自动加载存在")
	expect(AudioServer.get_bus_index(&"Music") >= 0, "Music 总线存在")
	expect(AudioServer.get_bus_effect_count(AudioServer.get_bus_index(&"Music")) > 0, "Music 总线挂了低通")

	for key in ["chapter_1", "chapter_2", "chapter_3", "chapter_4"]:
		var stream := BANK.stream_for(key)
		expect(stream != null, "曲库 %s 可加载" % key)
		expect(stream.get_length() > 180.0, "曲库 %s 是完整曲目而非音效" % key)
	expect(BANK.credits.size() == 4, "CC BY 署名四条齐全")
	expect(not BANK.short_credit.is_empty(), "设置页紧凑署名非空")
	expect(BANK.short_credit.contains("\n"), "署名按两行排版")
	expect(BANK.short_credit.contains("CC-BY 4.0"), "署名含许可信息")

	# 主菜单：借用第一章曲子（压低音量）。
	music.sync("home", 0, false)
	await frames(72)
	expect(music.current_track() == "chapter_1", "主菜单播放第一章曲")

	# 菜单 → 第一关：同一首，只提亮，绝不从头开始。
	var before: int = music.track_switches()
	music.sync("game", 0, true)
	await frames(8)
	expect(music.current_track() == "chapter_1", "第一章仍是同一首")
	expect(music.track_switches() == before, "菜单进第一关不重启播放")

	# 同章换房 / 重试：也不重启。
	music.sync("game", 0, true)
	await frames(8)
	expect(music.track_switches() == before, "同章换房不重启")

	# 跨章：交叉淡变切到第二章曲。
	music.sync("game", 1, true)
	await frames(72)
	expect(music.current_track() == "chapter_2", "第二章切到 Hiraeth")
	expect(music.track_switches() > before, "跨章确实切轨")
	expect(not music.is_switching(), "淡变在设定时长内收完")

	music.sync("game", 2, true)
	await frames(72)
	expect(music.current_track() == "chapter_3", "第三章切到 A Kind Of Hope")
	music.sync("game", 3, true)
	await frames(72)
	expect(music.current_track() == "chapter_4", "第四章切到 Dreams Become Real")

	# 全部通关收束到最后一首（即使从第三章提前到达）。
	music.sync("finished", 2, true)
	await frames(72)
	expect(music.current_track() == "chapter_4", "全部通关收束到第四首")

	# 暂停：低通收紧 + 压低音量；恢复后打开。
	var open_cutoff: float = music.lowpass_cutoff()
	expect(open_cutoff > 10000.0, "未暂停时低通全开")
	music.set_paused(true)
	await frames(24)
	expect(music.is_paused(), "暂停状态已记录")
	expect(music.lowpass_cutoff() < 2000.0, "暂停时高频被闷掉")
	music.set_paused(false)
	await frames(24)
	expect(music.lowpass_cutoff() > open_cutoff * 0.9, "恢复后低通重新打开")

	# 独立音乐音量，不碰 Master / SFX。
	music.set_level(42.0)
	var bus := AudioServer.get_bus_index(&"Music")
	expect(absf(AudioServer.get_bus_volume_linear(bus) - 0.42) < 0.01, "音乐音量写入 Music 总线")
	expect(absf(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"Master")) - 1.0) < 0.01, "音乐音量不影响主音量")

	print("GAME MUSIC TESTS OK")
	quit()
