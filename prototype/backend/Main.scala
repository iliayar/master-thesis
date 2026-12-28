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
      val program = Decoder.decode(Files.readString(Path.of(args(0))))
      Files.writeString(Path.of(args(1)), Cangjie.render(program))
      if (program.hasMacros) {
        Files.deleteIfExists(Path.of(args(2)))
        System.err.println("Preserved opaque verification macros; no Viper program generated.")
      } else {
        Files.writeString(Path.of(args(2)), Viper.render(program))
      }
    } catch {
      case NonFatal(e) =>
        System.err.println(s"${args(0)}: ${e.getMessage}")
        sys.exit(1)
    }
  }
}
