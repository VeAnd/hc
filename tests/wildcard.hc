// "use ...::*" zpřístupní všechna exportovaná jména bez předpony.
use geom::vec::*;

export fn answer() int = {
	let p: point = add(point { x = 20, y = 1 }, point { x = 20, y = 1 });
	calls += total(&p) - 42;
	return total(&p) + calls - 1;
};
