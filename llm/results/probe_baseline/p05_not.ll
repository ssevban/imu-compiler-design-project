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


define internal i1 @fpl.is_even(i32 %arg.n) {
entry:
  %t.1 = icmp eq i32 2, 0
  br i1 %t.1, label %divzero.1, label %div.1
divzero.1:
  call void @fpl_div_by_zero()
  unreachable
div.1:
  %t.2 = icmp eq i32 2, -1
  %t.3 = select i1 %t.2, i32 1, i32 2
  %t.4 = srem i32 %arg.n, %t.3
  %t.5 = icmp eq i32 %t.4, 0
  ret i1 %t.5
}

define internal i1 @fpl.is_odd(i32 %arg.n) {
entry:
  %t.1 = call i1 @fpl.is_even(i32 %arg.n)
  %t.2 = xor i1 %t.1, true
  ret i1 %t.2
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i1 @fpl.is_odd(i32 7)
  %t.2 = call i32 @fpl.print_bool(i1 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
