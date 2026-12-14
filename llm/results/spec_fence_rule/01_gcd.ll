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


define internal i32 @fpl.gcd(i32 %arg.a, i32 %arg.b) {
entry:
  %t.1 = icmp eq i32 %arg.b, 0
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = icmp eq i32 %arg.b, 0
  br i1 %t.2, label %divzero.2, label %div.2
divzero.2:
  call void @fpl_div_by_zero()
  unreachable
div.2:
  %t.3 = icmp eq i32 %arg.b, -1
  %t.4 = select i1 %t.3, i32 1, i32 %arg.b
  %t.5 = srem i32 %arg.a, %t.4
  %t.6 = call i32 @fpl.gcd(i32 %arg.b, i32 %t.5)
  br label %join.1
join.1:
  %t.7 = phi i32 [ %arg.a, %then.1 ], [ %t.6, %div.2 ]
  ret i32 %t.7
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.gcd(i32 1071, i32 462)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
