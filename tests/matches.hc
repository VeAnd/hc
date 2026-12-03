// match nad tagovanou unií a nullable ukazatelem. Vrací 42.

fn num(v: (int | str | void)) int = {
	return match (v) {
	case let i: int => yield i;
	case let s: str => yield len(s): int;
	case void => yield 100;
	};
};

fn nul(p: nullable *int) int = {
	return match (p) {
	case null => yield -1;
	case let q: *int => yield *q;
	};
};

export fn answer() int = {
	let x = 7;
	let r = num(5) + num("abc") + num(void);  // 108
	r += nul(null) + nul(&x);                  // 114
	let k: int = 0;
	let u: (int | str) = "zz";
	match (u) {
	case int => k = 1;
	case => k = 2;
	};
	r += k;                                    // 116
	let w = match (u) {
	case str => yield 3;
	case int => yield 4;
	};
	return r - 74 + w - 3;
};
