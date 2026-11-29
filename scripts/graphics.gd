class_name Graphics
extends RefCounted
## Global graphics quality switch (toggled from the main menu).
## HIGH: SSR, SSAO, volumetric fog, soft shadows, full particle counts.
## LOW:  those off, fewer particles. Gameplay is identical in both.

static var high_quality := true


## Scales a particle count for the current quality tier.
static func particles(amount: int) -> int:
	return amount if high_quality else maxi(4, amount / 3)
