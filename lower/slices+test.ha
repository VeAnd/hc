use ir;

// Počet porovnání s danou podmínkou ve všech blocích první funkce.
fn comparisons(out: ir::program, rel: ir::relation) size = {
	let n = 0z;
	for (let b .. out.funcs[0].blocks) {
		for (let i .. b.insts) {
			match (i) {
			case let c: ir::compare =>
				if (c.rel == rel) {
					n += 1;
				};
			case => void;
			};
		};
	};
	return n;
};

@test fn slice_index_is_checked() void = {
	// i konstantní index slicu se kontroluje za běhu
	const out = compile("fn f(s: []int) int = s[0];");
	assert(len(out.funcs[0].blocks) == 3);
	assert(comparisons(out, ir::relation::ULT) == 1);
};

@test fn array_slice_bounds() void = {
	// konstantní meze pole zkontroloval už překladač
	const fixed = compile("fn f(a: *[4]int) size = len(a[1..3]);");
	assert(len(fixed.funcs[0].blocks) == 1);
	const whole = compile("fn f(a: *[4]int) size = len(a[..]);");
	assert(len(whole.funcs[0].blocks) == 1);
	const one = compile(
		"fn f(a: *[4]int, i: size) size = len(a[i..]);");
	assert(comparisons(one, ir::relation::ULE) == 1);
	const two = compile(
		"fn f(a: *[4]int, i: size, j: size) size = len(a[i..j]);");
	assert(comparisons(two, ir::relation::ULE) == 2);
};

@test fn slice_of_slice_bounds() void = {
	// nula jako začátek vyhovuje vždy, nic se neporovnává
	const zero = compile("fn f(s: []int) size = len(s[0..]);");
	assert(comparisons(zero, ir::relation::ULE) == 0);
	// délku slicu známe až za běhu
	const fixed = compile("fn f(s: []int) size = len(s[1..2]);");
	assert(comparisons(fixed, ir::relation::ULE) == 1);
	const from = compile("fn f(s: []int) size = len(s[1..]);");
	assert(comparisons(from, ir::relation::ULE) == 1);
};
