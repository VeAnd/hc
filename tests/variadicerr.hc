// Tyto chyby hc ohlásí.
fn sum(items: int...) int = 0;
fn c_sum(count: int, ...) int;

fn errors(s: []u8, p: *opaque) void = {
	sum(s...);
	sum(1, s...);
	c_sum();
	c_sum(1, "text");
	let x: int = *p;
	let q: *int = p;
};
