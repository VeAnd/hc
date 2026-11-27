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
	is_byte: bool, // čte jen jeden bajt (bool)
	addr: temp,
};

export type store = struct {
	class: class,
	is_byte: bool, // zapíše jen jeden bajt (bool)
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

// Podmínky podle QBE, "S" se znaménkem, "U" bez.
export type relation = enum {
	EQ,
	NE,
	SLT,
	SLE,
	SGT,
	SGE,
	ULT,
	ULE,
	UGT,
	UGE,
};

// dest = left rel right, výsledek je vždy třídy W
export type compare = struct {
	dest: temp,
	operands: class,
	rel: relation,
	left: (u64 | temp),
	right: (u64 | temp),
};

export type inst = (binary | alloc_slot | load | store | call | compare);

// Návrat z funkce, void znamená bez hodnoty.
export type ret = struct {
	value: (u64 | temp | void),
};

// Nepodmíněný skok.
export type jmp = struct {
	target: str,
};

// Skok na if_true, je-li cond nenulová, jinak na if_false.
export type jnz = struct {
	cond: (u64 | temp),
	if_true: str,
	if_false: str,
};

export type jump = (ret | jmp | jnz);

export type block = struct {
	label: str,
	insts: []inst,
	jump: jump,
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
