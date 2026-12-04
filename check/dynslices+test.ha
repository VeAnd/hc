// alloc(), append(), insert() a delete() nad slicy.
use strings;

fn slcount(body: str) size = {
	const src = strings::concat("type pt = struct { x: int, y: int }; ", body)!;
	defer free(src);
	return error_count(src);
};

@test fn dynamic_slices() void = {
	assert(slcount("fn f() void = { let s: []int = []; append(s, 1)!; };") == 0);
	assert(slcount("fn f() (void | nomem) = { let s: []int = []; append(s, 1)?; return void; };") == 0);
	assert(slcount("fn f() void = { let s = alloc([1, 2, 3]...)!; free(s); };") == 0);
	assert(slcount("fn f() void = { let a = [1, 2]; let s = alloc(a...)!; free(s); };") == 0);
	assert(slcount("fn f() void = { let s = alloc([1, 2], 8)!; append(s, [3, 4]...)!; };") == 0);
	assert(slcount("fn f() void = { let s: []int = []; append(s, 1)!; insert(s[0], 2)!; delete(s[0]); delete(s[0..1]); delete(s[..]); };") == 0);
	assert(slcount("fn f() void = { let s: []pt = []; append(s, pt { x = 1, y = 2 })!; };") == 0);
	assert(slcount("fn f() void = { let s = alloc([0...], 4)!; s[0] = 1; free(s); };") == 0);
	assert(slcount("fn f() void = { let p = alloc([1, 2])!; free(p); };") == 0);
	assert(slcount("fn f() void = { let s: []int = []; append(s, 1); };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; append(s, \"a\")!; };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; append(s)!; };") == 1);
	assert(slcount("fn f() void = { let a = 5; append(a, 1)!; };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; insert(s, 1)!; };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; delete(s);  };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; const x: int = append(s, 1); };") == 1);
	assert(slcount("fn f() void = { let s: []int = []; let t: []str = []; append(s, t...)!; };") == 1);
};
