val passingTests = [
  It "asserts on int equality" (fn() => 3 + 3 == 6)
 ,It "asserts on int inequality" (fn() => 3 + 3 =/= 7)
 ,It "asserts on record equality" (fn() => {a=1} == {a=1})
 ,Pending "should never run" (
    fn()=> String.sub("", 234) == #"X") (* will not be eval'd *)
 ,It "all successful tests are equivalent to a pass" (
    fn()=> all[fn() => 2 == 2, fn()=> 3 == 3, fn()=> 4 == 4])
];

val failingTests = [
  It "fails int equality when not equal" (fn () => 3 + 2 == 4)
 ,It "fails int inequality when equal" (fn () => 2 + 2 =/= 4)
 ,It "fails record equality when values differ"
     (fn ()=> {a = "a", b=2} == {a = "A", b=3})
 ,It "explicit failure test" (fn ()=> flunk  "this should never happen")
 ,It "a singe failure in all() is equivalent to a failure" (
    fn ()=> all[fn() => 1==1, fn()=> 2==3, fn()=> 4==4])
];

fun main () =
  runTestsWith (passingTests @ failingTests) (CommandLine.arguments())

(* the default is to test with mlton *)
val _ = main ();
