// Co s řetězci nejde: hc musí všechny chyby ohlásit.
def NAME: str = "Hare";
const fixed: str = "pevný";

export fn answer() int = {
	let s: str = "abc";
	let first: u8 = s[0];
	let tail: str = s[1..];
	if (s < "abd") {
		s = s + "d";
	};
	s += "d";
	let n: int = len(s);
	let data: *u8 = s: *u8;
	let p: *str = &NAME;
	fixed = s;
	return "42";
};
