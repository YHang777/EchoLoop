extends GeometryInstance3D
## Put on a mesh StaticMerge has merged (scripts/static_merge.gd): tells it at once when the
## mesh (or a parent) moves, shows or hides, or leaves the tree, so it draws on its own again.

var merger: Node = null


func _notification(what: int) -> void:
	if merger == null:
		return
	if what == NOTIFICATION_TRANSFORM_CHANGED or what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_EXIT_TREE:
		if is_instance_valid(merger):
			merger.piece_changed(self, what == NOTIFICATION_TRANSFORM_CHANGED)
		else:
			merger = null
