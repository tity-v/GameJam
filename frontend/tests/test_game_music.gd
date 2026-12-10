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

	for key in ["menu", "chapter_1", "chapter_2", "chapter_3", "chapter_4", "level_3_5", "level_6_7", "level_13_15", "level_16_17", "final_stairs_loop", "final_original"]:
		var stream := BANK.stream_for(key)
		expect(stream != null, "曲库 %s 可加载" % key)
		var minimum_length := 1.0 if (key == "menu" or key == "level_3_5" or key == "level_6_7" or key == "level_13_15" or key == "level_16_17" or key == "final_stairs_loop") else 180.0
		expect(stream.get_length() > minimum_length, "曲库 %s 是有效完整音频" % key)
	expect(BANK.credits.size() == 10, "十条配乐署名齐全")
	expect(not BANK.short_credit.is_empty(), "设置页紧凑署名非空")
	expect(BANK.short_credit.contains("\n"), "署名按两行排版")
	expect(BANK.short_credit.contains("CC-BY 4.0"), "署名含许可信息")
	expect(BANK.short_credit.contains("Bells and Strings"), "设置页包含新增曲目署名")
	expect(BANK.short_credit.contains("宇宙の方舟"), "设置页包含宇宙の方舟署名")
	expect(BANK.short_credit.contains("Dark Forest Theme"), "设置页包含 Dark Forest 署名")
	expect(BANK.short_credit.contains("Cinematic Calm"), "设置页包含 Cinematic Calm 署名")
	expect(BANK.credits[9].contains("I know your dream"), "曲库包含结尾曲署名")

	# 主菜单：使用《悲しみ》（压低音量）。
	music.sync("home", 0, false)
	await frames(72)
	expect(music.current_track() == "menu", "主菜单播放 悲しみ")

	# 菜单 → 第一关：切到第一章曲，并保留菜单曲播放位置。
	var before: int = music.track_switches()
	music.sync("game", 0, true)
	await frames(72)
	expect(music.current_track() == "chapter_1", "第一章播放章节曲")
	expect(music.track_switches() == before + 1, "菜单进第一关切换到第一章")

	# 同章换房 / 重试：也不重启。
	music.sync("game", 0, true)
	await frames(72)
	expect(music.track_switches() == before + 1, "同章换房不重启")

	# 全局第 3–5 关共用《宇宙の方舟》。
	music.sync("game", 0, true, 2)
	await frames(72)
	expect(music.current_track() == "level_3_5", "全局第 3 关播放 宇宙の方舟")
	var level_3_switches: int = music.track_switches()
	music.sync("game", 0, true, 3)
	await frames(72)
	expect(music.current_track() == "level_3_5", "全局第 4 关继续播放 宇宙の方舟")
	music.sync("game", 0, true, 4)
	await frames(72)
	expect(music.current_track() == "level_3_5", "全局第 5 关继续播放 宇宙の方舟")
	expect(music.track_switches() == level_3_switches, "第 3–5 关之间不重启新增曲")

	# 全局第 6、7 关：第二章前两关共用新增曲目。
	music.sync("game", 1, true, 5)
	await frames(72)
	expect(music.current_track() == "level_6_7", "全局第 6 关播放 Bells and Strings")
	var level_6_switches: int = music.track_switches()
	music.sync("game", 1, true, 6)
	await frames(72)
	expect(music.current_track() == "level_6_7", "全局第 7 关继续播放新增曲")
	expect(music.track_switches() == level_6_switches, "第 6、7 关之间不重启新增曲")

	# 第二章第 3 关恢复章节原曲。
	music.sync("game", 1, true, 7)
	await frames(72)
	expect(music.current_track() == "chapter_2", "全局第 8 关恢复第二章原曲")
	expect(music.track_switches() > before, "跨章确实切轨")
	expect(not music.is_switching(), "淡变在设定时长内收完")

	# 第三章前两关使用 Dark Forest Theme。
	music.sync("game", 2, true, 10)
	await frames(72)
	expect(music.current_track() == "level_13_15", "全局第 11 关播放 Dark Forest Theme")
	var level_11_switches: int = music.track_switches()
	music.sync("game", 2, true, 11)
	await frames(72)
	expect(music.track_switches() == level_11_switches, "第 11、12 关使用同一首曲子")

	# 全局第 13、14、15 关共用 A Kind Of Hope。
	music.sync("game", 2, true, 12)
	await frames(72)
	expect(music.current_track() == "chapter_3", "全局第 13 关播放 A Kind Of Hope")
	var level_13_switches: int = music.track_switches()
	music.sync("game", 2, true, 13)
	await frames(72)
	expect(music.current_track() == "chapter_3", "全局第 14 关继续播放 A Kind Of Hope")
	music.sync("game", 2, true, 14)
	await frames(72)
	expect(music.current_track() == "chapter_3", "全局第 15 关继续播放 A Kind Of Hope")
	expect(music.track_switches() == level_13_switches, "第 13–15 关之间不重启新增曲")

	# 第四章前两关共用 Dreams Become Real。
	music.sync("game", 3, true, 15)
	await frames(72)
	expect(music.current_track() == "chapter_4", "全局第 16 关播放 Dreams Become Real")
	var level_16_switches: int = music.track_switches()
	music.sync("game", 3, true, 16)
	await frames(72)
	expect(music.current_track() == "chapter_4", "全局第 17 关继续播放 Dreams Become Real")
	expect(music.track_switches() == level_16_switches, "第 16、17 关之间不重启配乐")

	# 第四章后三关切到 Cinematic Calm，章内连续播放。
	music.sync("game", 3, true, 17)
	await frames(72)
	expect(music.current_track() == "level_16_17", "全局第 18 关切到 Cinematic Calm")
	var level_18_switches: int = music.track_switches()
	for index in [18, 19]:
		music.sync("game", 3, true, index)
		await frames(72)
		expect(music.current_track() == "level_16_17", "第四章后段继续播放 Cinematic Calm")
	expect(music.track_switches() == level_18_switches, "第四章后三关之间不重启配乐")
	music.sync("game", 3, true)
	await frames(72)
	expect(music.current_track() == "chapter_4", "第四章切到 Dreams Become Real")

	# 全部通关收束到最后一首（即使从第三章提前到达）。
	music.sync("finished", 2, true)
	await frames(72)
	expect(music.current_track() == "chapter_4", "全部通关收束到第四首")

	# 终章：前 1 级静音，第 2 级起渐强，第 11 级达到最大，进门后等循环结束再接原曲。
	music.start_final_stairs()
	await frames(72)
	expect(music.current_track() == "final_stairs_loop", "终章播放无 Rap 循环")
	expect(music.finale_gain_db() <= -79.0, "终章起始保持静音")
	music.set_final_stairs_step(0)
	expect(music.finale_gain_db() <= -79.0, "第 1 级台阶保持静音")
	music.set_final_stairs_step(1)
	expect(absf(music.finale_gain_db() + 26.0) < 0.01, "第 2 级台阶从低音量开始")
	music.set_final_stairs_step(10)
	expect(absf(music.finale_gain_db()) < 0.01, "第 11 级台阶达到最大音量")
	music.finish_final_stairs()
	expect(music.current_track() == "final_stairs_loop", "进门后仍继续播放无 Rap 循环")
	# 无声测试环境不可靠地推进 MP3 播放头，这里直接模拟当前循环自然结束的回调。
	music.call("_on_finished", music._players[music._active])
	expect(music.current_track() == "final_original", "循环结束后从原曲断开点继续播放")
	expect(absf(music.playhead() - 8.360) < 0.35, "原曲从循环断开点开始播放")
	music.sync("finished", 2, true)
	await frames(4)
	expect(music.current_track() == "final_original", "终章原曲不被结算页覆盖")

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
