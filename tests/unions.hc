// Tagované unie. Vrací 42.

type num = (int | str | void);

fn describe(v: (int | str | void)) int = {
	if (v is int) {
		return v as int;
	};
	if (v is str) {
		return len(v as str): int;
	};
	return 100;
};

fn pick(n: int) (int | str) = {
	if (n > 0) {
		return n;
	};
	return "abc";
};

export fn answer() int = {
	let a: (int | str | void) = 5;
	let b: num = "hello";
	let c: num = void;
	let r = describe(a) + describe(b) + describe(c);   // 5 + 5 + 100
	let d = pick(-1);
	if (d is str) {
		r += 1;
	};
	let wide: (int | str | void) = pick(7);
	r += describe(wide);                                // + 7
	let big: ([4]u64 | bool) = true;
	if (big is bool) {
		r += 1;
	};
	let p: (u8 | nullable *int) = null;
	if (p is nullable *int) {
		r += 1;
	};
	return r - 78;
};
