// Chyby: každý řádek je samostatná chyba.
export fn answer() int = {
	let a: bool = ~true;
	let b: int = 1 << 32;
	let c: int = 1 << -1;
	let d: u8 = 5i8;
	let e: rune = 97;
	let f: int = 'a';
	let g = [];
	let h = unknown;
	let i = 1;
	i = 2z;
	let j = 'a' + 1;
	let k = 1 ^^ 2;
	let p = &a;
	*p &&= true;
	return 0;
};
