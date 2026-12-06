// Mezikód, blízký QBE.

// Třídy hodnot podle QBE.
export type class = enum {
	W, // 32 bitů
	L, // 64 bitů
	S, // float, 32 bitů
	D, // float, 64 bitů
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
	AND,
	OR,
	XOR,
	SHL,
	SAR, // posun vpravo se znaménkem
	SHR, // posun vpravo bez znaménka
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
	bytes: size, // počet čtených bajtů: 1, 2, 4 nebo 8
	signed: bool, // u 1 a 2 bajtů rozšíření se znaménkem
	addr: temp,
};

export type store = struct {
	class: class,
	bytes: size, // počet zapsaných bajtů
	value: (u64 | temp),
	addr: temp,
};

// dest = spodních "bytes" bajtů hodnoty rozšířených na třídu dest
export type extend = struct {
	dest: temp,
	class: class,
	bytes: size, // 1, 2 nebo 4
	signed: bool,
	value: (u64 | temp),
};

// dest (třída W) = spodních 32 bitů hodnoty třídy L
export type truncate = struct {
	dest: temp,
	value: (u64 | temp),
};

// Struktura nebo pole předávané hodnotou, v IL je zastupuje adresa.
// Rozložení stačí k popisu pro QBE, protože hodnoty zatím neobsahují
// čísla s plovoucí řádovou čárkou.
export type aggregate = struct {
	bytes: size,
	alignment: size,
};

export type arg = struct {
	class: (class | aggregate),
	value: (u64 | temp), // u agregátu adresa hodnoty
};

export type call_result = struct {
	dest: temp, // u agregátu dostane adresu výsledku
	class: (class | aggregate),
};

// dest = call $symbol(args), bez result funkce nic nevrací
export type call = struct {
	symbol: str,
	args: []arg,
	result: (call_result | void),
	// volá se funkce s "..." jako v C: tolik argumentů je pevných
	fixed: (size | void),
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
	// porovnání čísel s plovoucí řádovou čárkou (rovnost jako EQ, NE)
	FLT,
	FLE,
	FGT,
	FGE,
};

// dest (třída S nebo D) = float s danými bity IEEE 754
export type fconst = struct {
	dest: temp,
	class: class,
	bits: u64,
};

// dest = -value, třída S nebo D
export type negate = struct {
	dest: temp,
	class: class,
	value: temp,
};

export type convop = enum {
	SWTOF, // w se znaménkem na float
	UWTOF,
	SLTOF, // l se znaménkem na float
	ULTOF,
	STOSI, // float s na celé číslo se znaménkem
	STOUI,
	DTOSI, // float d na celé číslo se znaménkem
	DTOUI,
	EXTS, // s na d
	TRUNCD, // d na s
};

// dest (třída "to") = value převedené podle op
export type convert = struct {
	dest: temp,
	to: class,
	op: convop,
	value: (u64 | temp),
};

// dest = left rel right, výsledek je vždy třídy W
export type compare = struct {
	dest: temp,
	operands: class,
	rel: relation,
	left: (u64 | temp),
	right: (u64 | temp),
};

// dest = adresa globálního symbolu
export type symbol_addr = struct {
	dest: temp,
	symbol: str,
};

// Volání funkce, jejíž adresa je v dočasné hodnotě; symbol ve volání se
// nepoužívá.
export type call_indirect = struct {
	target: temp,
	call: call,
};

export type inst = (binary | alloc_slot | load | store | call | compare
	| symbol_addr | extend | truncate | call_indirect | fconst | negate
	| convert);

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

// Konec toku řízení: za voláním funkce, která se nevrací.
export type hlt = void;

export type jump = (ret | jmp | jnz | hlt);

export type block = struct {
	label: str,
	insts: []inst,
	jump: jump,
};

// Příchozí hodnota parametru, u agregátu její adresa.
export type param = struct {
	temp: temp,
	class: (class | aggregate),
};

export type func = struct {
	symbol: str,
	exported: bool,
	params: []param,
	result: (class | aggregate | void),
	variadic: bool, // za parametry je "..." jako v C
	blocks: []block,
};

// Počáteční hodnota "str": adresa bajtů, délka a kapacita.
export type string_header = struct {
	symbol: str, // data s bajty, prázdný řetězec žádná nemá
	length: size,
};

// Bajty řetězce.
export type text = str;

// Část statických dat struktury nebo pole: číslo o dané šířce, hlavička
// řetězce, nebo "void": tolik nulových bajtů.
export type part = struct {
	width: size,
	value: (u64 | string_header | void),
};

// Ukazatel na funkci v zadané sekci: "@init" a "@fini" funkce.
export type hook = struct {
	section: str,
	target: str,
};

// Globální data: číslo, hlavička řetězce, bajty řetězce, nebo posloupnost částí.
export type data = struct {
	symbol: str,
	exported: bool,
	// zarovnání, u čísla zároveň jeho šířka: 1, 2, 4 nebo 8
	bytes: size,
	value: (u64 | string_header | text | []part | hook),
};

export type program = struct {
	data: []data,
	funcs: []func,
};
