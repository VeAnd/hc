use ast;
use fmt;
use source;
use strings;
use typesys;

export type status = enum {
	PENDING,
	RESOLVING,
	DONE,
};

export type object = struct {
	name: str,
	symbol: str, // jméno ve výstupu, obvykle stejné jako name
	decl: *ast::decl,
	sub: *ast::subunit, // kvůli importům: platí jen pro daný soubor
	status: status,
	_type: *typesys::_type, // neplatný, dokud není vyhodnocený
	global_var: nullable *variable, // jen u globálních "let" a "const"
	constant: (u64 | string_constant | void), // hodnota "def"
	// "def" z čísla bez přípony a bez zapsaného typu: číslo se
	// přizpůsobí místu použití, _type je jen výchozí typ podle hodnoty
	flexible: bool,
	// u funkce hodnoty vynechaných argumentů podle parametrů, void: bez výchozí
	defaults: [](u64 | string_constant | void),
};

export type context = struct {
	objects: []*object, // TODO: hash mapa
	diags: []source::diag,
	store: typesys::store,
	funcs: []func, // typovaný strom
	globals: []global, // globální proměnné s počáteční hodnotou
	scope: []*variable, // viditelné lokální proměnné, vnitřní na konci
	loop: nullable *loop_state, // nejvnitřnější smyčka, v níž jsme
	yield_ids: size, // počítadlo pro číslování cílů "yield"
	in_defer: bool, // kontrolujeme odložený výraz
	yields: nullable *yield_state, // nejvnitřnější blok nebo případ
	ret: nullable *typesys::_type, // výsledek právě kontrolované funkce
	ns: ast::ident, // jméno překládaného modulu, u kořenového prázdné
	modules: []*module, // zkontrolované moduly, na které lze odkázat
	sub: nullable *ast::subunit, // soubor, jehož jména se právě hledají
	nomem_object: nullable *object, // vestavěný chybový typ nomem
	done_object: nullable *object, // vestavěný typ done
	static_call: bool, // právě se kontroluje "static append/insert/delete"
};

// Zkontroluje jeden modul, tj. všechny jeho subunits dohromady. Moduly, na
// které vedou jeho "use", musí být předem zkontrolované funkcí dependency.
export fn unit(ctx: *context, subunits: []ast::subunit) (void | nomem) = {
	declarations(ctx, subunits)?;
	// 3. průchod: těla funkcí, všechny signatury už jsou známé
	for (let obj .. ctx.objects) {
		match (obj.decl.decl) {
		case let f: ast::decl_func =>
			ctx.sub = obj.sub;
			check_func(ctx, obj, f)?;
		case => void;
		};
	};
};

// Vše kromě těl funkcí.
fn declarations(
	ctx: *context,
	subunits: []ast::subunit,
) (void | nomem) = {
	// 1. průchod: zaregistrovat jména, nic nevyhodnocovat
	for (let sub &.. subunits) {
		check_imports(ctx, sub)?;
		collect(ctx, sub)?;
	};
	// 2. průchod: signatury, typy a konstanty podle závislostí
	for (let obj .. ctx.objects) {
		resolve(ctx, obj)?;
	};
};

fn collect(ctx: *context, sub: *ast::subunit) (void | nomem) = {
	for (let d &.. sub.decls) {
		const id = decl_ident(d);
		const name = strings::join("::", id...)?;
		match (lookup(ctx.objects, name)) {
		case null =>
			// Alias vzniká hned, aby na něj šel udělat ukazatel
			// dřív, než známe jeho obsah.
			const t = if (d.decl is ast::decl_type)
				typesys::new_alias(&ctx.store, name)?
				else typesys::lookup_invalid(&ctx.store)?;
			const symbol = symbol_of(ctx, d, name)?;
			const obj = alloc(object {
				name = name,
				symbol = symbol,
				decl = d,
				sub = sub,
				status = status::PENDING,
				_type = t,
				global_var = null,
				constant = void,
				flexible = false,
				defaults = [],
			})?;
			append(ctx.objects, obj)?;
		case *object =>
			free(name);
			report(ctx, d.pos, "redeklarace identifikátoru")?;
		};
	};
};

