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


define internal i32 @fpl.abs(i32 %arg.x) {
entry:
  %t.1 = icmp slt i32 %arg.x, 0
  br i1 %t.1, label %then.1, label %else.1
then.1:
  %t.2 = sub i32 0, %arg.x
  br label %join.1
else.1:
  br label %join.1
join.1:
  %t.3 = phi i32 [ %t.2, %then.1 ], [ %arg.x, %else.1 ]
  ret i32 %t.3
}

define internal i32 @fpl.main() {
entry:
  %t.1 = sub i32 0, 7
  %t.2 = call i32 @fpl.abs(i32 %t.1)
  %t.3 = call i32 @fpl.print_int(i32 %t.2)
  %t.4 = call i32 @fpl.abs(i32 3)
  %t.5 = call i32 @fpl.print_int(i32 %t.4)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
