// Celočíselné typy a přetypování. Každá splněná kontrola přidá jedničku,
// všech čtrnáct dá po vynásobení třemi 42.
def WRAPPED: u8 = 200: u8 + 100;

let small: i8 = 127;
let half: u16 = 65535;

fn add_bytes(a: u8, b: u8) u8 = a + b;

export fn answer() int = {
	let ok: int = 0;

	// přetečení u8 za běhu i při překladu
	if (add_bytes(200, 100) == WRAPPED && WRAPPED == 44) {
		ok += 1;
	};

	// přetečení globálních proměnných
	small += 1;
	if (small == -128) {
		ok += 1;
	};
	half += 3;
	if (half == 2) {
		ok += 1;
	};

	// rozšíření se řídí znaménkem zdroje
	const negative: i8 = -1;
	if (negative: i64 == -1) {
		ok += 1;
	};
	if (negative: u8 == 255) {
		ok += 1;
	};
	if (negative: u64 == 18446744073709551615) {
		ok += 1;
	};

	// zúžení ponechá spodní bity
	let big: u64 = 4294967296 + 300;
	if (big: u8 == 44) {
		ok += 1;
	};
	if (big: u32 == 300) {
		ok += 1;
	};

	// stejné bity, jiné znaménko
	const wide: u32 = 4294967295;
	if (wide > 0 && wide: int < 0) {
		ok += 1;
	};
	if (wide: i64 == 4294967295) {
		ok += 1;
	};

	// násobení v 64 bitech
	let product: i64 = 1000000: i64 * 1000000;
	if (product / 1000000 == 1000000) {
		ok += 1;
	};

	// čtení a zápis jednoho bajtu přes ukazatel
	let low: u8 = 0;
	let p: *u8 = &low;
	*p -= 1;
	if (low == 255) {
		ok += 1;
	};

	// nejmenší hodnota dělená -1 přeteče zpět na sebe
	let short: i16 = -32768;
	short /= -1;
	if (short == -32768) {
		ok += 1;
	};

	// dělení bez znaménka a se znaménkem
	const m: u32 = 4294967295;
	const n: int = -7;
	if (m / 2 == 2147483647 && n / 2 == -3) {
		ok += 1;
	};

	return ok * 3;
};
