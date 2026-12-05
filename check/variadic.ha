// Argumenty volání, také u funkcí s proměnným počtem parametrů.
use ast;
use source;
use typesys;

// Zkontroluje argumenty proti signatuře. Pro "a: T..." vrátí na místě
// přebytečných argumentů jediný slice.
fn check_arguments(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
	signature: typesys::func_type,
	defaults: [](u64 | string_constant | void),
) ([]*expr | void | nomem) = {
	const variadism = signature.variadism;
	// parametry, kterým odpovídá právě jeden argument
	let fixed = len(signature.params);
	if (variadism == ast::variadism::HARE) {
		fixed -= 1;
	};
	if (c.spread && variadism != ast::variadism::HARE) {
		report(ctx, pos,
			"'...' za argumentem patří jen k parametru 'T...'")?;
		return;
	};
	// vynechat lze jen koncové parametry, které mají výchozí hodnotu
	let required = fixed;
	for (required > 0 && required <= len(defaults)
			&& !(defaults[required - 1] is void)) {
		required -= 1;
	};
	if (len(c.args) < required || (variadism != ast::variadism::C
			&& variadism != ast::variadism::HARE
			&& len(c.args) > fixed)) {
		report(ctx, pos, "nesprávný počet argumentů")?;
		return;
	};
	if (c.spread && len(c.args) != fixed + 1) {
		report(ctx, pos,
			"'...' smí být jen za jediným argumentem pro parametr 'T...'")?;
		return;
	};

	let args: []*expr = [];
	let failed = false;
	for (let i = 0z; i < fixed; i += 1) {
		if (i >= len(c.args)) {
			append(args, default_argument(pos, signature.params[i],
				defaults[i]))?;
			continue;
		};
		match (check_expr(ctx, c.args[i], signature.params[i])?) {
		case let x: *expr =>
			append(args, x)?;
		case void =>
			failed = true;
		};
	};
	switch (variadism) {
	case ast::variadism::NONE => void;
	case ast::variadism::HARE =>
		const rest = if (c.spread)
			check_spread(ctx, c.args[fixed], signature.params[fixed])?
		else collect_arguments(ctx, pos,
			if (len(c.args) > fixed) c.args[fixed..] else [],
			signature.params[fixed])?;
		match (rest) {
		case let x: *expr =>
			append(args, x)?;
		case void =>
			failed = true;
		};
	case ast::variadism::C =>
		for (let i = fixed; i < len(c.args); i += 1) {
			match (check_extra(ctx, c.args[i])?) {
			case let x: *expr =>
				append(args, x)?;
			case void =>
				failed = true;
			};
		};
	};
	if (failed) {
		return;
	};
	return args;
};

// Argumenty pro "a: T..." uloží do dočasného pole a vrátí slice nad ním,
// tedy hodnotu typu expected.
fn collect_arguments(
	ctx: *context,
	pos: source::pos,
	items: []*ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (len(items) == 0) {
		return empty_slice(ctx, pos, expected)?;
	};
	const elem = (typesys::dealias(expected).repr
		as typesys::slice_type).elem;
	if (typesys::dealias(elem).repr is typesys::invalid) {
		return;
	};
	if (!has_value(elem)) {
		report(ctx, pos, "prvek tohoto typu zatím neumím")?;
		return;
	};

	let inits: []field_init = [];
	let failed = false;
	for (let i = 0z; i < len(items); i += 1) {
		match (check_expr(ctx, items[i], elem)?) {
		case let x: *expr =>
			append(inits, field_init {
				off = i * elem.layout.bytes,
				value = x,
				copies = 1,
			})?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};

	const array = typesys::lookup_array(&ctx.store, elem, len(items))?;
	const literal = alloc(expr {
		pos = pos,
		result = array,
		terminates = false,
		value = struct_literal { fields = inits },
	})?;
	const pointer = typesys::lookup_pointer(&ctx.store, array)?;
	const addr = alloc(expr {
		pos = pos,
		result = pointer,
		terminates = false,
		value = temporary_address { value = literal },
	})?;
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = subslice {
			base = addr,
			count = len(items): u64,
			start = null,
			end = null,
			stride = elem.layout.bytes,
		},
	})?;
};

// "x..." pro parametr "a: T...": x je slice, pole, nebo ukazatel na pole
// s prvky typu T. Pole se předá jako slice nad ním.
fn check_spread(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const elem = (typesys::dealias(expected).repr
		as typesys::slice_type).elem;
	if (typesys::dealias(elem).repr is typesys::invalid) {
		return;
	};
	const t = match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		// "[]..." nebo chyba, kterou ohlásí kontrola
		return check_expr(ctx, e, expected);
	};
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	let target = t;
	match (referent_of(t)) {
	case let r: *typesys::_type =>
		target = r;
	case void => void;
	};
	const found: nullable *typesys::_type =
		match (typesys::dealias(target).repr) {
		case let a: typesys::array_type =>
			yield a.elem;
		case let s: typesys::slice_type =>
			// ukazatel na slice se sám nedereferencuje
			yield if (target == t) s.elem else null;
		case =>
			yield null;
		};
	if (found != elem: nullable *typesys::_type) {
		report(ctx, e.pos,
			"před '...' musí být pole nebo slice se stejným typem prvků")?;
		return;
	};
	if (typesys::dealias(t).repr is typesys::slice_type) {
		let value = match (check_expr(ctx, e, t)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		value.result = expected;
		return value;
	};
	const whole = ast::slicing { object = e, start = null, end = null };
	return check_slicing_value(ctx, e.pos, whole, expected);
};

// Argument za pevnými parametry funkce s "..." jako v C. Typ mu nikdo
// nepředepisuje, samotná číselná konstanta je int.
fn check_extra(ctx: *context, e: *ast::expr) (*expr | void | nomem) = {
	const t = match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		yield typesys::lookup_builtin(&ctx.store, ast::builtin::INT)?;
	};
	const value = match (check_expr(ctx, e, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (!is_scalar(value.result)
			&& !(typesys::dealias(value.result).repr
				is typesys::invalid)) {
		report(ctx, e.pos,
			"do '...' lze zatím předat jen celé číslo, bool nebo ukazatel")?;
		return;
	};
	return value;
};

// Hodnota vynechaného argumentu: uložená konstanta výchozí hodnoty.
fn default_argument(
	pos: source::pos,
	t: *typesys::_type,
	value: (u64 | string_constant | void),
) *expr = {
	const node: (u64 | bool | string_constant) = match (value) {
	case let v: u64 =>
		if (is_bool(t)) {
			yield v != 0;
		};
		yield v;
	case let s: string_constant =>
		yield s;
	case void =>
		abort("chybí výchozí hodnota");
	};
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = node,
	})!;
};
