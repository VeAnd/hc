// Tagované unie "(T1 | T2 | ...)".
use ast;
use source;
use strconv;
use strings;
use typesys;

// "T1 | T2": hodnota tagované unie. Tag je číslo člena (typesys::tag_of).
export type tagged = struct {
	tag: u32,
	value: *expr,
};

// Hodnota unie převedená na větší unii, která má všechny její členy (nebo,
// u for-each, na menší unii bez členu done).
export type widen_union = struct {
	operand: *expr,
};

// "x is T" pro unii
export type tag_test = struct {
	operand: *expr,
	tag: u32,
};

// "x as T" pro unii: jiný člen ukončí program
export type tag_assert = struct {
	operand: *expr,
	tag: u32,
};

fn union_of(t: *typesys::_type) (typesys::union_type | void) = {
	match (typesys::dealias(t).repr) {
	case let u: typesys::union_type =>
		return u;
	case => void;
	};
	return;
};

fn is_union(t: *typesys::_type) bool = union_of(t) is typesys::union_type;

fn has_member(u: typesys::union_type, t: *typesys::_type) bool = {
	for (let m .. u.members) {
		if (m == t) {
			return true;
		};
	};
	return false;
};

// Jsou všechny členy a v unii b?
fn is_subset(a: typesys::union_type, b: typesys::union_type) bool = {
	for (let m .. a.members) {
		if (!has_member(b, m)) {
			return false;
		};
	};
	return true;
};

// Přidá člen, vnořené unie rozvine a duplicity zahodí.
fn add_member(
	out: *[]*typesys::_type,
	t: *typesys::_type,
) (void | nomem) = {
	match (union_of(t)) {
	case let u: typesys::union_type =>
		for (let m .. u.members) {
			add_member(out, m)?;
		};
		return;
	case void => void;
	};
	for (let m .. *out) {
		if (m == t) {
			return;
		};
	};
	append(out, t)?;
};

// Typ "(T1 | T2 | ...)".
fn walk_union(
	ctx: *context,
	pos: source::pos,
	u: ast::union_type,
) (*typesys::_type | nomem) = {
	let members: []*typesys::_type = [];
	let failed = false;
	for (let item .. u.members) {
		const m = walk_type(ctx, item, false)?;
		if (is_opaque(m) || typesys::dealias(m).repr is typesys::invalid) {
			if (is_opaque(m)) {
				report(ctx, item.pos,
					"unie nemůže obsahovat typ opaque")?;
			};
			failed = true;
			continue;
		};
		add_member(&members, m)?;
	};
	for (let m .. members) {
		if (!is_storable(m) && !is_void(m)) {
			report(ctx, pos,
				"člen unie tohoto typu zatím neumím")?;
			failed = true;
			break;
		};
	};
	if (failed || len(members) < 2) {
		if (!failed) {
			report(ctx, pos,
				"unie potřebuje aspoň dva různé členy")?;
		};
		free(members);
		return typesys::lookup_invalid(&ctx.store)?;
	};
	return typesys::lookup_union(&ctx.store, members)?;
};

fn is_void(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::VOID;
	case => void;
	};
	return false;
};

fn wrap_member(
	ctx: *context,
	pos: source::pos,
	whole: *typesys::_type,
	member: *typesys::_type,
	value: *expr,
) (*expr | nomem) = {
	return alloc(expr {
		pos = pos,
		result = whole,
		terminates = false,
		value = tagged {
			tag = typesys::tag_of(&ctx.store, member),
			value = value,
		},
	})?;
};

// Převod výrazu na očekávanou unii: výraz typu člena se zabalí, menší
// unie se rozšíří. Číselné a jiné literály bez vlastního typu se zkusí
// postupně jako jednotlivé členy; vezme se první, který projde.
// Volá se jen tehdy, když typ výrazu není přímo očekávaná unie.
fn check_to_union(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | bool | void | nomem) = {
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		if (t == expected) {
			return true;
		};
	case void => void;
	};
	match (convert_to_union(ctx, e, expected)?) {
	case let x: *expr =>
		return x;
	case void =>
		return;
	};
};

