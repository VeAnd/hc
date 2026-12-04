// alloc() a free(). Vrací 42.

type node = struct {
	value: int,
	next: nullable *node,
};

fn make(v: int) (*int | nomem) = {
	const p = alloc(v)?;
	return p;
};

fn push(head: nullable *node, v: int) (*node | nomem) = {
	return alloc(node { value = v, next = head })?;
};

fn sum(head: nullable *node) int = {
	let total = 0;
	let cur = head;
	for (cur is *node) {
		const n = cur as *node;
		total += n.value;
		cur = n.next;
	};
	return total;
};

fn release(head: nullable *node) void = {
	let cur = head;
	for (cur is *node) {
		const n = cur as *node;
		cur = n.next;
		free(n);
	};
};

export fn answer() int = {
	const a = alloc(40)!;
	*a += 2;
	const r = *a;
	free(a);
	const p = make(7)!;
	const k = *p;
	free(p);
	let list: nullable *node = null;
	list = push(list, 1)!;
	list = push(list, 2)!;
	list = push(list, 3)!;
	const s = sum(list);               // 6
	release(list);
	const e = alloc(5);
	if (e is nomem) {
		return 1;
	};
	free(e as *int);
	return r + k - 7 + s - 6;
};
