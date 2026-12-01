// Program z adresáře: "hc build" najde oba soubory i modul shapes::square a
// sestaví je. Chybná kontrola vrátí své číslo, jinak je výsledek 42.
use shapes::square;

@symbol("exit") fn exit(status: int) void; // z knihovny C

export fn main() void = {
	exit(check());
};
