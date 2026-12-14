let double (x : int) : int = x * 2
let square (x : int) : int = x * x
let pick (big : bool) (x : int) : int = (if big then square else double) x
let compose_apply (f : int -> int) (g : int -> int) (x : int) : int = f (g x)
let twice_value = double

let () =
  Printf.printf "%d\n" (pick true 5);
  Printf.printf "%d\n" (pick false 5);
  Printf.printf "%d\n" (compose_apply square double 3);
  let h = fun (n : int) -> n - 1 in
  Printf.printf "%d\n" (compose_apply h twice_value 10);
  Printf.printf "%d\n" (twice_value 21)
