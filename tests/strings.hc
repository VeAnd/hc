// Řetězce: literály, porovnání, len a předávání do C a zpět. Chybná
// kontrola vrátí své číslo, jinak je výsledek 42.
type name = str;
type entry = struct { key: str, values: [3]str };

def LANGUAGE: name = "Ha" "re": name;
def IS_HARE: bool = LANGUAGE == "Hare": name;

let title: str = "kom" "pilátor";
export let c_visible: str = "sdílený";
const nothing: str = "";

fn c_same(s: str, id: int) bool;
fn c_greeting() str;
fn c_reset(p: *str) void;

fn pick(n: int) str = {
	if (n == 1) {
		return "jedna";
	};
	return "mnoho";
};

// parametr je kopie
fn replace(s: str) str = {
	s = "jiný";
	return s;
};

fn assign(p: *str, s: str) void = {
	*p = s;
};

fn total(words: []str) size = {
	let result: size = 0;
	for (let i: size = 0; i < len(words); i += 1) {
		result += len(words[i]);
	};
	return result;
};

export fn answer() int = {
	let s: str = "žluťoučký kůň";
	if (len(s) != 19) return 1;
	if (s != "žluťoučký kůň") return 2;
	if (s == "žluťoučký kůl") return 3;
	if ("foo" == "foobar" || "foobar" != "foobar") return 4;
	if ("foo\0bar" == "foo\0foo" || len("foo\0bar") != 7) return 5;
	if ("\xc3\xa0" != "à" || "\xc3" "" "\xa0" != "à") return 6;
	if ("\U000000e0" != "à" || "\x345" != "45") return 7;
	if (len(`a\n"`) != 4 || `a\n` != "a\\n") return 8;
	if ("" != nothing || len(nothing) != 0 || s == "") return 9;
	if (len("první
druhý") != len("první\ndruhý")) return 10;

	if (LANGUAGE != "Hare": name || !IS_HARE || len(LANGUAGE) != 4) {
		return 11;
	};
	if (title != "kompilátor") return 12;
	title = s;
	if (title != s || len(title) != 19) return 13;

	let t: str = replace(s);
	if (t != "jiný" || s != "žluťoučký kůň") return 14;
	assign(&t, pick(1));
	if (t != "jedna" || pick(2) != "mnoho") return 15;
	if (len(pick(1)) != 5) return 16;
	let p: *str = &t;
	let pp: **str = &p;
	if (len(p) != 5 || len(pp) != 5 || *p != **pp) return 17;

	let e: entry = entry { key = "klíč", values = ["a", "bb", "ccc"] };
	let copy: entry = e;
	e.values[0] = "změna";
	if (copy.values[0] != "a" || e.values[0] != "změna") return 18;
	if (total(copy.values[..]) != 6) return 19;
	let words: []str = e.values[1..];
	words[0] = e.key;
	if (e.values[1] != "klíč" || total(words) != 9) return 20;

	if (!c_same(s, 1)) return 21;
	if (!c_same("", 2)) return 22;
	if (!c_same("a\0b", 3)) return 23;
	if (!c_same("\"uvozovky\" a \\ \t\x01\x7f", 4)) return 24;
	if (c_greeting() != "ahoj z C") return 25;
	t = c_greeting();
	if (len(t) != 8) return 26;
	c_reset(&e.key);
	if (e.key != "z C" || copy.key != "klíč") return 27;
	return 42;
};
