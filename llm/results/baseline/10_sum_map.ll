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


define internal i32 @fpl.sum_map(ptr %arg.f, i32 %arg.n) {
entry:
  %t.1 = icmp sle i32 %arg.n, 0
  br i1 %t.1, label %then.1, label %join.1
then.1:
  ret i32 0
join.1:
  %t.2 = call i32 %arg.f(i32 %arg.n)
  %t.3 = sub i32 %arg.n, 1
  %t.4 = call i32 @fpl.sum_map(ptr %arg.f, i32 %t.3)
  %t.5 = add i32 %t.2, %t.4
  ret i32 %t.5
}

define internal i32 @fpl.lambda.1(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, %arg.x
  ret i32 %t.1
}

define internal i32 @fpl.lambda.2(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, %arg.x
  %t.2 = mul i32 %t.1, %arg.x
  ret i32 %t.2
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.sum_map(ptr @fpl.lambda.1, i32 10)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  %t.3 = call i32 @fpl.sum_map(ptr @fpl.lambda.2, i32 10)
  %t.4 = call i32 @fpl.print_int(i32 %t.3)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
