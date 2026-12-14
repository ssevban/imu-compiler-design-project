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


define internal i32 @fpl.sum_digits(i32 %arg.n) {
entry:
  %t.1 = icmp slt i32 %arg.n, 10
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = icmp eq i32 10, 0
  br i1 %t.2, label %divzero.2, label %div.2
divzero.2:
  call void @fpl_div_by_zero()
  unreachable
div.2:
  %t.3 = icmp eq i32 10, -1
  %t.4 = select i1 %t.3, i32 1, i32 10
  %t.5 = srem i32 %arg.n, %t.4
  %t.6 = icmp eq i32 10, 0
  br i1 %t.6, label %divzero.3, label %div.3
divzero.3:
  call void @fpl_div_by_zero()
  unreachable
div.3:
  %t.7 = icmp eq i32 10, -1
  %t.8 = select i1 %t.7, i32 1, i32 10
  %t.9 = sdiv i32 %arg.n, %t.8
  %t.10 = sub i32 0, %arg.n
  %t.11 = select i1 %t.7, i32 %t.10, i32 %t.9
  %t.12 = call i32 @fpl.sum_digits(i32 %t.11)
  %t.13 = add i32 %t.5, %t.12
  br label %join.1
join.1:
  %t.14 = phi i32 [ %arg.n, %then.1 ], [ %t.13, %div.3 ]
  ret i32 %t.14
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.sum_digits(i32 98765)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
