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
export type binary = struct {
	dest: temp,
	class: class,
	op: op,
	left: (u64 | temp),
	right: (u64 | temp),
};

// Místo na zásobníku, dest dostane jeho adresu.
// ("alloc", "size" a "align" jsou klíčová slova.)
export type alloc_slot = struct {
	dest: temp,
	bytes: size,
	alignment: size,
};

export type load = struct {
	dest: temp,
	class: class,
	addr: temp,
};

export type store = struct {
	class: class,
	value: (u64 | temp),
	addr: temp,
};

export type arg = struct {
	class: class,
	value: (u64 | temp),
};

export type call_result = struct {
	dest: temp,
	class: class,
};

// dest = call $symbol(args), bez result funkce nic nevrací
export type call = struct {
	symbol: str,
	args: []arg,
	result: (call_result | void),
};

export type inst = (binary | alloc_slot | load | store | call);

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

// Příchozí hodnota parametru.
export type param = struct {
	temp: temp,
	class: class,
};

export type func = struct {
	symbol: str,
	exported: bool,
	params: []param,
	result: (class | void),
	blocks: []block,
};

export type program = struct {
	funcs: []func,
};
