extends Resource
## Experimental Editor v2 document container.
## This probe compares Resource ownership with a RefCounted model while keeping
## the same ID-based cel graph and JSON DTO boundary.

@export var schema_version: int = 1
@export var cel_contents: Dictionary = {}
@export var exposures: Dictionary = {}

func to_dto() -> Dictionary:
	return {
		"schema_version": schema_version,
		"cel_contents": cel_contents.duplicate(true),
		"exposures": exposures.duplicate(true),
	}

func load_dto(dto: Dictionary) -> void:
	schema_version = int(dto.get("schema_version", 1))
	cel_contents = (dto.get("cel_contents", {}) as Dictionary).duplicate(true)
	exposures = (dto.get("exposures", {}) as Dictionary).duplicate(true)
