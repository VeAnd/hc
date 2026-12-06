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
	let t = typesys::lookup_invalid(&ctx.store)?;
	match (c._type) {
	case let written: *ast::_type =>
		t = walk_type(ctx, written, false)?;
	case null =>
		if (len(ctx.diags) != before) {
			return;
		};
		match (infer_declared(ctx, c.init)?) {
		case let inferred: *typesys::_type =>
			t = inferred;
		case void =>
			return;
		};
	};
	obj._type = t;
	if (len(ctx.diags) != before
			|| typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (c._type is null && !(c.init.repr is ast::array_literal)
			&& infer(ctx, c.init)? is void
			&& (flexible_float(c.init)
				|| flexible_value(ctx, c.init)? is flexible)) {
		obj.flexible = true;
	};
	if (!is_integer(t) && !is_float(t) && !is_bool(t) && !is_string(t)
			&& !is_rune(t)) {
		report(ctx, obj.decl.pos,
			"zatím jen číselné konstanty, bool a řetězce")?;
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
	let t = typesys::lookup_invalid(&ctx.store)?;
	match (g._type) {
	case let written: *ast::_type =>
		t = walk_type(ctx, written, false)?;
	case null =>
		const init = match (g.init) {
		case let e: *ast::expr =>
			yield e;
		case null =>
			return; // parser to vyloučil
		};
		if (len(ctx.diags) != before) {
			return;
		};
		match (infer_declared(ctx, init)?) {
		case let inferred: *typesys::_type =>
			t = inferred;
		case void =>
			return;
		};
	};
	obj._type = t;
	// proměnná vzniká i po chybě, ať nepřibývají další hlášení
	obj.global_var = alloc(variable {
		symbol = obj.symbol,
		name = obj.symbol, // u globální proměnné slouží jako symbol
		_type = t,
		is_const = g.is_const,
		is_global = true,
	})?;
	if (len(ctx.diags) != before
			|| typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	const init = match (g.init) {
	case let e: *ast::expr =>
		yield e;
	case null =>
		return;
	};
	if (!is_scalar(t) && !is_string(t)) {
		match (aggregate_init(ctx, init, t)?) {
		case let parts: []data_part =>
			append(ctx.globals, global {
				symbol = obj.symbol,
				exported = obj.decl.exported,
				_type = t,
				value = 0,
				text = void,
				aggregate = true,
				parts = parts,
			})?;
		case void => void;
		};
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
		aggregate = false,
		parts = [],
	})?;
};

// Zkontroluje inicializátor struktury nebo pole a rozloží ho na části.
fn aggregate_init(
	ctx: *context,
	init: *ast::expr,
	t: *typesys::_type,
) ([]data_part | void | nomem) = {
	if (!is_storable(t)) {
		report(ctx, init.pos, "globální proměnnou tohoto typu zatím neumím")?;
		return;
	};
	const checked = match (check_expr(ctx, init, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	let parts: []data_part = [];
	if (!flatten(checked, 0, &parts)?) {
		report(ctx, init.pos, "inicializátor není konstantní")?;
		return;
	};
	// seřadit podle posunu (pole se v literálu smí psát v libovolném pořadí)
	for (let i = 1z; i < len(parts); i += 1) {
		let j = i;
		for (j > 0 && parts[j - 1].off > parts[j].off; j -= 1) {
			const tmp = parts[j];
			parts[j] = parts[j - 1];
			parts[j - 1] = tmp;
		};
	};
	return parts;
};

// Rozloží konstantní výraz na čísla a řetězce na pevných posunech.
fn flatten(
	e: *expr,
	base: size,
	parts: *[]data_part,
) (bool | nomem) = {
	if (is_string(e.result)) {
		match (constant_string(e)) {
		case let s: string_constant =>
			append(parts, data_part {
				off = base, width = 24, value = 0, text = s,
			})?;
			return true;
		case void =>
			return false;
		};
	};
	match (e.value) {
	case let l: struct_literal =>
		for (let f .. l.fields) {
			const width = typesys::dealias(f.value.result).layout.bytes;
			for (let k = 0z; k < f.copies; k += 1) {
				if (!flatten(f.value, base + f.off + k * width, parts)?) {
					return false;
				};
			};
		};
		return true;
	case =>
		void;
	};
	match (constant_value(e)) {
	case let v: u64 =>
		append(parts, data_part {
			off = base,
			width = typesys::dealias(e.result).layout.bytes,
			value = v,
			text = void,
		})?;
		return true;
	case void =>
		return false;
	};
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
			if (is_float(e.result)) {
				return eval::float_negate(kind_of(e.result), a);
			};
			return eval::unary(u.op, kind_of(e.result), a);
		case void =>
			return;
		};
	case let b: binary =>
		return constant_binary(b);
	case let c: cast =>
		match (constant_value(c.operand)) {
		case let a: u64 =>
			if (is_float(e.result) || is_float(c.operand.result)) {
				return eval::convert(kind_of(c.operand.result),
					kind_of(e.result), a);
			};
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
	if (is_float(b.left.result)) {
		return eval::float_binary(b.op, kind_of(b.left.result), left,
			right);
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
	case ast::decl_type =>
		// jméno typu, který má jedinou hodnotu void ("type e = !void;")
		if (!is_void(obj._type) || obj._type != expected) {
			report(ctx, pos, "jméno typu zde nelze použít jako hodnotu")?;
			return;
		};
		return alloc(expr {
			pos = pos,
			result = expected,
			terminates = false,
			value = void,
		})?;
	case =>
		report(ctx, pos, "jméno neoznačuje hodnotu")?;
		return;
	};
	if (obj.constant is void) {
		return; // chyba v deklaraci už byla ohlášena
	};
	if (obj.flexible) {
		return check_flexible_def(ctx, pos, obj, expected);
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

// Konstanta z čísla bez přípony se vejde do kteréhokoli celočíselného typu,
// do kterého se vejde její hodnota.
fn check_flexible_def(
	ctx: *context,
	pos: source::pos,
	obj: *object,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const v = obj.constant as u64;
	if (is_float(obj._type)) {
		// "def X = 1e-14;" se hodí do f32 i f64
		if (!is_float(expected)) {
			report(ctx, pos, "typ konstanty neodpovídá")?;
			return;
		};
		return alloc(expr {
			pos = pos,
			result = expected,
			terminates = false,
			value = eval::convert(kind_of(obj._type),
				kind_of(expected), v),
		})?;
	};
	const negative = is_signed(obj._type) && (v: i64) < 0;
	if (!is_integer(expected)) {
		report(ctx, pos, "typ konstanty neodpovídá")?;
		return;
	};
	if (negative) {
		const smallest = -(typesys::largest(kind_of(expected)): i64) - 1;
		if (!is_signed(expected) || (v: i64) < smallest) {
			report(ctx, pos, "hodnota konstanty se do typu nevejde")?;
			return;
		};
	} else if (v > typesys::largest(kind_of(expected))) {
		report(ctx, pos, "hodnota konstanty se do typu nevejde")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = eval::truncate(kind_of(expected), v),
	})?;
};

// Typ konstanty z "def" pro infer. Číslo bez přípony typ nemá.
fn infer_constant(
	ctx: *context,
	id: ast::ident,
) (*typesys::_type | void | nomem) = {
	match (find_object(ctx, id)?) {
	case let obj: *object =>
		if (obj.decl.decl is ast::decl_const && !obj.flexible) {
			return obj._type;
		};
		if (obj.decl.decl is ast::decl_type && is_void(obj._type)) {
			return obj._type;
		};
	case null => void;
	};
	return;
};
