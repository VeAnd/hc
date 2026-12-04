// Ukazatele na funkce. Vrací 42.

fn inc(x: int) int = x + 1;
fn twice(x: int) int = x * 2;
fn sum(a: int, b: int) int = a + b;

type unary = *fn(x: int) int;

fn apply(f: *fn(x: int) int, v: int) int = f(v);

fn apply_alias(f: unary, v: int) int = f(f(v));

fn pick(n: int) *fn(x: int) int = {
	if (n == 0) {
		return &inc;
	};
	return &twice;
};

type holder = struct {
	op: *fn(x: int) int,
	value: int,
};

export fn answer() int = {
	let p: *fn(x: int) int = &inc;
	let r = p(1);                               // 2
	r += apply(&twice, 5);                      // 12
	r += apply_alias(&inc, 1);                  // 15
	r += pick(0)(1) + pick(1)(2);               // 21
	let h = holder { op = &twice, value = 6 };
	r += h.op(h.value);                         // 33
	let maybe: nullable *fn(x: int) int = null;
	if (maybe is null) {
		r += 1;                                 // 34
	};
	maybe = &inc;
	r += (maybe as *fn(x: int) int)(7);         // 42
	let q: *fn(a: int, b: int) int = &sum;
	if (q == &sum) {
		return r + q(0, 0);
	};
	return 0;
};
