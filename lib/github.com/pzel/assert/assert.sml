signature ASSERT = sig
  type testresult = (string * bool)
  type tcase
  type assertion
  type 'a show

  val It : string -> (unit -> assertion) -> tcase
  val T : (unit -> assertion) -> tcase
  val Pending : string -> (unit -> assertion) -> tcase
  val succeed : string -> assertion
  val flunk : string -> assertion

  val ==  : (''a * ''a)             -> assertion
  val === : (''a * ''a) -> ''a show -> assertion
  val eq  : ''a show -> (''a * ''a) -> assertion
  val equal : ('a * 'a -> bool) -> ('a show) -> ('a * 'a) -> assertion

  val =/=  : (''a * ''a)             -> assertion
  val =//= : (''a * ''a) -> ''a show -> assertion
  val neq  : ''a show -> (''a * ''a) -> assertion
  val unequal : ('a * 'a -> bool) -> ('a show) -> ('a * 'a) -> assertion

  val != : (exn * (unit -> 'z))      -> assertion

  val =?= : (''a * ''a) -> ''a
  val =??= : (''a * ''a) -> ''a show -> ''a

  val all : (unit -> assertion) list -> assertion

  val runTest : tcase -> testresult
  val runTests : tcase list -> unit
  val runTestsWith : tcase list -> string list -> unit;

  (* stateful, io-full interface *)
  val addTests : string -> tcase list -> unit
  val runKnownTests : unit -> unit;
end


structure Assert = struct


datatype Assertee = Pair of string * string
                  | Message of string

exception TestOK of Assertee
exception TestErr of Assertee
datatype assertion = RAISES of unit
infixr 2 == ===
infixr 2 =/= =//=
infixr 2 =?= =??=
infixr 2 !=

fun return (a: 'a) : assertion = RAISES (ignore a)

type testresult = (string * bool)
type 'a show = ('a -> string)
datatype tcase = TC of (string * (unit -> assertion))

fun succeed (msg : string) : assertion =
  return (raise TestOK (Message msg))

fun flunk (msg : string) : assertion =
  return (raise TestErr (Message msg))

fun It desc t = TC(desc, t)
fun T t = TC("", t)
fun Pending desc _ = TC(desc, fn () => succeed "PENDING")

fun eq show (left : ''a, right: ''a) : assertion =
  return (if left <> right
          then raise TestErr (Pair(show left, show right))
          else raise TestOK (Pair(show left, show right)))

fun neq show (left : ''a, right: ''a) : assertion =
  return (if left = right
          then raise TestErr (Pair (show left, show right))
          else raise TestOK (Pair (show left, show right)))

fun equal check show (left : 'a, right: 'a) : assertion =
  return (if not (check(left,right))
          then raise TestErr (Pair (show left, show right))
          else raise TestOK (Pair (show left, show right)))

fun unequal check show (left : 'a, right: 'a) : assertion =
  return (if check(left,right)
          then raise TestErr (Pair (show left, show right))
          else raise TestOK (Pair (show left, show right)))

fun defaultShow (_ : 'a) : string =
  "?"

fun (left : ''a) == (right : ''a) : assertion =
  eq defaultShow (left, right)

fun (left : ''a) === (right : ''a) : (''a show -> assertion) =
  fn show => eq show (left, right)

fun (left : ''a) =/= (right : ''a) : assertion =
  neq defaultShow (left, right)

fun (left : ''a) =//= (right : ''a) : (''a show -> assertion) =
  fn show => neq show (left, right)

fun (expected : exn) != (f : (unit -> 'z)) : assertion =
  (return (ignore(f())
           handle e => let val (exp, got) = (exnMessage expected, exnMessage e);
                           fun fmt e = "exception "^ e;
                       in if exp = got
                          then raise TestOK (Pair (fmt exp, fmt got))
                          else raise TestErr (Pair (fmt exp, fmt got))
                       end);
   (* We ran left() without any errors, even though we expected them.
        This makes the current test case a failure. *)
   raise TestErr (Message ("failed to raise "^exnMessage expected)))


fun (left : ''a) =??= (right: ''a) =
  fn show =>
     if left = right
     then left
     else raise TestErr (Pair("=??= "^ show left, "=??= "^show right))

fun (left : ''a) =?= (right : ''a) : ''a =
  (left =??= right) defaultShow

fun all ls =
  return(app (fn a => ignore(a ()) handle TestOK _ => ()) ls;
         raise TestOK(Message "all passed"))

fun panic s = ( TextIO.output(TextIO.stdErr, "ASSERT.SML ERROR: "^s^"\n")
              ; TextIO.flushOut TextIO.stdErr
              ; OS.Process.exit(OS.Process.failure)
              ; raise Fail "Panic")

fun runTest ((TC (desc,f)) : tcase) : testresult =
  let fun fmt (result, data) =
        String.concat([result, " ", desc, "\n\t", data, "\n"]);
      fun ppExn (e : exn) : string = "exception " ^ exnMessage e;
      fun sentinel () : testresult =
        (* If this value is ever seen, it means the testcase `f` was
               constructed in a way that defeats the type system. (i.e. the
               test was somehow not wrapped in RAISES f.)

               We can't remove it outright from the code, as the in-clause
               needs to be nominally typed `testresult`, while `f` is typed
               `assertion`.
         *)
        (panic "INTERNAL ERROR: Testcase ran without an assertion"
        ; ("", false))
  in (f (); sentinel())
     handle TestOK(Pair(a,b)) =>  (fmt ("OK",  "left:  "^a^"\n\tright: "^b), true)
          | TestOK(Message m) =>  (fmt ("OK",  "msg:  <"^m^">"), true)
          | TestErr(Pair(a,b)) => (fmt ("FAILED", "left:  "^a^"\n\tright: "^b), false)
          | TestErr(Message m) => (fmt ("FAILED", "msg:  <"^m^">"), false)
          | exn =>                (fmt ("ERROR", ppExn exn), false)
  end;


fun runTestVerbose (t as (TC (desc,_)) : tcase) : testresult =
  (print ("Testing: '"^desc^"'\n"); runTest t)

fun runTestProgress (t : tcase) : testresult =
  (runTest t before print ".")

type opts = {
  verbose : bool,
  progress: bool,
  filter: string list,
  exclude: string list
}

fun findTail (pred : string -> bool) [] = []
  | findTail pred (a::b::c) = if (pred a) then b::c else findTail pred (b::c)
  | findTail pred (a::[]) = if (pred a)
                            then panic ("Missing argument value for argument: "^a)
                            else []

fun parseArgs (args : string list) : opts =
  let fun eql (s: ''a) = fn t => s = t
      val filterStrings = (case findTail (eql "--filter") args
                            of (s::_) => [s]
                            |  _ => [])
      val excludeStrings = (case findTail (eql "--exclude") args
                             of (s::_) => [s]
                             |  _ => [])
      val verbose = List.exists (eql "--verbose") args
                    orelse (not (null filterStrings))
      val progress = List.exists (eql "--progress") args
                     andalso (not verbose)
  in {verbose=verbose,
      progress=progress,
      filter=filterStrings,
      exclude=excludeStrings}
  end

fun runTestsWith (allTests: tcase list) (cmdLineOptions: string list) : unit = let
  val opts as {verbose,filter,exclude,progress} = parseArgs cmdLineOptions
  fun reject f l = List.filter (not o f) l
  fun matches set = fn (TC(n,_)) => List.exists (fn s => String.isSubstring s n) set
  val filteredTests = if (null filter) then allTests
                      else List.filter (matches filter) allTests
  val tests = if (null exclude) then filteredTests
              else reject (matches exclude) filteredTests
  val _ = if null tests
          then panic "No test cases selected, failing suite."
          else ()
  val results = map (if verbose
                     then runTestVerbose
                     else if progress
                     then runTestProgress
                     else runTest) tests
  val errors = List.filter (fn (_, n) => not n) results
  val successes = List.filter (fn (_, n) => n) results
  val error_count = length errors
  val test_count = length results
  val p = fn s => ignore(print (s ^"\n"))
  val i = Int.toString
  val error_ratio = concat [i error_count, "/", i test_count]
  val success_ratio = concat [i test_count, "/", i test_count]
in
  if error_count = 0
  then (p "";
        if verbose then app (p o #1) successes else ();
        p ("ALL TESTS PASSED: " ^ success_ratio))
  else (p "";
        if verbose then app (p o #1) successes else ();
        app (p o #1) errors;
        p ("\nTESTS FAILED: " ^ error_ratio ^ "\n");
        OS.Process.exit(OS.Process.failure))
end

fun runTests tests = runTestsWith tests (CommandLine.arguments())

local
  val testDB : tcase list ref = ref []
in

fun addTests ctx ts =
  testDB := (!testDB) @ (map (fn (TC(desc, f)) => TC(ctx ^ ": " ^ desc, f)) ts)

fun runKnownTests () =
  runTestsWith (!testDB) (CommandLine.arguments());

end (* local *)

end : ASSERT
