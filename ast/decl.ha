use source;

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
	is_enum: bool, // "type e = enum { ... };": _type je úložný typ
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
