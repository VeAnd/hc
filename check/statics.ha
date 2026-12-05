// "static assert", "static let/const" a "static append/insert/delete".
use ast;
use fmt;
use source;
use strings;
use typesys;

// Podmínka "static assert" se vyhodnotí při překladu. Zpráva je řetězcový
// literál.
fn eval_assert(
	ctx: *context,
	pos: source::pos,
	cond: *ast::expr,
	message: nullable *ast::expr,
) (void | nomem) = {
	const before = len(ctx.diags);
	walk_expr(ctx, cond)?;
	if (len(ctx.diags) != before) {
		return;
	};
	const t = typesys::lookup_builtin(&ctx.store, ast::builtin::BOOL)?;
	const checked = match (check_expr(ctx, cond, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const value = match (constant_value(checked)) {
	case let v: u64 =>
		yield v;
	case void =>
		report(ctx, pos, "podmínka static assert není konstantní")?;
		return;
	};
	if (value != 0) {
		return;
	};
	let text = "static assert selhal";
	match (message) {
	case let m: *ast::expr =>
		match (m.repr) {
		case let s: ast::string_literal =>
			text = fmt::asprintf("static assert selhal: {}", s.value)?;
		case =>
			report(ctx, m.pos, "zpráva musí být řetězcový literál")?;
			return;
		};
	case null => void;
	};
	report(ctx, pos, text)?;
};

fn resolve_assert(ctx: *context, a: ast::decl_assert) (void | nomem) = {
	eval_assert(ctx, a.cond.pos, a.cond, a.message)?;
};

fn static_callee(c: ast::call) str = {
	match (c.callee.repr) {
	case let n: ast::name =>
		if (len(n.ident) == 1) {
			return n.ident[0];
		};
	case => void;
	};
	return "";
};

// "static assert(...)", "static append(...)", "static insert(...)" a
// "static delete(...)"
fn check_static_call(
	ctx: *context,
	pos: source::pos,
	s: ast::static_expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const c = s.call.repr as ast::call;
	switch (static_callee(c)) {
	case "assert" =>
		if (len(c.args) < 1 || len(c.args) > 2 || c.spread) {
			report(ctx, pos, "static assert bere podmínku a zprávu")?;
			return;
		};
		eval_assert(ctx, pos, c.args[0],
			if (len(c.args) == 2) c.args[1] else null)?;
		return check_constant(ctx, pos, void, expected);
	case "append", "insert", "delete" =>
		ctx.static_call = true;
		defer ctx.static_call = false;
		return check_expr(ctx, s.call, expected);
	case =>
		report(ctx, pos,
			"'static' smí stát jen před let, const, assert, append, insert a delete")?;
		return;
	};
};

// Typ výrazu "static ...".
fn infer_static_call(
	ctx: *context,
	s: ast::static_expr,
) (*typesys::_type | void | nomem) = {
	const c = s.call.repr as ast::call;
	switch (static_callee(c)) {
	case "assert" =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID);
	case "append", "insert", "delete" =>
		return infer(ctx, s.call);
	case =>
		report(ctx, s.call.pos,
			"'static' smí stát jen před let, const, assert, append, insert a delete")?;
		return;
	};
};

// "static let x = init;": hodnota leží v datech programu a počáteční hodnotu
// musí znát překladač.
fn check_static_binding(
	ctx: *context,
	pos: source::pos,
	s: ast::static_binding,
) (*expr | void | nomem) = {
	const b = s.binding;
	let t = typesys::lookup_invalid(&ctx.store)?;
	match (b._type) {
	case let written: *ast::_type =>
		t = walk_type(ctx, resolve_unsized(written, b.init)?, false)?;
	case null =>
		match (infer_declared(ctx, b.init)?) {
		case let inferred: *typesys::_type =>
			t = inferred;
		case void => void;
		};
	};
	const before = len(ctx.diags);
	const init = check_initializer(ctx, pos, b.init, t)?;
	let name = "";
	if (len(ctx.ns) > 0) {
		name = strings::join(".", ctx.ns...)?;
	};
	const symbol = fmt::asprintf("{}.static.{}.{}", name,
		len(ctx.globals), b.name)?;
	append(ctx.scope, alloc(variable {
		name = b.name,
		_type = t,
		is_const = b.is_const,
		is_global = true,
		symbol = symbol,
	})?)?;
	match (init) {
	case let x: *expr =>
		let parts: []data_part = [];
		if (!flatten(x, 0, &parts)?) {
			report(ctx, b.init.pos, "inicializátor není konstantní")?;
			return;
		};
		for (let i = 1z; i < len(parts); i += 1) {
			let j = i;
			for (j > 0 && parts[j - 1].off > parts[j].off; j -= 1) {
				const tmp = parts[j];
				parts[j] = parts[j - 1];
				parts[j - 1] = tmp;
			};
		};
		append(ctx.globals, global {
			symbol = symbol,
			exported = false,
			_type = t,
			value = 0,
			text = void,
			aggregate = true,
			parts = parts,
		})?;
	case void =>
		if (len(ctx.diags) == before) {
			return;
		};
		return;
	};
	return check_constant(ctx, pos, void, void_type(ctx)?);
};
