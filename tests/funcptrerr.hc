// Ukazatel na funkci s jinou signaturou, hc musí program odmítnout.

fn inc(x: int) int = x + 1;

export fn answer() int = {
	let p: *fn(x: int, y: int) int = &inc;
	return p(1, 2);
};
