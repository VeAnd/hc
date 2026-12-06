// Rozložení typů v paměti pro 64bitový cíl.
use ast;

// Pozor: "size", "align" a "offset" jsou v Hare klíčová slova.
export type layout = struct {
	bytes: size,
	alignment: size, // vždy alespoň 1
};

// Prázdné rozložení: začátek struktury, void nebo typ s chybou.
export fn unknown() layout = layout { bytes = 0, alignment = 1 };

export fn pointer() layout = layout { bytes = 8, alignment = 8 };

// Slice leží v paměti jako ukazatel na data, délka a kapacita.
export def SLICE_LENGTH: size = 8;
export def SLICE_CAPACITY: size = 16;

export fn slice() layout = layout { bytes = 24, alignment = 8 };

export fn builtin(b: ast::builtin) layout = {
	return switch (b) {
	case ast::builtin::BOOL, ast::builtin::I8, ast::builtin::U8 =>
		yield layout { bytes = 1, alignment = 1 };
	case ast::builtin::I16, ast::builtin::U16 =>
		yield layout { bytes = 2, alignment = 2 };
	case ast::builtin::INT, ast::builtin::UINT, ast::builtin::I32,
			ast::builtin::U32, ast::builtin::RUNE =>
		yield layout { bytes = 4, alignment = 4 };
	case ast::builtin::F32 =>
		yield layout { bytes = 4, alignment = 4 };
	case ast::builtin::F64 =>
		yield layout { bytes = 8, alignment = 8 };
	case ast::builtin::SIZE, ast::builtin::I64, ast::builtin::U64,
			ast::builtin::UINTPTR =>
		yield layout { bytes = 8, alignment = 8 };
	case ast::builtin::STR => // data, délka, kapacita
		yield layout { bytes = 24, alignment = 8 };
	case ast::builtin::VOID, ast::builtin::OPAQUE, ast::builtin::NEVER =>
		yield unknown();
	};
};

export fn is_integer(b: ast::builtin) bool = {
	switch (b) {
	case ast::builtin::BOOL, ast::builtin::STR, ast::builtin::VOID,
			ast::builtin::OPAQUE, ast::builtin::RUNE,
			ast::builtin::NEVER, ast::builtin::F32,
			ast::builtin::F64 =>
		return false;
	case =>
		return true;
	};
};

export fn is_float(b: ast::builtin) bool =
	b == ast::builtin::F32 || b == ast::builtin::F64;

// Celočíselný typ se znaménkem.
export fn is_signed(b: ast::builtin) bool = {
	switch (b) {
	case ast::builtin::INT, ast::builtin::I8, ast::builtin::I16,
			ast::builtin::I32, ast::builtin::I64 =>
		return true;
	case =>
		return false;
	};
};

// Největší hodnota celočíselného typu.
export fn largest(b: ast::builtin) u64 = {
	const bits = (builtin(b).bytes * 8): u64;
	const all: u64 = if (bits == 64) ~0u64 else (1u64 << bits) - 1;
	return if (is_signed(b)) all >> 1 else all;
};

// Přidá pole na konec struktury a vrátí jeho posun od začátku.
export fn add_field(s: *layout, member: layout) size = {
	const off = round_up(s.bytes, member.alignment);
	s.bytes = off + member.bytes;
	if (member.alignment > s.alignment) {
		s.alignment = member.alignment;
	};
	return off;
};

// Doplní koncové zarovnání.
export fn finish_struct(s: *layout) void = {
	s.bytes = round_up(s.bytes, s.alignment);
};

fn round_up(n: size, a: size) size = (n + a - 1) / a * a;
