use source;

export type _type = struct {
	pos: source::pos,
	repr: (builtin | name | pointer | struct_type | func_type
		| array_type | slice_type | tuple_type | union_type
		| resolved),
};

// Minimální typy a výrazy; další varianty přidávejte postupně.
export type builtin = enum {
	BOOL,
	INT,
	SIZE,
	STR,
	VOID,
	OPAQUE, // hodnotu nemá, má smysl jen za ukazatelem
	UINT,
	I8,
	I16,
	I32,
	I64,
	U8,
	U16,
	U32,
	U64,
	RUNE,
	UINTPTR,
	NEVER, // jen jako výsledek funkce, která se nevrací
	F32,
	F64,
};

export type pointer = struct {
	referent: *_type,
	maybe_null: bool, // "nullable *T"
};

export type field = struct {
	pos: source::pos,
	name: str,
	_type: *_type,
};

export type struct_type = struct {
	fields: []field,
	packed: bool, // "@packed struct": bez mezer, zarovnání 1
	overlay: bool, // "union { ... }": členy leží přes sebe
};

export type param = struct {
	pos: source::pos,
	name: str,
	_type: *_type,
	is_const: bool, // "a: const T": parametr je konstantní vazba
	default: nullable *expr, // "a: int = 5": hodnota vynechaného argumentu
};

// Proměnný počet argumentů
export type variadism = enum {
	NONE,
	HARE, // "a: T...", poslední parametr, ve funkci má typ "[]T"
	C, // "..." za parametry, jako v jazyce C
};

export type func_type = struct {
	params: []param, // typ "a: T..." je zde "T"
	result: *_type,
	variadism: variadism,
};

// "[length]elem", délka je konstantní výraz; u "[_]elem" chybí a určí ji
// literál pole v inicializátoru
export type array_type = struct {
	unbounded: bool, // "[*]T"
	length: nullable *expr,
	elem: *_type,
};

// "[]elem"
export type slice_type = struct {
	elem: *_type,
};

// "(T1, T2, ...)"
export type tuple_type = struct {
	items: []*_type,
};

// "(T1 | T2 | ...)": tagovaná unie
export type union_type = struct {
	members: []*_type,
};

// Už vyřešený typ, který si kontrola sama vložila do syntaktického stromu.
export type resolved = struct {
	value: *opaque,
};
