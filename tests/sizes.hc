// size(T) a "const" v typech. Chybná kontrola vrátí své číslo, jinak 42.
type point = struct { x: int, y: i64 };
type color = enum u8 { RED, GREEN };

def WORD: size = size(u16) * 2;

fn total(label: const str, items: const []int) int = {
	let n = len(label): int;
	for (let v .. items) {
		n += v;
	};
	return n;
};

fn load(p: *const int) int = *p;

// parametr "const []int" je konstantní vazba: nelze do něj zapisovat
fn first(items: const []int) int = items[0];

export fn answer() int = {
	if (size(u8) != 1 || size(i64) != 8 || size(*int) != 8) {
		return 1;
	};
	if (size(point) != 16 || size(color) != 1 || size([4]u32) != 16) {
		return 2;
	};
	if (size(str) != 24 || size([]int) != 24 || size((int | u8)) != 16) {
		return 3;
	};
	if (WORD != 4) {
		return 4;
	};
	let a: [size(i64)]u8 = [0...];
	if (len(a) != 8) {
		return 5;
	};
	let x: const int = 7;
	let sz: size = size(point);
	let three = [1, 2, 3];
	let two = [5, 6];
	if (total("ab", three[..]) != 8 || load(&x) != 7) {
		return 6;
	};
	if (first(two[..]) != 5 || sz: int != 16) {
		return 7;
	};
	return 42;
};
