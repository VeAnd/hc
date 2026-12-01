// Načtení všech modulů, na které vedou "use", v pořadí jejich závislostí.
use ast;
use fmt;
use fs;
use io;
use lex;
use parse;
use source;
use strings;

// Modul, na který vede "use".
export type dependency = struct {
	ident: ast::ident,
	subunits: []ast::subunit,
};

export type loader = struct {
	files: *source::table,
	roots: []str, // adresáře pro vyhledávání
	tags: []str,
	// Modul stojí až za všemi moduly, na které sám odkazuje.
	deps: []dependency,
	loading: []str, // moduly, jejichž importy se právě načítají
};

export type error = !source::diag;

// Najde a rozparsuje moduly, na které vedou "use" daných souborů, a stejně
// i moduly, na které odkazují ony.
export fn load_imports(
	l: *loader,
	subunits: []ast::subunit,
) (void | error | nomem) = {
	for (let u .. subunits) {
		for (let imp .. u.imports) {
			load_module(l, imp)?;
		};
	};
};

fn load_module(l: *loader, imp: ast::import) (void | error | nomem) = {
	const name = strings::join("::", imp.ident...)?;
	for (let other .. l.loading) {
		if (other == name) {
			return failure(imp.pos, fmt::asprintf(
				"cyklická závislost modulů: {}", name)?);
		};
	};
	for (let dep .. l.deps) {
		const loaded = strings::join("::", dep.ident...)?;
		defer free(loaded);
		if (loaded == name) {
			return;
		};
	};

	const paths = match (find(l.roots, imp.ident, l.tags)) {
	case let p: []str =>
		yield p;
	case not_found =>
		return failure(imp.pos,
			fmt::asprintf("modul {} nenalezen", name)?);
	case let c: conflict =>
		return failure(imp.pos, fmt::asprintf(
			"v modulu {} nelze vybrat mezi {} a {}",
			name, c.first, c.second)?);
	case let err: fs::error =>
		return failure(imp.pos, fmt::asprintf("modul {}: {}",
			name, fs::strerror(err))?);
	case nomem =>
		return nomem;
	};

	let subunits: []ast::subunit = [];
	for (let path .. paths) {
		const id = match (source::load(l.files, path)) {
		case let id: source::file_id =>
			yield id;
		case let err: fs::error =>
			return failure(imp.pos, fmt::asprintf("{}: {}",
				path, fs::strerror(err))?);
		case let err: io::error =>
			return failure(imp.pos, fmt::asprintf("{}: {}",
				path, io::strerror(err))?);
		case nomem =>
			return nomem;
		};
		let p = match (parse::init(l.files.files[id].data, id)) {
		case let p: parse::parser =>
			yield p;
		case let err: lex::error =>
			return (err: source::diag): error;
		};
		match (parse::subunit(&p)) {
		case let u: ast::subunit =>
			append(subunits, u)?;
		case let err: lex::error =>
			return (err: source::diag): error;
		case nomem =>
			return nomem;
		};
	};

	append(l.loading, name)?;
	load_imports(l, subunits)?;
	delete(l.loading[len(l.loading) - 1]);
	append(l.deps, dependency {
		ident = imp.ident,
		subunits = subunits,
	})?;
};

fn failure(at: source::pos, msg: str) error =
	source::diag { at = at, msg = msg }: error;
