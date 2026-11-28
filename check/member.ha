// Struktury: přístup k polím a literály.
use ast;
use source;
use typesys;

// Místo v paměti.
type place = struct {
	addr: *expr, // jeho adresa, typ výsledku je ukazatel
	is_const: bool, // nesmí se do něj zapisovat
};

// Hodnota "object.name". Pole se čte z adresy jako u "*".
fn check_member(
	ctx: *context,
	pos: source::pos,
	m: ast::member,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const location = match (field_place(ctx, pos, m)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	if (referent_of(location.addr.result) as *typesys::_type != expected) {
		report(ctx, pos, "typ pole neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = deref { operand = location.addr },
	})?;
};

// Místo pole. Objekt je struktura, nebo ukazatel na ni; ukazatele se
// dereferencují samy.
fn field_place(
	ctx: *context,
	pos: source::pos,
	m: ast::member,
) (place | void | nomem) = {
	const t = match (infer(ctx, m.object)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		// kontrola proti int ohlásí příčinu, např. neznámou proměnnou
		const int_type = typesys::lookup_builtin(&ctx.store,
			ast::builtin::INT)?;
		if (check_expr(ctx, m.object, int_type)? is *expr) {
			report(ctx, pos, "pole má jen struktura")?;
		};
		return;
	};
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	const target = strip_pointers(t);
	if (typesys::dealias(target).repr is typesys::invalid) {
		return;
	};
	if (!is_struct(target)) {
		report(ctx, pos, "pole má jen struktura")?;
		return;
	};
	const found = match (find_field(target, m.name)) {
	case let f: *typesys::field =>
		yield f;
	case null =>
		report(ctx, pos, "struktura takové pole nemá")?;
		return;
	};
	if (typesys::dealias(found._type).repr is typesys::invalid) {
		return;
	};
	if (!is_storable(found._type)) {
		report(ctx, pos, "pole tohoto typu zatím neumím")?;
		return;
	};

	let is_const = false;
	let base: nullable *expr = null;
	if (is_pointer(t)) {
		let value = match (check_expr(ctx, m.object, t)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		// dokud hodnota neukazuje přímo na strukturu
		for (true) {
			const referent = referent_of(value.result)
				as *typesys::_type;
			if (!is_pointer(referent)) {
				break;
			};
			value = alloc(expr {
				pos = pos,
				result = referent,
				terminates = false,
				value = deref { operand = value },
			})?;
		};
		base = value;
	} else {
		const outer = match (check_place(ctx, m.object)?) {
		case let l: place =>
			yield l;
		case void =>
			return;
		};
		base = outer.addr;
		is_const = outer.is_const;
	};

	const addr_type = typesys::lookup_pointer(&ctx.store, found._type)?;
	const addr = alloc(expr {
		pos = pos,
		result = addr_type,
		terminates = false,
		value = field_address { base = base as *expr, off = found.off },
	})?;
	return place { addr = addr, is_const = is_const };
};

// Místo výrazu: proměnná, "*p" nebo pole.
fn check_place(
	ctx: *context,
	e: *ast::expr,
) (place | void | nomem) = {
	match (e.repr) {
	case let n: ast::name =>
		match (find_variable(ctx, n.ident)?) {
		case let v: *variable =>
			return variable_place(ctx, e.pos, v)?;
		case null => void;
		};
	case let u: ast::unary =>
		if (u.op == ast::unop::DEREF) {
			const addr = match (check_pointer(ctx, e.pos,
					u.operand)?) {
			case let x: *expr =>
				yield x;
			case void =>
				return;
			};
			return place { addr = addr, is_const = false };
		};
	case let m: ast::member =>
		return field_place(ctx, e.pos, m);
	case => void;
	};
	report(ctx, e.pos,
		"k poli lze přistoupit jen přes proměnnou nebo ukazatel")?;
	return;
};

fn variable_place(
	ctx: *context,
	pos: source::pos,
	v: *variable,
) (place | nomem) = {
	const t = typesys::lookup_pointer(&ctx.store, v._type)?;
	const addr = alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = address { target = v },
	})?;
	return place { addr = addr, is_const = v.is_const };
};

// "point { x = 1, y = 2 }": každé pole právě jednou, v libovolném pořadí.
fn check_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::struct_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const t = walk_type(ctx, l._type, false)?;
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	const count = match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		yield len(st.fields);
	case =>
		report(ctx, pos, "literál vyžaduje typ struktury")?;
		return;
	};

	let inits: []field_init = [];
	let failed = false;
	for (let i = 0z; i < len(l.fields); i += 1) {
		const f = &l.fields[i];
		let repeated = false;
		for (let j = 0z; j < i; j += 1) {
			if (l.fields[j].name == f.name) {
				repeated = true;
			};
		};
		if (repeated) {
			report(ctx, f.pos, "pole je uvedeno dvakrát")?;
			failed = true;
			continue;
		};
		const found = match (find_field(t, f.name)) {
		case let x: *typesys::field =>
			yield x;
		case null =>
			report(ctx, f.pos, "struktura takové pole nemá")?;
			failed = true;
			continue;
		};
		if (!is_storable(found._type)) {
			report(ctx, f.pos, "pole tohoto typu zatím neumím")?;
			failed = true;
			continue;
		};
		match (check_expr(ctx, f.value, found._type)?) {
		case let x: *expr =>
			const item = field_init { off = found.off, value = x };
			append(inits, item)?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};
	if (len(inits) != count) {
		report(ctx, pos, "chybí hodnota některého pole")?;
		return;
	};
	if (t != expected) {
		report(ctx, pos, "typ literálu neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = struct_literal { fields = inits },
	})?;
};

// Typ pole pro infer.
fn infer_member(
	ctx: *context,
	m: ast::member,
) (*typesys::_type | void | nomem) = {
	const t = match (infer(ctx, m.object)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	match (find_field(strip_pointers(t), m.name)) {
	case let f: *typesys::field =>
		return f._type;
	case null =>
		return;
	};
};

// Typ za všemi ukazateli. Typ jako "type n = *n;" konec nemá, počet
// kroků je proto omezený.
fn strip_pointers(t: *typesys::_type) *typesys::_type = {
	let result = t;
	for (let i = 0; i < 16; i += 1) {
		match (referent_of(result)) {
		case let r: *typesys::_type =>
			result = r;
		case void =>
			break;
		};
	};
	return result;
};

fn find_field(t: *typesys::_type, name: str) nullable *typesys::field = {
	match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		for (let f &.. st.fields) {
			if (f.name == name) {
				return f;
			};
		};
	case => void;
	};
	return null;
};

fn is_struct(t: *typesys::_type) bool =
	typesys::dealias(t).repr is typesys::struct_type;

// Typy, které umíme mít v proměnné: skaláry a struktury z nich složené.
// Neplatný typ projde, chyba už byla ohlášena.
fn is_storable(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		for (let f .. st.fields) {
			if (!is_storable(f._type)) {
				return false;
			};
		};
		return true;
	case typesys::invalid =>
		return true;
	case =>
		return is_scalar(t);
	};
};
