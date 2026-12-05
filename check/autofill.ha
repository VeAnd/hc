// Výchozí hodnoty typů pro literály "T { a = 1, ... }".
use source;
use typesys;
use ast;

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
		else if (is_integer(t) || is_rune(t) || is_nullable(t)) 0u64
		else if (is_string(t)) string_constant { data = "" }
		else match (typesys::dealias(t).repr) {
		case typesys::slice_type =>
			return empty_slice(ctx, pos, t)?;
		case let st: typesys::struct_type =>
			let inits: []field_init = [];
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
