// Výchozí hodnoty typů pro literály "T { a = 1, ... }".
use source;
use typesys;
use ast;

// "@undefined": obsah není určený, použije se výchozí hodnota, nebo nuly.
fn undefined_value(
	ctx: *context,
	pos: source::pos,
	t: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_storable(t)) {
		report(ctx, pos, "@undefined: hodnotu tohoto typu zatím neumím")?;
		return;
	};
	if (is_bool(t)) {
		return alloc(expr {
			pos = pos, result = t, terminates = false, value = false,
		})?;
	};
	if (is_scalar(t)) {
		return alloc(expr {
			pos = pos, result = t, terminates = false, value = 0u64,
		})?;
	};
	match (default_value(ctx, pos, t)?) {
	case let x: *expr =>
		return x;
	case void => void;
	};
	// agregát bez výchozí hodnoty: bajty zůstanou, jak jsou
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = struct_literal { fields = [] },
	})?;
};

// Doplní výchozí hodnoty polí, která literál neuvedl. Pole vložených struktur
// se berou po jednom, union se doplní jen když není zadaný žádný její člen.
// Vrací false po chybě.
fn autofill_fields(
	ctx: *context,
	pos: source::pos,
	t: *typesys::_type,
	base: size,
	l: ast::struct_literal,
	inits: *[]field_init,
) (bool | nomem) = {
	const st = typesys::dealias(t).repr as typesys::struct_type;
	let ok = true;
	for (let f .. st.fields) {
		if (f.name != "") {
			let present = false;
			for (let item .. l.fields) {
				if (item.name == f.name) {
					present = true;
				};
			};
			if (present) {
				continue;
			};
		} else {
			const inner = typesys::dealias(f._type).repr
				as typesys::struct_type;
			if (!inner.overlay) {
				if (!autofill_fields(ctx, pos, f._type, base + f.off,
						l, inits)?) {
					ok = false;
				};
				continue;
			};
			let given = false;
			for (let m .. inner.fields) {
				for (let item .. l.fields) {
					if (item.name == m.name) {
						given = true;
					};
				};
			};
			if (given) {
				continue;
			};
		};
		match (default_value(ctx, pos, f._type)?) {
		case let x: *expr =>
			append(inits, field_init {
				off = base + f.off, value = x, copies = 1,
			})?;
		case void =>
			if (!l.undefined) {
				report(ctx, pos, "pole nemá výchozí hodnotu")?;
				ok = false;
			};
		};
	};
	return ok;
};

// Výchozí hodnota typu: nuly, false, prázdný řetězec a řez, null u nullable
// ukazatele; u struktury a pole hodnoty po složkách. Typy bez výchozí
// hodnoty (neprázdné ukazatele, tagované unie, funkce) vrátí void.
fn default_value(
	ctx: *context,
	pos: source::pos,
	t: *typesys::_type,
) (*expr | void | nomem) = {
	const value: (u64 | bool | string_constant | struct_literal) =
		if (is_bool(t)) false
		else if (is_integer(t) || is_float(t) || is_rune(t) || is_nullable(t)) 0u64
		else if (is_string(t)) string_constant { data = "" }
		else match (typesys::dealias(t).repr) {
		case typesys::slice_type =>
			return empty_slice(ctx, pos, t)?;
		case let st: typesys::struct_type =>
			let inits: []field_init = [];
			if (st.overlay) {
				// union: výchozí hodnota prvního člena, který ji má
				for (let f .. st.fields) {
					match (default_value(ctx, pos, f._type)?) {
					case let x: *expr =>
						append(inits, field_init {
							off = 0, value = x, copies = 1,
						})?;
						break;
					case void => void;
					};
				};
				if (len(inits) == 0) {
					return;
				};
				yield struct_literal { fields = inits };
			};
			for (let f .. st.fields) {
				match (default_value(ctx, pos, f._type)?) {
				case let x: *expr =>
					append(inits, field_init {
						off = f.off, value = x, copies = 1,
					})?;
				case void =>
					return;
				};
			};
			yield struct_literal { fields = inits };
		case let a: typesys::array_type =>
			const x = match (default_value(ctx, pos, a.elem)?) {
			case let x: *expr =>
				yield x;
			case void =>
				return;
			};
			let inits: []field_init = [];
			if (a.length > 0) {
				append(inits, field_init {
					off = 0, value = x, copies = a.length,
				})?;
			};
			yield struct_literal { fields = inits };
		case =>
			return;
		};
	return alloc(expr {
		pos = pos,
		result = t,
		terminates = false,
		value = match (value) {
		case let b: bool => yield b;
		case let n: u64 => yield n;
		case let s: string_constant => yield s;
		case let l: struct_literal => yield l;
		},
	})?;
};
