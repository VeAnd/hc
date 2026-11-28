// Typovaný strom: výstup sémantické analýzy a vstup pro lower/.
use ast;
use source;
use strings;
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

export type unary = struct {
	op: ast::unop,
	operand: *expr,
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

export type if_expr = struct {
	cond: *expr,
	then: *expr,
	otherwise: nullable *expr,
};

export type for_loop = struct {
	init: nullable *expr,
	cond: *expr,
	after: nullable *expr,
	body: *expr,
};

export type break_stmt = void;
export type continue_stmt = void;

export type expr = struct {
	pos: source::pos,
	result: *typesys::_type,
	terminates: bool, // řízení se za tento výraz nedostane
	value: (u64 | bool | void | binary | block | return_expr | binding
		| assign | access | call | if_expr | for_loop | break_stmt
		| continue_stmt | unary),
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
		if (!is_scalar(t) && !(typesys::dealias(t).repr
				is typesys::invalid)) {
			report(ctx, p.pos,
				"zatím jen parametry typu int, size a bool")?;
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
	case let v: bool =>
		yield check_constant(ctx, e.pos, v, expected)?;
	case ast::void_literal =>
		yield check_constant(ctx, e.pos, void, expected)?;
	case let n: ast::name =>
		yield check_access(ctx, e.pos, n.ident, expected)?;
	case let b: ast::binary =>
		yield if (ast::is_comparison(b.op))
			check_comparison(ctx, e.pos, b, expected)?
		else if (ast::is_logical(b.op))
			check_logical(ctx, e.pos, b, expected)?
		else check_binary(ctx, e.pos, b, expected)?;
	case let u: ast::unary =>
		yield check_unary(ctx, e.pos, u, expected)?;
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
	value: (u64 | bool | void),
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

// Aritmetika: oba operandy i výsledek mají stejný celočíselný typ.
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

// "&&" a "||": oba operandy i výsledek jsou bool.
fn check_logical(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_bool(expected)) {
		report(ctx, pos, "výsledkem logické operace je bool")?;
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
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

// "!x" pro bool, "-x" pro znaménkový celočíselný typ.
fn check_unary(
	ctx: *context,
	pos: source::pos,
	u: ast::unary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	switch (u.op) {
	case ast::unop::NOT =>
		if (!is_bool(expected)) {
			report(ctx, pos, "výsledkem logické operace je bool")?;
			return;
		};
	case ast::unop::NEG =>
		if (!is_signed(expected)) {
			report(ctx, pos,
				"unární minus vyžaduje znaménkový typ")?;
			return;
		};
	};

	let operand: nullable *expr = null;
	match (u.operand.repr) {
	case let n: u64 =>
		// 2147483648 se do int nevejde, ale -2147483648 ano
		if (u.op == ast::unop::NEG && n == 2147483648) {
			operand = alloc(expr {
				pos = u.operand.pos,
				result = expected,
				terminates = false,
				value = n,
			})?;
		};
	case => void;
	};
	if (operand == null) {
		match (check_expr(ctx, u.operand, expected)?) {
		case let x: *expr =>
			operand = x;
		case void =>
			return;
		};
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = unary { op = u.op, operand = operand as *expr },
	})?;
};

// Porovnání: operandy mají stejný typ, výsledek je bool.
fn check_comparison(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_bool(expected)) {
		report(ctx, pos, "výsledkem porovnání je bool")?;
		return;
	};
	// typ operandů určí ten z nich, který ho má; jinak int
	let hint = infer(ctx, b.left)?;
	if (hint is void) {
		hint = infer(ctx, b.right)?;
	};
	const t = match (hint) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		yield typesys::lookup_builtin(&ctx.store, ast::builtin::INT)?;
	};
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	const equality = b.op == ast::binop::EQ || b.op == ast::binop::NE;
	if (!is_integer(t) && !(equality && is_bool(t))) {
		report(ctx, pos, "tyto hodnoty nelze porovnat")?;
		return;
	};
	const left = match (check_expr(ctx, b.left, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const right = match (check_expr(ctx, b.right, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

// Typ výrazu, pokud ho lze poznat bez očekávaného typu. Nic nehlásí.
// Číselná konstanta vlastní typ nemá.
fn infer(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (e.repr) {
	case bool =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::BOOL)?;
	case let n: ast::name =>
		match (find_local(ctx, n.ident)) {
		case let l: *local =>
			return l._type;
		case null =>
			return;
		};
	case let c: ast::call =>
		return infer_call(ctx, c);
	case let u: ast::unary =>
		return infer(ctx, u.operand);
	case let b: ast::binary =>
		if (ast::is_comparison(b.op)) {
			return typesys::lookup_builtin(&ctx.store,
				ast::builtin::BOOL)?;
		};
		match (infer(ctx, b.left)?) {
		case let t: *typesys::_type =>
			return t;
		case void =>
			return infer(ctx, b.right);
		};
	case =>
		return;
	};
};

fn infer_call(
	ctx: *context,
	c: ast::call,
) (*typesys::_type | void | nomem) = {
	const id = match (c.callee.repr) {
	case let n: ast::name =>
		yield n.ident;
	case =>
		return;
	};
	if (find_local(ctx, id) != null) {
		return;
	};
	const name = strings::join("::", id...)?;
	defer free(name);
	match (lookup(ctx, name)) {
	case let obj: *object =>
		match (obj._type.repr) {
		case let ft: typesys::func_type =>
			return ft.result;
		case =>
			return;
		};
	case null =>
		return;
	};
};

fn is_bool(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::BOOL;
	case => void;
	};
	return false;
};

fn is_signed(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::INT;
	case => void;
	};
	return false;
};

// Typy, které se vejdou do jednoho registru a umíme je uložit.
fn is_scalar(t: *typesys::_type) bool = is_integer(t) || is_bool(t);

fn is_integer(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::INT || b == ast::builtin::SIZE;
	case => void;
	};
	return false;
};

// Lze konstantu použít tam, kde se čeká typ t?
fn fits(value: (u64 | bool | void), t: *typesys::_type) bool = {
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
	case bool =>
		yield b == ast::builtin::BOOL;
	case void =>
		yield b == ast::builtin::VOID;
	};
};
