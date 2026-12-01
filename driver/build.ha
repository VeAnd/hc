// "hc build": přeloží všechny moduly programu, každý zvlášť, a pomocí qbe
// a cc z nich sestaví spustitelný soubor.
use ast;
use check;
use emit::qbe;
use fmt;
use fs;
use io;
use module;
use os;
use os::exec;
use path;
use source;
use strings;
use temp;

export type build_options = struct {
	output: str, // prázdný: jméno se odvodí ze vstupu
	inputs: []str, // adresář modulu, nebo zdrojové soubory
	extra: []str, // další soubory a volby pro cc, např. "x.c" nebo "-lm"
	qbe: str,
	cc: str,
};

export fn build(opts: *build_options) (void | failed) = {
	const sources = root_sources(opts.inputs)?;
	const output = if (opts.output != "") opts.output
		else output_name(opts.inputs)?;

	const dir = strings::dup(temp::dir())!;
	defer free(dir);
	defer os::rmdirall(dir): void;

	let asm = compile_all(opts.qbe, dir, sources)?;
	defer free(asm);

	let args: []str = alloc(["-o", output])!;
	defer free(args);
	append(args, asm...)!;
	append(args, opts.extra...)!;
	run(opts.cc, args)?;
};

// Soubory kořenového modulu: buď zadané přímo, nebo všechny z adresáře.
// Bez vstupu jde o aktuální adresář.
fn root_sources(inputs: []str) ([]str | failed) = {
	const dir = if (len(inputs) == 0) "."
		else if (len(inputs) == 1 && is_dir(inputs[0])) inputs[0]
		else {
			for (let input .. inputs) {
				if (is_dir(input)) {
					return fail(
						"adresář {} musí být jediným vstupem",
						input);
				};
			};
			return inputs;
		};
	const tags = module::default_tags()!;
	match (module::sources(dir, tags)) {
	case let paths: []str =>
		if (len(paths) == 0) {
			return fail("{}: žádné zdrojové soubory", dir);
		};
		return paths;
	case module::not_found =>
		return fail("{}: žádné zdrojové soubory", dir);
	case let c: module::conflict =>
		return fail("nelze vybrat mezi {} a {}", c.first, c.second);
	case let err: fs::error =>
		return fail("{}: {}", dir, fs::strerror(err));
	case nomem =>
		return fail("nedostatek paměti");
	};
};

fn is_dir(path: str) bool = {
	match (os::stat(path)) {
	case let st: fs::filestat =>
		return fs::isdir(st.mode) || fs::islink(st.mode);
	case fs::error =>
		return false;
	};
};

// Jméno výstupu jako u "hare build": jméno adresáře, nebo prvního souboru
// bez přípony. Vznikne v aktuálním adresáři.
fn output_name(inputs: []str) (str | failed) = {
	const input = if (len(inputs) == 0) "." else inputs[0];
	if (is_dir(input)) {
		match (os::realpath(input)) {
		case let full: str =>
			return strings::dup(path::basename(full))!;
		case let err: fs::error =>
			return fail("{}: {}", input, fs::strerror(err));
		};
	};
	const name = path::basename(input);
	match (strings::rindex(name, ".")) {
	case let dot: size =>
		if (dot > 0) {
			return strings::dup(strings::sub(name, 0, dot))!;
		};
	case void => void;
	};
	return fail("jméno výstupu pro {} zadejte volbou -o", input);
};

// Zkontroluje celý graf modulů, každý modul přeloží do adresáře "dir" a
// vrátí soubory v assembleru. Kořenový modul je první.
fn compile_all(qbe_path: str, dir: str, paths: []str) ([]str | failed) = {
	let files = source::table { ... };
	defer source::finish(&files);

	const root = parse_files(&files, paths)?;
	const deps = load_deps(&files, [], root)?;

	let ctx = check::context { ... };
	let ils: []str = [];
	defer free(ils);
	// závislosti jsou před moduly, které na ně odkazují, kořen je poslední
	for (let i = 0z; i <= len(deps); i += 1) {
		let subunits = root;
		if (i < len(deps)) {
			ctx.ns = deps[i].ident;
			subunits = deps[i].subunits;
		};
		check::unit(&ctx, subunits)!;
		// po první chybě se dál jen kontroluje, aby byla vidět všechna
		// hlášení
		if (len(ctx.diags) == 0) {
			const name = if (i < len(deps))
				strings::join(".", deps[i].ident...)!
				else strings::dup("")!;
			defer free(name);
			const il = fmt::asprintf("{}/{}-{}", dir, i, name)!;
			write_il(&ctx, il)?;
			insert(ils[0], il)!;
		};
		check::publish(&ctx)!;
	};
	report(&files, ctx.diags)?;

	let asm: []str = [];
	for (let il .. ils) {
		const ssa = fmt::asprintf("{}.ssa", il)!;
		defer free(ssa);
		const out = fmt::asprintf("{}.s", il)!;
		run(qbe_path, ["-o", out, ssa])?;
		append(asm, out)!;
	};
	return asm;
};

fn write_il(ctx: *check::context, name: str) (void | failed) = {
	const program = lower_module(ctx)?;
	const path = fmt::asprintf("{}.ssa", name)!;
	defer free(path);
	const file = match (os::create(path, 0o644, fs::flag::WRONLY)) {
	case let f: io::file =>
		yield f;
	case let err: fs::error =>
		return fail("{}: {}", path, fs::strerror(err));
	};
	defer io::close(file)!;
	match (qbe::emit(file, &program)) {
	case void => void;
	case let err: io::error =>
		return fail("{}: {}", path, io::strerror(err));
	case nomem =>
		return fail("nedostatek paměti");
	};
};

// Spustí nástroj a počká na něj. Své chyby vypisuje nástroj sám.
fn run(name: str, args: []str) (void | failed) = {
	let cmd = match (exec::cmd(name, args...)) {
	case let c: exec::command =>
		yield c;
	case let err: exec::error =>
		return fail("{}: {}", name, exec::strerror(err));
	case nomem =>
		return fail("nedostatek paměti");
	};
	let proc = match (exec::start(&cmd)) {
	case let p: exec::process =>
		yield p;
	case let err: exec::error =>
		return fail("{}: {}", name, exec::strerror(err));
	};
	let status = match (exec::wait(&proc)) {
	case let s: exec::status =>
		yield s;
	case let err: exec::error =>
		return fail("{}: {}", name, exec::strerror(err));
	};
	match (exec::check(&status)) {
	case void => void;
	case let s: !exec::exit_status =>
		return fail("{} selhal: {}", name, exec::exitstr(s));
	};
};
