// Pole: typ "[N]T", literály, indexování a "len".
use ast;
use source;
use typesys;

// Největší velikost pole v bajtech.
def ARRAY_LIMIT: u64 = 2147483647;

fn walk_array(
	ctx: *context,
	a: ast::array_type,
) (*typesys::_type | nomem) = {
	const elem = walk_type(ctx, a.elem, false)?;
	const count = match (array_length(ctx, a.length)?) {
	case let n: u64 =>
		yield n;
	case void =>
		return typesys::lookup_invalid(&ctx.store);
	};
	match (typesys::dealias(elem).repr) {
	case typesys::invalid =>
		return typesys::lookup_invalid(&ctx.store);
	case => void;
	};
	// bez velikosti je jen void a funkce
	if (elem.layout.bytes == 0) {
		report(ctx, a.elem.pos, "prvek pole musí mít velikost")?;
		return typesys::lookup_invalid(&ctx.store);
	};
	if (count > ARRAY_LIMIT / (elem.layout.bytes: u64)) {
		report(ctx, a.length.pos, "pole je příliš velké")?;
		return typesys::lookup_invalid(&ctx.store);
	};
	return typesys::lookup_array(&ctx.store, elem, count: size);
};

// Délka pole: kladný celočíselný konstantní výraz.
fn array_length(ctx: *context, e: *ast::expr) (u64 | void | nomem) = {
	const before = len(ctx.diags);
	walk_expr(ctx, e)?;
	if (len(ctx.diags) != before) {
		return;
	};
	let t = typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE)?;
	match (infer(ctx, e)?) {
	case let hint: *typesys::_type =>
		if (is_integer(hint)) {
			t = hint;
		};
	case void => void;
	};
	const checked = match (check_expr(ctx, e, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const n = match (constant_value(checked)) {
	case let n: u64 =>
		yield n;
	case void =>
		report(ctx, e.pos, "délka pole není konstantní")?;
		return;
	};
	if (n == 0 || (is_signed(t) && (n: i64) < 0)) {
		report(ctx, e.pos, "délka pole musí být kladná")?;
		return;
	};
	return n;
};

// Popis pole, na které vede typ t, případně přes ukazatele.
fn array_of(t: *typesys::_type) (typesys::array_type | void) = {
	match (typesys::dealias(strip_pointers(t)).repr) {
	case let a: typesys::array_type =>
		return a;
	case =>
		return;
	};
};

// "[1, 2, 3]": počet prvků musí odpovídat délce pole.
fn check_array_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::array_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const array = match (typesys::dealias(expected).repr) {
	case let a: typesys::array_type =>
		yield a;
	case =>
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	if (len(l.items) != array.length) {
		report(ctx, pos, "počet prvků neodpovídá délce pole")?;
		return;
	};

	let inits: []field_init = [];
	let failed = false;
	for (let i = 0z; i < len(l.items); i += 1) {
		match (check_expr(ctx, l.items[i], array.elem)?) {
		case let x: *expr =>
			const item = field_init {
				off = i * array.elem.layout.bytes,
				value = x,
			};
			append(inits, item)?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = struct_literal { fields = inits },
	})?;
};

// Hodnota "object[index]". Prvek se čte z adresy jako u "*".
fn check_index(
	ctx: *context,
	pos: source::pos,
	i: ast::indexing,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const location = match (index_place(ctx, pos, i)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	if (referent_of(location.addr.result) as *typesys::_type != expected) {
		report(ctx, pos, "typ prvku neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = deref { operand = location.addr },
	})?;
};

// Místo prvku. Objekt je pole, nebo ukazatel na ně.
fn index_place(
	ctx: *context,
	pos: source::pos,
	i: ast::indexing,
) (place | void | nomem) = {
	const t = match (object_type(ctx, pos, i.object,
			"indexovat lze jen pole")?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	const array = match (array_of(t)) {
	case let a: typesys::array_type =>
		yield a;
	case void =>
		if (!(typesys::dealias(strip_pointers(t)).repr
				is typesys::invalid)) {
			report(ctx, pos, "indexovat lze jen pole")?;
		};
		return;
	};
	if (typesys::dealias(array.elem).repr is typesys::invalid) {
		return;
	};
	if (!is_storable(array.elem)) {
		report(ctx, pos, "prvek tohoto typu zatím neumím")?;
		return;
	};
	const base = match (object_place(ctx, pos, i.object, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	const index = match (check_array_index(ctx, i.index,
			array.length: u64)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};

	const addr_type = typesys::lookup_pointer(&ctx.store, array.elem)?;
	const addr = alloc(expr {
		pos = pos,
		result = addr_type,
		terminates = false,
		value = element_address {
			base = base.addr,
			index = index,
			stride = array.elem.layout.bytes,
			count = array.length: u64,
		},
	})?;
	return place { addr = addr, is_const = base.is_const };
};

// Index: celé číslo bez znaménka, samotná konstanta má typ size.
// Konstantní index mimo meze je chyba už při překladu.
fn check_array_index(
	ctx: *context,
	e: *ast::expr,
	count: u64,
) (*expr | void | nomem) = {
	let t = typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE)?;
	match (infer(ctx, e)?) {
	case let hint: *typesys::_type =>
		if (is_integer(hint)) {
			if (is_signed(hint)) {
				report(ctx, e.pos,
					"index musí mít celočíselný typ bez znaménka")?;
				return;
			};
			t = hint;
		};
	case void => void;
	};
	const index = match (check_expr(ctx, e, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	match (constant_value(index)) {
	case let n: u64 =>
		if (n >= count) {
			report(ctx, e.pos, "index je mimo meze pole")?;
			return;
		};
	case void => void;
	};
	return index;
};

// "len(pole)" nebo "len(ukazatel na pole)", výsledek má typ size.
fn check_len(
	ctx: *context,
	pos: source::pos,
	operand: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = match (object_type(ctx, pos, operand,
			"len zatím funguje jen pro pole")?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	const array = match (array_of(t)) {
	case let a: typesys::array_type =>
		yield a;
	case void =>
		report(ctx, pos, "len zatím funguje jen pro pole")?;
		return;
	};
	const location = match (object_place(ctx, pos, operand, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	if (expected != typesys::lookup_builtin(&ctx.store,
			ast::builtin::SIZE)?) {
		report(ctx, pos, "výsledek len má typ size")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = length_of {
			addr = location.addr,
			count = array.length: u64,
		},
	})?;
};

// Typ prvku pro infer.
fn infer_index(
	ctx: *context,
	i: ast::indexing,
) (*typesys::_type | void | nomem) = {
	const t = match (infer(ctx, i.object)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	match (array_of(t)) {
	case let a: typesys::array_type =>
		return a.elem;
	case void =>
		return;
	};
};

fn is_array(t: *typesys::_type) bool =
	typesys::dealias(t).repr is typesys::array_type;