// Je operand "is"/"as" unie?
fn is_union_operand(
	ctx: *context,
	e: *ast::expr,
) (bool | nomem) = {
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		return is_union(t);
	case void =>
		return false;
	};
};

fn convert_to_union(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const u = union_of(expected) as typesys::union_type;
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		match (union_of(t)) {
		case let from: typesys::union_type =>
			if (!is_subset(from, u)) {
				report(ctx, e.pos,
					"unie má členy, které cílová unie nemá")?;
				return;
			};
			const inner = match (check_expr(ctx, e, t)?) {
			case let x: *expr =>
				yield x;
			case void =>
				return;
			};
			return alloc(expr {
				pos = e.pos,
				result = expected,
				terminates = false,
				value = widen_union { operand = inner },
			})?;
		case void => void;
		};
		if (!has_member(u, t)) {
			// třeba povýšení čísla nebo ukazatele na člen
			return try_members(ctx, e, expected, u)?;
		};
		const inner = match (check_expr(ctx, e, t)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		return wrap_member(ctx, e.pos, expected, t, inner)?;
	case void =>
		return try_members(ctx, e, expected, u)?;
	};
};

// Vyzkouší všechny členy; neúspěšné pokusy po sobě nenechají hlášení.
// Projít musí právě jeden člen, jinak je převod nejednoznačný (stejně jako
// u harec).
fn try_members(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
	u: typesys::union_type,
) (*expr | void | nomem) = {
	let found: (*expr | void) = void;
	let found_member: *typesys::_type = expected;
	let count = 0z;
	for (let m .. u.members) {
		if (typesys::is_error(m)) {
			continue; // chybový typ vyžaduje výslovný převod "x: e"
		};
		const mark = len(ctx.diags);
		match (check_expr(ctx, e, m)?) {
		case let x: *expr =>
			if (len(ctx.diags) == mark) {
				count += 1;
				found = x;
				found_member = m;
			};
		case void => void;
		};
		for (len(ctx.diags) > mark) {
			delete(ctx.diags[len(ctx.diags) - 1]);
		};
	};
	if (count == 0) {
		report(ctx, e.pos, "hodnota nepasuje do žádného členu unie")?;
		return;
	};
	if (count > 1) {
		report(ctx, e.pos, "hodnota pasuje do více členů unie")?;
		return;
	};
	return wrap_member(ctx, e.pos, expected, found_member,
		found as *expr)?;
};

// "x is T" a "x as T" na unii; T musí být člen.
fn union_target(
	ctx: *context,
	pos: source::pos,
	u: typesys::union_type,
	written: *ast::_type,
) (*typesys::_type | void | nomem) = {
	const target = walk_type(ctx, written, false)?;
	if (!has_member(u, target)) {
		report(ctx, pos, "tento typ není členem unie")?;
		return;
	};
	return target;
};

fn check_union_test(
	ctx: *context,
	pos: source::pos,
	t: ast::type_test,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const ot = infer(ctx, t.operand)? as *typesys::_type;
	const u = union_of(ot) as typesys::union_type;
	const written = match (t._type) {
	case let w: *ast::_type =>
		yield w;
	case null =>
		report(ctx, pos, "'is null' jen u nullable ukazatele")?;
		return;
	};
	const target = match (union_target(ctx, pos, u, written)?) {
	case let x: *typesys::_type =>
		yield x;
	case void =>
		return;
	};
	const operand = match (check_expr(ctx, t.operand, ot)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = tag_test {
			operand = operand,
			tag = typesys::tag_of(&ctx.store, target),
		},
	})?;
};

fn check_union_assert(
	ctx: *context,
	pos: source::pos,
	a: ast::type_assert,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const ot = infer(ctx, a.operand)? as *typesys::_type;
	const u = union_of(ot) as typesys::union_type;
	// Cyklus for-each zužuje unii o člen done: v typu, který kontrola vložila
	// sama, jde o menší unii a hodnota se jen zkopíruje.
	if (a._type.repr is ast::resolved) {
		const narrow = walk_type(ctx, a._type, false)?;
		match (union_of(narrow)) {
		case let nu: typesys::union_type =>
			if (!is_subset(nu, u) || narrow != expected) {
				report(ctx, pos, "hodnota neodpovídá typu")?;
				return;
			};
			const operand = match (check_expr(ctx, a.operand, ot)?) {
			case let x: *expr =>
				yield x;
			case void =>
				return;
			};
			return alloc(expr {
				pos = pos,
				result = narrow,
				terminates = false,
				value = widen_union { operand = operand },
			})?;
		case void => void;
		};
	};
	const target = match (union_target(ctx, pos, u, a._type)?) {
	case let x: *typesys::_type =>
		yield x;
	case void =>
		return;
	};
	if (target != expected) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	const operand = match (check_expr(ctx, a.operand, ot)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = target,
		terminates = false,
		value = tag_assert {
			operand = operand,
			tag = typesys::tag_of(&ctx.store, target),
		},
	})?;
};

