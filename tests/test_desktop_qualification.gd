extends SceneTree

const Capture = preload("res://src/diagnostics/desktop_qualification.gd")

func _init() -> void:
	var frames := []
	frames.resize(99)
	frames.fill(10.0)
	frames.append(100.0)
	var exact := Capture.metrics(frames)
	if not is_equal_approx(exact.mean_fps, 100000.0 / 1090.0) or exact.one_percent_low_fps != 10.0 or exact.frames_over_50_ms != 1:
		printerr("Incorrect 1% slow-frame aggregation")
		quit(1)
		return
	var capture := Capture.new()
	var path := "user://benchmarks/desktop_2027_test_" + str(Time.get_ticks_usec())
	if not capture.open(path):
		quit(1)
		return
	for p in ["loading", "rain", "night"]:
		capture.record(p, 0.1, 200.0 if p == "loading" else 10.0,
			{"cpu_process_ms": 3.0, "gpu_render_ms": null, "draw_calls": 0.0})
	var ok: bool = capture.finish(path) and capture.summary().gameplay.frames == 2 and capture.summary().gameplay.frames_over_50_ms == 0
	var csv := FileAccess.get_file_as_string(path + ".csv")
	DirAccess.remove_absolute(path + ".csv")
	if not ok or not csv.contains("rain") or not csv.contains("night"):
		quit(1)
		return
	print("ANGERS_DESKTOP_METRICS|passed")
	quit(0)
