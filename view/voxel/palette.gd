class_name Palette
extends RefCounted
## Fixed colours (alpha 0) for voxel art, plus the team-part helper (alpha 1).
## Vertex colour convention: alpha 1 = team part (rgb = shade of team colour).

const CONCRETE := Color("#8f8b82", 0.0)
const CONCRETE_DARK := Color("#5f5c57", 0.0)
const ASPHALT := Color("#3a3a3e", 0.0)
const RUST := Color("#8c5a3c", 0.0)
const RUST_DARK := Color("#5e3a26", 0.0)
const COPPER := Color("#b8703c", 0.0)
const WOOD := Color("#6d4c32", 0.0)
const WOOD_DARK := Color("#46301f", 0.0)
const CANVAS := Color("#b9ad8a", 0.0)
const SOIL := Color("#6b4a2e", 0.0)
const CROP := Color("#6aa83e", 0.0)
const LEAF := Color("#4c9a3a", 0.0)
const LEAF_DARK := Color("#2f6b2a", 0.0)
const BONE := Color("#e6dcc0", 0.0)
const HIDE := Color("#8a6a4a", 0.0)
const METAL := Color("#4a4d52", 0.0)
const METAL_DARK := Color("#2c2e32", 0.0)
const GLASS := Color("#7fb6c4", 0.0)
const EMBER := Color("#ff8a2a", 0.0)
const SKIN := Color("#d2a07a", 0.0)
const STONE := Color("#a39d90", 0.0)
const GOLD := Color("#d4a93c", 0.0)
const WATER := Color("#3f86b8", 0.0)
const FOAM := Color("#cfe6ee", 0.0)
const TECH := Color("#2fd8e0", 0.0)
const PETAL_RED := Color("#c8483c", 0.0)
const PETAL_VIOLET := Color("#8a6ac8", 0.0)
const BRICK := Color("#7a3b2a", 0.0)


## Team-tinted part: rgb is a brightness shade, alpha 1 marks it as a team part.
static func team(shade: float = 1.0) -> Color:
	return Color(shade, shade, shade, 1.0)
