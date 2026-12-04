// Dynamické slicy: alloc, append, insert, delete. Vrací 42.

type item = struct {
	a: int,
	b: i64,
};

fn collect(n: int) ([]int | nomem) = {
	let s: []int = [];
	for (let i = 0; i < n; i += 1) {
		append(s, i)?;
	};
	return s;
};

fn total(s: []int) int = {
	let t = 0;
	for (let i = 0z; i < len(s); i += 1) {
		t += s[i];
	};
	return t;
};

export fn answer() int = {
	let s = alloc([1, 2, 3]...)!;                  // 1 2 3
	append(s, 4)!;                                // 1 2 3 4
	const more = [5, 6];
	append(s, more...)!;                          // 1 .. 6
	insert(s[0], 10)!;                            // 10 1 2 3 4 5 6
	insert(s[len(s)], 20)!;                       // ... 6 20
	delete(s[1]);                                 // 10 2 3 4 5 6 20
	delete(s[1..3]);                              // 10 4 5 6 20
	let r = total(s);                             // 45
	free(s);

	let t = collect(100)!;                        // roste přes realloc
	r += len(t): int - 99;                        // 46 + ... = 46
	r += t[99] - 99;                              // 46
	free(t);

	let items: []item = [];
	append(items, item { a = 1, b = 2 })!;
	append(items, item { a = 3, b = 4 })!;
	insert(items[0], item { a = 5, b = 6 })!;
	r += items[0].a + items[2].a - 5 - 3 + items[1].a;   // 47
	free(items);

	let copy = alloc(more...)!;
	let cap = alloc([7, 8], 10)!;
	append(cap, 9)!;
	r += copy[1] + cap[2] - 6 - 9 - 5 + len(cap): int - 3;   // 42
	free(copy);
	free(cap);
	let zeros = alloc([0...], 5)!;
	zeros[4] = 1;
	r += len(zeros): int + zeros[4] + zeros[0] - 6;
	free(zeros);
	let arr = alloc([4, 5, 6])!;                  // ukazatel na pole
	r += arr[1] - 5;
	free(arr);
	return r;
};
