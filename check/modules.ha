// Moduly: kontrola těch, na které vede "use", hledání jmen v nich a pravidla
// pro export.
use ast;
use source;
use strings;

export type module = struct {
	ident: ast::ident,
	objects: []*object,
};

// Zkontroluje deklarace modulu, na který vede "use". Těla funkcí se
// nekontrolují a data se negenerují, to udělá až překlad toho modulu.
// Volá se před unit, a to v pořadí závislostí.
export fn dependency(
	ctx: *context,
	ident: ast::ident,
	subunits: []ast::subunit,
) (void | nomem) = {
	ctx.ns = ident;
	declarations(ctx, subunits)?;
	publish(ctx)?;
};

// Zařadí právě zkontrolovaný modul mezi ty, na které lze odkázat, a připraví
// kontext na další. Typovaný strom a globální proměnné se zahodí, takže si je
// volající musí vyzvednout předtím.
export fn publish(ctx: *context) (void | nomem) = {
	append(ctx.modules, alloc(module {
		ident = ctx.ns,
		objects = ctx.objects,
	})?)?;
	ctx.objects = [];
	ctx.funcs = [];
	ctx.globals = [];
	ctx.ns = [];
};

fn find_module(ctx: *context, id: ast::ident) nullable *module = {
	for (let m .. ctx.modules) {
		if (len(m.ident) == len(id) && has_prefix(id, m.ident)) {
			return m;
		};
	};
	return null;
};

// Ohlásí "use" neznámého modulu a jména, která modul neexportuje.
fn check_imports(ctx: *context, sub: *ast::subunit) (void | nomem) = {
	for (let imp .. sub.imports) {
		const m = match (find_module(ctx, imp.ident)) {
		case let m: *module =>
			yield m;
		case null =>
			report(ctx, imp.pos, "neznámý modul")?;
			continue;
		};
		const members = match (imp.bindings) {
		case let members: ast::import_members =>
			yield members;
		case =>
			continue;
		};
		for (let name .. members) {
			if (exported_object(m, name) == null) {
				report(ctx, imp.pos,
					"modul některé z uvedených jmen neexportuje")?;
				break;
			};
		};
	};
};

fn exported_object(m: *module, name: str) nullable *object = {
	match (lookup(m.objects, name)) {
	case let obj: *object =>
		if (obj.decl.exported) {
			return obj;
		};
	case null => void;
	};
	return null;
};

// Deklarace daného jména: nejdřív v překládaném modulu, potom přes "use"
// aktuálního souboru. Stejně jako v harec má pozdější "use" přednost.
fn find_object(
	ctx: *context,
	id: ast::ident,
) (nullable *object | nomem) = {
	const name = strings::join("::", id...)?;
	defer free(name);
	match (lookup(ctx.objects, name)) {
	case let obj: *object =>
		return obj;
	case null => void;
	};
	const sub = match (ctx.sub) {
	case let sub: *ast::subunit =>
		yield sub;
	case null =>
		return null;
	};
	for (let i = len(sub.imports); i > 0; i -= 1) {
		const imp = &sub.imports[i - 1];
		const wanted = match (imported_name(imp, id)?) {
		case let s: str =>
			yield s;
		case void =>
			continue;
		};
		match (find_module(ctx, imp.ident)) {
		case let m: *module =>
			match (exported_object(m, wanted)) {
			case let obj: *object =>
				return obj;
			case null => void;
			};
		case null => void;
		};
	};
	if (len(id) == 1 && id[0] == "nomem") {
		return builtin_nomem(ctx)?;
	};
	if (len(id) == 1 && id[0] == "done") {
		return builtin_done(ctx)?;
	};
	return null;
};

// Pokud lze jménem "id" přes dané "use" něco označit, vrátí jméno, které
// se má v modulu hledat. Jméno v modulu může mít víc částí, např. hodnota
// výčtu "typ::HODNOTA".
fn imported_name(imp: *ast::import, id: ast::ident) (str | void | nomem) = {
	match (imp.bindings) {
	case void =>
		// "use a::b;" zpřístupní "b::x" i "a::b::x"
		if (len(id) >= 2 && id[0] == imp.ident[len(imp.ident) - 1]) {
			return strings::join("::", id[1..]...)?;
		};
		if (len(id) > len(imp.ident) && has_prefix(id, imp.ident)) {
			return strings::join("::", id[len(imp.ident)..]...)?;
		};
	case let alias: ast::import_alias =>
		if (len(id) >= 2 && id[0] == alias) {
			return strings::join("::", id[1..]...)?;
		};
	case let members: ast::import_members =>
		// k vloženému výčtu patří i jeho hodnoty
		for (let m .. members) {
			if (m == id[0]) {
				return strings::join("::", id...)?;
			};
		};
	case ast::import_wildcard =>
		return strings::join("::", id...)?;
	};
};

// Začíná jméno "id" všemi částmi "prefix"?
fn has_prefix(id: ast::ident, prefix: ast::ident) bool = {
	if (len(id) < len(prefix)) {
		return false;
	};
	for (let i = 0z; i < len(prefix); i += 1) {
		if (id[i] != prefix[i]) {
			return false;
		};
	};
	return true;
};

// Exportovaná deklarace smí ve svém typu používat jen exportované typy.
fn check_exported_decl(ctx: *context, d: *ast::decl) (void | nomem) = {
	match (d.decl) {
	case let c: ast::decl_const =>
		match (c._type) {
		case let t: *ast::_type =>
			check_exported_type(ctx, t)?;
		case null => void;
		};
	case let g: ast::decl_global =>
		match (g._type) {
		case let t: *ast::_type =>
			check_exported_type(ctx, t)?;
		case null => void;
		};
	case let t: ast::decl_type =>
		check_exported_type(ctx, t._type)?;
	case let f: ast::decl_func =>
		check_exported_type(ctx, f.prototype)?;
	case ast::decl_assert => void;
	};
};

fn check_exported_type(ctx: *context, t: *ast::_type) (void | nomem) = {
	match (t.repr) {
	case ast::builtin => void;
	case let n: ast::name =>
		// neznámé jméno už ohlásil walk_type
		match (find_object(ctx, n.ident)?) {
		case let obj: *object =>
			if (obj.decl.decl is ast::decl_type && !obj.decl.exported) {
				report(ctx, t.pos,
					"exportovaná deklarace nemůže používat neexportovaný typ")?;
			};
		case null => void;
		};
	case let p: ast::pointer =>
		check_exported_type(ctx, p.referent)?;
	case let st: ast::struct_type =>
		for (let f .. st.fields) {
			check_exported_type(ctx, f._type)?;
		};
	case let ft: ast::func_type =>
		for (let p .. ft.params) {
			check_exported_type(ctx, p._type)?;
		};
		check_exported_type(ctx, ft.result)?;
	case let a: ast::array_type =>
		check_exported_type(ctx, a.elem)?;
	case let s: ast::slice_type =>
		check_exported_type(ctx, s.elem)?;
	case let tu: ast::tuple_type =>
		for (let item .. tu.items) {
			check_exported_type(ctx, item)?;
		};
	case let un: ast::union_type =>
		for (let m .. un.members) {
			check_exported_type(ctx, m)?;
		};
	case ast::resolved => void;
	};
};
