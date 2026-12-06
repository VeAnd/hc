// Struktury: přístup k polím a literály.
use ast;
use source;
use typesys;

// Místo v paměti.
type place = struct {
	addr: *expr, // jeho adresa, typ výsledku je ukazatel
	is_const: bool, // leží v konstantě: nelze zapsat ani vzít adresu
	// leží v prvku konstantního slicu: nelze zapsat, adresu vzít lze
	frozen: bool,
	temporary: bool, // výsledek volání, smí se z něj jen číst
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
	const t = match (object_type(ctx, pos, m.object,
			"pole má jen struktura")?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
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

	const base = match (object_place(ctx, pos, m.object, t)?) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};

	const addr_type = typesys::lookup_pointer(&ctx.store, found._type)?;
	const addr = alloc(expr {
		pos = pos,
		result = addr_type,
		terminates = false,
		value = field_address { base = base.addr, off = found.off },
	})?;
	return place {
		addr = addr,
		is_const = base.is_const,
		frozen = base.frozen,
		temporary = base.temporary,
	};
};

// Typ objektu před ".", "[" nebo uvnitř "len". Pokud ho nelze určit,
// ohlásí příčinu; msg je hlášení pro hodnotu nevhodného druhu.
fn object_type(
	ctx: *context,
	pos: source::pos,
	object: *ast::expr,
	msg: str,
) (*typesys::_type | void | nomem) = {
	match (infer(ctx, object)?) {
	case let t: *typesys::_type =>
		if (typesys::dealias(t).repr is typesys::invalid) {
			return;
		};
		return t;
	case void =>
		// kontrola proti int ohlásí příčinu, např. neznámou proměnnou
		const int_type = typesys::lookup_builtin(&ctx.store,
			ast::builtin::INT)?;
		if (check_expr(ctx, object, int_type)? is *expr) {
			report(ctx, pos, msg)?;
		};
		return;
	};
};

// Místo struktury nebo pole typu t. Je-li objekt ukazatel, dereferencuje
// se, dokud neukazuje přímo na ni.
fn object_place(
	ctx: *context,
	pos: source::pos,
	object: *ast::expr,
	t: *typesys::_type,
) (place | void | nomem) = {
	if (!is_pointer(t)) {
		return check_place(ctx, object);
	};
	let value = match (check_expr(ctx, object, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	for (true) {
		const referent = referent_of(value.result) as *typesys::_type;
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
	return place {
		addr = value,
		is_const = false,
		frozen = false,
		temporary = false,
	};
};

// Místo výrazu: proměnná, "*p", pole struktury, prvek, výsledek volání
// nebo řez.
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
			return place {
				addr = addr,
				is_const = false,
				frozen = false,
				temporary = false,
			};
		};
	case let m: ast::member =>
		return field_place(ctx, e.pos, m);
	case let i: ast::indexing =>
		return index_place(ctx, e.pos, i);
	case let c: ast::call =>
		return result_place(ctx, e.pos, c);
	case let s: ast::slicing =>
		let frozen = false;
		const value = match (check_slicing(ctx, e.pos, s, &frozen)?) {
		case let x: *expr =>
			yield x;
		case void =>
			return;
		};
		let result = temporary_place(ctx, e.pos, value)?;
		result.frozen = frozen;
		return result;
	case => void;
	};
	report(ctx, e.pos,
		"k poli a prvku lze přistoupit jen přes proměnnou, ukazatel nebo volání")?;
	return;
};

// Výsledek volání, který je struktura nebo pole. Leží v dočasném místě.
fn result_place(
	ctx: *context,
	pos: source::pos,
	c: ast::call,
) (place | void | nomem) = {
	const value = match (check_call(ctx, pos, c)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return temporary_place(ctx, pos, value)?;
};

// Místo dočasné hodnoty, smí se z něj jen číst.
fn temporary_place(
	ctx: *context,
	pos: source::pos,
	value: *expr,
) (place | nomem) = {
	const t = typesys::lookup_pointer(&ctx.store, value.result)?;
	const addr = alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = temporary_address { value = value },
	})?;
	return place {
		addr = addr,
		is_const = false,
		frozen = false,
		temporary = true,
	};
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
	return place {
		addr = addr,
		is_const = v.is_const,
		frozen = false,
		temporary = false,
	};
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
	if (!(typesys::dealias(t).repr is typesys::struct_type)) {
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
			const item = field_init {
				off = found.off,
				value = x,
				copies = 1,
			};
			append(inits, item)?;
		case void =>
			failed = true;
		};
	};
	if (failed) {
		return;
	};
	if (l.autofill) {
		if (!autofill_fields(ctx, pos, t, 0, l, &inits)?) {
			return;
		};
	} else if (missing_field(t, l.fields)) {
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

// Pole podle jména. Pole vložených struktur a unií se hledají také a jejich
// posun se počítá od začátku rodiče.
fn find_field(t: *typesys::_type, name: str) nullable *typesys::field = {
	match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		for (let f &.. st.fields) {
			if (f.name == name) {
				return f;
			};
		};
		for (let f &.. st.fields) {
			if (f.name != "") {
				continue;
			};
			match (find_field(f._type, name)) {
			case let inner: *typesys::field =>
				return alloc(typesys::field {
					name = inner.name,
					off = f.off + inner.off,
					_type = inner._type,
				})!;
			case null => void;
			};
		};
	case => void;
	};
	return null;
};

// Má struktura (nebo union) pole tohoto jména, i vložené?
fn has_field(t: *typesys::_type, name: str) bool = find_field(t, name) != null;

// Pole, které literál bez "..." nezadal. Union pole nevyžaduje a členy
// vložených unií také ne.
fn missing_field(t: *typesys::_type, given: []ast::field_value) bool = {
	const st = match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		yield st;
	case =>
		return false;
	};
	if (st.overlay) {
		return false;
	};
	for (let f .. st.fields) {
		if (f.name == "") {
			if (missing_field(f._type, given)) {
				return true;
			};
			continue;
		};
		let present = false;
		for (let item .. given) {
			if (item.name == f.name) {
				present = true;
			};
		};
		if (!present) {
			return true;
		};
	};
	return false;
};

fn is_struct(t: *typesys::_type) bool =
	typesys::dealias(t).repr is typesys::struct_type;

// Typy, které umíme mít v proměnné: skaláry, řetězce, slicy a struktury
// a pole z nich složené. U slicu se prvek kontroluje až při přístupu k němu.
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
	case let a: typesys::array_type =>
		return a.length != typesys::UNBOUNDED && is_storable(a.elem);
	case typesys::slice_type =>
		return true;
	case typesys::invalid =>
		return true;
	case let u: typesys::union_type =>
		for (let m .. u.members) {
			if (!is_storable(m) && !is_void(m)) {
				return false;
			};
		};
		return true;
	case =>
		return is_scalar(t) || is_string(t);
	};
};
