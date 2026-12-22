extends RefCounted
## Converts between the production asset JSON DTO and the isolated Editor v2 domain graph.
## Legacy schema migration remains owned by the existing ProjectMigrator/StudioState boundary.

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")

const CURRENT_ASSET_FORMAT: String = "dankyanz.asset.v2"
const DOMAIN_ASSET_FORMAT: String = "dankyanz.editor_v2.asset.v1"

## asset_id is supplied by the owning project/profile/library because asset v2 JSON omits it.
func from_current_dto(source_dto: Dictionary, asset_id: String) -> RefCounted:
	if str(source_dto.get("format", "")) != CURRENT_ASSET_FORMAT or asset_id.is_empty():
		return null
	var domain_dto: Dictionary = source_dto.duplicate(true)
	domain_dto["format"] = DOMAIN_ASSET_FORMAT
	domain_dto["id"] = asset_id
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", domain_dto)):
		return null
	return document

## Frames in the Editor v2 DTO store cel IDs only. The production loader rebuilds its
## compatibility layer maps from cel_contents during ensure_frame_layers().
func to_current_dto(document: RefCounted) -> Dictionary:
	if document == null:
		return {}
	var current_dto: Dictionary = document.call("to_dto")
	current_dto["format"] = CURRENT_ASSET_FORMAT
	current_dto.erase("id")
	return current_dto
