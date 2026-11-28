// Prohození dvou proměnných přes ukazatele.
fn swap(a: *int, b: *int) void = {
	const tmp: int = *a;
	*a = *b;
	*b = tmp;
};

export fn answer() int = {
	let x: int = 2;
	let y: int = 4;
	swap(&x, &y);
	return x * 10 + y;
};
