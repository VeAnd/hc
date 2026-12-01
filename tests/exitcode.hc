// "main" vrací 0 bez ohledu na to, co zbylo v registrech.
fn g() int = 42;

export fn main() void = {
	let x: int = g();
	if (x == 42) {
		x = g() + 1;
	};
};
