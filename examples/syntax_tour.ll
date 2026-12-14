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

@fpl.val.limit = internal global i32 0

define internal i32 @fpl.double(i32 %arg.x) {
entry:
  %t.1 = mul i32 %arg.x, 2
  ret i32 %t.1
}

define internal i32 @fpl.apply(ptr %arg.f, i32 %arg.x) {
entry:
  %t.1 = call i32 %arg.f(i32 %arg.x)
  ret i32 %t.1
}

define internal i32 @fpl.fact(i32 %arg.n) {
entry:
  %t.1 = icmp sle i32 %arg.n, 1
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = sub i32 %arg.n, 1
  %t.3 = call i32 @fpl.fact(i32 %t.2)
  %t.4 = mul i32 %arg.n, %t.3
  br label %join.1
join.1:
  %t.5 = phi i32 [ 1, %then.1 ], [ %t.4, %else.1 ]
  ret i32 %t.5
}

define internal i1 @fpl.is_even(i32 %arg.n) {
entry:
  %t.1 = icmp eq i32 %arg.n, 0
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = sub i32 %arg.n, 1
  %t.3 = call i1 @fpl.is_odd(i32 %t.2)
  br label %join.1
join.1:
  %t.4 = phi i1 [ true, %then.1 ], [ %t.3, %else.1 ]
  ret i1 %t.4
}

define internal i1 @fpl.is_odd(i32 %arg.n) {
entry:
  %t.1 = icmp eq i32 %arg.n, 0
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = sub i32 %arg.n, 1
  %t.3 = call i1 @fpl.is_even(i32 %t.2)
  br label %join.1
join.1:
  %t.4 = phi i1 [ false, %then.1 ], [ %t.3, %else.1 ]
  ret i1 %t.4
}

define internal i32 @fpl.lambda.1(i32 %arg.a, i32 %arg.b) {
entry:
  %t.1 = add i32 %arg.a, %arg.b
  ret i32 %t.1
}

define internal i32 @fpl.lambda.2(i32 %arg.n) {
entry:
  %t.1 = add i32 %arg.n, 1
  ret i32 %t.1
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.apply(ptr @fpl.double, i32 5)
  %t.2 = call i1 @fpl.is_even(i32 %t.1)
  br i1 %t.2, label %rhs.1, label %join.1
rhs.1:
  %t.3 = icmp ne i32 %t.1, 0
  br i1 %t.3, label %join.2, label %rhs.2
rhs.2:
  %t.4 = xor i1 true, true
  br label %join.2
join.2:
  %t.5 = phi i1 [ true, %rhs.1 ], [ %t.4, %rhs.2 ]
  br label %join.1
join.1:
  %t.6 = phi i1 [ false, %entry ], [ %t.5, %join.2 ]
  br i1 %t.6, label %then.3, label %else.3
then.3:
  %t.7 = icmp eq i32 3, 0
  br i1 %t.7, label %divzero.4, label %div.4
divzero.4:
  call void @fpl_div_by_zero()
  unreachable
div.4:
  %t.8 = icmp eq i32 3, -1
  %t.9 = select i1 %t.8, i32 1, i32 3
  %t.10 = srem i32 %t.1, %t.9
  %t.11 = call i32 @fpl.lambda.2(i32 %t.10)
  %t.12 = call i32 @fpl.print_int(i32 %t.11)
  br label %join.3
else.3:
  %t.13 = load i32, ptr @fpl.val.limit
  %t.14 = icmp sgt i32 5, %t.13
  br i1 %t.14, label %then.5, label %else.5
then.5:
  %t.15 = call i32 @fpl.print_int(i32 0)
  br label %join.5
else.5:
  %t.16 = call i32 @fpl.print_int(i32 1)
  br label %join.5
join.5:
  br label %join.3
join.3:
  br i1 %t.6, label %then.6, label %else.6
then.6:
  %t.17 = mul i32 2, 3
  %t.18 = add i32 1, %t.17
  %t.19 = sub i32 0, 4
  %t.20 = sub i32 %t.18, %t.19
  %t.21 = call i32 @fpl.lambda.1(i32 %t.20, i32 %t.1)
  br label %join.6
else.6:
  %t.22 = call i32 @fpl.fact(i32 3)
  br label %join.6
join.6:
  %t.23 = phi i32 [ %t.21, %then.6 ], [ %t.22, %else.6 ]
  %t.24 = call i32 @fpl.print_int(i32 %t.23)
  ret i32 0
}

define i32 @main() {
entry:
  store i32 100, ptr @fpl.val.limit
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
