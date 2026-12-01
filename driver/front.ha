// Řízení překladu: společná část obou režimů, tj. načtení souborů a modulů,
// a režim, který vypíše QBE IL jednoho modulu.
use ast;
use check;
use emit::qbe;
use fmt;
use fs;
use io;
use ir;
use lex;
use lower;
use module;
use os;
use parse;
use source;
use strings;

// Překlad neuspěl, hlášení už je vypsané.
export type failed = !void;

// Přeloží soubory jednoho modulu a QBE IL vypíše na standardní výstup. Z
// modulů, na které vedou "use", se kontrolují jen deklarace.
export fn emit_il(ns: ast::ident, paths: []str) (void | failed) = {
	let files = source::table { ... };
	defer source::finish(&files);

	const subunits = parse_files(&files, paths)?;
	const deps = load_deps(&files, ns, subunits)?;

	let ctx = check::context { ... };
	for (let dep .. deps) {
		check::dependency(&ctx, dep.ident, dep.subunits)!;
	};
	ctx.ns = ns;
	check::unit(&ctx, subunits)!;
	report(&files, ctx.diags)?;

	const program = lower_module(&ctx)?;
	qbe::emit(os::stdout, &program)!;
};

fn parse_files(
	files: *source::table,
	paths: []str,
) ([]ast::subunit | failed) = {
	let subunits: []ast::subunit = [];
	for (let path .. paths) {
		const id = match (source::load(files, path)) {
		case let id: source::file_id =>
			yield id;
		case let err: fs::error =>
			return fail("{}: {}", path, fs::strerror(err));
		case let err: io::error =>
			return fail("{}: {}", path, io::strerror(err));
		case nomem =>
			return fail("nedostatek paměti");
		};
		match (parse_file(files.files[id].data, id)) {
		case let u: ast::subunit =>
			append(subunits, u)!;
		case let err: lex::error =>
			source::print(os::stderr, files, err: source::diag)!;
			return failed;
		case nomem =>
			return fail("nedostatek paměti");
		};
	};
	return subunits;
};

fn parse_file(
	data: []u8,
	id: source::file_id,
) (ast::subunit | lex::error | nomem) = {
	let p = parse::init(data, id)?;
	return parse::subunit(&p);
};

// Moduly, na které překládaný modul "ns" odkazuje přímo i nepřímo, v pořadí
// jejich závislostí.
fn load_deps(
	files: *source::table,
	ns: ast::ident,
	subunits: []ast::subunit,
) ([]module::dependency | failed) = {
	let loader = module::loader {
		files = files,
		roots = module::search_path()!,
		tags = module::default_tags()!,
		deps = [],
		// překládaný modul se nesmí objevit mezi svými závislostmi
		loading = if (len(ns) > 0)
			alloc([strings::join("::", ns...)!])!
			else [],
	};
	match (module::load_imports(&loader, subunits)) {
	case void =>
		return loader.deps;
	case let err: module::error =>
		source::print(os::stderr, files, err: source::diag)!;
		return failed;
	case nomem =>
		return fail("nedostatek paměti");
	};
};

// Vypíše hlášení; pokud nějaká jsou, překlad neuspěl.
fn report(files: *source::table, diags: []source::diag) (void | failed) = {
	for (let d .. diags) {
		source::print(os::stderr, files, d)!;
	};
	if (len(diags) > 0) {
		return failed;
	};
};

// Přeloží typovaný strom právě zkontrolovaného modulu do IL.
fn lower_module(ctx: *check::context) (ir::program | failed) = {
	match (lower::program(ctx.funcs, ctx.globals...)) {
	case let p: ir::program =>
		return p;
	case let err: lower::error =>
		return fail("chyba: {}", err: str);
	case nomem =>
		return fail("nedostatek paměti");
	};
};

fn fail(format: str, args: fmt::field...) failed = {
	fmt::errorfln(format, args...)!;
	return failed;
};
