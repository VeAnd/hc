// Vlastní funkce a proměnné se jmény z knihovny C nenahradí ty, které volá
// přeložený kód. Chybná kontrola vrátí své číslo, jinak je výsledek 42.
type numbers = struct { items: [40]int };

fn memcmp(x: int) int = x;
let memmove: int = 7;

export fn answer() int = {
	let a: str = "a";
	if (a == "b" || a != "a") return 1;
	let n: numbers = numbers { items = [
		1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
		1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 42,
	] };
	let copy: numbers = n;
	if (memcmp(copy.items[39]) != 42 || memmove != 7) return 2;
	return 42;
};