// Kontrola úplnosti rozepsaného "match": hodnota uložená v proměnné
// subject musí mít všechny možnosti pokryté (nebo musí být "case =>").
fn check_match_guard(
	ctx: *context,
	pos: source::pos,
	g: ast::match_guard,
) (*expr | void | nomem) = {
	const id: ast::ident = alloc([g.subject])?;
	defer free(id);
	const subject = match (find_variable(ctx, id)?) {
	case let v: *variable =>
		yield v;
	case null =>
		return; // chyba v hodnotě už byla ohlášena
	};
	const t = subject._type;
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	// možnosti: typy členů unie, u nullable ukazatele null a ukazatel
	let wanted: []nullable *typesys::_type = [];
	defer free(wanted);
	match (union_of(t)) {
	case let u: typesys::union_type =>
		for (let m .. u.members) {
			append(wanted, m)?;
		};
	case void =>
		match (nullable_referent(t)) {
		case let r: *typesys::_type =>
			append(wanted, null)?;
			append(wanted, typesys::lookup_pointer(&ctx.store, r)?)?;
		case void =>
			report(ctx, pos,
				"'match' zatím jen nad unií nebo nullable ukazatelem")?;
			return;
		};
	};
	let covered: []bool = [];
	defer free(covered);
	for (let i = 0z; i < len(wanted); i += 1) {
		append(covered, false)?;
	};
	for (let c .. g.cases) {
		let target: nullable *typesys::_type = null;
		match (c) {
		case let w: *ast::_type =>
			// případné chyby typu ohlásí zkouška případu sama
			const mark = len(ctx.diags);
			target = walk_type(ctx, w, false)?;
			for (len(ctx.diags) > mark) {
				delete(ctx.diags[len(ctx.diags) - 1]);
			};
		case null => void;
		};
		for (let i = 0z; i < len(wanted); i += 1) {
			if (wanted[i] == target) {
				if (covered[i]) {
					report(ctx, pos,
						"tento případ už v 'match' je")?;
				};
				covered[i] = true;
			};
		};
	};
	if (!g.has_default) {
		for (let i = 0z; i < len(covered); i += 1) {
			if (!covered[i]) {
				report(ctx, pos,
					"'match' nepokrývá všechny možnosti")?;
				break;
			};
		};
	};
	return check_constant(ctx, pos, void, void_type(ctx)?)?;
};

// Chybové a ostatní členy unie typu t, je-li chybový aspoň jeden.
fn split_errors(
	ctx: *context,
	pos: source::pos,
	t: *typesys::_type,
	errors: *[]*typesys::_type,
	rest: *[]*typesys::_type,
) (bool | nomem) = {
	const u = match (union_of(t)) {
	case let u: typesys::union_type =>
		yield u;
	case void =>
		report(ctx, pos, "'?' a '!' jen u unie s chybovým členem")?;
		return false;
	};
	for (let m .. u.members) {
		if (typesys::is_error(m)) {
			append(errors, m)?;
		} else {
			append(rest, m)?;
		};
	};
	if (len(errors) == 0) {
		report(ctx, pos, "unie nemá žádný chybový člen")?;
		return false;
	};
	return true;
};

// Typ, který zbyde po odebrání chybových členů.
fn rest_type(
	ctx: *context,
	rest: []*typesys::_type,
) (*typesys::_type | nomem) = {
	if (len(rest) == 0) {
		return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?;
	};
	if (len(rest) == 1) {
		return rest[0];
	};
	return typesys::lookup_union(&ctx.store, alloc(rest...)?)?;
};

