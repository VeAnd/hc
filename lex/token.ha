use source;

export type kind = enum {
	// klíčová slova
	BREAK,
	CONST,
	CONTINUE,
	DEF,
	ELSE,
	EXPORT,
	FALSE,
	FN,
	FOR,
	IF,
	LEN,
	LET,
	RETURN,
	STRUCT,
	TRUE,
	TYPE,
	USE,
	// atributy
	ATTR_SYMBOL, // @symbol
	// interpunkce
	AMPERSAND, // &
	AND_AND, // &&
	COLON, // :
	COMMA, // ,
	DOT, // .
	DOUBLE_COLON, // ::
	DOUBLE_DOT, // ..
	ELLIPSIS, // ...
	EQUAL, // =
	EQUAL_EQUAL, // ==
	EXCLAMATION, // !
	GREATER, // >
	GREATER_EQUAL, // >=
	LBRACE, // {
	LBRACKET, // [
	LESS, // <
	LESS_EQUAL, // <=
	LPAREN, // (
	MINUS, // -
	MINUS_EQUAL, // -=
	NOT_EQUAL, // !=
	OR_OR, // ||
	PERCENT, // %
	PERCENT_EQUAL, // %=
	PLUS, // +
	PLUS_EQUAL, // +=
	RBRACE, // }
	RBRACKET, // ]
	RPAREN, // )
	SEMICOLON, // ;
	SLASH, // /
	SLASH_EQUAL, // /=
	STAR, // *
	STAR_EQUAL, // *=
	// ostatní
	IDENT,
	NUMBER,
	STRING, // text i s oddělovači, hodnotu složí unquote()
	EOF,
};

export type token = struct {
	kind: kind,
	pos: source::pos,
	text: str, // ukazuje do zdrojových dat, neuvolňovat
};
