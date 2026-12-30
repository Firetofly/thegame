extends RefCounted
## Цвета игры в одном месте: ночной город под дождём.
## Свои светятся бирюзовым, враги красным, чтобы в темноте их не путать.

const INK := Color("0d1122")
const PAPER := Color("e8f1ff")
const MUTED := Color("93a3c7")
const COIN := Color("ffd23f")
const HEART := Color("ff3b6b")
const GOOD := Color("0f8f83")
const PANEL := Color("1c2546")
const LINE := Color("2fe6d0")

const PAVE_DARK := Color("2b3147")
const PAVE_LIGHT := Color("444d69")
const ROAD := Color("565d76")
const ROAD_EDGE := Color("7a8199")
const STEEL := Color("7d879f")
const STEEL_DARK := Color("414a63")
const CONCRETE := Color("6d7488")
const WEED := Color("2f6f63")

const CYAN := Color("22f0dc")
const PINK := Color("ff2fa0")
const AMBER := Color("ffb02e")
const VIOLET := Color("8a5bff")
const RED := Color("ff2b3d")
const NEON: Array[Color] = [CYAN, PINK, AMBER, VIOLET]

const TOWER := {
	"gunner": Color("22f0b0"),
	"emp": Color("4fb4ff"),
	"mortar": Color("ff8a2b"),
}
const ENEMY := {
	"cyborg": Color("5b6480"),
	"hound": Color("6b7288"),
	"walker": Color("8b8577"),
}
