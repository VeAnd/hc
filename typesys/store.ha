// Type store: každý typ existuje právě jednou, takže dva typy jsou
// totožné, právě když se rovnají ukazatele na ně.
use ast;

export type pointer_type = struct {
	referent: *_type,
	maybe_null: bool, // "nullable *T" smí být null
};

export type field = struct {
	name: str,
	off: size, // posun od začátku struktury, doplní store
	_type: *_type,
};

export type struct_type = struct {
	fields: []field,
	packed: bool, // "@packed": bez mezer mezi poli, zarovnání 1
	overlay: bool, // "union": všechna pole začínají na posunu 0
};

export type array_type = struct {
	elem: *_type,
	length: size, // počet prvků
};

// Tagovaná unie. Členy jsou seřazené podle pořadí typů ve store, takže
// stejná množina členů dává vždy týž typ. V paměti leží nejdřív číslo
// členu (u32, viz tag_of), pak od posunu UNION_PAYLOAD hodnota.
export type union_type = struct {
	members: []*_type,
};

export def UNION_PAYLOAD: size = 8;

export type slice_type = struct {
	elem: *_type,
};

// Pojmenovaný typ. underlying je null, dokud není dokončený.
export type alias_type = struct {
	name: str,
	underlying: nullable *_type,
	is_error: bool, // "type e = !T;"
	is_enum: bool, // "type e = enum { ... };"
};

// Typ funkce.
export type func_type = struct {
	params: []*_type, // u "a: T..." je poslední typ "[]T"
	result: *_type,
	variadism: ast::variadism,
};

// Zástupný typ po chybě.
export type invalid = void;

export type repr = (ast::builtin | pointer_type | struct_type | array_type
	| slice_type | alias_type | func_type | union_type | invalid);

export type _type = struct {
	layout: layout,
	repr: repr,
};

export type store = struct {
	types: []*_type, // TODO: hash mapa
};

export fn lookup_invalid(s: *store) (*_type | nomem) = {
	for (let t .. s.types) {
		if (t.repr is invalid) {
			return t;
		};
	};
	return add(s, unknown(), invalid);
};

export fn lookup_builtin(s: *store, b: ast::builtin) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: ast::builtin =>
			if (other == b) {
				return t;
			};
		case => void;
		};
	};
	return add(s, builtin(b), b);
};

export fn lookup_pointer(s: *store, referent: *_type) (*_type | nomem) =
	lookup_pointer_kind(s, referent, false);

export fn lookup_nullable_pointer(
	s: *store,
	referent: *_type,
) (*_type | nomem) = lookup_pointer_kind(s, referent, true);

fn lookup_pointer_kind(
	s: *store,
	referent: *_type,
	maybe_null: bool,
) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: pointer_type =>
			if (other.referent == referent && other.maybe_null == maybe_null) {
				return t;
			};
		case => void;
		};
	};
	return add(s, pointer(), pointer_type {
		referent = referent,
		maybe_null = maybe_null,
	});
};

// Přebírá vlastnictví fields. Typy polí kromě ukazatelů musí být dokončené.
export fn lookup_struct(s: *store, fields: []field) (*_type | nomem) =
	lookup_struct_packed(s, fields, false);

export fn lookup_struct_packed(
	s: *store,
	fields: []field,
	packed: bool,
) (*_type | nomem) = lookup_aggregate(s, fields, packed, false);

// Struktura, nebo (overlay) union, jejíž pole leží přes sebe.
export fn lookup_aggregate(
	s: *store,
	fields: []field,
	packed: bool,
	overlay: bool,
) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: struct_type =>
			if (other.packed == packed && other.overlay == overlay
					&& same_fields(other.fields, fields)) {
				free(fields);
				return t;
			};
		case => void;
		};
	};
	let shape = unknown();
	for (let f &.. fields) {
		const member = if (packed) layout {
			bytes = f._type.layout.bytes, alignment = 1,
		} else f._type.layout;
		if (overlay) {
			f.off = 0;
			if (member.bytes > shape.bytes) {
				shape.bytes = member.bytes;
			};
			if (member.alignment > shape.alignment) {
				shape.alignment = member.alignment;
			};
		} else {
			f.off = add_field(&shape, member);
		};
	};
	finish_struct(&shape);
	return add(s, shape, struct_type {
		fields = fields, packed = packed, overlay = overlay,
	});
};

// Číslo, kterým se v tagované unii značí člen t: jeho pořadí ve store plus
// jedna. Stejný typ má v každé unii stejné číslo, takže se hodnota unie
// převádí na větší unii prostým zkopírováním.
export fn tag_of(s: *store, t: *_type) u32 = {
	for (let i = 0z; i < len(s.types); i += 1) {
		if (s.types[i] == t) {
			return (i + 1): u32;
		};
	};
	abort("typ není ve store");
};

// Přebírá vlastnictví members; typy musí být dokončené, bez unií (ty se
// rozvinou dřív) a navzájem různé.
export fn lookup_union(s: *store, members: []*_type) (*_type | nomem) = {
	// řazení vkládáním podle pořadí ve store
	for (let i = 1z; i < len(members); i += 1) {
		let j = i;
		for (j > 0 && tag_of(s, members[j - 1]) > tag_of(s, members[j])) {
			const tmp = members[j - 1];
			members[j - 1] = members[j];
			members[j] = tmp;
			j -= 1;
		};
	};
	for (let t .. s.types) {
		match (t.repr) {
		case let other: union_type =>
			if (same_types(other.members, members)) {
				free(members);
				return t;
			};
		case => void;
		};
	};
	let payload = 0z;
	for (let m .. members) {
		if (m.layout.bytes > payload) {
			payload = m.layout.bytes;
		};
	};
	const shape = layout {
		bytes = UNION_PAYLOAD + (payload + 7) / 8 * 8,
		alignment = 8,
	};
	return add(s, shape, union_type { members = members });
};

