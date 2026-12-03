// nullable ukazatele, null, is a as. Vrací 42, jinak číslo neprošlé zkoušky.

type node = struct { value: int, next: nullable *node };

fn length(n: nullable *node) int = {
	let count = 0;
	let cur = n;
	for (cur != null) {
		let item = cur as *node;
		count += 1;
		cur = item.next;
	};
	return count;
};

fn first(p: nullable *int) int = if (p is null) -1 else *(p as *int);

export fn answer() int = {
	let x = 7;
	if (first(null) != -1 || first(&x) != 7) return 1;
	let c = node { value = 3, next = null };
	let b = node { value = 2, next = &c };
	let a = node { value = 1, next = &b };
	if (length(&a) != 3 || length(null) != 0) return 2;
	let p: nullable *int = &x;
	if (p is null || !(p is *int)) return 3;
	let q: *int = &x;
	if (p != q || q != p) return 4;
	let arr: [2]nullable *int = [null, &x];
	if (!(arr[0] is null) || arr[1] is null) return 5;
	if (*(arr[1] as *int) != 7) return 6;
	return 42;
};
