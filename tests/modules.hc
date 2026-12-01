// Program ze tří modulů, ostatní jsou v tests/use-path. Chybná kontrola
// vrátí své číslo, jinak je výsledek 42.
use geom::vec;
use u = geom::util;
use geom::vec::{point, add};

// vlastní jméno má přednost před jménem z modulu
fn total(x: int) int = x + 100;

export fn answer() int = {
	let a: point = point { x = 1, y = 2 };
	let b: vec::point = vec::doubled(a);
	let c: geom::vec::point = add(a, b);
	if (vec::total(&c) != 9) return 1;
	if (geom::vec::calls != 1) return 2;
	vec::calls += 10;
	if (vec::calls != 11) return 3;
	if (vec::name != "vec" || vec::PLATFORM != 1) return 4;
	const all: vec::points = [a, b, c];
	if (len(all) != 3 || all[2].y != 6) return 5;
	if (u::twice(u::STEP) != 4 || total(1) != 101) return 6;
	return 42;
};
