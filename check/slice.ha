// Slicy: řezy "x[i..j]" a prázdný slice "[]".
use ast;
use source;
use typesys;

// Řez použitý jako hodnota typu expected.
fn check_slicing_value(
	ctx: *context,
	pos: source::pos,
	s: ast::slicing,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	let frozen = false;
	let result = match (check_slicing(ctx, pos, s, &frozen)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (typesys::dealias(expected) != typesys::dealias(result.result)) {
		report(ctx, pos, "typ řezu neodpovídá")?;
		return;
	};
	result.result = expected;
	return result;
};

// Řez pole, slicu nebo ukazatele na ně. Řez pole má typ "[]T", řez slicu
// stejný typ jako slice sám. Do frozen zapíše, zda se řeže obsah
// konstanty, do kterého se přes výsledek nesmí zapisovat.
fn check_slicing(
	ctx: *context,
	pos: source::pos,
	s: ast::slicing,
	frozen: *bool,
) (*expr | void | nomem) = {
	def OPERAND: str = "řez lze vytvořit jen z pole nebo slicu";
	const t = match (object_type(ctx, pos, s.object, OPERAND)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	let count: (u64 | void) = void; // void: řez slicu
	let elem: nullable *typesys::_type = null;
	let result: nullable *typesys::_type = null;
	match (sequence_of(t)) {
	case let a: typesys::array_type =>
		count = a.length: u64;
		elem = a.elem;
		result = typesys::lookup_slice(&ctx.store, a.elem)?;
	case let sl: typesys::slice_type =>
		elem = sl.elem;
		result = strip_pointers(t);
	case void =>
		if (!(typesys::dealias(strip_pointers(t)).repr
				is typesys::invalid)) {
			report(ctx, pos, OPERAND)?;
		};
		return;
	};
	const elem = elem as *typesys::_type;
	if (typesys::dealias(elem).repr is typesys::invalid) {
		return;
	};
	if (!has_value(elem)) {
		report(ctx, pos, "prvek tohoto typu zatím neumím")?;
		return;
	};
	const base = match (object_place(ctx, pos, s.object, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	*frozen = base.is_const || base.frozen;
	if (count is u64) {
		// slice by ukazoval do dočasného místa
		if (base.temporary) {
			report(ctx, pos,
				"řez pole z výsledku volání vytvořit nelze")?;
			return;
		};
		// přes slice by šla konstanta změnit
		if (base.is_const) {
			report(ctx, pos,
				"řez konstantního pole zatím vytvořit nelze")?;
			return;
		};
	};

	let start: nullable *expr = null;
	let end: nullable *expr = null;
	let failed = false;
	match (s.start) {
	case let e: *ast::expr =>
		match (check_bound(ctx, e, count)?) {
		case let x: *expr =>
			start = x;
		case void =>
			failed = true;
		};
	case null => void;
	};
	match (s.end) {
	case let e: *ast::expr =>
		match (check_bound(ctx, e, count)?) {
		case let x: *expr =>
			end = x;
		case void =>
			failed = true;
		};
	case null => void;
	};
	if (failed) {
		return;
	};
	if (count is u64 && (count as u64: size) == typesys::UNBOUNDED && end == null) {
		report(ctx, pos, "řez neomezeného pole musí mít zadaný konec")?;
		return;
	};
	if (is_reversed(start, end)) {
		report(ctx, pos, "začátek řezu je za jeho koncem")?;
		return;
	};

	return alloc(expr {
		pos = pos,
		result = result as *typesys::_type,
		terminates = false,
		value = subslice {
			base = base.addr,
			count = count,
			start = start,
			end = end,
			stride = elem.layout.bytes,
		},
	})?;
};

// Mez řezu. Konstantní mez za koncem pole je chyba už při překladu.
fn check_bound(
	ctx: *context,
	e: *ast::expr,
	count: (u64 | void),
) (*expr | void | nomem) = {
	const bound = match (check_unsigned(ctx, e)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	match (constant_value(bound)) {
	case let n: u64 =>
		match (count) {
		case let c: u64 =>
			if (n > c) {
				report(ctx, e.pos,
					"mez řezu je mimo meze pole")?;
				return;
			};
		case void => void;
		};
	case void => void;
	};
	return bound;
};

// Jsou obě meze konstantní a začátek je za koncem?
fn is_reversed(start: nullable *expr, end: nullable *expr) bool = {
	const first = match (start) {
	case let x: *expr =>
		yield constant_value(x);
	case null =>
		return false;
	};
	const last = match (end) {
	case let x: *expr =>
		yield constant_value(x);
	case null =>
		return false;
	};
	return first is u64 && last is u64 && first as u64 > last as u64;
};

// "[]" jako slice: bez dat, s nulovou délkou i kapacitou.
fn empty_slice(
	ctx: *context,
	pos: source::pos,
	expected: *typesys::_type,
) (*expr | nomem) = {
	const word = typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE)?;
	const offsets: [_]size = [
		0, typesys::SLICE_LENGTH, typesys::SLICE_CAPACITY,
	];
	let inits: []field_init = [];
	for (let off .. offsets) {
		const zero = alloc(expr {
			pos = pos,
			result = word,
			terminates = false,
			value = 0u64,
		})?;
		append(inits, field_init { off = off, value = zero, copies = 1 })?;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = struct_literal { fields = inits },
	})?;
};

// Typ řezu pro infer.
fn infer_slicing(
	ctx: *context,
	s: ast::slicing,
) (*typesys::_type | void | nomem) = {
	const t = match (infer(ctx, s.object)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	match (sequence_of(t)) {
	case let a: typesys::array_type =>
		return typesys::lookup_slice(&ctx.store, a.elem)?;
	case typesys::slice_type =>
		return strip_pointers(t);
	case void =>
		return;
	};
};
