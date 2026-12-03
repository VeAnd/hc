// Chybné použití ? a !, hc musí program odmítnout: funkce vrací int,
// chyba se z ní tedy vrátit nemůže.

type oom = !void;

fn get() (int | oom) = 1;

fn f() int = {
	const x = get()?;
	return x;
};

export fn answer() int = 0;
