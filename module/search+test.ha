use ast;
use fmt;
use fs;
use io;
use os;
use parse;
use source;
use strings;
use temp;

// Vytvoří soubor i s adresáři nad ním.
fn put(root: str, path: str, content: str) void = {
	const full = fmt::asprintf("{}/{}", root, path)!;
	defer free(full);
	const slash = strings::rindex(full, "/") as size;
	os::mkdirs(strings::sub(full, 0, slash), 0o755)!;
	const f = os::create(full, 0o644, fs::flag::WRONLY)!;
	defer io::close(f)!;
	io::writeall(f, strings::toutf8(content))!;
};

fn tree() str = strings::dup(temp::dir())!;

// Cesty bez společného začátku.
fn relative(root: str, paths: []str) str = {
	let names: []str = [];
	for (let p .. paths) {
		append(names, strings::trimprefix(p, root))!;
	};
	return strings::join(" ", names...)!;
};

fn found(roots: []str, name: []str) []str =
	find(roots, name, ["x86_64", "linux"]) as []str;

@test fn tagged_files() void = {
	const root = tree();
	defer os::rmdirall(root)!;
	const files: [_]str = [
		"m/a.ha", "m/b.ha", "m/b+linux.ha", "m/c+freebsd.ha",
		"m/+linux/d.ha", "m/-linux/e.ha", "m/sub/f.ha", "m/notes.txt",
		"m/+x86_64/g+freebsd.ha", "m/h-freebsd.ha",
	];
	for (let f .. files) {
		put(root, f, "");
	};
	assert(relative(root, found([root], ["m"]))
		== "/m/+linux/d.ha /m/a.ha /m/b+linux.ha /m/h-freebsd.ha");
	assert(relative(root, found([root], ["m", "sub"])) == "/m/sub/f.ha");
};

@test fn same_priority() void = {
	const root = tree();
	defer os::rmdirall(root)!;
	put(root, "m/x+linux.ha", "");
	put(root, "m/+linux/x.ha", "");
	assert(find([root], ["m"], ["linux"]) is conflict);
};

@test fn missing_and_readme() void = {
	const root = tree();
	defer os::rmdirall(root)!;
	put(root, "empty/notes.txt", "");
	put(root, "documented/README", "");
	assert(find([root], ["missing"], []) is not_found);
	assert(find([root], ["empty"], []) is not_found);
	assert(len(found([root], ["documented"])) == 0);
};

@test fn search_order() void = {
	const first = tree();
	defer os::rmdirall(first)!;
	const second = tree();
	defer os::rmdirall(second)!;
	put(first, "m/first.ha", "");
	put(first, "n/notes.txt", "");
	put(second, "m/second.ha", "");
	put(second, "n/second.ha", "");
	const roots: []str = [first, second];
	assert(relative(first, found(roots, ["m"])) == "/m/first.ha");
	// adresář bez zdrojů není modul, hledá se dál
	assert(relative(second, found(roots, ["n"])) == "/n/second.ha");
};

// Načte moduly, na které odkazuje program, a vrátí jejich jména v pořadí
// zpracování, nebo hlášení chyby.
fn loaded(root: str, program: str) str = {
	let p = parse::init(strings::toutf8(program), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let files = source::table { ... };
	let l = loader {
		files = &files,
		roots = alloc([root])!,
		tags = [],
		deps = [],
		loading = [],
	};
	match (load_imports(&l, subs)) {
	case void => void;
	case let err: error =>
		return (err: source::diag).msg;
	case nomem =>
		abort("nomem");
	};
	let names: []str = [];
	for (let dep .. l.deps) {
		append(names, strings::join("::", dep.ident...)!)!;
	};
	return strings::join(" ", names...)!;
};

@test fn dependency_order() void = {
	const root = tree();
	defer os::rmdirall(root)!;
	put(root, "a/a.ha", "use b; use c::d;");
	put(root, "b/b.ha", "use c::d;");
	put(root, "c/d/d.ha", "");
	assert(loaded(root, "use a; use b;") == "c::d b a");
};

@test fn dependency_errors() void = {
	const root = tree();
	defer os::rmdirall(root)!;
	put(root, "a/a.ha", "use b;");
	put(root, "b/b.ha", "use a;");
	put(root, "broken/broken.ha", "fn");
	assert(loaded(root, "use a;") == "cyklická závislost modulů: a");
	assert(loaded(root, "use x::y;") == "modul x::y nenalezen");
	assert(loaded(root, "use broken;") != "broken");
};
