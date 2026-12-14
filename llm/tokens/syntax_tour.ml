(* every construct of the language, for --emit-ast *)
let limit = 100

let double (x : int) : int = x * 2

let apply (f : int -> int) (x : int) : int = f x

let rec fact (n : int) : int = if n <= 1 then 1 else n * fact (n - 1)

let rec is_even (n : int) : bool = if n = 0 then true else is_odd (n - 1)
and is_odd (n : int) : bool = if n = 0 then false else is_even (n - 1)

let () =
  let x = 5 in
  let y = apply double x in
  let add = fun (a : int) (b : int) -> a + b in
  let inc = fun (n : int) -> n + 1 in
  let ok = is_even y && (y <> 0 || not true) in
  if ok then Printf.printf "%d\n" (inc (y mod 3))
  else if x > limit then Printf.printf "%d\n" 0
  else Printf.printf "%d\n" 1;
  Printf.printf "%d\n" (if ok then add (1 + 2 * 3 - -4) y else fact 3)
