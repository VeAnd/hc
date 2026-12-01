// Vyhledávání modulů a jejich zdrojových souborů podle stejných pravidel
// jako hare::module z knihovny Hare. Zatím jen soubory ".ha".
use ascii;
use ast;
use fmt;
use fs;
use os;
use sort;
use sort::cmp;
use strings;

// Modul daného jména není v žádném z prohledávaných adresářů.
export type not_found = !void;

// Dva soubory stejného jména se stejným počtem značek, takže nelze vybrat.
export type conflict = !struct {
	first: str,
	second: str,
};

// Soubor, který zatím vyhrává mezi soubory stejného jména.
type candidate = struct {
	base: str, // jméno souboru bez značek a přípony
	ntags: size, // počet značek včetně značek adresářů nad ním
	path: str,
	other: (str | void), // jiný soubor se stejným počtem značek
};

// Adresáře, ve kterých se moduly hledají: aktuální a potom ty z HAREPATH.
export fn search_path() ([]str | nomem) = {
	let roots: []str = [];
	append(roots, ".")?;
	const parts = strings::split(os::tryenv("HAREPATH", ""), ":")?;
	defer free(parts);
	for (let part .. parts) {
		if (part != "") {
			append(roots, part)?;
		};
	};
	return roots;
};

// Značky počítače, na kterém překladač běží, např. x86_64 a linux.
export fn default_tags() ([]str | nomem) = {
	let tags: []str = [];
	append(tags, os::arch_name(os::architecture()))?;
	append(tags, ascii::strlower(os::sysname())?)?;
	return tags;
};

// Vrátí seřazené zdrojové soubory modulu. Použije první z adresářů "roots",
// ve kterém modul je. Modul musí mít aspoň jeden soubor, který vyhovuje
// značkám, nebo soubor README.
export fn find(
	roots: []str,
	id: ast::ident,
	tags: []str,
) ([]str | not_found | conflict | fs::error | nomem) = {
	const relative = strings::join("/", id...)?;
	defer free(relative);
	for (let root .. roots) {
		const dir = if (root == ".") strings::dup(relative)?
			else fmt::asprintf("{}/{}", root, relative)?;
		defer free(dir);
		match (sources(dir, tags)) {
		case not_found => void;
		case let result: ([]str | conflict | fs::error | nomem) =>
			return result;
		};
	};
	return not_found;
};

// Vrátí seřazené zdrojové soubory modulu v daném adresáři.
export fn sources(
	dir: str,
	tags: []str,
) ([]str | not_found | conflict | fs::error | nomem) = {
	match (os::stat(dir)) {
	case let st: fs::filestat =>
		if (!fs::isdir(st.mode) && !fs::islink(st.mode)) {
			return not_found;
		};
	case fs::error =>
		return not_found;
	};

	let found: []candidate = [];
	defer free(found);
	scan(dir, tags, 0, &found)?;
	if (len(found) == 0) {
		const readme = fmt::asprintf("{}/README", dir)?;
		defer free(readme);
		if (!os::exists(readme)) {
			return not_found;
		};
	};
	let paths: []str = [];
	for (let c .. found) {
		match (c.other) {
		case let other: str =>
			return conflict { first = c.path, second = other };
		case void => void;
		};
		append(paths, c.path)?;
	};
	sort::sort(paths, size(str), &cmp::strs)?;
	return paths;
};

// Projde adresář modulu. Vstupuje jen do adresářů se značkami ("+linux"),
// ostatní podadresáře jsou samostatné moduly.
fn scan(
	dir: str,
	tags: []str,
	depth: size,
	found: *[]candidate,
) (void | fs::error | nomem) = {
	const entries = os::readdir(dir)?;
	defer fs::dirents_free(entries);
	for (let entry .. entries) {
		const path = fmt::asprintf("{}/{}", dir, entry.name)?;
		const mode = match (file_mode(path)) {
		case let m: fs::mode =>
			yield m;
		case fs::error =>
			continue; // např. odkaz na neexistující soubor
		};
		if (fs::isdir(mode)) {
			if (tag_start(entry.name) != 0) {
				continue;
			};
			match (match_tags(entry.name, tags)) {
			case let n: size =>
				scan(path, tags, depth + n, found)?;
			case void => void;
			};
		} else if (fs::isfile(mode)
				&& strings::hassuffix(entry.name, ".ha")) {
			const stem = strings::trimsuffix(entry.name, ".ha");
			const start = tag_start(stem);
			const rest = strings::sub(stem, start, strings::end);
			match (match_tags(rest, tags)) {
			case let n: size =>
				add(found, strings::sub(stem, 0, start),
					depth + n, path)?;
			case void => void;
			};
		};
	};
};

// Druh souboru, u symbolického odkazu druh jeho cíle.
fn file_mode(path: str) (fs::mode | fs::error) = {
	let st = os::stat(path)?;
	if (fs::islink(st.mode)) {
		st = os::stat(os::realpath(path)?)?;
	};
	return st.mode;
};

// Mezi soubory stejného jména vyhrává ten s více značkami.
fn add(
	found: *[]candidate,
	base: str,
	ntags: size,
	path: str,
) (void | nomem) = {
	for (let c &.. *found) {
		if (c.base != base) {
			continue;
		};
		if (ntags > c.ntags) {
			c.ntags = ntags;
			c.path = path;
			c.other = void;
		} else if (ntags == c.ntags) {
			c.other = path;
		};
		return;
	};
	append(found, candidate {
		base = strings::dup(base)?,
		ntags = ntags,
		path = path,
		other = void,
	})?;
};

// Pozice první značky ve jméně, tj. prvního "+" nebo "-", jinak délka jména.
fn tag_start(name: str) size = {
	const bytes = strings::toutf8(name);
	let i = 0z;
	for (i < len(bytes) && bytes[i] != '+' && bytes[i] != '-') {
		i += 1;
	};
	return i;
};

// Vyhovují značky "+linux-arm" nastaveným značkám? Vrátí jejich počet.
fn match_tags(s: str, tags: []str) (size | void) = {
	let rest = s;
	let count = 0z;
	for (len(rest) > 0) {
		const after = strings::sub(rest, 1, strings::end);
		const end = tag_start(after);
		const name = strings::sub(after, 0, end);
		if (strings::hasprefix(rest, '+') != has_tag(tags, name)) {
			return;
		};
		rest = strings::sub(after, end, strings::end);
		count += 1;
	};
	return count;
};

fn has_tag(tags: []str, name: str) bool = {
	for (let tag .. tags) {
		if (tag == name) {
			return true;
		};
	};
	return false;
};
