// Pro b == 0 by pravá strana dělila nulou, zkrácené vyhodnocení ji
// musí přeskočit.
fn both(a: int, b: int) bool = b != 0 && a / b > 1;

fn either(a: int, b: int) bool = b == 0 || a / b > 1;

export fn answer() int = {
	let result: int = 0;
	if (!both(10, 0)) {
		result += 1;
	};
	if (either(10, 0)) {
		result += 2;
	};
	if (both(10, 2) && either(10, 2)) {
		result += 4;
	};
	if (both(1, 2) || either(1, 2)) {
		result += 100;
	};
	if (-result < 0) {
		result *= 3;
	};
	return result;
};
