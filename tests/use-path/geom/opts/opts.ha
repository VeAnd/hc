// Výchozí hodnoty parametrů se vyhodnocují v modulu funkce, ne u volajícího.
use geom::kinds;

def FACTOR: int = 3;

export fn scaled(
	v: int,
	factor: int = FACTOR * 2,
	kind: kinds::kind = kinds::kind::LINE,
	label: str = "ab",
) int = v * factor + (kind: int) + len(label): int;
