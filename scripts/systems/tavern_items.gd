class_name TavernItems
extends RefCounted
## Single authoritative location per item; locations except rack/floor are exclusive.
var _items: Dictionary = {}
var _next_id := 0
var _hand := -1

func reset(count: int) -> void:
	_items.clear()
	_next_id = 0
	_hand = -1
	for i in count:
		create("mug", "empty", "rack")

func create(kind: String, content: String, location: String) -> int:
	if location == "hand" or (location not in ["rack", "rack2", "floor"] and at(location) >= 0):
		return -1
	var id := _next_id
	_next_id += 1
	_items[id] = {"kind": kind, "content": content, "location": location}
	return id

func snapshot() -> Dictionary:
	return _items.duplicate(true)

func hand() -> int:
	return _hand

func item(id: int) -> Dictionary:
	return _items.get(id, {}).duplicate()

func at(location: String) -> int:
	for id in _items:
		if _items[id].location == location:
			return id
	return -1

func pickup(id: int) -> bool:
	if _hand >= 0 or not _items.has(id) or _items[id].location == "hand":
		return false
	_items[id].location = "hand"
	_hand = id
	return true

func place(location: String) -> bool:
	if _hand < 0 or location == "hand" or (location not in ["rack", "rack2", "floor"] and at(location) >= 0):
		return false
	_items[_hand].location = location
	_hand = -1
	return true

func set_content(id: int, content: String) -> void:
	if _items.has(id):
		_items[id].content = content

## Move a world item without passing through the player's hand.
func move_world(id: int, source: String, destination: String) -> bool:
	if not _items.has(id) or id == _hand or _items[id].location != source or destination == "hand":
		return false
	if destination not in ["rack", "rack2", "floor"] and at(destination) >= 0:
		return false
	_items[id].location = destination
	return true