// Jméno ve výstupu. "@symbol" ho určuje celé. Jinak části jména s "::" spojí
// tečka stejně jako v harec, "a::b" je tedy symbol "a.b". Jméno bez "::"
// dostane před sebe jméno překládaného modulu, "f" v modulu "m" je "m.f".
// Identifikátor tečku obsahovat nemůže.
//
// Přeložený kód sám volá memcmp() a memmove() z knihovny C. Vlastní
// definice stejného jména proto dostane jiný symbol, aby je nenahradila;
// číslo za tečkou se s jménem ze zdroje nesrazí. Deklarace bez těla nebo
// hodnoty dál označuje funkci z knihovny.
fn symbol_of(
	ctx: *context,
	d: *ast::decl,
	name: str,
) (str | nomem) = {
	if (d.symbol != "") {
		return d.symbol;
	};
	const id = decl_ident(d);
	if (len(id) > 1) {
		return strings::join(".", id...);
	};
	if (len(ctx.ns) > 0) {
		let parts: []str = [];
		defer free(parts);
		append(parts, ctx.ns...)?;
		append(parts, name)?;
		return strings::join(".", parts...);
	};
	if ((name != "memcmp" && name != "memmove") || !is_definition(d)) {
		return name;
	};
	if (d.exported) {
		report(ctx, d.pos,
			"toto jméno z knihovny C nelze exportovat, přeložený kód ho sám volá")?;
	};
	return fmt::asprintf("{}.0", name);
};

// Vzniká touto deklarací symbol ve výstupu?
fn is_definition(d: *ast::decl) bool = {
	match (d.decl) {
	case let f: ast::decl_func =>
		return f.body is *ast::expr;
	case let g: ast::decl_global =>
		return g.init is *ast::expr;
	case =>
		return false;
	};
};

fn decl_ident(d: *ast::decl) ast::ident = {
	return match (d.decl) {
	case let c: ast::decl_const =>
		yield c.ident;
	case let g: ast::decl_global =>
		yield g.ident;
	case let t: ast::decl_type =>
		yield t.ident;
	case let f: ast::decl_func =>
		yield f.ident;
	case let a: ast::decl_assert =>
		yield a.ident;
	};
};

fn lookup(objects: []*object, name: str) nullable *object = {
	for (let obj .. objects) {
		if (obj.name == name) {
			return obj;
		};
	};
	return null;
};

fn resolve(ctx: *context, obj: *object) (void | nomem) = {
	switch (obj.status) {
	case status::DONE =>
		return;
	case status::RESOLVING =>
		return report(ctx, obj.decl.pos, "cyklická závislost");
	case status::PENDING => void;
	};
	obj.status = status::RESOLVING;
	defer obj.status = status::DONE;
	// jména v deklaraci se hledají přes "use" jejího souboru
	const sub = ctx.sub;
	ctx.sub = obj.sub;
	defer ctx.sub = sub;

	match (obj.decl.decl) {
	case let c: ast::decl_const =>
		resolve_constant(ctx, obj, c)?;
	case let g: ast::decl_global =>
		resolve_global(ctx, obj, g)?;
	case let t: ast::decl_type =>
		const underlying = walk_type(ctx, t._type, false)?;
		typesys::complete_alias(obj._type, underlying);
		if (t.is_error) {
			typesys::mark_error(obj._type);
		};
		if (t.is_enum) {
			typesys::mark_enum(obj._type);
			if (!is_integer(underlying) && !is_rune(underlying)) {
				report(ctx, t._type.pos,
					"výčet má mít úložný typ celé číslo nebo rune")?;
			};
		};
	case let a: ast::decl_assert =>
		resolve_assert(ctx, a)?;
	case let f: ast::decl_func =>
		// jen signatura, tělo až ve 3. průchodu
		obj._type = walk_type(ctx, f.prototype, false)?;
		resolve_defaults(ctx, obj, f)?;
	};
	if (obj.decl.exported) {
		check_exported_decl(ctx, obj.decl)?;
	};
};

