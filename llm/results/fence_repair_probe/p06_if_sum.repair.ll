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


define internal i32 @fpl.count_true(i1 %arg.a, i1 %arg.b, i1 %arg.c) {
entry:
  br i1 %arg.a, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  br label %join.1
join.1:
  %t.1 = phi i32 [ 1, %then.1 ], [ 0, %else.1 ]
  br i1 %arg.b, label %then.2, label %else.2
then.2:
  br label %join.2
else.2:
  br label %join.2
join.2:
  %t.2 = phi i32 [ 1, %then.2 ], [ 0, %else.2 ]
  %t.3 = add i32 %t.1, %t.2
  br i1 %arg.c, label %then.3, label %else.3
then.3:
  br label %join.3
else.3:
  br label %join.3
join.3:
  %t.4 = phi i32 [ 1, %then.3 ], [ 0, %else.3 ]
  %t.5 = add i32 %t.3, %t.4
  ret i32 %t.5
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.count_true(i1 true, i1 false, i1 true)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
