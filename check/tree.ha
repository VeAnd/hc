// Typovaný strom: výstup sémantické analýzy a vstup pro lower/.
use ast;
use source;
use typesys;

export type binary = struct {
	op: ast::binop,
	left: *expr,
	right: *expr,
};

export type local = struct {
	name: str,
	_type: *typesys::_type,
	is_const: bool,
};

export type block = struct {
	exprs: []*expr,
};

export type return_expr = struct {
	value: nullable *expr,
};

export type binding = struct {
	target: *local,
	init: *expr,
};

export type assign = struct {
	target: *local,
	value: *expr,
};

// Čtení lokální proměnné.
export type access = struct {
	target: *local,
};

export type call = struct {
	symbol: str,
	args: []*expr,
};

export type expr = struct {
	pos: source::pos,
	result: *typesys::_type,
	terminates: bool, // řízení se za tento výraz nedostane
	value: (u64 | void | binary | block | return_expr | binding | assign
		| access | call),
};

export type func = struct {
	symbol: str,
	exported: bool,
	_type: *typesys::_type,
	params: []*local, // v pořadí deklarace
	body: nullable *expr, // null: jen prototyp nebo chyba v těle
};

fn check_func(
	ctx: *context,
	obj: *object,
	f: ast::decl_func,
) (void | nomem) = {
	const signature = match (obj._type.repr) {
	case let ft: typesys::func_type =>
		yield ft;
	case =>
		return;
	};
	const result = signature.result;
	// TODO: pravidlo platí jen v kořenovém modulu
	if (obj.name == "main") {
		if (!obj.decl.exported || len(signature.params) != 0
				|| !fits(void, result)) {
			report(ctx, obj.decl.pos,
				"očekáváno 'export fn main() void'")?;
		};
	};

	// parametry jsou viditelné v celém těle
	const mark = len(ctx.scope);
	defer delete(ctx.scope[mark..]);

	const prototype = f.prototype.repr as ast::func_type;
	let params: []*local = [];
	for (let i = 0z; i < len(prototype.params); i += 1) {
		const p = &prototype.params[i];
		const t = signature.params[i];
		if (!is_integer(t) && !(typesys::dealias(t).repr
				is typesys::invalid)) {
			report(ctx, p.pos, "zatím jen celočíselné parametry")?;
		};
		const target = alloc(local {
			name = p.name,
			_type = t,
			is_const = false,
		})?;
		append(params, target)?;
		append(ctx.scope, target)?;
	};

	let body: nullable *expr = null;
	match (f.body) {
	case let e: *ast::expr =>
		match (check_body(ctx, e, result)?) {
		case let checked: *expr =>
			body = checked;
		case void => void;
		};
	case null => void;
	};
	append(ctx.funcs, func {
		symbol = obj.name,
		exported = obj.decl.exported,
		_type = obj._type,
		params = params,
		body = body,
	})?;
};

// Zkontroluje výraz proti očekávanému typu. Po chybě vrací void.
fn check_expr(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (typesys::dealias(expected).repr is typesys::invalid) {
		return; // chyba už byla ohlášena
	};
	return match (e.repr) {
	case let n: u64 =>
		yield check_constant(ctx, e.pos, n, expected)?;
	case ast::void_literal =>
		yield check_constant(ctx, e.pos, void, expected)?;
	case let n: ast::name =>
		yield check_access(ctx, e.pos, n.ident, expected)?;
	case let b: ast::binary =>
		yield check_binary(ctx, e.pos, b, expected)?;
	case let c: ast::call =>
		yield check_call_value(ctx, e.pos, c, expected)?;
	case =>
		report(ctx, e.pos, "tento výraz jako hodnotu zatím neumím")?;
		yield void;
	};
};

fn check_constant(
	ctx: *context,
	pos: source::pos,
	value: (u64 | void),
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!fits(value, expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = value,
	})?;
};

// Oba operandy i výsledek mají stejný celočíselný typ.
fn check_binary(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_integer(expected)) {
		report(ctx, pos, "aritmetika vyžaduje celočíselný typ")?;
		return;
	};
	const left = match (check_expr(ctx, b.left, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const right = match (check_expr(ctx, b.right, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	// TODO: po zavedení eval/ hlídat i složené konstantní výrazy
	if (b.op == ast::binop::DIV || b.op == ast::binop::MOD) {
		match (right.value) {
		case let n: u64 =>
			if (n == 0) {
				report(ctx, pos, "dělení nulou")?;
				return;
			};
		case => void;
		};
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

fn is_integer(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::INT || b == ast::builtin::SIZE;
	case => void;
	};
	return false;
};

// Lze konstantu použít tam, kde se čeká typ t?
fn fits(value: (u64 | void), t: *typesys::_type) bool = {
	const b = match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		yield b;
	case =>
		return false;
	};
	return match (value) {
	case let n: u64 =>
		yield b == ast::builtin::SIZE
			|| (b == ast::builtin::INT && n <= 2147483647);
	case void =>
		yield b == ast::builtin::VOID;
	};
};
