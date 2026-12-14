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


define internal i32 @fpl.count_from(ptr %arg.f, i32 %arg.i, i32 %arg.n) {
entry:
  %t.1 = icmp sgt i32 %arg.i, %arg.n
  br i1 %t.1, label %then.1, label %join.1
then.1:
  ret i32 0
join.1:
  %t.2 = call i1 %arg.f(i32 %arg.i)
  br i1 %t.2, label %then.2, label %else.2
then.2:
  br label %join.2
else.2:
  br label %join.2
join.2:
  %t.3 = phi i32 [ 1, %then.2 ], [ 0, %else.2 ]
  %t.4 = add i32 %arg.i, 1
  %t.5 = call i32 @fpl.count_from(ptr %arg.f, i32 %t.4, i32 %arg.n)
  %t.6 = add i32 %t.3, %t.5
  ret i32 %t.6
}

define internal i32 @fpl.count_if(ptr %arg.f, i32 %arg.n) {
entry:
  %t.1 = call i32 @fpl.count_from(ptr %arg.f, i32 1, i32 %arg.n)
  ret i32 %t.1
}

define internal i1 @fpl.lambda.1(i32 %arg.x) {
entry:
  %t.1 = icmp eq i32 2, 0
  br i1 %t.1, label %divzero.1, label %div.1
divzero.1:
  call void @fpl_div_by_zero()
  unreachable
div.1:
  %t.2 = icmp eq i32 2, -1
  %t.3 = select i1 %t.2, i32 1, i32 2
  %t.4 = srem i32 %arg.x, %t.3
  %t.5 = icmp eq i32 %t.4, 0
  ret i1 %t.5
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.count_if(ptr @fpl.lambda.1, i32 10)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
