// Hodnoty z if, bloků a switch. Vrací 42, jinak číslo první neprošlé zkoušky.

type pair = struct { a: int, b: int };

fn pick(c: bool) pair = if (c) pair { a = 1, b = 2 } else pair { a = 3, b = 4 };

fn name(n: int) str = switch (n) {
case 1 => yield "one";
case 2, 3 => yield "few";
case => yield "many";
};

fn sign(n: int) int = {
	return if (n < 0) -1 else if (n == 0) 0 else 1;
};

fn early(n: int) int = {
	let x = if (n > 5) return 99 else n * 2;
	return x;
};

export fn answer() int = {
	if (sign(-7) != -1) return 1;
	if (sign(0) != 0) return 2;
	if (sign(9) != 1) return 3;
	let b: int = {
		let t = 10;
		yield t * 2;
	};
	if (b != 20) return 4;
	let p = pick(false);
	if (p.a != 3 || p.b != 4) return 5;
	if (len(name(1)) != 3 || len(name(3)) != 3 || len(name(9)) != 4) return 6;
	if (early(9) != 99 || early(2) != 4) return 7;
	let r: int = switch (true) {
	case true => yield 5;
	case false => yield 6;
	};
	if (r != 5) return 8;
	let sum = 0;
	for (let i = 0; i < 5; i += 1) {
		sum += switch (i) {
		case 0 => continue;
		case 1, 2 => yield 10;
		case => yield 1;
		};
	};
	if (sum != 22) return 9;
	let q: int = {
		if (sum > 100) yield 1;
		yield 7;
	};
	if (q != 7) return 10;
	let ch = 'b';
	let k: int = switch (ch) {
	case 'a' => yield 1;
	case 'b' => yield 2;
	case => yield 3;
	};
	if (k != 2) return 11;
	return 42;
};
