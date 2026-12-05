// for-each iterátor: "for (let x => výraz)" běží, dokud výraz nevrátí done.
// Výsledek 42 znamená, že všechno prošlo; jinak se vrátí chybný součet.
// Testovací funkce knihovny se při běžném překladu zahodí.
@test fn ignored() void = {
	assert(false);
};

type e = !void;

fn counter(p: *int) (int | done) = {
	if (*p >= 5) {
		return done;
	};
	*p += 1;
	return *p;
};

fn pairs(p: *int) ((int, int) | done) = {
	if (*p >= 3) {
		return done;
	};
	*p += 1;
	return (*p, *p * 2);
};

fn mixed(p: *int) (int | e | done) = {
	if (*p >= 4) {
		return done;
	};
	*p += 1;
	if (*p == 3) {
		return e;
	};
	return *p;
};

fn total() (int | e) = {
	let n = 0;
	let c = 0;
	for (let v => counter(&c)) {
		n += v;
	};
	return n;
};

export fn answer() int = {
	let n = 0;

	// obyčejný průchod, continue a break
	let c = 0;
	for (let v => counter(&c)) {
		n += v;
	};
	c = 0;
	for (let v => counter(&c)) {
		if (v == 2) {
			continue;
		};
		if (v == 4) {
			break;
		};
		n += v;
	};

	// návěští, vnoření, n-tice
	c = 0;
	for :outer (let v => counter(&c)) {
		let d = 0;
		for (let w => counter(&d)) {
			if (w == 3) {
				continue :outer;
			};
			n += v * w;
		};
	};
	c = 0;
	for (let (a, b) => pairs(&c)) {
		n += a * b;
	};

	// unie s chybou: zbývající členy tvoří menší unii
	c = 0;
	for (let v => mixed(&c)) {
		match (v) {
		case let i: int =>
			n += i;
		case e =>
			n += 100;
		};
	};

	// "?" uvnitř výrazu
	match (total()) {
	case let i: int =>
		n += i;
	case e =>
		n += 1000;
	};

	// done jako hodnota
	let r: (int | done) = done;
	if (r is done) {
		n += 1;
	};
	if (n != 215) {
		return n;
	};
	return 42;
};
