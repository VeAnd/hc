// Chybové typy a operátory ? a !. Vrací 42.

type oom = !void;
type bad = !int;

fn half(n: int) (int | bad) = {
	if (n % 2 != 0) {
		return n: bad;
	};
	return n / 2;
};

fn maybe(n: int) (int | str | oom) = {
	if (n < 0) {
		return oom;
	};
	if (n == 0) {
		return "nula";
	};
	return n;
};

fn quarter(n: int) (int | bad) = {
	const h = half(n)?;
	return half(h)?;
};

fn nothing(n: int) (void | oom) = {
	if (n < 0) {
		return oom;
	};
	return void;
};

fn both(n: int) (int | bad | oom) = {
	const a = half(n)?;
	nothing(a)?;
	return a;
};

fn count(n: int) (int | oom) = {
	const v = maybe(n)!;                // zbyde (int | str)
	if (v is int) {
		return v as int;
	};
	return 0;
};

export fn answer() int = {
	let r = 0;
	const a = quarter(40)!;             // 10
	r += a;
	const b = quarter(6);               // half(6)=3, half(3) = chyba
	if (b is bad) {
		r += (b as bad): int;           // 3
	};
	const c = both(8)!;                 // 4
	r += c;
	const d = both(-2);
	if (d is oom) {
		r += 20;
	};
	if (count(1)! == 1) {
		r += 5;
	};
	return r;                           // 10 + 3 + 4 + 20 + 5
};
