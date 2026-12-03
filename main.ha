use ast;
use driver;
use fmt;
use lex;
use os;
use parse;
use strings;

export fn main() void = {
	const args = os::args[1..];
	const result = if (len(args) > 0 && args[0] == "build")
		driver::build(&build_args(args[1..]))
		else emit_args(args);
	if (result is driver::failed) {
		os::exit(1);
	};
};

fn usage() never = {
	fmt::fatalf(
	"použití: {0} [-N modul] soubor.ha ...\n"
	"         {0} build [-o výstup] [adresář | soubory] [soubory.c ...] [-l...]",
	os::args[0]);
};

// "[-N modul] soubor.ha ..." vypíše QBE IL. Volba "-N" udává jméno
// překládaného modulu, bez ní jde o kořenový.
fn emit_args(args: []str) (void | driver::failed) = {
	let args = args;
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
		usage();
	};
	return driver::emit_il(ns, args);
};

// Argumenty za "build". Soubory v C, assembleru, objekty, knihovny a volby
// "-l" a "-L" dostane cc, ostatní jsou vstupem překladače.
fn build_args(args: []str) driver::build_options = {
	let opts = driver::build_options {
		output = "",
		inputs = [],
		extra = [],
		qbe = os::tryenv("QBE", "qbe"),
		cc = os::tryenv("CC", "cc"),
	};
	for (let i = 0z; i < len(args); i += 1) {
		const arg = args[i];
		if (arg == "-o") {
			if (i + 1 == len(args)) {
				usage();
			};
			i += 1;
			opts.output = args[i];
		} else if (strings::hasprefix(arg, "-l")
				|| strings::hasprefix(arg, "-L")) {
			append(opts.extra, arg)!;
		} else if (strings::hasprefix(arg, "-")) {
			usage();
		} else if (strings::hassuffix(arg, ".c")
				|| strings::hassuffix(arg, ".s")
				|| strings::hassuffix(arg, ".o")
				|| strings::hassuffix(arg, ".a")) {
			append(opts.extra, arg)!;
		} else {
			append(opts.inputs, arg)!;
		};
	};
	return opts;
};
