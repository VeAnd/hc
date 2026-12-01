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

export fn main() void = {
	let args = os::args[1..];
	// "-N modul" udává jméno překládaného modulu, bez něj jde o kořenový
	let ns: ast::ident = [];
	if (len(args) >= 2 && args[0] == "-N") {
		ns = match (parse::module_name(args[1])) {
		case let id: ast::ident =>
			yield id;
		case lex::error =>
			fmt::fatalf("neplatné jméno modulu: {}", args[1]);
		case nomem =>
			fmt::fatal("nedostatek paměti");
		};
		args = args[2..];
	};
	if (len(args) == 0) {
		fmt::fatalf("použití: {} [-N modul] soubor.ha ...", os::args[0]);
	};

	let files = source::table { ... };
	defer source::finish(&files);

	let subunits: []ast::subunit = [];
	defer free(subunits);

	for (let path .. args) {
		const id = match (source::load(&files, path)) {
		case let id: source::file_id =>
			yield id;
		case let err: fs::error =>
			fmt::fatalf("{}: {}", path, fs::strerror(err));
		case let err: io::error =>
			fmt::fatalf("{}: {}", path, io::strerror(err));
		case nomem =>
			fmt::fatal("nedostatek paměti");
		};
		match (parse_file(files.files[id].data, id)) {
		case let u: ast::subunit =>
			append(subunits, u)!;
		case let err: lex::error =>
			source::print(os::stderr, &files, err: source::diag)!;
			os::exit(1);
		case nomem =>
			fmt::fatal("nedostatek paměti");
		};
	};

	let loader = module::loader {
		files = &files,
		roots = module::search_path()!,
		tags = module::default_tags()!,
		deps = [],
		// překládaný modul se nesmí objevit mezi svými závislostmi
		loading = if (len(ns) > 0)
			alloc([strings::join("::", ns...)!])!
			else [],
	};
	match (module::load_imports(&loader, subunits)) {
	case void => void;
	case let err: module::error =>
		source::print(os::stderr, &files, err: source::diag)!;
		os::exit(1);
	case nomem =>
		fmt::fatal("nedostatek paměti");
	};

	let ctx = check::context { ... };
	for (let dep .. loader.deps) {
		check::dependency(&ctx, dep.ident, dep.subunits)!;
	};
	ctx.ns = ns;
	check::unit(&ctx, subunits)!;

	for (let d .. ctx.diags) {
		source::print(os::stderr, &files, d)!;
	};
	if (len(ctx.diags) > 0) {
		os::exit(1);
	};

	// Na standardní výstup jde jen QBE IL.
	match (lower::program(ctx.funcs, ctx.globals...)) {
	case let p: ir::program =>
		qbe::emit(os::stdout, &p)!;
	case let err: lower::error =>
		fmt::fatalf("chyba: {}", err: str);
	case nomem =>
		fmt::fatal("nedostatek paměti");
	};
};

fn parse_file(
	data: []u8,
	id: source::file_id,
) (ast::subunit | lex::error | nomem) = {
	let p = parse::init(data, id)?;
	return parse::subunit(&p);
};
