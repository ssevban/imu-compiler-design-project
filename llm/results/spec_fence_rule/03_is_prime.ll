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


define internal i1 @fpl.has_divisor(i32 %arg.n, i32 %arg.d) {
entry:
  %t.1 = mul i32 %arg.d, %arg.d
  %t.2 = icmp sgt i32 %t.1, %arg.n
  br i1 %t.2, label %then.1, label %join.1
then.1:
  ret i1 false
join.1:
  %t.3 = icmp eq i32 %arg.d, 0
  br i1 %t.3, label %divzero.2, label %div.2
divzero.2:
  call void @fpl_div_by_zero()
  unreachable
div.2:
  %t.4 = icmp eq i32 %arg.d, -1
  %t.5 = select i1 %t.4, i32 1, i32 %arg.d
  %t.6 = srem i32 %arg.n, %t.5
  %t.7 = icmp eq i32 %t.6, 0
  br i1 %t.7, label %then.3, label %join.3
then.3:
  ret i1 true
join.3:
  %t.8 = add i32 %arg.d, 1
  %t.9 = call i1 @fpl.has_divisor(i32 %arg.n, i32 %t.8)
  ret i1 %t.9
}

define internal i1 @fpl.is_prime(i32 %arg.n) {
entry:
  %t.1 = call i1 @fpl.has_divisor(i32 %arg.n, i32 2)
  %t.2 = xor i1 %t.1, true
  ret i1 %t.2
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i1 @fpl.is_prime(i32 97)
  %t.2 = call i32 @fpl.print_bool(i1 %t.1)
  %t.3 = call i1 @fpl.is_prime(i32 91)
  %t.4 = call i32 @fpl.print_bool(i1 %t.3)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
