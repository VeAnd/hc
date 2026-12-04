// Dynamická paměť: nomem, alloc() a free().
use ast;
use source;
use typesys;

// "nomem" je vestavěný chybový typ "type nomem = !void;" společný pro všechny
// moduly.
fn builtin_nomem(ctx: *context) (*object | nomem) = {
	match (ctx.nomem_object) {
	case let obj: *object =>
		return obj;
	case null => void;
	};
	const t = typesys::new_alias(&ctx.store, "nomem")?;
	typesys::complete_alias(t,
		typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?);
	typesys::mark_error(t);
	const pos = source::pos { file = 0, line = 0, col = 0 };
	const ident: ast::ident = alloc(["nomem"])?;
	const written = alloc(ast::_type {
		pos = pos,
		repr = ast::builtin::VOID,
	})?;
	const d = alloc(ast::decl {
		pos = pos,
		exported = false,
		symbol = "",
		decl = ast::decl_type {
			ident = ident,
			_type = written,
			is_error = true,
		},
	})?;
	const obj = alloc(object {
		name = "nomem",
		symbol = "nomem",
		decl = d,
		sub = alloc(ast::subunit { imports = [], decls = [] })?,
		status = status::DONE,
		_type = t,
		global_var = null,
		constant = void,
		flexible = false,
	})?;
	ctx.nomem_object = obj;
	return obj;
};

// "alloc(x)": hodnota se zkopíruje do nové paměti; výsledek je
// "(*T | nomem)". Tagy členů jsou předem vypočtené pro lowering.
export type alloc_expr = struct {
	value: *expr,
	pointer_tag: u32,
	nomem_tag: u32,
};

// "free(p)": uvolní paměť ukazatele (i nullable); u slicu a řetězce paměť,
// na kterou ukazuje jejich hlavička.
export type free_expr = struct {
	operand: *expr,
	is_header: bool,
};

// Je volání "name(...)" vestavěnou funkcí?
fn is_builtin_call(
	ctx: *context,
	c: ast::call,
	name: str,
) (bool | nomem) = {
	match (c.callee.repr) {
	case let n: ast::name =>
		if (len(n.ident) != 1 || n.ident[0] != name) {
			return false;
		};
		if (find_local(ctx, n.ident) != null) {
			return false;
		};
		return find_object(ctx, n.ident)? is null;
	case =>
		return false;
	};
};

// Typ, který má mít hodnota v "alloc(x)": typ výrazu, u čísla bez přípony int.
fn alloc_value_type(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		return t;
	case void => void;
	};
	match (flexible_value(ctx, e)?) {
	case let f: flexible =>
		return default_integer(ctx, [f])?;
	case void =>
		return;
	};
};

fn alloc_result_type(
	ctx: *context,
	value: *typesys::_type,
) (*typesys::_type | nomem) = {
	const nomem_t = builtin_nomem(ctx)?._type;
	let members: []*typesys::_type = [];
	append(members, typesys::lookup_pointer(&ctx.store, value)?)?;
	append(members, nomem_t)?;
	return typesys::lookup_union(&ctx.store, members)?;
};

fn infer_alloc(
	ctx: *context,
	c: ast::call,
) (*typesys::_type | void | nomem) = {
	if (len(c.args) != 1 || c.spread) {
		return;
	};
	const t = match (alloc_value_type(ctx, c.args[0])?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	return alloc_result_type(ctx, t)?;
};

fn check_alloc(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	if (len(c.args) != 1 || c.spread) {
		report(ctx, pos, "alloc() zatím umí jen jednu hodnotu")?;
		return;
	};
	const t = match (alloc_value_type(ctx, c.args[0])?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ hodnoty v alloc() nelze odvodit")?;
		return;
	};
	if (!is_storable(t) || size_of_type(t) == 0) {
		report(ctx, pos, "hodnotu tohoto typu alloc() zatím neumí")?;
		return;
	};
	const value = match (check_expr(ctx, c.args[0], t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const result = alloc_result_type(ctx, t)?;
	const nomem_t = builtin_nomem(ctx)?._type;
	return alloc(expr {
		pos = pos,
		result = result,
		terminates = false,
		value = alloc_expr {
			value = value,
			pointer_tag = typesys::tag_of(&ctx.store,
				typesys::lookup_pointer(&ctx.store, t)?),
			nomem_tag = typesys::tag_of(&ctx.store, nomem_t),
		},
	})?;
};

fn size_of_type(t: *typesys::_type) size = typesys::dealias(t).layout.bytes;

fn check_free(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	if (len(c.args) != 1 || c.spread) {
		report(ctx, pos, "free() bere jeden argument")?;
		return;
	};
	const t = match (infer(ctx, c.args[0])?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ argumentu free() nelze odvodit")?;
		return;
	};
	const d = typesys::dealias(t);
	let header = false;
	match (d.repr) {
	case let p: typesys::pointer_type =>
		if (typesys::dealias(p.referent).repr is typesys::func_type) {
			report(ctx, pos, "ukazatel na funkci uvolnit nelze")?;
			return;
		};
	case typesys::slice_type =>
		header = true;
	case =>
		if (!is_string(t)) {
			report(ctx, pos, "free() bere ukazatel, slice nebo řetězec")?;
			return;
		};
		header = true;
	};
	const operand = match (check_expr(ctx, c.args[0], t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?,
		terminates = false,
		value = free_expr { operand = operand, is_header = header },
	})?;
};
