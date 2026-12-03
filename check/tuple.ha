// N-tice jsou struktury s poli pojmenovanými "0", "1", ...; takové jméno
// uživatel napsat nemůže, takže se s žádnou strukturou nepletou.
use ast;
use source;
use strconv;
use strings;
use typesys;

// Typ proměnné, kterou založil příkaz let.
fn declared_type(e: *expr) *typesys::_type = {
	return (e.value as binding).target._type;
};

fn tuple_field_name(i: size) (str | nomem) = strings::dup(strconv::u64tos(i))?;

// Typ "(T1, T2, ...)".
fn walk_tuple(
	ctx: *context,
	t: ast::tuple_type,
) (*typesys::_type | nomem) = {
	let fields: []typesys::field = [];
	for (let i = 0z; i < len(t.items); i += 1) {
		const item = t.items[i];
		const member = walk_type(ctx, item, false)?;
		if (is_opaque(member)) {
			report(ctx, item.pos, "n-tice nemůže obsahovat typ opaque")?;
		};
		append(fields, typesys::field {
			name = tuple_field_name(i)?,
			off = 0,
			_type = member,
		})?;
	};
	return typesys::lookup_struct(&ctx.store, fields);
};

// Pole typu t, je-li to n-tice.
fn tuple_fields(t: *typesys::_type) ([]typesys::field | void) = {
	match (typesys::dealias(t).repr) {
	case let st: typesys::struct_type =>
		if (len(st.fields) > 0 && st.fields[0].name == "0") {
			return st.fields;
		};
	case => void;
	};
	return;
};

// "(a, b)" s typem z kontextu.
fn check_tuple_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::tuple_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const fields = match (tuple_fields(expected)) {
	case let f: []typesys::field =>
		yield f;
	case void =>
		report(ctx, pos, "tady se n-tice nehodí")?;
		return;
	};
	if (len(fields) != len(l.items)) {
		report(ctx, pos, "počet hodnot neodpovídá n-tici")?;
		return;
	};
	let inits: []field_init = [];
	let failed = false;
	for (let i = 0z; i < len(l.items); i += 1) {
		if (!is_storable(fields[i]._type)) {
			report(ctx, l.items[i].pos,
				"hodnotu tohoto typu zatím v n-tici neumím")?;
			failed = true;
			continue;
		};
		match (check_expr(ctx, l.items[i], fields[i]._type)?) {
		case let x: *expr =>
			append(inits, field_init {
				off = fields[i].off,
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
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = struct_literal { fields = inits },
	})?;
};

// Typ n-tice bez nápovědy: z typů jednotlivých hodnot.
fn infer_tuple(
	ctx: *context,
	l: ast::tuple_literal,
) (*typesys::_type | void | nomem) = {
	let fields: []typesys::field = [];
	for (let i = 0z; i < len(l.items); i += 1) {
		const t = match (infer_initializer(ctx, l.items[i])?) {
		case let t: *typesys::_type =>
			yield t;
		case void =>
			free(fields);
			return;
		};
		append(fields, typesys::field {
			name = tuple_field_name(i)?,
			off = 0,
			_type = t,
		})?;
	};
	return typesys::lookup_struct(&ctx.store, fields)?;
};

let hidden_count = 0z;

// Pomocná proměnná pro rozbalení; "$" ve jménu uživatel nenapíše.
fn hidden_name() (str | nomem) = {
	hidden_count += 1;
	return strings::concat("$n-tice", strconv::u64tos(hidden_count))?;
};

fn member_of(
	pos: source::pos,
	hidden: str,
	i: size,
) (*ast::expr | nomem) = {
	const object = alloc(ast::expr {
		pos = pos,
		repr = ast::name { ident = alloc([hidden])? },
	})?;
	return alloc(ast::expr {
		pos = pos,
		repr = ast::member { object = object, name = tuple_field_name(i)? },
	})?;
};

// Složí výsledky do jednoho příkazu.
fn statements_of(
	ctx: *context,
	pos: source::pos,
	items: []*expr,
) (*expr | nomem) = {
	return alloc(expr {
		pos = pos,
		result = void_type(ctx)?,
		terminates = false,
		value = block { exprs = items, has_yield = false, id = 0 },
	})?;
};

// "let (a, b) = hodnota;" je "let $t = hodnota; let a = $t.0; let b = $t.1;".
fn check_unpack(
	ctx: *context,
	pos: source::pos,
	u: ast::unpack_binding,
) (*expr | void | nomem) = {
	const hidden = hidden_name()?;
	const whole = ast::expr {
		pos = pos,
		repr = ast::binding {
			name = hidden,
			is_const = true,
			_type = u._type,
			init = u.init,
		},
	};
	let checked: []*expr = [];
	match (check_binding(ctx, pos, whole.repr as ast::binding)?) {
	case let x: *expr =>
		append(checked, x)?;
	case void =>
		return;
	};
	const count = match (tuple_fields(declared_type(checked[0]))) {
	case let f: []typesys::field =>
		yield len(f);
	case void =>
		report(ctx, pos, "rozbalit lze jen n-tici")?;
		return;
	};
	if (count != len(u.names)) {
		report(ctx, pos, "počet jmen neodpovídá počtu hodnot n-tice")?;
		return;
	};
	for (let i = 0z; i < len(u.names); i += 1) {
		if (u.names[i] == "_") {
			continue;
		};
		const b = ast::binding {
			name = u.names[i],
			is_const = u.is_const,
			_type = null,
			init = member_of(pos, hidden, i)?,
		};
		match (check_binding(ctx, pos, b)?) {
		case let x: *expr =>
			append(checked, x)?;
		case void => void;
		};
	};
	return statements_of(ctx, pos, checked)?;
};
