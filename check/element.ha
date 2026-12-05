// Pole: typ "[N]T", literály, indexování a "len". Slicy jsou v slice.ha.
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
	if (a.unbounded) {
		if (typesys::dealias(elem).repr is typesys::invalid) {
			return typesys::lookup_invalid(&ctx.store);
		};
		if (elem.layout.bytes == 0) {
			report(ctx, a.elem.pos, "prvek pole musí mít velikost")?;
			return typesys::lookup_invalid(&ctx.store);
		};
		return typesys::lookup_unbounded(&ctx.store, elem);
	};
	const length = match (a.length) {
	case let l: *ast::expr =>
		yield l;
	case null =>
		report(ctx, a.elem.pos,
			"délku '_' lze použít jen s literálem pole v deklaraci")?;
		return typesys::lookup_invalid(&ctx.store);
	};
	const count = match (array_length(ctx, length)?) {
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
		report(ctx, length.pos, "pole je příliš velké")?;
		return typesys::lookup_invalid(&ctx.store);
	};
	return typesys::lookup_array(&ctx.store, elem, count: size);
};

// Zapsaný typ "[_]T" se u deklarace s literálem pole změní na "[N]T", kde N
// je počet prvků literálu. Jiné typy se nemění.
fn resolve_unsized(
	written: *ast::_type,
	init: *ast::expr,
) (*ast::_type | nomem) = {
	const a = match (written.repr) {
	case let a: ast::array_type =>
		yield a;
	case =>
		return written;
	};
	if (a.length != null) {
		return written;
	};
	const l = match (init.repr) {
	case let l: ast::array_literal =>
		yield l;
	case =>
		return written; // chybu ohlásí walk_array
	};
	if (l.expand) {
		return written;
	};
	const count = alloc(ast::expr {
		pos = written.pos,
		repr = len(l.items): u64,
	})?;
	return alloc(ast::_type {
		pos = written.pos,
		repr = ast::array_type {
			unbounded = false, length = count, elem = a.elem,
		},
	})?;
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

// Popis pole nebo slicu, na který vede typ t, případně přes ukazatele.
fn sequence_of(
	t: *typesys::_type,
) (typesys::array_type | typesys::slice_type | void) = {
	match (typesys::dealias(strip_pointers(t)).repr) {
	case let a: typesys::array_type =>
		return a;
	case let s: typesys::slice_type =>
		return s;
	case =>
		return;
	};
};

// "[1, 2, 3]": počet prvků musí odpovídat délce pole. "[]" je i prázdný
// slice.
fn check_array_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::array_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const array = match (typesys::dealias(expected).repr) {
	case let a: typesys::array_type =>
		yield a;
	case typesys::slice_type =>
		if (len(l.items) != 0) {
			report(ctx, pos,
				"literál pole nelze použít jako slice")?;
			return;
		};
		return empty_slice(ctx, pos, expected)?;
	case =>
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	if (l.expand) {
		if (len(l.items) > array.length) {
			report(ctx, pos, "příliš mnoho prvků pro pole")?;
			return;
		};
	} else if (len(l.items) != array.length) {
		report(ctx, pos, "počet prvků neodpovídá délce pole")?;
		return;
	};

	let inits: []field_init = [];
	let failed = false;
	for (let i = 0z; i < len(l.items); i += 1) {
		match (check_expr(ctx, l.items[i], array.elem)?) {
		case let x: *expr =>
			// "[a, b...]": poslední prvek se opakuje do konce pole
			let copies = 1z;
			if (l.expand && i == len(l.items) - 1) {
				copies = array.length - i;
			};
			const item = field_init {
				off = i * array.elem.layout.bytes,
				value = x,
				copies = copies,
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

// Místo prvku. Objekt je pole, slice, nebo ukazatel na ně.
fn index_place(
	ctx: *context,
	pos: source::pos,
	i: ast::indexing,
) (place | void | nomem) = {
	const t = match (object_type(ctx, pos, i.object,
			"indexovat lze jen pole a slicy")?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	let count: (u64 | void) = void; // void: slice
	let elem: nullable *typesys::_type = null;
	match (sequence_of(t)) {
	case let a: typesys::array_type =>
		count = a.length: u64;
		elem = a.elem;
	case let s: typesys::slice_type =>
		elem = s.elem;
	case void =>
		if (!(typesys::dealias(strip_pointers(t)).repr
				is typesys::invalid)) {
			report(ctx, pos, "indexovat lze jen pole a slicy")?;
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
	const base = match (object_place(ctx, pos, i.object, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	const index = match (check_array_index(ctx, i.index, count,
			elem.layout.bytes)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};

	const addr_type = typesys::lookup_pointer(&ctx.store, elem)?;
	let addr = alloc(expr {
		pos = pos,
		result = addr_type,
		terminates = false,
		value = slice_element {
			slice = base.addr,
			index = index,
			stride = elem.layout.bytes,
		},
	})?;
	match (count) {
	case let n: u64 =>
		addr.value = element_address {
			base = base.addr,
			index = index,
			stride = elem.layout.bytes,
			count = n,
		};
		return place {
			addr = addr,
			is_const = base.is_const,
			frozen = base.frozen,
			temporary = base.temporary,
		};
	case void =>
		// prvky slicu leží jinde, takže jejich adresu vzít lze,
		// ale přes konstantní slice se do nich nezapisuje
		return place {
			addr = addr,
			is_const = false,
			frozen = base.is_const || base.frozen,
			temporary = false,
		};
	};
};

// Prvek, který umíme číst a zapisovat.
fn has_value(elem: *typesys::_type) bool =
	is_storable(elem) && elem.layout.bytes != 0;

// Konstantní index mimo meze pole je chyba už při překladu. U slicu
// (count je void) délku známe až za běhu, ale prvek dál než ARRAY_LIMIT
// bajtů od začátku nepřijmeme (jeho posun by se nevešel do instrukce).
fn check_array_index(
	ctx: *context,
	e: *ast::expr,
	count: (u64 | void),
	stride: size,
) (*expr | void | nomem) = {
	const index = match (check_unsigned(ctx, e)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	match (constant_value(index)) {
	case let n: u64 =>
		match (count) {
		case let c: u64 =>
			if (n >= c) {
				report(ctx, e.pos, "index je mimo meze pole")?;
				return;
			};
			if ((c: size) == typesys::UNBOUNDED
					&& n > ARRAY_LIMIT / (stride: u64)) {
				report(ctx, e.pos, "index je příliš velký")?;
				return;
			};
		case void =>
			if (n > ARRAY_LIMIT / (stride: u64)) {
				report(ctx, e.pos, "index je příliš velký")?;
				return;
			};
		};
	case void => void;
	};
	return index;
};

// Celé číslo bez znaménka, samotná konstanta má typ size.
fn check_unsigned(
	ctx: *context,
	e: *ast::expr,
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
	return check_expr(ctx, e, t);
};

// "len(x)" pro pole, slice, řetězec (jeho počet bajtů) nebo ukazatel na
// ně, výsledek má typ size.
fn check_len(
	ctx: *context,
	pos: source::pos,
	operand: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = match (object_type(ctx, pos, operand,
			"len funguje jen pro pole, slicy a řetězce")?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	if (is_string(strip_pointers(t))) {
		return check_string_len(ctx, pos, operand, t, expected);
	};
	const kind = match (sequence_of(t)) {
	case let a: typesys::array_type =>
		if (a.length == typesys::UNBOUNDED) {
			report(ctx, pos, "len nelze použít na neomezené pole")?;
			return;
		};
		yield a;
	case let s: typesys::slice_type =>
		yield s;
	case void =>
		report(ctx, pos, "len funguje jen pro pole, slicy a řetězce")?;
		return;
	};
	const location = match (object_place(ctx, pos, operand, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	const size_type = typesys::lookup_builtin(&ctx.store,
		ast::builtin::SIZE)?;
	if (expected != size_type) {
		report(ctx, pos, "výsledek len má typ size")?;
		return;
	};
	match (kind) {
	case let a: typesys::array_type =>
		return alloc(expr {
			pos = pos,
			result = expected,
			terminates = false,
			value = length_of {
				addr = location.addr,
				count = a.length: u64,
			},
		})?;
	case typesys::slice_type =>
		// délka se čte přímo ze slicu
		return read_length(ctx, pos, location.addr, expected)?;
	};
};

// Délka uložená ve slicu nebo řetězci, který leží na adrese base.
fn read_length(
	ctx: *context,
	pos: source::pos,
	base: *expr,
	size_type: *typesys::_type,
) (*expr | nomem) = {
	const addr_type = typesys::lookup_pointer(&ctx.store, size_type)?;
	const addr = alloc(expr {
		pos = pos,
		result = addr_type,
		terminates = false,
		value = field_address {
			base = base,
			off = typesys::SLICE_LENGTH,
		},
	})?;
	return alloc(expr {
		pos = pos,
		result = size_type,
		terminates = false,
		value = deref { operand = addr },
	})?;
};

// Řetězec nemusí ležet v proměnné, smí to být i literál nebo "def".
// Hodnotou výrazu typu str je v lower/ adresa, délka se čte z ní.
fn check_string_len(
	ctx: *context,
	pos: source::pos,
	operand: *ast::expr,
	t: *typesys::_type,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	let value = match (check_expr(ctx, operand, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	for (is_pointer(value.result)) {
		value = alloc(expr {
			pos = pos,
			result = referent_of(value.result) as *typesys::_type,
			terminates = false,
			value = deref { operand = value },
		})?;
	};
	const size_type = typesys::lookup_builtin(&ctx.store,
		ast::builtin::SIZE)?;
	if (expected != size_type) {
		report(ctx, pos, "výsledek len má typ size")?;
		return;
	};
	return read_length(ctx, pos, value, expected)?;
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
	match (sequence_of(t)) {
	case let a: typesys::array_type =>
		return a.elem;
	case let s: typesys::slice_type =>
		return s.elem;
	case void =>
		return;
	};
};

// "size(T)": velikost typu v bajtech jako konstanta typu size.
fn check_size(
	ctx: *context,
	pos: source::pos,
	s: ast::size_expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = walk_type(ctx, s._type, false)?;
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (is_opaque(t)) {
		report(ctx, pos, "typ nemá definitní velikost")?;
		return;
	};
	const size_type = typesys::lookup_builtin(&ctx.store,
		ast::builtin::SIZE)?;
	if (expected != size_type) {
		report(ctx, pos, "size(T) má typ size")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = size_type,
		terminates = false,
		value = t.layout.bytes: u64,
	})?;
};
