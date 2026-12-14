declare i32 @fpl_print_int(i32)
declare i32 @fpl_print_bool(i32)
declare void @fpl_div_by_zero() noreturn

define internal i32 @fpl.print_int(i32 %x) {
entry:
  %r = call i32 @fpl_print_int(i32 %x)
  ret i32 %r
}

define internal i32 @fpl.print_bool(i1 %b) {
entry:
  %w = zext i1 %b to i32
  %r = call i32 @fpl_print_bool(i32 %w)
  ret i32 %r
}

@fpl.val.twice_value = internal global ptr null

define internal i32 @fpl.double(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, 2
  ret i32 %t.1
}

define internal i32 @fpl.square(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, %arg.x
  ret i32 %t.1
}

define internal i32 @fpl.pick(i1 %arg.big, i32 %arg.x) {
entry:
  br i1 %arg.big, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  br label %join.1
join.1:
  %t.1 = phi ptr [ @fpl.square, %then.1 ], [ @fpl.double, %else.1 ]
  %t.2 = call i32 %t.1(i32 %arg.x)
  ret i32 %t.2
}

define internal i32 @fpl.compose_apply(ptr %arg.f, ptr %arg.g, i32 %arg.x) {
entry:
  %t.1 = call i32 %arg.g(i32 %arg.x)
  %t.2 = call i32 %arg.f(i32 %t.1)
  ret i32 %t.2
}

define internal i32 @fpl.lambda.1(i32 %arg.n) {
entry:
  %t.1 = sub i32 %arg.n, 1
  ret i32 %t.1
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.pick(i1 true, i32 5)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  %t.3 = call i32 @fpl.pick(i1 false, i32 5)
  %t.4 = call i32 @fpl.print_int(i32 %t.3)
  %t.5 = call i32 @fpl.compose_apply(ptr @fpl.square, ptr @fpl.double, i32 3)
  %t.6 = call i32 @fpl.print_int(i32 %t.5)
  %t.7 = load ptr, ptr @fpl.val.twice_value
  %t.8 = call i32 @fpl.compose_apply(ptr @fpl.lambda.1, ptr %t.7, i32 10)
  %t.9 = call i32 @fpl.print_int(i32 %t.8)
  %t.10 = load ptr, ptr @fpl.val.twice_value
  %t.11 = call i32 %t.10(i32 21)
  %t.12 = call i32 @fpl.print_int(i32 %t.11)
  ret i32 0
}

define i32 @main() {
entry:
  store ptr @fpl.double, ptr @fpl.val.twice_value
  %t.1 = call i32 @fpl.main()
  ret i32 %t.1
}
