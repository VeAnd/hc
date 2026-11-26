// Těla funkcí: bloky, příkazy a lokální proměnné.
// Všechny funkce vracejí po ohlášené chybě void.
use ast;
use source;
use typesys;

fn check_body(
	ctx: *context,
	e: *ast::expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	match (e.repr) {
	case let b: ast::block =>
		const checked = match (check_block(ctx, e.pos, b, result)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		if (!checked.terminates && !fits(void, result)
				&& !(typesys::dealias(result).repr
					is typesys::invalid)) {
			report(ctx, e.pos,
				"funkce musí skončit příkazem return")?;
			return;
		};
		return checked;
	case => void;
	};
	return check_expr(ctx, e, result);
};

fn check_block(
	ctx: *context,
	pos: source::pos,
	b: ast::block,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	// proměnné deklarované v bloku na jeho konci zaniknou
	const mark = len(ctx.scope);
	defer delete(ctx.scope[mark..]);

	let exprs: []*expr = [];
	let terminates = false;
	let failed = false;
	for (let item .. b.exprs) {
		if (terminates) {
			report(ctx, item.pos, "nedosažitelný kód")?;
			return;
		};
		match (check_stmt(ctx, item, result)?) {
		case let checked: *expr =>
			terminates = checked.terminates;
			append(exprs, checked)?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = terminates,
		value = block { exprs = exprs },
	})?;
};

fn check_stmt(
	ctx: *context,
	e: *ast::expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	return match (e.repr) {
	case let b: ast::binding =>
		yield check_binding(ctx, e.pos, b)?;
	case let a: ast::assign =>
		yield check_assign(ctx, e.pos, a)?;
	case let r: ast::return_expr =>
		yield check_return(ctx, e.pos, r, result)?;
	case let b: ast::block =>
		yield check_block(ctx, e.pos, b, result)?;
	case ast::void_literal =>
		const t = void_type(ctx)?;
		yield check_constant(ctx, e.pos, void, t)?;
	case =>
		report(ctx, e.pos, "zahození hodnoty zatím neumím")?;
		yield void;
	};
};

fn check_binding(
	ctx: *context,
	pos: source::pos,
	b: ast::binding,
) (*expr | void | nomem) = {
	const t = walk_type(ctx, b._type, false)?;
	// inicializátor ještě novou proměnnou nevidí
	const init = check_initializer(ctx, pos, b.init, t)?;
	// proměnná vzniká i po chybě, ať nepřibývají další hlášení
	const target = alloc(local {
		name = b.name,
		_type = t,
		is_const = b.is_const,
	})?;
	append(ctx.scope, target)?;

	const value = match (init) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const stmt_type = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = stmt_type,
		terminates = false,
		value = binding { target = target, init = value },
	})?;
};

fn check_initializer(
	ctx: *context,
	pos: source::pos,
	init: *ast::expr,
	t: *typesys::_type,
) (*expr | void | nomem) = {
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (!is_integer(t)) {
		report(ctx, pos, "zatím jen celočíselné proměnné")?;
		return;
	};
	return check_expr(ctx, init, t);
};

fn check_assign(
	ctx: *context,
	pos: source::pos,
	a: ast::assign,
) (*expr | void | nomem) = {
	let found: nullable *local = null;
	match (a.target.repr) {
	case let n: ast::name =>
		found = find_local(ctx, n.ident);
	case => void;
	};
	const target = match (found) {
	case let l: *local =>
		yield l;
	case null =>
		report(ctx, pos, "přiřadit lze jen do lokální proměnné")?;
		return;
	};
	if (target.is_const) {
		report(ctx, pos, "do konstanty nelze přiřadit")?;
		return;
	};
	const value = match (check_expr(ctx, a.value, target._type)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = assign { target = target, value = value },
	})?;
};

fn check_return(
	ctx: *context,
	pos: source::pos,
	r: ast::return_expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	let value: nullable *expr = null;
	match (r.value) {
	case let v: *ast::expr =>
		match (check_expr(ctx, v, result)?) {
		case let x: *expr =>
			value = x;
		case void =>
			return;
		};
	case null =>
		if (!fits(void, result)) {
			report(ctx, pos, "chybí návratová hodnota")?;
			return;
		};
	};
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = true,
		value = return_expr { value = value },
	})?;
};

fn check_access(
	ctx: *context,
	pos: source::pos,
	id: ast::ident,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const target = match (find_local(ctx, id)) {
	case let l: *local =>
		yield l;
	case null =>
		report(ctx, pos, "neznámá lokální proměnná")?;
		return;
	};
	if (typesys::dealias(target._type).repr is typesys::invalid) {
		return;
	};
	if (target._type != expected) {
		report(ctx, pos, "typ proměnné neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = access { target = target },
	})?;
};

// Hledá od nejvnitřnější deklarace, takže funguje zastínění.
fn find_local(ctx: *context, id: ast::ident) nullable *local = {
	if (len(id) != 1) {
		return null;
	};
	for (let i = len(ctx.scope); i > 0; i -= 1) {
		if (ctx.scope[i - 1].name == id[0]) {
			return ctx.scope[i - 1];
		};
	};
	return null;
};

fn void_type(ctx: *context) (*typesys::_type | nomem) = {
	return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID);
};
