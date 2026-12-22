extends RefCounted
## Experimental Editor v2 document container.
## Mutable document data is owned by the editor session and serialized through
## an explicit JSON-compatible DTO; no scene-tree or ResourceLoader ownership.

var schema_version: int = 1
var cel_contents: Dictionary = {}
var exposures: Dictionary = {}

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

func duplicate_document() -> RefCounted:
	var copy: Object = get_script().new()
	copy.set("schema_version", schema_version)
	copy.set("cel_contents", cel_contents.duplicate(true))
	copy.set("exposures", exposures.duplicate(true))
	return copy as RefCounted
