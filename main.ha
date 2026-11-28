use ast;
use check;
use emit::qbe;
use fmt;
use fs;
use io;
use ir;
use lex;
use lower;
use os;
use parse;
use source;

export fn main() void = {
	if (len(os::args) < 2) {
		fmt::fatalf("použití: {} soubor.ha ...", os::args[0]);
	};

	let files = source::table { ... };
	defer source::finish(&files);

	let subunits: []ast::subunit = [];
	defer free(subunits);

	for (let path .. os::args[1..]) {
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

	let ctx = check::context { ... };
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
