// Povýšení celých čísel téhož znaménka. Vrací 42, jinak číslo neprošlé zkoušky.

fn widen(a: u16) u32 = a;
fn sum(a: u16, b: u32) u64 = a + b;

export fn answer() int = {
	let a: u8 = 200;
	let b: u16 = 300;
	let c = a + b;
	if ((c: int) != 500) return 1;
	let n: i8 = -3;
	let m: i64 = 50;
	if (n * m != -150) return 2;
	if (a != b - 100) return 3;
	if (widen(7u8) != 7) return 4;
	if (sum(1u8, 2u16) != 3) return 5;
	let s: u32 = 7;
	let z: size = s;
	if (z != 7) return 6;
	let w: i32 = -5;
	let i: int = w;
	if (i != -5) return 7;
	let d: u16 = b + 100;
	if (d != 400) return 8;
	let arr: [2]u16 = [a, 9u8];
	if (arr[0] + arr[1] != 209) return 9;
	return 42;
};
