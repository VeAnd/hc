// Konstantní aritmetika nad hodnotami cílového stroje. int je 32bitový
// se znaménkem, size 64bitový bez znaménka. Hodnota se ukládá jako u64,
// int rozšířený se znaménkem, bool jako 0 nebo 1.
use ast;

export type kind = enum {
	BOOL,
	INT,
	SIZE,
};

export type zero_division = !void;

// Ořízne hodnotu na šířku typu, přetečení tedy "přetočí".
export fn truncate(k: kind, v: u64) u64 = {
	switch (k) {
	case kind::BOOL =>
		return v & 1;
	case kind::INT =>
		return v: u32: i32: i64: u64;
	case kind::SIZE =>
		return v;
	};
};

// "a op b" pro operandy druhu k. Porovnání a logické operace dávají
// 0 nebo 1.
export fn binary(
	op: ast::binop,
	k: kind,
	a: u64,
	b: u64,
) (u64 | zero_division) = {
	const signed = k == kind::INT;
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
		yield if (signed) ((a: i64) / (b: i64)): u64 else a / b;
	case ast::binop::MOD =>
		if (b == 0) {
			return zero_division;
		};
		yield if (signed) ((a: i64) % (b: i64)): u64 else a % b;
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
	};
	return truncate(k, result);
};

// "-a" nebo "!a". Adresu a dereferenci při překladu spočítat nelze.
export fn unary(op: ast::unop, k: kind, a: u64) u64 = {
	switch (op) {
	case ast::unop::NEG =>
		return truncate(k, 0 - a);
	case ast::unop::NOT =>
		return truncate(k, a ^ 1);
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
