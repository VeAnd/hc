use source;

export type kind = enum {
	// klíčová slova
	CONST,
	DEF,
	EXPORT,
	FN,
	LET,
	RETURN,
	STRUCT,
	TYPE,
	USE,
	// interpunkce
	COLON, // :
	COMMA, // ,
	DOUBLE_COLON, // ::
	EQUAL, // =
	LBRACE, // {
	LPAREN, // (
	MINUS, // -
	PERCENT, // %
	PLUS, // +
	RBRACE, // }
	RPAREN, // )
	SEMICOLON, // ;
	SLASH, // /
	STAR, // *
	// ostatní
	IDENT,
	NUMBER,
	EOF,
};

export type token = struct {
	kind: kind,
	pos: source::pos,
	text: str, // ukazuje do zdrojových dat, neuvolňovat
};
