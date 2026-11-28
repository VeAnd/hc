// Počítadlo ověří, že "*pick(...) += 10" zavolá funkci jen jednou.
fn pick(calls: *int, target: *int) *int = {
	*calls += 1;
	return target;
};

fn set(flag: *bool) void = {
	*flag = true;
};

export fn answer() int = {
	let calls: int = 0;
	let value: int = 5;
	*pick(&calls, &value) += 10; // value je 15

	let p: *int = &value;
	let pp: **int = &p;
	**pp *= 2; // value je 30
	let other: int = 100;
	*pp = &other; // p ukazuje na other
	*p += 1; // other je 101

	let flag: bool = false;
	set(&flag);

	let result: int = value + calls; // 31
	if (flag && p == &other && *p == 101) {
		result += 11;
	};
	return result;
};
