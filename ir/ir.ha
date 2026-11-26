// Mezikód. Zatím jen to, co potřebuje "export fn answer() int = 42;".

// Třídy hodnot podle QBE.
export type class = enum {
	W, // 32 bitů
	L, // 64 bitů
};

// Dočasná hodnota, v QBE "%t0".
export type temp = struct {
	id: uint,
};

export type op = enum {
	ADD,
	SUB,
	MUL,
	DIV, // se znaménkem
	REM,
	UDIV, // bez znaménka
	UREM,
};

// dest = left op right
export type inst = struct {
	dest: temp,
	class: class,
	op: op,
	left: (u64 | temp),
	right: (u64 | temp),
};

// Návrat z funkce, void znamená bez hodnoty.
export type ret = struct {
	value: (u64 | temp | void),
};

// TODO: další druhy skoků
export type block = struct {
	label: str,
	insts: []inst,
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
