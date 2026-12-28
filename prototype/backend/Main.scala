package fcj

import java.nio.file.{Files, Path}
import scala.util.control.NonFatal

object Main {
  def main(args: Array[String]): Unit = {
    if (args.length != 3) {
      System.err.println("usage: fcj.Main input.fcj.json output.cj output.vpr")
      sys.exit(2)
    }
    try {
      val source = Files.readString(Path.of(args(0)))
      val viper = Path.of(args(2))
      // Neither invalid IR nor an annotated program may leave stale verification input.
      Files.deleteIfExists(viper)
      val program = Decoder.decode(source)
      Files.writeString(Path.of(args(1)), Cangjie.render(program))
      if (program.hasMacros) {
        System.err.println("Specifications type-checked but not verified; no Viper program generated.")
      } else {
        Files.writeString(viper, Viper.render(program))
      }
    } catch {
      case NonFatal(e) =>
        System.err.println(s"${args(0)}: ${e.getMessage}")
        sys.exit(1)
    }
  }
}
