use source;

export type expr = struct {
	pos: source::pos, // u operátoru jeho pozice
	repr: (u64 | bool | name | void_literal | undefined_literal | string_literal | binary
		| typed_literal | float_literal | rune_literal
		| block | return_expr | binding | assign | call | if_expr
		| for_loop | for_each | break_stmt | continue_stmt | switch_expr | yield_expr
		| defer_expr | null_literal | type_test | type_assert
		| tuple_literal | unpack_binding
		| unary | cast | member
		| struct_literal | array_literal | indexing | len_expr | size_expr
		| slicing | match_guard | error_check | static_expr | static_binding | binding_group),
};

// "static append(...)", "static assert(...)": volání s mimořádnou sémantikou
export type static_expr = struct {
	call: *expr, // vždy ast::call
};

// "let i = 0, j = 1" v hlavičce "for": vazby ve společném rozsahu
export type binding_group = struct {
	items: []*expr,
};

// "static let x = ...;": proměnná s trvalým úložištěm
export type static_binding = struct {
	binding: binding,
};

// "@undefined": hodnota libovolného typu s nedefinovaným obsahem
export type undefined_literal = void;

export type void_literal = void;

// Hodnota po vyhodnocení escape sekvencí, vždy platné UTF-8.
export type string_literal = struct {
	value: str,
};

export type binary = struct {
	op: binop,
	left: *expr,
	right: *expr,
};

// Celé číslo s příponou, např. "5u8". Hodnota je zatím neoříznutá.
export type typed_literal = struct {
	value: u64,
	kind: builtin,
};

// Číslo s plovoucí řádovou čárkou: "1.5", "2e-3", "1f32". Bez přípony
// (kind je void) má typ podle očekávání a jinak f64.
export type float_literal = struct {
	value: f64,
	kind: (builtin | void),
};

// Literál rune
export type rune_literal = rune;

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

// "break" nebo "break :návěští"; bez návěští je label prázdné
export type break_stmt = struct {
	label: str,
};

export type continue_stmt = struct {
	label: str,
};

export type each_kind = enum {
	VALUE, // "for (let x .. pole)"
	POINTER, // "for (let p &.. pole)"
	ITERATOR, // "for (let x => výraz)"
};

// "for (let x .. pole) tělo": kontrola ho rozepíše na obyčejné "for".
export type for_each = struct {
	label: str,
	kind: each_kind,
	names: []str, // jedno jméno, nebo n-tice
	tuple: bool,
	is_const: bool,
	_type: nullable *_type,
	source: *expr,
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

// "defer výraz": provede se při opuštění nejbližšího bloku
export type defer_expr = struct {
	value: *expr,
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

export type unary = struct {
	op: unop,
	operand: *expr,
};

// "operand: typ"
export type cast = struct {
	operand: *expr,
	_type: *_type,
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
	autofill: bool, // "...": zbylá pole dostanou výchozí hodnoty
	undefined: bool, // "@undefined ...": pole bez výchozí hodnoty zůstanou nedefinovaná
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

// "size(typ)": velikost typu v bajtech, typ size
export type size_expr = struct {
	_type: *_type,
};

// "len(operand)"
export type len_expr = struct {
	operand: *expr,
};

// "object[start..end]", obě meze lze vynechat
export type slicing = struct {
	object: *expr,
	start: nullable *expr,
	end: nullable *expr,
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
