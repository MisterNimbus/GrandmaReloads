class_name SceneList
## Lists whose rows are placed in the editor, so the scene shows what the game will: the code only
## fills them in, and adds or hides rows when their number changes.

## `count` rows of `list`: its children in order, plus copies of the first one if there are too few.
## Rows left over are hidden.
static func rows(list: Node, count: int) -> Array[Node]:
	for i in range(list.get_child_count(), count):
		# No signals: a copied row must not repeat what the first one is connected to.
		list.add_child(list.get_child(0).duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_USE_INSTANTIATION))
	for i in list.get_child_count():
		list.get_child(i).visible = i < count
	return list.get_children().slice(0, count)