fn infer_error_check(
	ctx: *context,
	c: ast::error_check,
) (*typesys::_type | void | nomem) = {
	const t = match (infer(ctx, c.operand)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	let errors: []*typesys::_type = [];
	let rest: []*typesys::_type = [];
	defer free(errors);
	defer free(rest);
	const mark = len(ctx.diags);
	const ok = split_errors(ctx, c.operand.pos, t, &errors, &rest)?;
	for (len(ctx.diags) > mark) {
		delete(ctx.diags[len(ctx.diags) - 1]);
	};
	if (!ok) {
		return;
	};
	return rest_type(ctx, rest)?;
};

fn resolved_type(
	pos: source::pos,
	t: *typesys::_type,
) (*ast::_type | nomem) = {
	return alloc(ast::_type {
		pos = pos,
		repr = ast::resolved { value = t },
	})?;
};

// "x?" a "x!" se rozepíšou na
// "{ const $q = x; if ($q is E) return $q as E; ...; yield $q as R; }".
// U "!" se chyby chytí tím, že "$q as R" při chybovém členu ukončí program.
fn check_error_check(
	ctx: *context,
	pos: source::pos,
	c: ast::error_check,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = match (infer(ctx, c.operand)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ výrazu nelze odvodit")?;
		return;
	};
	let errors: []*typesys::_type = [];
	let rest: []*typesys::_type = [];
	defer free(errors);
	defer free(rest);
	if (!split_errors(ctx, c.operand.pos, t, &errors, &rest)?) {
		return;
	};
	hidden_count += 1;
	const name = strings::concat("$chyba", strconv::u64tos(hidden_count))?;
	let items: []*ast::expr = [];
	append(items, alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = name,
			is_const = true,
			_type = null,
			init = c.operand,
		},
	})?)?;
	if (c.propagate) {
		for (let err .. errors) {
			const target = resolved_type(pos, err)?;
			append(items, alloc(ast::expr {
				pos = pos,
				repr = ast::if_expr {
					cond = alloc(ast::expr {
						pos = pos,
						repr = ast::type_test {
							operand = name_ref(pos, name)?,
							_type = target,
						},
					})?,
					then = alloc(ast::expr {
						pos = pos,
						repr = ast::return_expr {
							value = alloc(ast::expr {
								pos = pos,
								repr = ast::type_assert {
									operand = name_ref(pos, name)?,
									_type = target,
								},
							})?,
						},
					})?,
					otherwise = null,
				},
			})?)?;
		};
	};
	// hodnoty ostatních členů: každý člen kromě posledního se zkouší
	for (let i = 0z; i < len(rest); i += 1) {
		const target = resolved_type(pos, rest[i])?;
		const asserted = alloc(ast::expr {
			pos = pos,
			repr = ast::type_assert {
				operand = name_ref(pos, name)?,
				_type = target,
			},
		})?;
		const give = alloc(ast::expr {
			pos = pos,
			repr = ast::yield_expr { label = "", value = asserted },
		})?;
		if (i + 1 == len(rest)) {
			append(items, give)?;
		} else {
			append(items, alloc(ast::expr {
				pos = pos,
				repr = ast::if_expr {
					cond = alloc(ast::expr {
						pos = pos,
						repr = ast::type_test {
							operand = name_ref(pos, name)?,
							_type = target,
						},
					})?,
					then = give,
					otherwise = null,
				},
			})?)?;
		};
	};
	const block = ast::expr {
		pos = pos,
		repr = ast::block { label = "", exprs = items },
	};
	return check_expr(ctx, &block, expected)?;
};

fn name_ref(pos: source::pos, name: str) (*ast::expr | nomem) = {
	return alloc(ast::expr {
		pos = pos,
		repr = ast::name { ident = alloc([name])? },
	})?;
};

// Obsahuje typ chybový člen (nebo je sám chybový)?
fn has_error_member(t: *typesys::_type) bool = {
	if (typesys::is_error(t)) {
		return true;
	};
	match (union_of(t)) {
	case let u: typesys::union_type =>
		for (let m .. u.members) {
			if (typesys::is_error(m)) {
				return true;
			};
		};
	case void => void;
	};
	return false;
};
