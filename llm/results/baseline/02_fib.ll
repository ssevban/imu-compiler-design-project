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


define internal i32 @fpl.fib(i32 %arg.n) {
entry:
  %t.1 = icmp eq i32 %arg.n, 0
  br i1 %t.1, label %then.1, label %join.1
then.1:
  ret i32 0
join.1:
  %t.2 = icmp eq i32 %arg.n, 1
  br i1 %t.2, label %then.2, label %join.2
then.2:
  ret i32 1
join.2:
  %t.3 = sub i32 %arg.n, 1
  %t.4 = call i32 @fpl.fib(i32 %t.3)
  %t.5 = sub i32 %arg.n, 2
  %t.6 = call i32 @fpl.fib(i32 %t.5)
  %t.7 = add i32 %t.4, %t.6
  ret i32 %t.7
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.fib(i32 20)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
