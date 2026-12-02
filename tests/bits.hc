// Zápisy čísel, bitové operace, posuny, rune a odvození typu.
// Vrací 42, jinak číslo první neprošlé zkoušky.

def MASK = 0xf0;
def BIG = 3000000000;
def LIMIT = 4 * 4;
let counter = 40;

fn first(r: rune) rune = r;

export fn answer() int = {
	// soustavy, oddělovače, přípony
	if (0x1F + 0o17 + 0b101 != 51) return 1;
	if (1_000 / 10 != 100) return 2;
	if (2e3 != 2000) return 3;
	if (255u8: int != 255) return 4;
	if (0xffu8 + 1u8 != 0u8) return 5;
	if (7z << 2z != 28z) return 6;

	// bitové operace a priorita (& před ^ před |, před porovnáním)
	if (0xff & 0x0f | 0x30 ^ 0x11 != 47) return 7;
	let a: u8 = 0b1010_0101;
	if (~a != 0b0101_1010u8) return 8;
	if ((a & MASK) != 0xa0) return 9;
	let s: i8 = -5;
	if (~s != 4) return 10;
	if (a ^ a != 0) return 11;

	// posuny
	let x: i32 = -64;
	if (x >> 2 != -16) return 12;
	let u: u32 = 0xf0000000;
	if (u >> 28 != 15) return 13;
	let w: u8 = 0x81;
	if (w << 1 != 0x02) return 14;
	let one: size = 1;
	if (one << 40 >> 38 != 4) return 15;
	if (1 + 2 << 1 != 6) return 16;

	// složená přiřazení
	let n = 6;
	n |= 1;
	n &= 5;
	n ^= 2;
	n <<= 3;
	n >>= 1;
	if (n != 28) return 17;
	let p = &n;
	*p <<= 1;
	*p |= 1;
	if (n != 57) return 18;
	let flag = true;
	flag ^^= true;
	flag ||= false;
	if (flag) return 19;
	flag &&= true;
	if (true ^^ true) return 20;
	if (!(true ^^ false)) return 21;

	// rune
	let r = 'a';
	if (r: u32 != 97) return 22;
	if ('\x41': u32 != 65 || 'é': u32 != 233 || 'é': u32 != 233)
		return 23;
	if ('\n': int != 10 || '\'': int != 39 || '\\': int != 92) return 24;
	if (r == 'b' || r != 'a') return 25;
	if (first('z') != 'z') return 26;
	let t: rune = 66: rune;
	if (t: int != 66) return 27;

	// odvození typu
	let big = BIG;
	if (big - 2999999990 != 10) return 28;
	let sz: size = LIMIT;
	if (sz != 16) return 29;
	let arr = [1, 2, 3];
	if (arr[0] + arr[2] != 4) return 30;
	let sums = [1, 2z];
	if (sums[1] != 2) return 31;
	counter += 2;
	if (counter != 42) return 32;
	const c = 1 + 2 * 3;
	if (c != 7) return 33;
	let eq = 1 < 2;
	if (!eq) return 34;
	let txt = "hello";
	if (len(txt) != 5) return 35;
	let total = 0;
	for (let i = 0; i < 5; i += 1) {
		total += i;
	};
	if (total != 10) return 36;
	return 42;
};