// Přeloží typ ze syntaktického stromu na typ v type store.
// indirect: jméno stojí přímo za ukazatelem, stačí tedy, že existuje
fn walk_type(
	ctx: *context,
	t: *ast::_type,
	indirect: bool,
) (*typesys::_type | nomem) = {
	return match (t.repr) {
	case let b: ast::builtin =>
		yield typesys::lookup_builtin(&ctx.store, b)?;
	case let p: ast::pointer =>
		const referent = walk_type(ctx, p.referent,
			p.referent.repr is ast::name)?;
		yield if (p.maybe_null) typesys::lookup_nullable_pointer(
			&ctx.store, referent)? else typesys::lookup_pointer(
			&ctx.store, referent)?;
	case let n: ast::name =>
		yield use_name(ctx, n.ident, t.pos, true, indirect)?;
	case let st: ast::struct_type =>
		yield walk_struct(ctx, st)?;
	case let tu: ast::tuple_type =>
		yield walk_tuple(ctx, tu)?;
	case let un: ast::union_type =>
		yield walk_union(ctx, t.pos, un)?;
	case let r: ast::resolved =>
		yield r.value: *typesys::_type;
	case let a: ast::array_type =>
		yield walk_array(ctx, a)?;
	case let s: ast::slice_type =>
		// prvek za jménem stačí znát jen podle jména, jako u ukazatele
		const elem = walk_type(ctx, s.elem,
			s.elem.repr is ast::name)?;
		yield typesys::lookup_slice(&ctx.store, elem)?;
	case let ft: ast::func_type =>
		yield walk_func(ctx, ft)?;
	};
};

fn walk_func(
	ctx: *context,
	ft: ast::func_type,
) (*typesys::_type | nomem) = {
	let params: []*typesys::_type = [];
	for (let i = 0z; i < len(ft.params); i += 1) {
		const p = &ft.params[i];
		for (let j = 0z; j < i; j += 1) {
			if (ft.params[j].name == p.name) {
				report(ctx, p.pos, "duplicitní jméno parametru")?;
			};
		};
		let t = walk_type(ctx, p._type, false)?;
		// "a: T..." se uvnitř funkce chová jako "a: []T"
		if (ft.variadism == ast::variadism::HARE
				&& i == len(ft.params) - 1) {
			t = typesys::lookup_slice(&ctx.store, t)?;
		};
		append(params, t)?;
	};
	const result = walk_type(ctx, ft.result, false)?;
	return typesys::lookup_func(&ctx.store, params, result, ft.variadism);
};

fn is_invalid(t: *typesys::_type) bool =
	typesys::dealias(t).repr is typesys::invalid;

fn walk_struct(
	ctx: *context,
	st: ast::struct_type,
) (*typesys::_type | nomem) = {
	let fields: []typesys::field = [];
	for (let i = 0z; i < len(st.fields); i += 1) {
		const f = &st.fields[i];
		for (let j = 0z; j < i; j += 1) {
			if (f.name != "" && st.fields[j].name == f.name) {
				report(ctx, f.pos, "duplicitní jméno pole")?;
			};
		};
		const member = walk_type(ctx, f._type, false)?;
		if (is_opaque(member)) {
			report(ctx, f.pos, "pole nemůže mít typ opaque")?;
		};
		if (f.name == "" && !is_invalid(member)
				&& !(typesys::dealias(member).repr is typesys::struct_type)) {
			report(ctx, f.pos,
				"člen bez jména musí být struktura nebo union")?;
		};
		append(fields, typesys::field {
			name = f.name,
			off = 0,
			_type = member,
		})?;
	};
	return typesys::lookup_aggregate(&ctx.store, fields, st.packed,
		st.overlay);
};

