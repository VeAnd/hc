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

export fn builtin(b: ast::builtin) layout = {
	return switch (b) {
	case ast::builtin::BOOL =>
		yield layout { bytes = 1, alignment = 1 };
	case ast::builtin::INT =>
		yield layout { bytes = 4, alignment = 4 };
	case ast::builtin::SIZE =>
		yield layout { bytes = 8, alignment = 8 };
	case ast::builtin::STR => // data, délka, kapacita
		yield layout { bytes = 24, alignment = 8 };
	case ast::builtin::VOID =>
		yield unknown();
	};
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
