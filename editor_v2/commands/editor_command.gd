extends RefCounted
## Reversible document command contract.
## Subclasses must make apply/undo atomic: false means the document is unchanged.

var label: String = "Edit"

func apply(_document: RefCounted) -> bool:
	return false

func undo(_document: RefCounted) -> bool:
	return false
