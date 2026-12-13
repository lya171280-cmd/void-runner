extends RefCounted
class_name StageData
## Static level definitions. Positions are in metres on the XZ plane; `r` is the
## island radius, `y` an optional height offset. Every stage lists its islands,
## how many shells to place, the goal island index and a time limit.
##
## Tuning rule: horizontal gap between island rims stays between 3.5 m and 6.0 m
## (a single jump clears ~4.5 m, a dash-jump ~7 m).

const LEVELS: Array = [
	{
		"id": "beach",
		"name_key": "STAGE_BEACH",
		"name_ar": "الشاطئ الهادئ",
		"name_en": "Quiet Beach",
		"islands": [
			[0.0, 0.0, 5.0, 0.0],
			[7.5, 1.0, 3.6, 0.0],
			[1.0, 9.5, 3.4, 0.8],
			[-7.5, 3.0, 3.8, 0.0],
			[0.0, 18.0, 5.0, 2.0],
		],
		"shells": 7,
		"goal": 4,
		"time": 150.0,
		"palette": 0,
	},
	{
		"id": "mist",
		"name_key": "STAGE_MIST",
		"name_ar": "الأرخبيل الغائم",
		"name_en": "Misty Archipelago",
		"islands": [
			[0.0, 0.0, 5.0, 0.0],
			[8.0, -6.0, 3.8, 0.0],
			[15.5, 2.5, 3.6, 1.0],
			[22.0, -6.5, 3.6, 0.0],
			[28.5, 2.0, 3.8, 1.2],
			[35.0, -6.0, 4.6, 2.2],
		],
		"shells": 9,
		"goal": 5,
		"time": 170.0,
		"palette": 1,
	},
	{
		"id": "volcano",
		"name_key": "STAGE_VOLCANO",
		"name_ar": "جزيرة البركان",
		"name_en": "Volcano Isle",
		"islands": [
			[0.0, 0.0, 4.5, 0.0],
			[8.0, 6.0, 3.4, 0.8],
			[14.5, -2.0, 3.4, 0.0],
			[21.0, 5.0, 3.4, 1.2],
			[27.5, -3.0, 3.4, 0.4],
			[34.0, 4.0, 3.6, 1.6],
			[41.0, -4.0, 5.0, 2.6],
		],
		"shells": 11,
		"goal": 6,
		"time": 200.0,
		"palette": 2,
	},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(idx: int) -> Dictionary:
	return LEVELS[clampi(idx, 0, LEVELS.size() - 1)]


## Stage name in the current language (falls back to Arabic, then the key).
static func stage_name(idx: int) -> String:
	var d := get_level(idx)
	var loc := TranslationServer.get_locale()
	if loc.begins_with("en"):
		return String(d["name_en"])
	return String(d["name_ar"])


## "1/3" style counter, digits kept Latin in both languages so numbers read the
## same everywhere in the UI.
static func stage_counter(idx: int) -> String:
	return "%d/%d" % [idx + 1, LEVELS.size()]
