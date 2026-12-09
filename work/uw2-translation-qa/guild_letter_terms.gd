extends SceneTree

const GuildJobs = preload("res://guild_jobs.gd")

func _initialize() -> void:
	var count := 0
	var ports := {}
	for port in 100:
		for day in range(1, 32):
			var date := Vector3i(1522, 5, day)
			var board := GuildJobs.new()
			var offers := board.available_at(port, date)
			for id: String in offers:
				if offers[id].kind != "letter": continue
				var guild := GuildJobs.new()
				var loaded := GuildJobs.new()
				if not guild.accept_listing(id, port, date, day, day + 30) or not loaded.restore(JSON.parse_string(JSON.stringify(guild.save_state()))):
					push_error("Failed to accept or restore %s at %d on day %d" % [id, port, day])
					quit(1)
					return
				for job: Dictionary in [guild.job, loaded.job]:
					var terms := GuildJobs.terms_for(job)
					if terms.origin != port or terms.destination != offers[id].port:
						push_error("Wrong endpoints for %s at %d on day %d" % [id, port, day])
						quit(1)
						return
				ports[port] = true
				count += 1
	var legacy := GuildJobs.terms_for({"kind": "letter"})
	if ports.size() != 100 or legacy.origin != 29 or legacy.destination != 31:
		quit(1)
		return
	print("Letter routes checked before and after JSON restore: %d offers across %d ports; legacy 29 -> 31" % [count, ports.size()])
	quit()
