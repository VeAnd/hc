export type binop = enum {
	ADD,
	SUB,
	MUL,
	DIV,
	MOD,
	EQ,
	NE,
	LT,
	LE,
	GT,
	GE,
	LAND, // "&&"
	LOR, // "||"
	LXOR, // "^^"
	BAND, // "&"
	BOR, // "|"
	BXOR, // "^"
	SHL, // "<<"
	SHR, // ">>"
};

export fn is_comparison(op: binop) bool = {
	switch (op) {
	case binop::EQ, binop::NE, binop::LT, binop::LE, binop::GT,
			binop::GE =>
		return true;
	case =>
		return false;
	};
};

export fn is_logical(op: binop) bool =
	op == binop::LAND || op == binop::LOR || op == binop::LXOR;

export fn is_shift(op: binop) bool = op == binop::SHL || op == binop::SHR;
