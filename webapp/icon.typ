// Source for icon-192.png and icon-512.png (the web app manifest icons). Regenerate from webapp/:
//   typst compile --format png --ppi 72 icon.typ icon-192.png
//   typst compile --format png --ppi 192 icon.typ icon-512.png
// Full-bleed square; artwork stays inside the central 80% maskable safe zone.
#set page(width: 192pt, height: 192pt, margin: 0pt, fill: rgb("#355748"))
#place(top + left, dx: 54pt, dy: 42pt,
  polygon(fill: rgb("#fffcf7"),
    (0pt, 0pt), (64pt, 0pt), (84pt, 20pt), (84pt, 108pt), (0pt, 108pt)))
#place(top + left, dx: 118pt, dy: 42pt,
  polygon(fill: rgb("#dedfd3"), (0pt, 0pt), (20pt, 20pt), (0pt, 20pt)))
#for (i, w) in ((0, 48pt), (1, 56pt), (2, 40pt)) {
  place(top + left, dx: 68pt, dy: 76pt + i * 14pt,
    rect(width: w, height: 5pt, radius: 2.5pt, fill: rgb("#c9cfc2")))
}
#place(top + left, dx: 0pt, dy: 0pt,
  curve(stroke: (paint: rgb("#995336"), thickness: 9pt, cap: "round", join: "round"),
    curve.move((92pt, 128pt)), curve.line((104pt, 140pt)), curve.line((126pt, 114pt))))
