// Palette — PC-98 風の固定 16 色。ゲーム側(scene.json / chara.json の "@名前"・床)は
// 必ずここから引く。ui.json 側は assets/palette.json(同じ 16 色)を paletteFile で参照し、
// 値のずれは TestPalette が検査する。

mod Palette {
    use Util.Json.Json
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    pub def black(): Color   = rgb(0.000, 0.000, 0.067)
    pub def navy(): Color    = rgb(0.000, 0.000, 0.533)
    pub def blue(): Color    = rgb(0.133, 0.267, 0.800)
    pub def cyan(): Color    = rgb(0.000, 0.667, 0.667)
    pub def aqua(): Color    = rgb(0.333, 0.867, 0.800)
    pub def green(): Color   = rgb(0.000, 0.667, 0.267)
    pub def lime(): Color    = rgb(0.400, 0.867, 0.267)
    pub def red(): Color     = rgb(0.800, 0.133, 0.133)
    pub def orange(): Color  = rgb(0.867, 0.467, 0.133)
    pub def yellow(): Color  = rgb(0.933, 0.867, 0.267)
    pub def magenta(): Color = rgb(0.800, 0.267, 0.667)
    pub def pink(): Color    = rgb(0.933, 0.533, 0.800)
    pub def purple(): Color  = rgb(0.400, 0.267, 0.667)
    pub def gray(): Color    = rgb(0.533, 0.533, 0.667)
    pub def silver(): Color  = rgb(0.800, 0.800, 0.867)
    pub def white(): Color   = rgb(0.933, 0.933, 1.000)

    /// scene.json の "@名前" をここへ引き当てる(未知の名前は None — 呼び手が loud に断る)。
    pub def resolve(name: String): Option[Color] =
        match name {
            case "black"   => Some(black())
            case "navy"    => Some(navy())
            case "blue"    => Some(blue())
            case "cyan"    => Some(cyan())
            case "aqua"    => Some(aqua())
            case "green"   => Some(green())
            case "lime"    => Some(lime())
            case "red"     => Some(red())
            case "orange"  => Some(orange())
            case "yellow"  => Some(yellow())
            case "magenta" => Some(magenta())
            case "pink"    => Some(pink())
            case "purple"  => Some(purple())
            case "gray"    => Some(gray())
            case "silver"  => Some(silver())
            case "white"   => Some(white())
            case _         => None
        }

    /// JSON のキー(値は "@名前")をここから引く。scene / chara の色は 16 色に固定する。
    pub def colorAt(key: String, m: Map[String, Json]): Result[JsonError, Color] =
        forM (
            s <- (JsonCompat.getAtKey(Root, key, m): Result[JsonError, String]);
            c <- if (String.startsWith(prefix = "@", s))
                     resolve(String.drop(1, s)) |> Option.toOk(JsonCompat.jsonError(Root,
                         Set#{"${key}: unknown palette color '${s}' (defined: ${names()})"}))
                 else Err(JsonCompat.jsonError(Root, Set#{"${key} must be \"@名前\" (16 色パレットに固定)"}))
        ) yield c

    pub def names(): String =
        "black, navy, blue, cyan, aqua, green, lime, red, orange, yellow, magenta, pink, purple, gray, silver, white"

    def rgb(r: Float64, g: Float64, b: Float64): Color =
        { r = Float64.truncateToFloat32(r),
          g = Float64.truncateToFloat32(g),
          b = Float64.truncateToFloat32(b) }
}
