use source;

// Části jména oddělené "::", např. a::b je ["a", "b"].
export type ident = []str;

export type name = struct {
	ident: ident,
};

export type import_alias = str;
export type import_members = []str;
export type import_wildcard = void;

export type import = struct {
	pos: source::pos,
	ident: ident,
	bindings: (void | import_alias | import_members | import_wildcard),
};

export type unop = enum {
	NEG, // "-"
	NOT, // "!"
	BNOT, // "~"
	ADDR, // "&"
	DEREF, // "*"
};

// Jeden zdrojový soubor.
export type subunit = struct {
	imports: []import,
	decls: []decl,
};
