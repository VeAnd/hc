// Konstantní aritmetika nad hodnotami cílového stroje. Hodnota se ukládá
// jako u64: u typů se znaménkem rozšířená se znaménkem, jinak nulami,
// bool jako 0 nebo 1.
use ast;
use typesys;

export type zero_division = !void;

// Ořízne hodnotu na šířku typu t, přetečení tedy "přetočí".
export fn truncate(t: ast::builtin, v: u64) u64 = {
	if (t == ast::builtin::BOOL) {
		return v & 1;
	};
	const bits = (typesys::builtin(t).bytes * 8): u64;
	if (bits == 64) {
		return v;
	};
	const mask = (1u64 << bits) - 1;
	let result = v & mask;
	if (typesys::is_signed(t) && result > typesys::largest(t)) {
		result |= ~mask;
	};
	return result;
};

// "a op b" pro operandy typu t. Porovnání a logické operace dávají
// 0 nebo 1.
export fn binary(
	op: ast::binop,
	t: ast::builtin,
	a: u64,
	b: u64,
) (u64 | zero_division) = {
	const signed = typesys::is_signed(t);
	const result: u64 = switch (op) {
	case ast::binop::ADD =>
		yield a + b;
	case ast::binop::SUB =>
		yield a - b;
	case ast::binop::MUL =>
		yield a * b;
	case ast::binop::DIV =>
		if (b == 0) {
			return zero_division;
		};
		// dělení -1 je negace; nejmenší hodnotu by jinak nešlo
		// vydělit ani v překladači
		yield if (signed && b == ~0u64) 0 - a
			else if (signed) ((a: i64) / (b: i64)): u64
			else a / b;
	case ast::binop::MOD =>
		if (b == 0) {
			return zero_division;
		};
		yield if (signed && b == ~0u64) 0u64
			else if (signed) ((a: i64) % (b: i64)): u64
			else a % b;
	case ast::binop::EQ =>
		yield flag(a == b);
	case ast::binop::NE =>
		yield flag(a != b);
	case ast::binop::LT =>
		yield flag(less(signed, a, b));
	case ast::binop::LE =>
		yield flag(!less(signed, b, a));
	case ast::binop::GT =>
		yield flag(less(signed, b, a));
	case ast::binop::GE =>
		yield flag(!less(signed, a, b));
	case ast::binop::LAND =>
		yield a & b;
	case ast::binop::LOR =>
		yield a | b;
	case ast::binop::LXOR, ast::binop::BXOR =>
		yield a ^ b;
	case ast::binop::BAND =>
		yield a & b;
	case ast::binop::BOR =>
		yield a | b;
	case ast::binop::SHL =>
		yield if (b >= 64) 0u64 else a << b;
	case ast::binop::SHR =>
		yield if (signed) ((a: i64) >> (if (b >= 64) 63i64 else b: i64)): u64
			else if (b >= 64) 0u64
			else a >> b;
	};
	return truncate(t, result);
};

// "-a" nebo "!a". Adresu a dereferenci při překladu spočítat nelze.
export fn unary(op: ast::unop, t: ast::builtin, a: u64) u64 = {
	switch (op) {
	case ast::unop::NEG =>
		return truncate(t, 0 - a);
	case ast::unop::NOT =>
		return truncate(t, a ^ 1);
	case ast::unop::BNOT =>
		return truncate(t, ~a);
	case ast::unop::ADDR, ast::unop::DEREF =>
		abort("operaci s ukazatelem nelze spočítat při překladu");
	};
};

fn less(signed: bool, a: u64, b: u64) bool = {
	if (signed) {
		return (a: i64) < (b: i64);
	};
	return a < b;
};

fn flag(v: bool) u64 = if (v) 1 else 0;
