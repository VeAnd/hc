use source;

// Části jména oddělené "::", např. a::b je ["a", "b"].
export type ident = []str;

export type import_alias = str;
export type import_members = []str;
export type import_wildcard = void;

export type import = struct {
	pos: source::pos,
	ident: ident,
	bindings: (void | import_alias | import_members | import_wildcard),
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
};

export type name = struct {
	ident: ident,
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
};

// "[length]elem", délka je konstantní výraz; u "[_]elem" chybí a určí ji
// literál pole v inicializátoru
export type array_type = struct {
	length: nullable *expr,
	elem: *_type,
};

// "[]elem"
export type slice_type = struct {
	elem: *_type,
};

export type param = struct {
	pos: source::pos,
	name: str,
	_type: *_type,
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

export type _type = struct {
	pos: source::pos,
	repr: (builtin | name | pointer | struct_type | func_type
		| array_type | slice_type | tuple_type | union_type
		| resolved),
};

export type void_literal = void;

// Celé číslo s příponou, např. "5u8". Hodnota je zatím neoříznutá.
export type typed_literal = struct {
	value: u64,
	kind: builtin,
};

// Literál rune
export type rune_literal = rune;

// Hodnota po vyhodnocení escape sekvencí, vždy platné UTF-8.
export type string_literal = struct {
	value: str,
};

export type binop = enum {
	ADD,
	SUB,
	MUL,
	DIV,
	MOD,
	EQ,
	NE,
	LT,
	LE,
	GT,
	GE,
	LAND, // "&&"
	LOR, // "||"
	LXOR, // "^^"
	BAND, // "&"
	BOR, // "|"
	BXOR, // "^"
	SHL, // "<<"
	SHR, // ">>"
};

export fn is_comparison(op: binop) bool = {
	switch (op) {
	case binop::EQ, binop::NE, binop::LT, binop::LE, binop::GT,
			binop::GE =>
		return true;
	case =>
		return false;
	};
};

export fn is_logical(op: binop) bool =
	op == binop::LAND || op == binop::LOR || op == binop::LXOR;

export fn is_shift(op: binop) bool = op == binop::SHL || op == binop::SHR;

export type binary = struct {
	op: binop,
	left: *expr,
	right: *expr,
};

export type unop = enum {
	NEG, // "-"
	NOT, // "!"
	BNOT, // "~"
	ADDR, // "&"
	DEREF, // "*"
};

export type unary = struct {
	op: unop,
	operand: *expr,
};

// "null"
export type null_literal = void;

// "výraz is typ" nebo "výraz is null" (_type je pak null)
export type type_test = struct {
	operand: *expr,
	_type: nullable *_type,
};

// "výraz as typ": ukazatel, o kterém víme, že není null
export type type_assert = struct {
	operand: *expr,
	_type: *_type,
};

// "operand: typ"
export type cast = struct {
	operand: *expr,
	_type: *_type,
};

// "(T1, T2, ...)"
export type tuple_type = struct {
	items: []*_type,
};

// Už vyřešený typ, který si kontrola sama vložila do syntaktického stromu.
export type resolved = struct {
	value: *opaque,
};

// "(T1 | T2 | ...)": tagovaná unie
export type union_type = struct {
	members: []*_type,
};

// "(a, b, ...)" s alespoň dvěma hodnotami
export type tuple_literal = struct {
	items: []*expr,
};

// "let (a, b) = hodnota"; jméno "_" hodnotu zahodí
export type unpack_binding = struct {
	names: []str,
	is_const: bool,
	_type: nullable *_type,
	init: *expr,
};

// "object.name"
export type member = struct {
	object: *expr,
	name: str,
};

// Hodnota jednoho pole v literálu struktury.
export type field_value = struct {
	pos: source::pos,
	name: str,
	value: *expr,
};

// "point { x = 1, y = 2 }", pole v pořadí zápisu
export type struct_literal = struct {
	_type: *_type, // pojmenovaný typ struktury
	fields: []field_value,
};

// "[1, 2, 3]"
export type array_literal = struct {
	items: []*expr,
	expand: bool, // "[a, b...]": poslední prvek vyplní zbytek pole
};

// "object[index]"
export type indexing = struct {
	object: *expr,
	index: *expr,
};

// "object[start..end]", obě meze lze vynechat
export type slicing = struct {
	object: *expr,
	start: nullable *expr,
	end: nullable *expr,
};

// "len(operand)"
export type len_expr = struct {
	operand: *expr,
};

export type block = struct {
	label: str, // ":návěští { ... }", jinak prázdné
	exprs: []*expr,
};

// "return" je klíčové slovo, proto "_expr".
export type return_expr = struct {
	value: nullable *expr,
};

// Lokální "let" nebo "const".
export type binding = struct {
	name: str,
	is_const: bool,
	_type: nullable *_type, // null: typ se odvodí z inicializátoru
	init: *expr,
};

export type assign = struct {
	op: (void | binop), // u "+=" apod. příslušná operace
	target: *expr,
	value: *expr,
};

export type call = struct {
	callee: *expr,
	args: []*expr,
	spread: bool, // za posledním argumentem je "..."
};

// "if" i "else" jsou klíčová slova.
export type if_expr = struct {
	cond: *expr,
	then: *expr,
	otherwise: nullable *expr,
};

export type for_loop = struct {
	label: str, // "for :návěští (...)", jinak prázdné
	init: nullable *expr, // vazba před první iterací
	cond: *expr,
	after: nullable *expr, // krok na konci každé iterace
	body: *expr,
};

// "switch (hodnota) { case a, b => příkazy; case => příkazy; }"
export type switch_expr = struct {
	label: str, // "switch :návěští (...)": označuje tělo každého případu
	value: *expr,
	cases: []switch_case,
};

// Bez možností jde o případ "case =>", který platí pro všechno ostatní.
export type switch_case = struct {
	options: []*expr,
	body: []*expr,
};

// "yield" nebo "yield hodnota": hodnota nejvnitřnějšího bloku nebo případu
export type yield_expr = struct {
	label: str, // "yield :návěští, hodnota"; bez návěští míří na nejbližší blok
	value: nullable *expr,
};

// "break" nebo "break :návěští"; bez návěští je label prázdné
export type break_stmt = struct {
	label: str,
};

export type continue_stmt = struct {
	label: str,
};

// "defer výraz": provede se při opuštění nejbližšího bloku
export type defer_expr = struct {
	value: *expr,
};

// "výraz?" (propagate) nebo "výraz!": operand je unie s chybovými členy.
// "?" chyby vrátí z funkce, "!" na nich ukončí program.
export type error_check = struct {
	operand: *expr,
	propagate: bool,
};

// Pomocný příkaz, který parser vkládá do rozepsaného "match": ověří, že
// případy pokrývají všechny možnosti hodnoty uložené v proměnné subject.
// Případ null znamená "case null", default "case =>".
export type match_guard = struct {
	subject: str,
	cases: []nullable *_type,
	has_default: bool,
};

export type expr = struct {
	pos: source::pos, // u operátoru jeho pozice
	repr: (u64 | bool | name | void_literal | string_literal | binary
		| typed_literal | rune_literal
		| block | return_expr | binding | assign | call | if_expr
		| for_loop | break_stmt | continue_stmt | switch_expr | yield_expr
		| defer_expr | null_literal | type_test | type_assert
		| tuple_literal | unpack_binding
		| unary | cast | member
		| struct_literal | array_literal | indexing | len_expr
		| slicing | match_guard | error_check),
};

export type decl_const = struct {
	ident: ident,
	_type: nullable *_type,
	init: *expr,
};

export type decl_global = struct {
	is_const: bool,
	ident: ident,
	_type: nullable *_type,
	init: nullable *expr,
};

export type decl_type = struct {
	ident: ident,
	_type: *_type,
	is_error: bool, // "type e = !T;"
};

export type decl_func = struct {
	ident: ident,
	prototype: *_type, // repr je func_type
	body: nullable *expr,
};

// "def a = 1, b = 2;" parser rozloží na dvě deklarace.
export type decl = struct {
	pos: source::pos,
	exported: bool,
	symbol: str, // z "@symbol", prázdný: atribut tam není
	decl: (decl_const | decl_global | decl_type | decl_func),
};

// Jeden zdrojový soubor.
export type subunit = struct {
	imports: []import,
	decls: []decl,
};
