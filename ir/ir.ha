// Mezikód. Zatím jen to, co potřebuje "export fn answer() int = 42;".

// Třídy hodnot podle QBE.
export type class = enum {
	W, // 32 bitů
	L, // 64 bitů
};

// Návrat z funkce, void znamená bez hodnoty.
export type ret = struct {
	value: (u64 | void),
};

// TODO: instrukce a další druhy skoků
export type block = struct {
	label: str,
	jump: ret,
};

export type func = struct {
	symbol: str,
	exported: bool,
	result: (class | void),
	blocks: []block,
};

export type program = struct {
	funcs: []func,
};
