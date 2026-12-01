// Zdrojové soubory, pozice a diagnostiky.
use fmt;
use fs;
use io;
use os;
use strings;

export type file = struct {
	path: str,
	data: []u8,
};

// Všechny načtené soubory. Hodnota pos.file je index do tohoto seznamu.
export type table = struct {
	files: []file,
};

export type file_id = uint;

export type pos = struct {
	file: file_id,
	line: uint, // od 1
	col: uint, // od 1
};

export type diag = struct {
	at: pos,
	msg: str, // statický, nebo vytvořený pro tuto zprávu
};

// Načte celý soubor a vrátí jeho index v tabulce.
export fn load(t: *table, path: str) (file_id | fs::error | io::error | nomem) = {
	const f = os::open(path)?;
	defer io::close(f)!;

	const data = io::drain(f)?;
	const name = strings::dup(path)?;
	append(t.files, file { path = name, data = data })?;
	return (len(t.files) - 1): file_id;
};

// Vypíše diagnostiku ve tvaru "cesta:řádek:sloupec: chyba: zpráva".
export fn print(out: io::handle, t: *table, d: diag) (void | io::error) = {
	fmt::fprintfln(out, "{}:{}:{}: chyba: {}",
		t.files[d.at.file].path, d.at.line, d.at.col, d.msg)?;
};

export fn finish(t: *table) void = {
	for (let f .. t.files) {
		free(f.path);
		free(f.data);
	};
	free(t.files);
};
