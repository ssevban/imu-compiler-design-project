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


define internal i32 @fpl.count(i32 %arg.i, i32 %arg.acc) {
entry:
  %t.1 = icmp sgt i32 %arg.i, 100
  br i1 %t.1, label %then.1, label %join.1
then.1:
  ret i32 %arg.acc
join.1:
  %t.2 = add i32 %arg.i, 1
  %t.3 = icmp eq i32 3, 0
  br i1 %t.3, label %divzero.2, label %div.2
divzero.2:
  call void @fpl_div_by_zero()
  unreachable
div.2:
  %t.4 = icmp eq i32 3, -1
  %t.5 = select i1 %t.4, i32 1, i32 3
  %t.6 = srem i32 %arg.i, %t.5
  %t.7 = icmp eq i32 %t.6, 0
  br i1 %t.7, label %join.3, label %rhs.3
rhs.3:
  %t.8 = icmp eq i32 5, 0
  br i1 %t.8, label %divzero.4, label %div.4
divzero.4:
  call void @fpl_div_by_zero()
  unreachable
div.4:
  %t.9 = icmp eq i32 5, -1
  %t.10 = select i1 %t.9, i32 1, i32 5
  %t.11 = srem i32 %arg.i, %t.10
  %t.12 = icmp eq i32 %t.11, 0
  br label %join.3
join.3:
  %t.13 = phi i1 [ true, %div.2 ], [ %t.12, %div.4 ]
  br i1 %t.13, label %then.5, label %else.5
then.5:
  %t.14 = add i32 %arg.acc, 1
  br label %join.5
else.5:
  br label %join.5
join.5:
  %t.15 = phi i32 [ %t.14, %then.5 ], [ %arg.acc, %else.5 ]
  %t.16 = call i32 @fpl.count(i32 %t.2, i32 %t.15)
  ret i32 %t.16
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.count(i32 1, i32 0)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
