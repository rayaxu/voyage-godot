class_name UW2CampaignState
extends "res://uw2_core/world_state.gd"

const NewGame := preload("res://uw2_core/new_game.gd")

## This view of the M1 extension field shares the M1 serialization contract.
var story_flags: Dictionary:
	get: return flags.get("story_flags", {})
	set(value): flags.story_flags = value


static func create(captain: String, seed_val := 0) -> UW2CampaignState:
	var baseline := NewGame.create(captain, seed_val)
	var state := new()
	return state if baseline != null and state.from_dict(baseline.to_dict()) else null
