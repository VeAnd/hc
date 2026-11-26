// Typovaný strom: výstup sémantické analýzy a vstup pro lower/.
use ast;
use source;
use typesys;

export type expr = struct {
	pos: source::pos,
	result: *typesys::_type,
	value: (u64 | void), // zatím jen konstanty
};

export type func = struct {
	symbol: str,
	exported: bool,
	_type: *typesys::_type,
	body: nullable *expr, // null: jen prototyp nebo chyba v těle
};

fn check_func(
	ctx: *context,
	obj: *object,
	f: ast::decl_func,
) (void | nomem) = {
	const result = match (obj._type.repr) {
	case let ft: typesys::func_type =>
		yield ft.result;
	case =>
		return;
	};
	// TODO: pravidlo platí jen v kořenovém modulu
	if (obj.name == "main") {
		if (!obj.decl.exported || !fits(void, result)) {
			report(ctx, obj.decl.pos,
				"očekáváno 'export fn main() void'")?;
		};
	};

	let body: nullable *expr = null;
	match (f.body) {
	case let e: *ast::expr =>
		match (check_expr(ctx, e, result)?) {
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
	const value: (u64 | void) = match (e.repr) {
	case let n: u64 =>
		yield n;
	case ast::void_literal =>
		yield void;
	case ast::name =>
		report(ctx, e.pos, "v těle funkce zatím jen číslo nebo void")?;
		return;
	};
	if (!fits(value, expected)) {
		report(ctx, e.pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = e.pos,
		result = expected,
		value = value,
	})?;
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
