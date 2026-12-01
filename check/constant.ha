// Konstanty a globální proměnné: vyhodnocení deklarací a hledání jmen.
use ast;
use eval;
use source;
use strings;
use typesys;

// "def": hodnota se spočítá při překladu a dosadí všude, kde se jméno
// použije.
fn resolve_constant(
	ctx: *context,
	obj: *object,
	c: ast::decl_const,
) (void | nomem) = {
	const before = len(ctx.diags);
	walk_expr(ctx, c.init)?;
	const t = match (c._type) {
	case let t: *ast::_type =>
		yield walk_type(ctx, t, false)?;
	case null =>
		if (len(ctx.diags) == before) {
			report(ctx, obj.decl.pos,
				"typ konstanty je zatím povinný")?;
		};
		return;
	};
	obj._type = t;
	if (len(ctx.diags) != before
			|| typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (!is_integer(t) && !is_bool(t) && !is_string(t)) {
		report(ctx, obj.decl.pos,
			"zatím jen celočíselné konstanty, bool a řetězce")?;
		return;
	};
	obj.constant = constant_init(ctx, c.init, t)?;
};

// Globální "let" a "const". Bez inicializátoru jde jen o deklaraci
// proměnné definované jinde.
fn resolve_global(
	ctx: *context,
	obj: *object,
	g: ast::decl_global,
) (void | nomem) = {
	const before = len(ctx.diags);
	match (g.init) {
	case let e: *ast::expr =>
		walk_expr(ctx, e)?;
	case null => void;
	};
	const t = match (g._type) {
	case let t: *ast::_type =>
		yield walk_type(ctx, t, false)?;
	case null =>
		if (len(ctx.diags) == before) {
			report(ctx, obj.decl.pos,
				"typ globální proměnné je zatím povinný")?;
		};
		return;
	};
	obj._type = t;
	// proměnná vzniká i po chybě, ať nepřibývají další hlášení
	obj.global_var = alloc(variable {
		name = obj.symbol, // u globální proměnné slouží jako symbol
		_type = t,
		is_const = g.is_const,
		is_global = true,
	})?;
	if (len(ctx.diags) != before
			|| typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (!is_scalar(t) && !is_string(t)) {
		report(ctx, obj.decl.pos,
			"zatím jen celočíselné globální proměnné, bool, ukazatele a řetězce")?;
		return;
	};
	const init = match (g.init) {
	case let e: *ast::expr =>
		yield e;
	case null =>
		return;
	};
	let value = 0u64;
	let text: (string_constant | void) = void;
	match (constant_init(ctx, init, t)?) {
	case let v: u64 =>
		value = v;
	case let s: string_constant =>
		text = s;
	case void =>
		return;
	};
	append(ctx.globals, global {
		symbol = obj.symbol,
		exported = obj.decl.exported,
		_type = t,
		value = value,
		text = text,
	})?;
};

// Zkontroluje inicializátor a spočítá jeho hodnotu. Jména, na kterých
// závisí, už musí být vyhodnocená (walk_expr).
fn constant_init(
	ctx: *context,
	e: *ast::expr,
	t: *typesys::_type,
) (u64 | string_constant | void | nomem) = {
	const checked = match (check_expr(ctx, e, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (is_string(t)) {
		match (constant_string(checked)) {
		case let s: string_constant =>
			return s;
		case void => void;
		};
	} else {
		match (constant_value(checked)) {
		case let v: u64 =>
			return v;
		case void => void;
		};
	};
	report(ctx, e.pos, "inicializátor není konstantní")?;
};

// Hodnota konstantního výrazu typu str.
fn constant_string(e: *expr) (string_constant | void) = {
	match (e.value) {
	case let s: string_constant =>
		return s;
	case let c: cast =>
		return constant_string(c.operand);
	case =>
		return;
	};
};

// Hodnota konstantního výrazu z typovaného stromu, bool jako 0 nebo 1.
// void: výraz konstantní není, nebo se v něm dělí nulou.
fn constant_value(e: *expr) (u64 | void) = {
	match (e.value) {
	case let n: u64 =>
		return n;
	case let v: bool =>
		return if (v) 1u64 else 0u64;
	case let u: unary =>
		match (constant_value(u.operand)) {
		case let a: u64 =>
			return eval::unary(u.op, kind_of(e.result), a);
		case void =>
			return;
		};
	case let b: binary =>
		return constant_binary(b);
	case let c: cast =>
		match (constant_value(c.operand)) {
		case let a: u64 =>
			return eval::truncate(kind_of(e.result), a);
		case void =>
			return;
		};
	case =>
		return;
	};
};

fn constant_binary(b: binary) (u64 | void) = {
	if (is_string(b.left.result)) {
		return constant_string_comparison(b);
	};
	const left = match (constant_value(b.left)) {
	case let v: u64 =>
		yield v;
	case void =>
		return;
	};
	// zkrácené vyhodnocení: o výsledku může rozhodnout už levá strana
	if ((b.op == ast::binop::LAND && left == 0)
			|| (b.op == ast::binop::LOR && left != 0)) {
		return left;
	};
	const right = match (constant_value(b.right)) {
	case let v: u64 =>
		yield v;
	case void =>
		return;
	};
	match (eval::binary(b.op, kind_of(b.left.result), left, right)) {
	case let v: u64 =>
		return v;
	case eval::zero_division =>
		return;
	};
};

// "==" a "!=" dvou konstantních řetězců.
fn constant_string_comparison(b: binary) (u64 | void) = {
	const left = match (constant_string(b.left)) {
	case let s: string_constant =>
		yield s;
	case void =>
		return;
	};
	const right = match (constant_string(b.right)) {
	case let s: string_constant =>
		yield s;
	case void =>
		return;
	};
	const equal = left.data == right.data;
	return if (equal == (b.op == ast::binop::EQ)) 1u64 else 0u64;
};

// Vestavěný typ, podle kterého se počítá. Jiné než vestavěné typy
// konstantní hodnotu nemají.
fn kind_of(t: *typesys::_type) ast::builtin = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b;
	case =>
		return ast::builtin::INT;
	};
};

fn find_object(
	ctx: *context,
	id: ast::ident,
) (nullable *object | nomem) = {
	const name = strings::join("::", id...)?;
	defer free(name);
	return lookup(ctx, name);
};

// Lokální proměnná, jinak globální. Lokální jméno globální zastíní.
fn find_variable(
	ctx: *context,
	id: ast::ident,
) (nullable *variable | nomem) = {
	let result = find_local(ctx, id);
	if (result == null) {
		match (find_object(ctx, id)?) {
		case let obj: *object =>
			result = obj.global_var;
		case null => void;
		};
	};
	return result;
};

// Jméno, které není proměnnou: konstanta z "def", jinak chyba.
fn check_def_access(
	ctx: *context,
	pos: source::pos,
	id: ast::ident,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const obj = match (find_object(ctx, id)?) {
	case let o: *object =>
		yield o;
	case null =>
		report(ctx, pos, "neznámý identifikátor")?;
		return;
	};
	match (obj.decl.decl) {
	case ast::decl_const => void;
	case ast::decl_global =>
		return; // chyba v deklaraci už byla ohlášena
	case =>
		report(ctx, pos, "jméno neoznačuje hodnotu")?;
		return;
	};
	if (obj.constant is void) {
		return; // chyba v deklaraci už byla ohlášena
	};
	if (obj._type != expected) {
		report(ctx, pos, "typ konstanty neodpovídá")?;
		return;
	};
	const node: (u64 | bool | string_constant) = match (obj.constant) {
	case let v: u64 =>
		if (is_bool(expected)) {
			yield v != 0;
		};
		yield v;
	case let s: string_constant =>
		yield s;
	case void =>
		abort("konstanta bez hodnoty");
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = node,
	})?;
};

// Typ konstanty z "def" pro infer.
fn infer_constant(
	ctx: *context,
	id: ast::ident,
) (*typesys::_type | void | nomem) = {
	match (find_object(ctx, id)?) {
	case let obj: *object =>
		if (obj.decl.decl is ast::decl_const) {
			return obj._type;
		};
	case null => void;
	};
	return;
};