fn walk_expr(ctx: *context, e: *ast::expr) (void | nomem) = {
	match (e.repr) {
	case u64 => void;
	case bool => void;
	case ast::typed_literal => void;
	case ast::float_literal => void;
	case ast::rune_literal => void;
	case ast::void_literal => void;
	case ast::undefined_literal => void;
	case ast::string_literal => void;
	case let n: ast::name =>
		use_name(ctx, n.ident, e.pos, false, false)?;
	case let b: ast::binary =>
		walk_expr(ctx, b.left)?;
		walk_expr(ctx, b.right)?;
	case let u: ast::unary =>
		if (u.op == ast::unop::ADDR || u.op == ast::unop::DEREF) {
			report(ctx, e.pos, "v inicializátoru to zatím neumím")?;
		} else {
			walk_expr(ctx, u.operand)?;
		};
	case let c: ast::cast =>
		walk_expr(ctx, c.operand)?;
		walk_type(ctx, c._type, false)?;
	case let s: ast::size_expr =>
		walk_type(ctx, s._type, false)?;
	case ast::null_literal => void;
	case let l: ast::struct_literal =>
		walk_type(ctx, l._type, false)?;
		for (let f .. l.fields) {
			walk_expr(ctx, f.value)?;
		};
	case let a: ast::array_literal =>
		for (let item .. a.items) {
			walk_expr(ctx, item)?;
		};
	case =>
		report(ctx, e.pos, "v inicializátoru to zatím neumím")?;
	};
};

fn use_name(
	ctx: *context,
	id: ast::ident,
	at: source::pos,
	want_type: bool,
	indirect: bool,
) (*typesys::_type | nomem) = {
	match (find_object(ctx, id)?) {
	case let obj: *object =>
		const is_type = obj.decl.decl is ast::decl_type;
		if (is_type != want_type) {
			const msg: str = if (want_type) "jméno neoznačuje typ"
				else "jméno neoznačuje hodnotu";
			report(ctx, at, msg)?;
		} else if (indirect) {
			return obj._type;
		} else {
			resolve(ctx, obj)?;
			// při cyklu zůstane objekt ve stavu RESOLVING
			if (obj.status == status::DONE) {
				return obj._type;
			};
		};
	case null =>
		report(ctx, at, "neznámý identifikátor")?;
	};
	return typesys::lookup_invalid(&ctx.store);
};

fn report(ctx: *context, at: source::pos, msg: str) (void | nomem) = {
	append(ctx.diags, source::diag { at = at, msg = msg })?;
};

// Výchozí hodnoty parametrů se vyhodnotí hned při deklaraci funkce, ve
// jménech jejího souboru a modulu, a uloží se jako konstanty.
fn resolve_defaults(
	ctx: *context,
	obj: *object,
	f: ast::decl_func,
) (void | nomem) = {
	const proto = match (f.prototype.repr) {
	case let ft: ast::func_type =>
		yield ft;
	case =>
		return;
	};
	const signature = match (obj._type.repr) {
	case let ft: typesys::func_type =>
		yield ft;
	case =>
		return;
	};
	let seen = false;
	for (let i = 0z; i < len(proto.params); i += 1) {
		const p = &proto.params[i];
		match (p.default) {
		case let d: *ast::expr =>
			seen = true;
			if (proto.variadism == ast::variadism::HARE
					&& i == len(proto.params) - 1) {
				report(ctx, p.pos,
					"parametr 'T...' nemůže mít výchozí hodnotu")?;
				append(obj.defaults, void)?;
				continue;
			};
			const before = len(ctx.diags);
			walk_expr(ctx, d)?;
			if (len(ctx.diags) != before) {
				append(obj.defaults, void)?;
				continue;
			};
			append(obj.defaults,
				constant_init(ctx, d, signature.params[i])?)?;
		case null =>
			if (seen && !(proto.variadism == ast::variadism::HARE
					&& i == len(proto.params) - 1)) {
				report(ctx, p.pos,
					"za parametrem s výchozí hodnotou musí všechny mít výchozí hodnotu")?;
			};
			append(obj.defaults, void)?;
		};
	};
};