// Typ prvku musí být dokončený. Prvky leží těsně za sebou, velikost typu
// už zahrnuje jeho koncové zarovnání.
// Počet prvků "[*]T": délka neomezeného pole, které smí ležet jen za ukazatelem.
export def UNBOUNDED: size = ~0z;

// Neomezené pole nemá velikost, jen zarovnání prvku.
export fn lookup_unbounded(s: *store, elem: *_type) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: array_type =>
			if (other.elem == elem && other.length == UNBOUNDED) {
				return t;
			};
		case => void;
		};
	};
	const shape = layout { bytes = 0, alignment = elem.layout.alignment };
	return add(s, shape, array_type { elem = elem, length = UNBOUNDED });
};

export fn lookup_array(
	s: *store,
	elem: *_type,
	length: size,
) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: array_type =>
			if (other.elem == elem && other.length == length) {
				return t;
			};
		case => void;
		};
	};
	const shape = layout {
		bytes = elem.layout.bytes * length,
		alignment = elem.layout.alignment,
	};
	return add(s, shape, array_type { elem = elem, length = length });
};

// Rozložení slicu na prvku nezávisí, typ prvku nemusí být dokončený.
export fn lookup_slice(s: *store, elem: *_type) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: slice_type =>
			if (other.elem == elem) {
				return t;
			};
		case => void;
		};
	};
	return add(s, slice(), slice_type { elem = elem });
};

// Funkce sama nemá velikost. Přebírá vlastnictví params.
export fn lookup_func(
	s: *store,
	params: []*_type,
	result: *_type,
	variadism: ast::variadism,
) (*_type | nomem) = {
	for (let t .. s.types) {
		match (t.repr) {
		case let other: func_type =>
			if (other.result == result && other.variadism == variadism
					&& same_types(other.params, params)) {
				free(params);
				return t;
			};
		case => void;
		};
	};
	return add(s, unknown(), func_type {
		params = params,
		result = result,
		variadism = variadism,
	});
};

// Každé volání vytvoří nový, odlišný typ. Jméno si store jen půjčuje.
export fn new_alias(s: *store, name: str) (*_type | nomem) = {
	return add(s, unknown(), alias_type {
		name = name,
		underlying = null,
		is_error = false,
		is_enum = false,
	});
};

export fn complete_alias(t: *_type, underlying: *_type) void = {
	match (t.repr) {
	case let a: alias_type =>
		t.repr = alias_type {
			name = a.name,
			underlying = underlying,
			is_error = a.is_error,
			is_enum = a.is_enum,
		};
		t.layout = underlying.layout;
	case =>
		abort("očekáván alias");
	};
};

// Označí alias jako chybový typ ("type e = !T;").
export fn mark_error(t: *_type) void = {
	match (t.repr) {
	case let a: alias_type =>
		t.repr = alias_type {
			name = a.name,
			underlying = a.underlying,
			is_error = true,
			is_enum = a.is_enum,
		};
	case =>
		abort("očekáván alias");
	};
};

// Označí alias jako výčet ("type e = enum { ... };").
export fn mark_enum(t: *_type) void = {
	match (t.repr) {
	case let a: alias_type =>
		t.repr = alias_type {
			name = a.name,
			underlying = a.underlying,
			is_error = a.is_error,
			is_enum = true,
		};
	case =>
		abort("očekáván alias");
	};
};

// Je t pojmenovaný výčet?
export fn is_enum(t: *_type) bool = {
	match (t.repr) {
	case let a: alias_type =>
		return a.is_enum;
	case =>
		return false;
	};
};

// Je t pojmenovaný chybový typ?
export fn is_error(t: *_type) bool = {
	match (t.repr) {
	case let a: alias_type =>
		return a.is_error;
	case =>
		return false;
	};
};

// Projde aliasy až k typu, který popisuje skutečný obsah.
export fn dealias(t: *_type) *_type = {
	match (t.repr) {
	case let a: alias_type =>
		match (a.underlying) {
		case let next: *_type =>
			return dealias(next);
		case null => void;
		};
	case => void;
	};
	return t;
};

export fn finish(s: *store) void = {
	for (let t .. s.types) {
		match (t.repr) {
		case let st: struct_type =>
			free(st.fields);
		case let ft: func_type =>
			free(ft.params);
		case let ut: union_type =>
			free(ut.members);
		case => void;
		};
		free(t);
	};
	free(s.types);
};

fn add(s: *store, shape: layout, r: repr) (*_type | nomem) = {
	const t = alloc(_type { layout = shape, repr = r })?;
	append(s.types, t)?;
	return t;
};

// Typy polí jsou už unikátní, stačí tedy porovnat ukazatele.
fn same_fields(a: []field, b: []field) bool = {
	if (len(a) != len(b)) {
		return false;
	};
	for (let i = 0z; i < len(a); i += 1) {
		if (a[i].name != b[i].name || a[i]._type != b[i]._type) {
			return false;
		};
	};
	return true;
};

fn same_types(a: []*_type, b: []*_type) bool = {
	if (len(a) != len(b)) {
		return false;
	};
	for (let i = 0z; i < len(a); i += 1) {
		if (a[i] != b[i]) {
			return false;
		};
	};
	return true;
};
