extends "res://tests/joao_savings_qa.gd"
## A separate save-based rehearsal, never counted as a new-game completion.
func main()->bool:
	if not await begin("joao",129178):return false
	var source:=""
	for opt in options:
		if opt.begins_with("--challenge="):source=opt.trim_prefix("--challenge=")
	if not FileAccess.file_exists(source):return fail("missing Cayenne checkpoint")
	var saved=JSON.parse_string(FileAccess.get_file_as_string(source))
	if not host.slots.write("manual",saved.game,saved.sea):return fail("manual slot")
	host._load_slot("manual")
	await settle(5)
	g=host.game
	if g.finale.stage!=F.COUNCIL:return fail("council")
	note("REHEARSAL after rescue")
	return await rendezvous()

func ending()->bool:
	return combat_results==["river win"]
