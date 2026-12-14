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


define internal i1 @fpl.has_factor(i32 %arg.n, i32 %arg.d) {
entry:
  %t.1 = mul i32 %arg.d, %arg.d
  %t.2 = icmp sgt i32 %t.1, %arg.n
  br i1 %t.2, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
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
  br i1 %t.7, label %then.3, label %else.3
then.3:
  br label %join.3
else.3:
  %t.8 = add i32 %arg.d, 1
  %t.9 = call i1 @fpl.has_factor(i32 %arg.n, i32 %t.8)
  br label %join.3
join.3:
  %t.10 = phi i1 [ true, %then.3 ], [ %t.9, %else.3 ]
  br label %join.1
join.1:
  %t.11 = phi i1 [ false, %then.1 ], [ %t.10, %join.3 ]
  ret i1 %t.11
}

define internal i1 @fpl.is_prime(i32 %arg.n) {
entry:
  %t.1 = icmp slt i32 %arg.n, 2
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = call i1 @fpl.has_factor(i32 %arg.n, i32 2)
  %t.3 = xor i1 %t.2, true
  br label %join.1
join.1:
  %t.4 = phi i1 [ false, %then.1 ], [ %t.3, %else.1 ]
  ret i1 %t.4
}

define internal i32 @fpl.count_primes(i32 %arg.i, i32 %arg.acc) {
entry:
  %t.1 = icmp sge i32 %arg.i, 100
  br i1 %t.1, label %then.1, label %else.1
then.1:
  br label %join.1
else.1:
  %t.2 = add i32 %arg.i, 1
  %t.3 = call i1 @fpl.is_prime(i32 %arg.i)
  br i1 %t.3, label %then.2, label %else.2
then.2:
  %t.4 = add i32 %arg.acc, 1
  br label %join.2
else.2:
  br label %join.2
join.2:
  %t.5 = phi i32 [ %t.4, %then.2 ], [ %arg.acc, %else.2 ]
  %t.6 = call i32 @fpl.count_primes(i32 %t.2, i32 %t.5)
  br label %join.1
join.1:
  %t.7 = phi i32 [ %arg.acc, %then.1 ], [ %t.6, %join.2 ]
  ret i32 %t.7
}

define internal i32 @fpl.main() {
entry:
  %t.1 = call i32 @fpl.count_primes(i32 0, i32 0)
  %t.2 = call i32 @fpl.print_int(i32 %t.1)
  ret i32 0
}

define i32 @main() {
entry:
  %t.1 = call i32 @fpl.main()
  ret i32 0
}
