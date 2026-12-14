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


define internal i32 @fpl.lambda.1(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, %arg.x
  ret i32 %t.1
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.lambda.1(i32 9)
  %t.2 = call i32 @fpl.lambda.1(i32 4)
  %t.3 = add i32 %t.1, %t.2
  %t.4 = call i32 @fpl.print_int(i32 %t.3)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
