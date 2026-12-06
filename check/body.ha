// Těla funkcí: bloky, příkazy a lokální proměnné.
// Všechny funkce vracejí po ohlášené chybě void.
use ast;
use source;
use strings;
use typesys;

// Co o smyčce zjistíme při kontrole jejího těla.
export type loop_state = struct {
	has_break: bool,
	label: str, // prázdné bez návěští
	outer: nullable *loop_state,
};

// Blok nebo případ "switch", na který míří "yield". Hodnota se kontroluje
// proti expected.
export type yield_state = struct {
	id: size,
	label: str,
	expected: *typesys::_type,
	used: bool,
	outer: nullable *yield_state,
};

fn current_return(ctx: *context) (*typesys::_type | nomem) = {
	match (ctx.ret) {
	case let t: *typesys::_type =>
		return t;
	case null =>
		return typesys::lookup_invalid(&ctx.store);
	};
};

fn check_body(
	ctx: *context,
	e: *ast::expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	match (e.repr) {
	case let b: ast::block =>
		const checked = match (check_block(ctx, e.pos, b, result,
				result)?) {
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

// Blok je hodnotou, kterou mu dají příkazy "yield"; bez nich má hodnotu
// void. Result je výsledek funkce kvůli "return", expected typ hodnoty bloku.
fn check_block(
	ctx: *context,
	pos: source::pos,
	b: ast::block,
	result: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	return check_sequence(ctx, pos, b.exprs, b.label, result, expected);
};

// Příkazy bloku nebo případu "switch".
fn check_sequence(
	ctx: *context,
	pos: source::pos,
	items: []*ast::expr,
	label: str,
	result: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	// proměnné deklarované v bloku na jeho konci zaniknou
	const mark = len(ctx.scope);
	defer delete(ctx.scope[mark..]);

	if (!fits(void, expected) && !is_storable(expected)
			&& !(typesys::dealias(expected).repr
				is typesys::invalid)) {
		report(ctx, pos, "hodnotu tohoto typu zatím neumím")?;
		return;
	};
	ctx.yield_ids += 1;
	let state = yield_state {
		id = ctx.yield_ids,
		label = label,
		expected = expected,
		used = false,
		outer = ctx.yields,
	};
	ctx.yields = &state;
	defer ctx.yields = state.outer;

	let exprs: []*expr = [];
	let terminates = false;
	let failed = false;
	for (let item .. items) {
		if (terminates) {
			report(ctx, item.pos, "nedosažitelný kód")?;
			return;
		};
		const stmt = match (item.repr) {
		case let d: ast::defer_expr =>
			yield check_defer(ctx, item.pos, d, result)?;
		case =>
			yield check_stmt(ctx, item, result)?;
		};
		match (stmt) {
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
	// bez "yield" na konci by měl blok hodnotu void
	if (!terminates && !fits(void, expected)
			&& !(typesys::dealias(expected).repr
				is typesys::invalid)) {
		report(ctx, pos, "blok musí skončit příkazem yield")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		// po "yield" řízení pokračuje za blokem
		terminates = terminates && !state.used,
		value = block {
			exprs = exprs,
			has_yield = state.used,
			id = state.id,
		},
	})?;
};

fn check_yield(
	ctx: *context,
	pos: source::pos,
	y: ast::yield_expr,
) (*expr | void | nomem) = {
	// bez návěští míří yield na nejbližší blok, jinak na ten s návěštím
	let found = ctx.yields;
	if (y.label != "") {
		for (found != null) {
			if ((found as *yield_state).label == y.label) {
				break;
			};
			found = (found as *yield_state).outer;
		};
	};
	const state = match (found) {
	case let s: *yield_state =>
		yield s;
	case null =>
		const msg: str = if (y.label != "")
			"žádný blok s tímto návěštím" else "'yield' mimo blok";
		report(ctx, pos, msg)?;
		return;
	};
	let value: nullable *expr = null;
	match (y.value) {
	case let e: *ast::expr =>
		match (check_expr(ctx, e, state.expected)?) {
		case let x: *expr =>
			value = x;
		case void =>
			return;
		};
	case null =>
		if (!fits(void, state.expected)) {
			report(ctx, pos, "chybí hodnota za 'yield'")?;
			return;
		};
	};
	// hodnota, která řízení nikdy nevrátí (všechny větve končí příkazem
	// return, break apod.), nic neposkytuje, tak se ani "yield" nekoná
	match (value) {
	case let v: *expr =>
		if (v.terminates) {
			return v;
		};
	case null => void;
	};
	state.used = true;
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = true,
		value = yield_expr { target = state.id, value = value },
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
	case let g: ast::binding_group =>
		yield check_binding_group(ctx, e.pos, g, result)?;
	case let u: ast::unpack_binding =>
		yield check_unpack(ctx, e.pos, u)?;
	case let a: ast::assign =>
		yield check_assign(ctx, e.pos, a)?;
	case let r: ast::return_expr =>
		yield check_return(ctx, e.pos, r, result)?;
	case let b: ast::block =>
		yield check_block(ctx, e.pos, b, result, void_type(ctx)?)?;
	case let c: ast::if_expr =>
		yield check_if(ctx, e.pos, c, result, void_type(ctx)?)?;
	case let s: ast::switch_expr =>
		yield check_switch(ctx, e.pos, s, result, void_type(ctx)?)?;
	case let y: ast::yield_expr =>
		yield check_yield(ctx, e.pos, y)?;
	case let l: ast::for_loop =>
		yield check_for(ctx, e.pos, l, result)?;
	case let f: ast::for_each =>
		yield check_for_each(ctx, e.pos, f, result)?;
	case let s: ast::static_binding =>
		yield check_static_binding(ctx, e.pos, s)?;
	case let s: ast::static_expr =>
		const checked = match (check_static_call(ctx, e.pos, s,
				match (infer_static_call(ctx, s)?) {
				case let t: *typesys::_type =>
					yield t;
				case void =>
					return;
				})?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		if (has_error_member(checked.result)) {
			report(ctx, e.pos, "chybu nelze zahodit, použijte ? nebo !")?;
			return;
		};
		yield checked;
	case let b: ast::break_stmt =>
		yield check_loop_exit(ctx, e.pos, b.label, true)?;
	case let c: ast::continue_stmt =>
		yield check_loop_exit(ctx, e.pos, c.label, false)?;
	case ast::defer_expr =>
		report(ctx, e.pos, "'defer' smí stát jen přímo v bloku")?;
		yield void;
	case let c: ast::call =>
		// výsledek volání se smí zahodit, ale chyba ne
		const checked = match (check_call(ctx, e.pos, c)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		if (has_error_member(checked.result)) {
			report(ctx, e.pos, "chybu nelze zahodit, použijte ? nebo !")?;
			return;
		};
		yield checked;
	case ast::void_literal =>
		const t = void_type(ctx)?;
		yield check_constant(ctx, e.pos, void, t)?;
	case let g: ast::match_guard =>
		yield check_match_guard(ctx, e.pos, g)?;
	case let c: ast::error_check =>
		// "x?;" zahodí nechybový zbytek, jen když je void
		const t = match (infer_error_check(ctx, c)?) {
		case let t: *typesys::_type =>
			yield t;
		case void =>
			return;
		};
		yield check_error_check(ctx, e.pos, c, t)?;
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
	let t = typesys::lookup_invalid(&ctx.store)?;
	match (b._type) {
	case let written: *ast::_type =>
		t = walk_type(ctx, resolve_unsized(written, b.init)?, false)?;
	case null =>
		match (infer_declared(ctx, b.init)?) {
		case let inferred: *typesys::_type =>
			t = inferred;
		case void => void; // chyba je ohlášená, typ zůstane neplatný
		};
	};
	// inicializátor ještě novou proměnnou nevidí
	const init = check_initializer(ctx, pos, b.init, t)?;
	// proměnná vzniká i po chybě, ať nepřibývají další hlášení
	const target = alloc(variable {
		symbol = "",
		name = b.name,
		_type = t,
		is_const = b.is_const,
		is_global = false,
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
	if (!is_storable(t)) {
		report(ctx, pos,
			"proměnnou tohoto typu zatím neumím")?;
		return;
	};
	return check_expr(ctx, init, t);
};

fn check_assign(
	ctx: *context,
	pos: source::pos,
	a: ast::assign,
) (*expr | void | nomem) = {
	let found: nullable *variable = null;
	match (a.target.repr) {
	case let n: ast::name =>
		found = find_variable(ctx, n.ident)?;
	case let u: ast::unary =>
		if (u.op == ast::unop::DEREF) {
			return check_indirect_assign(ctx, pos, a, u.operand);
		};
	case ast::member =>
		return check_element_assign(ctx, pos, a);
	case ast::indexing =>
		return check_element_assign(ctx, pos, a);
	case => void;
	};
	const target = match (found) {
	case let l: *variable =>
		yield l;
	case null =>
		report(ctx, pos,
			"přiřadit lze jen do proměnné, pole struktury, prvku pole nebo přes ukazatel")?;
		return;
	};
	if (target.is_const) {
		report(ctx, pos, "do konstanty nelze přiřadit")?;
		return;
	};
	const checked: (*expr | void) = match (a.op) {
	case let op: ast::binop =>
		// "x op= v" je totéž co "x = x op v", čtení proměnné nemá
		// vedlejší účinky
		const operation = ast::binary {
			op = op,
			left = a.target,
			right = a.value,
		};
		yield if (ast::is_logical(op))
			check_logical(ctx, pos, operation, target._type)?
		else check_binary(ctx, pos, operation, target._type)?;
	case void =>
		yield check_expr(ctx, a.value, target._type)?;
	};
	const value = match (checked) {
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

// "*p = v" a "*p op= v"
fn check_indirect_assign(
	ctx: *context,
	pos: source::pos,
	a: ast::assign,
	operand: *ast::expr,
) (*expr | void | nomem) = {
	const addr = match (check_pointer(ctx, a.target.pos, operand)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return check_store(ctx, pos, a, addr);
};

// "s.x = v" a "a[i] = v", také s "op="
fn check_element_assign(
	ctx: *context,
	pos: source::pos,
	a: ast::assign,
) (*expr | void | nomem) = {
	const location = match (check_place(ctx, a.target)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	if (location.temporary) {
		report(ctx, pos, "do výsledku volání nelze přiřadit")?;
		return;
	};
	if (location.is_const || location.frozen) {
		report(ctx, pos, "do konstanty nelze přiřadit")?;
		return;
	};
	return check_store(ctx, pos, a, location.addr);
};

// Přiřazení na adresu addr.
fn check_store(
	ctx: *context,
	pos: source::pos,
	a: ast::assign,
	addr: *expr,
) (*expr | void | nomem) = {
	const referent = referent_of(addr.result) as *typesys::_type;
	match (a.op) {
	case let op: ast::binop =>
		if (op == ast::binop::LAND || op == ast::binop::LOR) {
			// vedlejší účinky pravé strany by se musely přeskakovat
			report(ctx, pos,
				"'&&=' a '||=' zatím jen pro proměnné")?;
			return;
		} else if (op == ast::binop::LXOR) {
			if (!is_bool(referent)) {
				report(ctx, pos,
					"výsledkem logické operace je bool")?;
				return;
			};
		} else if (!is_integer(referent)) {
			report(ctx, pos,
				"aritmetika vyžaduje celočíselný typ")?;
			return;
		};
	case void => void;
	};
	const value = match (check_expr(ctx, a.value, referent)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	match (a.op) {
	case let op: ast::binop =>
		if (is_zero_division(op, value)) {
			report(ctx, pos, "dělení nulou")?;
			return;
		};
	case void => void;
	};
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = indirect_assign { addr = addr, op = a.op, value = value },
	})?;
};

fn check_return(
	ctx: *context,
	pos: source::pos,
	r: ast::return_expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	if (ctx.in_defer) {
		report(ctx, pos, "'return' nelze použít v 'defer'")?;
		return;
	};
	match (ctx.ret) {
	case let t: *typesys::_type =>
		if (is_never(t)) {
			report(ctx, pos, "funkce s typem 'never' se nesmí vrátit")?;
			return;
		};
	case null => void;
	};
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

// Větev "if" nebo případ "switch": při hodnotě void příkaz, jinak výraz
// daného typu. Řízení měnící příkazy jsou povolené vždy.
fn check_branch(
	ctx: *context,
	e: *ast::expr,
	result: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (fits(void, expected)) {
		return check_stmt(ctx, e, result);
	};
	if (e.repr is ast::return_expr || e.repr is ast::break_stmt
			|| e.repr is ast::continue_stmt) {
		return check_stmt(ctx, e, result);
	};
	return check_expr(ctx, e, expected);
};

// "if" s hodnotou typu expected. Bez "else" má hodnotu void.
fn check_if(
	ctx: *context,
	pos: source::pos,
	c: ast::if_expr,
	result: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (c.otherwise is null && !fits(void, expected)
			&& !(typesys::dealias(expected).repr
				is typesys::invalid)) {
		report(ctx, pos, "'if' bez 'else' nemá hodnotu")?;
		return;
	};
	// zkontrolovat všechny části, aby se ohlásily všechny chyby
	const cond = check_condition(ctx, c.cond)?;
	const then = check_branch(ctx, c.then, result, expected)?;
	let otherwise: nullable *expr = null;
	let failed = false;
	match (c.otherwise) {
	case let e: *ast::expr =>
		match (check_branch(ctx, e, result, expected)?) {
		case let x: *expr =>
			otherwise = x;
		case void =>
			failed = true;
		};
	case null => void;
	};
	const checked_cond = match (cond) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const checked_then = match (then) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (failed) {
		return;
	};
	// řízení končí, jen když končí obě větve
	const terminates = match (otherwise) {
	case let x: *expr =>
		yield checked_then.terminates && x.terminates;
	case null =>
		yield false;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = terminates,
		value = if_expr {
			cond = checked_cond,
			then = checked_then,
			otherwise = otherwise,
		},
	})?;
};

// "switch" nad celým číslem, bool nebo rune. Hodnoty případů musí být
// konstanty a každá hodnota musí být vybrána právě jedním případem.
fn check_switch(
	ctx: *context,
	pos: source::pos,
	s: ast::switch_expr,
	result: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = match (infer_initializer(ctx, s.value)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, s.value.pos, "typ hodnoty ve 'switch' nelze odvodit")?;
		return;
	};
	if (!is_integer(t) && !is_bool(t) && !is_rune(t) && !is_string(t)) {
		report(ctx, s.value.pos,
			"'switch' zatím jen nad celým číslem, bool, rune a řetězcem")?;
		return;
	};
	const strings = is_string(t);
	const value = check_expr(ctx, s.value, t)?;
	let failed = value is void;

	let cases: []switch_case = [];
	let seen: []u64 = [];
	defer free(seen);
	let seen_texts: []str = [];
	defer free(seen_texts);
	let has_default = false;
	let all_terminate = true;
	let any_reaches = false;
	for (let c .. s.cases) {
		let options: []u64 = [];
		let texts: []*expr = [];
		for (let o .. c.options) {
			const checked = match (check_expr(ctx, o, t)?) {
			case let x: *expr =>
				yield x;
			case void =>
				failed = true;
				continue;
			};
			if (strings) {
				const text = match (checked.value) {
				case let sc: string_constant =>
					yield sc.data;
				case =>
					report(ctx, o.pos,
						"hodnota případu není konstantní")?;
					failed = true;
					continue;
				};
				for (let old .. seen_texts) {
					if (old == text) {
						report(ctx, o.pos,
							"hodnota se ve 'switch' opakuje")?;
						failed = true;
						break;
					};
				};
				append(seen_texts, text)?;
				append(texts, checked)?;
				continue;
			};
			const v = match (constant_value(checked)) {
			case let v: u64 =>
				yield v;
			case void =>
				report(ctx, o.pos, "hodnota případu není konstantní")?;
				failed = true;
				continue;
			};
			for (let old .. seen) {
				if (old == v) {
					report(ctx, o.pos,
						"hodnota se ve 'switch' opakuje")?;
					failed = true;
					break;
				};
			};
			append(seen, v)?;
			append(options, v)?;
		};
		const is_default = len(c.options) == 0;
		if (is_default) {
			if (has_default) {
				report(ctx, pos, "'switch' má více případů 'case =>'")?;
				failed = true;
			};
			has_default = true;
		};
		match (check_sequence(ctx, pos, c.body, s.label, result, expected)?) {
		case let body: *expr =>
			if (!body.terminates) {
				all_terminate = false;
			};
			append(cases, switch_case {
				options = options,
				texts = texts,
				is_default = is_default,
				body = body,
			})?;
		case void =>
			failed = true;
		};
	};
	const checked_value = match (value) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (failed) {
		return;
	};
	// bool je vyčerpán dvěma hodnotami, jinak je nutné "case =>"
	if (!has_default && !(is_bool(t) && len(seen) == 2)) {
		report(ctx, pos, "'switch' není vyčerpávající, chybí 'case =>'")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = all_terminate && len(cases) > 0,
		value = switch_expr { value = checked_value, cases = cases },
	})?;
};

// Podmínka musí být bool, smí to být i jeho alias.
fn check_condition(
	ctx: *context,
	e: *ast::expr,
) (*expr | void | nomem) = {
	let t = typesys::lookup_builtin(&ctx.store, ast::builtin::BOOL)?;
	match (infer(ctx, e)?) {
	case let hint: *typesys::_type =>
		if (is_bool(hint)) {
			t = hint;
		};
	case void => void;
	};
	return check_expr(ctx, e, t);
};

// Proměnná z první části "for" platí jen uvnitř smyčky.
// Vazby v hlavičce "for" se kontrolují ve společném rozsahu a dají blok bez
// vlastního rozsahu.
fn check_binding_group(
	ctx: *context,
	pos: source::pos,
	g: ast::binding_group,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	let exprs: []*expr = [];
	let failed = false;
	for (let item .. g.items) {
		match (check_stmt(ctx, item, result)?) {
		case let x: *expr =>
			append(exprs, x)?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};
	return alloc(expr {
		pos = pos,
		result = void_type(ctx)?,
		terminates = false,
		value = block { exprs = exprs, has_yield = false, id = 0 },
	})?;
};

fn check_for(
	ctx: *context,
	pos: source::pos,
	l: ast::for_loop,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	const mark = len(ctx.scope);
	defer delete(ctx.scope[mark..]);

	let failed = false;
	let init: nullable *expr = null;
	match (l.init) {
	case let e: *ast::expr =>
		match (check_stmt(ctx, e, result)?) {
		case let x: *expr =>
			init = x;
		case void =>
			failed = true;
		};
	case null => void;
	};

	// "break" a "continue" patří jen do těla, ne do podmínky a kroku
	const outer = ctx.loop;
	ctx.loop = null;
	const cond = check_condition(ctx, l.cond)?;
	let after: nullable *expr = null;
	match (l.after) {
	case let e: *ast::expr =>
		match (check_stmt(ctx, e, result)?) {
		case let x: *expr =>
			if (x.terminates) {
				report(ctx, e.pos,
					"krok smyčky nesmí ukončit řízení")?;
				failed = true;
			};
			after = x;
		case void =>
			failed = true;
		};
	case null => void;
	};

	let state = loop_state {
		has_break = false,
		label = l.label,
		outer = outer,
	};
	ctx.loop = &state;
	const body = check_stmt(ctx, l.body, result)?;
	ctx.loop = outer;

	const checked_cond = match (cond) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const checked_body = match (body) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (failed) {
		return;
	};
	// za smyčku "for (true)" bez "break" se řízení nedostane
	let forever = false;
	match (checked_cond.value) {
	case let v: bool =>
		forever = v && !state.has_break;
	case => void;
	};
	const t = void_type(ctx)?;
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = forever,
		value = for_loop {
			init = init,
			cond = checked_cond,
			after = after,
			body = checked_body,
		},
	})?;
};

// "break" a "continue"
fn check_loop_exit(
	ctx: *context,
	pos: source::pos,
	label: str,
	is_break: bool,
) (*expr | void | nomem) = {
	// bez návěští míří skok na nejvnitřnější smyčku, jinak na tu s návěštím
	let found: nullable *loop_state = ctx.loop;
	let depth = 0z;
	if (label != "") {
		for (found != null) {
			if ((found as *loop_state).label == label) {
				break;
			};
			found = (found as *loop_state).outer;
			depth += 1;
		};
	};
	const state = match (found) {
	case let s: *loop_state =>
		yield s;
	case null =>
		if (label != "") {
			report(ctx, pos, "žádná smyčka s tímto návěštím")?;
			return;
		};
		const msg: str = if (is_break) "'break' mimo tělo smyčky"
			else "'continue' mimo tělo smyčky";
		report(ctx, pos, msg)?;
		return;
	};
	const t = void_type(ctx)?;
	let result = alloc(expr {
		pos = pos,
		result = t,
		terminates = true,
		value = continue_stmt { depth = depth },
	})?;
	if (is_break) {
		state.has_break = true;
		result.value = break_stmt { depth = depth };
	};
	return result;
};

// "defer výraz": kontroluje se jako samostatný příkaz, ze kterého nelze
// skočit ven (return, break, continue a yield by obešly jeho rozsah).
fn check_defer(
	ctx: *context,
	pos: source::pos,
	d: ast::defer_expr,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	const outer_loop = ctx.loop;
	const outer_yields = ctx.yields;
	const outer_defer = ctx.in_defer;
	ctx.loop = null;
	ctx.yields = null;
	ctx.in_defer = true;
	const value = check_stmt(ctx, d.value, result)?;
	ctx.loop = outer_loop;
	ctx.yields = outer_yields;
	ctx.in_defer = outer_defer;
	const v = match (value) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = void_type(ctx)?,
		terminates = false,
		value = defer_expr { value = v },
	})?;
};

fn check_access(
	ctx: *context,
	pos: source::pos,
	id: ast::ident,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const target = match (find_variable(ctx, id)?) {
	case let v: *variable =>
		yield v;
	case null =>
		return check_def_access(ctx, pos, id, expected);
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

// Volání použité jako hodnota: návratový typ musí odpovídat.
fn check_call_value(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const checked = match (check_call(ctx, pos, c)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (typesys::dealias(checked.result).repr is typesys::invalid) {
		return;
	};
	if (is_never(checked.result)) {
		// funkce, která se nevrací, se hodí na místo jakékoli hodnoty
		checked.terminates = true;
		return checked;
	};
	if (checked.result != expected) {
		report(ctx, pos, "návratový typ funkce neodpovídá")?;
		return;
	};
	return checked;
};

fn is_never(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::NEVER;
	case =>
		return false;
	};
};

// Zatím jen přímé volání funkce podle jména.
fn check_call(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	if (is_builtin_call(ctx, c, "alloc")?) {
		return check_alloc(ctx, pos, c)?;
	};
	if (is_builtin_call(ctx, c, "free")?) {
		return check_free(ctx, pos, c)?;
	};
	if (is_builtin_call(ctx, c, "append")?) {
		return check_append(ctx, pos, c)?;
	};
	if (is_builtin_call(ctx, c, "insert")?) {
		return check_insert(ctx, pos, c)?;
	};
	if (is_builtin_call(ctx, c, "delete")?) {
		return check_delete(ctx, pos, c)?;
	};
	if (!calls_function_by_name(ctx, c)?) {
		if (c.callee.repr is ast::name && find_local(ctx,
				(c.callee.repr as ast::name).ident) == null) {
			report(ctx, pos, "neznámá funkce")?;
			return;
		};
		return check_indirect_call(ctx, pos, c)?;
	};
	const id = (c.callee.repr as ast::name).ident;
	const obj = match (find_object(ctx, id)?) {
	case let obj: *object =>
		yield obj;
	case null =>
		report(ctx, pos, "neznámá funkce")?;
		return;
	};
	if (!(obj.decl.decl is ast::decl_func)) {
		report(ctx, pos, "jméno neoznačuje funkci")?;
		return;
	};
	const signature = match (obj._type.repr) {
	case let ft: typesys::func_type =>
		yield ft;
	case =>
		return;
	};
	const args = match (check_arguments(ctx, pos, c, signature, obj.defaults)?) {
	case let x: []*expr =>
		yield x;
	case void =>
		return;
	};
	const c_fixed: (size | void) =
		if (signature.variadism == ast::variadism::C)
			len(signature.params)
		else void;
	return alloc(expr {
		pos = pos,
		result = signature.result,
		terminates = is_never(signature.result),
		value = call {
			symbol = obj.symbol,
			target = null,
			args = args,
			fixed = c_fixed,
		},
	})?;
};

// Hledá od nejvnitřnější deklarace, takže funguje zastínění.
fn find_local(ctx: *context, id: ast::ident) nullable *variable = {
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

// Volání přes ukazatel na funkci: "p(1)" nebo "(p as *fn(...) T)(1)".
fn check_indirect_call(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (*expr | void | nomem) = {
	const signature = match (infer_callee_signature(ctx, c.callee)?) {
	case let ft: typesys::func_type =>
		yield ft;
	case void =>
		report(ctx, pos, "volat lze funkci nebo ukazatel na funkci")?;
		return;
	};
	const t = infer(ctx, c.callee)? as *typesys::_type;
	const target = match (check_expr(ctx, c.callee, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const args = match (check_arguments(ctx, pos, c, signature, [])?) {
	case let x: []*expr =>
		yield x;
	case void =>
		return;
	};
	const c_fixed: (size | void) =
		if (signature.variadism == ast::variadism::C)
			len(signature.params)
		else void;
	return alloc(expr {
		pos = pos,
		result = signature.result,
		terminates = is_never(signature.result),
		value = call {
			symbol = "",
			target = target,
			args = args,
			fixed = c_fixed,
		},
	})?;
};
