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


define internal i32 @fpl.collatz_steps(i32 %arg.n) {
entry:
  %t.1 = icmp eq i32 %arg.n, 1
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = icmp eq i32 2, 0
  br i1 %t.2, label %divzero.2, label %div.2
divzero.2:
  call void @fpl_div_by_zero()
  unreachable
div.2:
  %t.3 = icmp eq i32 2, -1
  %t.4 = select i1 %t.3, i32 1, i32 2
  %t.5 = srem i32 %arg.n, %t.4
  %t.6 = icmp eq i32 %t.5, 0
  br i1 %t.6, label %then.3, label %else.3
then.3:
  %t.7 = icmp eq i32 2, 0
  br i1 %t.7, label %divzero.4, label %div.4
divzero.4:
  call void @fpl_div_by_zero()
  unreachable
div.4:
  %t.8 = icmp eq i32 2, -1
  %t.9 = select i1 %t.8, i32 1, i32 2
  %t.10 = sdiv i32 %arg.n, %t.9
  %t.11 = sub i32 0, %arg.n
  %t.12 = select i1 %t.8, i32 %t.11, i32 %t.10
  %t.13 = call i32 @fpl.collatz_steps(i32 %t.12)
  %t.14 = add i32 1, %t.13
  br label %join.3
else.3:
  %t.15 = mul i32 3, %arg.n
  %t.16 = add i32 %t.15, 1
  %t.17 = call i32 @fpl.collatz_steps(i32 %t.16)
  %t.18 = add i32 1, %t.17
  br label %join.3
join.3:
  %t.19 = phi i32 [ %t.14, %div.4 ], [ %t.18, %else.3 ]
  br label %join.1
join.1:
  %t.20 = phi i32 [ 0, %then.1 ], [ %t.19, %join.3 ]
  ret i32 %t.20
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.collatz_steps(i32 27)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
