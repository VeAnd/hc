// Jména s "::" mají v symbolu místo "::" tečku, stejně jako v harec.
// Protistrana names.c na symboly odkazuje přes __asm__.
fn c::check() int; // definovaná v names.c

def mod::STEP: int = 2;
export let mod::counter: int = 1;
let mod::hidden: int = 10;

export fn mod::sub::add(x: int) int = x + mod::STEP;

fn mod::total(a: int) int = {
	let mod: int = a; // lokální jméno nezastíní "mod::hidden"
	return mod + mod::hidden;
};

// Obě funkce se jen jmenují podobně, žádná není hlavní.
fn mod::main(x: int) int = x;
fn main_value() int = mod::main(3);

export fn answer() int = {
	let p: *int = &mod::counter;
	*p = 5;
	if (mod::counter != 5) return 1;
	mod::hidden += 1;
	if (mod::total(1) != 12) return 2;
	if (main_value() != 3) return 3;
	const failed: int = c::check();
	if (failed != 0) return failed;
	if (mod::counter != 6) return 4;
	return 42;
};
