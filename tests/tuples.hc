// N-tice: typy, literály, přístup k položkám a rozbalení. Vrací 42.

fn pair(a: int, b: str) (int, str) = (a, b);
fn sum(t: (int, int)) int = t.0 + t.1;
fn swap(t: (int, u8)) (u8, int) = (t.1, t.0);

export fn answer() int = {
	let t = (1, 2);
	if (t.0 != 1 || t.1 != 2) return 1;
	let (a, s) = pair(40, "xy");
	if (a != 40 || len(s) != 2) return 2;
	if (sum((20, 22)) != 42) return 3;
	let nested = ((1, 2), 3);
	if (nested.0.1 != 2 || nested.1 != 3) return 4;
	let (x, _, z) = (5, "ignored", 7u8);
	if (x != 5 || z != 7) return 5;
	const (c, d) = (10, 20);
	if (c + d != 30) return 6;
	let w = (1u8, 2u64);
	w.1 = 9;
	if (w.1 != 9) return 7;
	let u = swap((3, 4u8));
	if (u.0 != 4u8 || u.1 != 3) return 8;
	let arr: [2](int, int) = [(1, 2), (3, 4)];
	if (arr[1].0 != 3) return 9;
	let p = &t;
	p.0 = 6;
	if (t.0 != 6) return 10;
	return 42;
};
