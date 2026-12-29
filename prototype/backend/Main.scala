package fcj

import java.nio.file.{Files, Path}
import scala.util.control.NonFatal
import spray.json._

object Main {
  // Re-emit only agent-owned clauses. The frontend parses them again and
  // decides whether each edit is legal in the new source.
  private def edits(program: FormalCangjie.Program): JsObject = {
    val items = for {
      f <- program.functions.iterator
      a <- f.allAnnotations
      key <- a.agentSite.iterator
    } yield {
      require(key.startsWith(f.name + ":"), s"invalid agent site on ${f.name}")
      key -> JsObject("kind" -> JsString(a.name), "payload" -> JsString(SpecSource.clause(a.tree)))
    }
    val helpers = for {
      f <- program.pure.iterator
      key <- f.agentSite.iterator
    } yield key -> JsObject("kind" -> JsString("Pure"), "payload" -> JsString(SpecSource.pure(f, program.model.flatMap(_.bound))))
    val grouped = (helpers ++ items).toVector.groupMap(_._1)(_._2)
    JsObject(grouped.iterator.map { case (site, entries) => site -> JsArray(entries) }.toMap)
  }

  def main(args: Array[String]): Unit = {
    def reportModel(program: FormalCangjie.Program): Unit = {
      program.model.foreach(m => System.err.println(
        s"Conditional client check: assuming ${m.pkg}.${m.tpe} contracts${m.boundAssumption}, not verifying their implementation."))
    }
    val fromStdin = args.length == 1 && Set("--view", "--view-viper", "--erase", "--edits")(args(0))
    if (!fromStdin && args.length != 3) {
      System.err.println("usage: fcj.Main input.fcj.json output.cj output.vpr | fcj.Main (--view|--view-viper|--erase|--edits) < input.fcj.json")
      sys.exit(2)
    }
    try {
      if (fromStdin) {
        val program = Decoder.decode(scala.io.Source.stdin.mkString)
        print(args(0) match {
          case "--view" => Cangjie.render(program)
          case "--erase" => Cangjie.render(program, erase = true)
          case "--view-viper" =>
            reportModel(program)
            Viper.render(program)
          case "--edits" => edits(program).compactPrint
        })
        return
      }
      val source = Files.readString(Path.of(args(0)))
      val viper = Path.of(args(2))
      // Failed decoding or lowering must not leave stale verification input.
      Files.deleteIfExists(viper)
      val program = Decoder.decode(source)
      reportModel(program)
      Files.writeString(Path.of(args(1)), Cangjie.render(program))
      Files.writeString(viper, Viper.render(program))
    } catch {
      case NonFatal(e) =>
        System.err.println(s"${args(0)}: ${e.getMessage}")
        sys.exit(1)
    }
  }
}
