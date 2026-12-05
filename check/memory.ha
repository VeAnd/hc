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
		exported = true,
		symbol = "",
		decl = ast::decl_type {
			ident = ident,
			_type = written,
			is_error = true,
			is_enum = false,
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
		defaults = [],
	})?;
	ctx.nomem_object = obj;
	return obj;
};

// "done" je vestavěný typ "type done = void;" pro konec iterace for-each.
fn builtin_done(ctx: *context) (*object | nomem) = {
	match (ctx.done_object) {
	case let obj: *object =>
		return obj;
	case null => void;
	};
	const t = typesys::new_alias(&ctx.store, "done")?;
	typesys::complete_alias(t,
		typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?);
	const pos = source::pos { file = 0, line = 0, col = 0 };
	const ident: ast::ident = alloc(["done"])?;
	const written = alloc(ast::_type {
		pos = pos,
		repr = ast::builtin::VOID,
	})?;
	const d = alloc(ast::decl {
		pos = pos,
		exported = true,
		symbol = "",
		decl = ast::decl_type {
			ident = ident,
			_type = written,
			is_error = false,
			is_enum = false,
		},
	})?;
	const obj = alloc(object {
		name = "done",
		symbol = "done",
		decl = d,
		sub = alloc(ast::subunit { imports = [], decls = [] })?,
		status = status::DONE,
		_type = t,
		global_var = null,
		constant = void,
		flexible = false,
		defaults = [],
	})?;
	ctx.done_object = obj;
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
	match (infer_declared(ctx, e)?) {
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
	if (is_slice_alloc(c)) {
		return infer_alloc_slice(ctx, c)?;
	};
	if (len(c.args) != 1) {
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
	if (is_slice_alloc(c)) {
		return check_alloc_slice(ctx, pos, c)?;
	};
	if (len(c.args) != 1) {
		report(ctx, pos, "alloc() tu bere jednu hodnotu")?;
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

// "(void | nomem)": výsledek append() a insert().
fn status_type(ctx: *context) (*typesys::_type | nomem) = {
	let members: []*typesys::_type = [];
	append(members, typesys::lookup_builtin(&ctx.store,
		ast::builtin::VOID)?)?;
	append(members, builtin_nomem(ctx)?._type)?;
	return typesys::lookup_union(&ctx.store, members)?;
};

fn size_type(ctx: *context) (*typesys::_type | nomem) = {
	return typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE);
};

// Typ prvku slicu t, jinak void.
fn slice_elem(t: *typesys::_type) (*typesys::_type | void) = {
	match (typesys::dealias(t).repr) {
	case let s: typesys::slice_type =>
		return s.elem;
	case =>
		return;
	};
};

// Zdroj hodnot za "...", nebo pole literál: typ pole nebo slicu s prvky elem.
// Vrací (typ, počet prvků pole nebo 0 pro slice, je pole).
type items_source = struct {
	t: *typesys::_type,
	elem: *typesys::_type,
	length: size,
	is_array: bool,
};

fn items_of(
	ctx: *context,
	e: *ast::expr,
) (items_source | void | nomem) = {
	const t = match (infer_declared(ctx, e)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	match (typesys::dealias(t).repr) {
	case let a: typesys::array_type =>
		return items_source {
			t = t, elem = a.elem, length = a.length, is_array = true,
		};
	case let s: typesys::slice_type =>
		return items_source {
			t = t, elem = s.elem, length = 0, is_array = false,
		};
	case =>
		return;
	};
};

// Slice vzniká z "alloc(x...)" a z "alloc(x, kapacita)"; "alloc([a, b])"
// samotné dává ukazatel na pole, stejně jako v harec.
fn is_slice_alloc(c: ast::call) bool = c.spread || len(c.args) == 2;

fn is_fill(c: ast::call) bool = {
	if (c.spread || len(c.args) != 2) {
		return false;
	};
	match (c.args[0].repr) {
	case let a: ast::array_literal =>
		return a.expand && len(a.items) == 1;
	case =>
		return false;
	};
};

fn infer_alloc_slice(
	ctx: *context,
	c: ast::call,
) (*typesys::_type | void | nomem) = {
	if (len(c.args) < 1 || len(c.args) > 2) {
		return;
	};
	if (is_fill(c)) {
		const item = (c.args[0].repr as ast::array_literal).items[0];
		const elem = match (alloc_value_type(ctx, item)?) {
		case let t: *typesys::_type =>
			yield t;
		case void =>
			return;
		};
		let members: []*typesys::_type = [];
		append(members, typesys::lookup_slice(&ctx.store, elem)?)?;
		append(members, builtin_nomem(ctx)?._type)?;
		return typesys::lookup_union(&ctx.store, members)?;
	};
	const src = match (items_of(ctx, c.args[0])?) {
	case let s: items_source =>
		yield s;
	case void =>
		return;
	};
	const slice = typesys::lookup_slice(&ctx.store, src.elem)?;
	let members: []*typesys::_type = [];
	append(members, slice)?;
	append(members, builtin_nomem(ctx)?._type)?;
	return typesys::lookup_union(&ctx.store, members)?;
};

// "alloc([a, b, c])", "alloc(pole...)", "alloc(slice...)" a s kapacitou
// "alloc(..., n)": nový slice s kopií prvků; výsledek "([]T | nomem)".
export type alloc_slice = struct {
	source: *expr, // adresa prvního prvku (pole) nebo hlavičky (slice)
	is_array: bool,
	length: size, // počet prvků pole
	capacity: nullable *expr,
	elem_size: size,
	slice_tag: u32,
	nomem_tag: u32,
};

fn check_alloc_slice(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	if (len(c.args) < 1 || len(c.args) > 2) {
		report(ctx, pos, "alloc() bere hodnoty a případně kapacitu")?;
		return;
	};
	if (is_fill(c)) {
		return check_alloc_fill(ctx, pos, c)?;
	};
	const src = match (items_of(ctx, c.args[0])?) {
	case let s: items_source =>
		yield s;
	case void =>
		report(ctx, pos, "alloc() bere pole nebo slice")?;
		return;
	};
	if (!is_storable(src.elem) || size_of_type(src.elem) == 0) {
		report(ctx, pos, "prvky tohoto typu alloc() zatím neumí")?;
		return;
	};
	const source = match (check_expr(ctx, c.args[0], src.t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	let capacity: nullable *expr = null;
	if (len(c.args) == 2) {
		match (check_expr(ctx, c.args[1], size_type(ctx)?)?) {
		case let x: *expr =>
			capacity = x;
		case void =>
			return;
		};
	};
	const slice = typesys::lookup_slice(&ctx.store, src.elem)?;
	const result = match (infer_alloc_slice(ctx, c)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = result,
		terminates = false,
		value = alloc_slice {
			source = source,
			is_array = src.is_array,
			length = src.length,
			capacity = capacity,
			elem_size = size_of_type(src.elem),
			slice_tag = typesys::tag_of(&ctx.store, slice),
			nomem_tag = typesys::tag_of(&ctx.store,
				builtin_nomem(ctx)?._type),
		},
	})?;
};

// Adresa slicu, který se mění: "&s" nad zapsaným výrazem s.
fn slice_header(
	ctx: *context,
	pos: source::pos,
	s: *ast::expr,
) (*expr | void | nomem) = {
	const t = match (infer(ctx, s)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ slicu nelze odvodit")?;
		return;
	};
	if (slice_elem(t) is void) {
		report(ctx, pos, "tady se čeká slice")?;
		return;
	};
	const address = alloc(ast::expr {
		pos = s.pos,
		repr = ast::unary { op = ast::unop::ADDR, operand = s },
	})?;
	return check_expr(ctx, address, typesys::lookup_pointer(&ctx.store, t)?)?;
};

// "append(s, x)", "append(s, pole...)" a "append(s, slice...)".
export type append_expr = struct {
	target: *expr, // adresa hlavičky slicu
	value: *expr, // prvek, nebo u spread pole či hlavička slicu
	spread: bool,
	is_array: bool,
	length: size, // počet prvků spread pole
	elem_size: size,
	void_tag: u32,
	nomem_tag: u32,
	is_static: bool, // "static append": nikdy nezvětšuje kapacitu
};

fn status_tags(
	ctx: *context,
) ((u32, u32) | nomem) = {
	return (typesys::tag_of(&ctx.store,
		typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?),
		typesys::tag_of(&ctx.store, builtin_nomem(ctx)?._type));
};

fn check_append(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	const is_static = ctx.static_call;
	ctx.static_call = false;
	if (len(c.args) != 2) {
		report(ctx, pos, "append() bere slice a hodnotu")?;
		return;
	};
	const target = match (slice_header(ctx, pos, c.args[0])?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const elem = slice_elem(referent_of(target.result) as *typesys::_type)
		as *typesys::_type;
	if (!is_storable(elem) || size_of_type(elem) == 0) {
		report(ctx, pos, "prvky tohoto typu append() zatím neumí")?;
		return;
	};
	let value: *expr = target;
	let is_array = false;
	let length = 0z;
	if (c.spread) {
		const src = match (items_of(ctx, c.args[1])?) {
		case let s: items_source =>
			yield s;
		case void =>
			report(ctx, pos, "za '...' patří pole nebo slice")?;
			return;
		};
		if (src.elem != elem) {
			report(ctx, pos, "prvky neodpovídají slicu")?;
			return;
		};
		match (check_expr(ctx, c.args[1], src.t)?) {
		case let x: *expr =>
			value = x;
		case void =>
			return;
		};
		is_array = src.is_array;
		length = src.length;
	} else {
		match (check_expr(ctx, c.args[1], elem)?) {
		case let x: *expr =>
			value = x;
		case void =>
			return;
		};
	};
	const (void_tag, nomem_tag) = status_tags(ctx)?;
	return alloc(expr {
		pos = pos,
		result = status_type(ctx)?,
		terminates = false,
		value = append_expr {
			target = target,
			value = value,
			spread = c.spread,
			is_array = is_array,
			length = length,
			elem_size = size_of_type(elem),
			void_tag = void_tag,
			nomem_tag = nomem_tag,
			is_static = is_static,
		},
	})?;
};

// "insert(s[i], x)": vloží prvek před index i (i smí být rovno délce).
export type insert_expr = struct {
	target: *expr,
	index: *expr,
	value: *expr,
	elem_size: size,
	void_tag: u32,
	nomem_tag: u32,
	is_static: bool,
};

fn check_insert(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	const is_static = ctx.static_call;
	ctx.static_call = false;
	if (len(c.args) != 2 || c.spread) {
		report(ctx, pos, "insert() bere s[i] a hodnotu")?;
		return;
	};
	const indexing = match (c.args[0].repr) {
	case let i: ast::indexing =>
		yield i;
	case =>
		report(ctx, pos, "insert() očekává slice[index]")?;
		return;
	};
	const target = match (slice_header(ctx, pos, indexing.object)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const elem = slice_elem(referent_of(target.result) as *typesys::_type)
		as *typesys::_type;
	if (!is_storable(elem) || size_of_type(elem) == 0) {
		report(ctx, pos, "prvky tohoto typu insert() zatím neumí")?;
		return;
	};
	const index = match (check_expr(ctx, indexing.index,
			size_type(ctx)?)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const value = match (check_expr(ctx, c.args[1], elem)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const (void_tag, nomem_tag) = status_tags(ctx)?;
	return alloc(expr {
		pos = pos,
		result = status_type(ctx)?,
		terminates = false,
		value = insert_expr {
			target = target,
			index = index,
			value = value,
			elem_size = size_of_type(elem),
			void_tag = void_tag,
			nomem_tag = nomem_tag,
			is_static = is_static,
		},
	})?;
};

// "delete(s[i])" nebo "delete(s[a..b])": odstraní prvky ze slicu.
export type delete_expr = struct {
	target: *expr,
	start: *expr,
	end: nullable *expr, // null: odstraní se jediný prvek
	to_end: bool, // "s[a..]": až do konce
	elem_size: size,
};

fn check_delete(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	if (len(c.args) != 1 || c.spread) {
		report(ctx, pos, "delete() bere s[i] nebo s[a..b]")?;
		return;
	};
	let object: *ast::expr = c.args[0];
	let first: nullable *ast::expr = null;
	let last: nullable *ast::expr = null;
	let single = false;
	match (c.args[0].repr) {
	case let i: ast::indexing =>
		object = i.object;
		first = i.index;
		single = true;
	case let s: ast::slicing =>
		object = s.object;
		first = s.start;
		last = s.end;
	case =>
		report(ctx, pos, "delete() očekává slice[index] nebo řez")?;
		return;
	};
	const target = match (slice_header(ctx, pos, object)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const elem = slice_elem(referent_of(target.result) as *typesys::_type)
		as *typesys::_type;
	if (size_of_type(elem) == 0) {
		report(ctx, pos, "prvky tohoto typu delete() zatím neumí")?;
		return;
	};
	const zero = alloc(ast::expr { pos = pos, repr = 0u64 })?;
	const start = match (check_expr(ctx, match (first) {
	case let f: *ast::expr =>
		yield f;
	case null =>
		yield zero;
	}, size_type(ctx)?)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	let end: nullable *expr = null;
	match (last) {
	case let l: *ast::expr =>
		match (check_expr(ctx, l, size_type(ctx)?)?) {
		case let x: *expr =>
			end = x;
		case void =>
			return;
		};
	case null => void;
	};
	return alloc(expr {
		pos = pos,
		result = typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?,
		terminates = false,
		value = delete_expr {
			target = target,
			start = start,
			end = end,
			to_end = !single && last == null,
			elem_size = size_of_type(elem),
		},
	})?;
};

// "alloc([x...], n)": slice délky n, jehož každý prvek je x.
export type alloc_fill = struct {
	value: *expr,
	count: *expr,
	elem_size: size,
	slice_tag: u32,
	nomem_tag: u32,
};

fn check_alloc_fill(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	const item = (c.args[0].repr as ast::array_literal).items[0];
	const elem = match (alloc_value_type(ctx, item)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ prvku nelze odvodit")?;
		return;
	};
	if (!is_storable(elem) || size_of_type(elem) == 0) {
		report(ctx, pos, "prvky tohoto typu alloc() zatím neumí")?;
		return;
	};
	const value = match (check_expr(ctx, item, elem)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const count = match (check_expr(ctx, c.args[1], size_type(ctx)?)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const slice = typesys::lookup_slice(&ctx.store, elem)?;
	return alloc(expr {
		pos = pos,
		result = infer_alloc_slice(ctx, c)? as *typesys::_type,
		terminates = false,
		value = alloc_fill {
			value = value,
			count = count,
			elem_size = size_of_type(elem),
			slice_tag = typesys::tag_of(&ctx.store, slice),
			nomem_tag = typesys::tag_of(&ctx.store,
				builtin_nomem(ctx)?._type),
		},
	})?;
};
