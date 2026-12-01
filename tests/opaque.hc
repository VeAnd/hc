// "*opaque" je ukazatel na cokoli, "@symbol" určuje jméno ve výstupu.
// Chybná kontrola vrátí své číslo, jinak je výsledek 42.
type point = struct { x: int, y: int };

@symbol("malloc") fn c::request(n: size) *opaque;
@symbol("free") fn c::release(p: *opaque) void;
@symbol("memcpy") fn c::copy(dest: *opaque, src: *opaque, n: size) *opaque;
@symbol("snprintf") fn c::format(buf: *u8, n: size, form: *u8, ...) int;
@symbol("strcmp") fn c::compare(a: *u8, b: *u8) int;

// definované v opaque.c
@symbol("opaque.total") let total: int;
fn c_check() int;

export @symbol("opaque.count") let count: int = 2;

export @symbol("opaque.twice") fn double_of(p: *opaque) int =
	*(p: *int) * 2;

// Adresa bajtů řetězce. Pro funkce z C musí řetězec končit "\0".
fn bytes(s: *str) *u8 = *(s: *opaque: **u8);

export fn answer() int = {
	let source: point = point { x = 3, y = 4 };
	let memory: *opaque = c::request(8);
	c::copy(memory, &source, 8);
	let copy: *point = memory: *point;
	if (copy.x != 3 || copy.y != 4) return 1;
	if (memory != copy || copy != memory) return 2;
	if (memory == &source) return 3;

	let items: [2]*opaque = [copy, &source];
	if (items[0] != memory || items[1] == memory) return 4;
	if (double_of(&source.y) != 8) return 5;
	c::release(memory);

	let buffer: [32]u8 = [
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	];
	let form: str = "%d %s %ld\0";
	let word: str = "ahoj\0";
	let expected: str = "-5 ahoj 5000000000\0";
	const small: i8 = -5;
	const written: int = c::format(&buffer[0], 32, bytes(&form), small,
		bytes(&word), 5000000000: i64);
	if (written != 18) return 6;
	if (c::compare(&buffer[0], bytes(&expected)) != 0) return 7;

	if (total != 40) return 8;
	total += count;
	const failed: int = c_check();
	if (failed != 0) return failed;
	return total;
};
