class_name Achievements
extends RefCounted
## Achievement list and progress (filled in by the achievements feature).

static func is_done(id: String) -> bool:
	return Profile.achievements.has(id)
