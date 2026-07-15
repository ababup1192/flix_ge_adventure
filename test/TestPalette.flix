// TestPalette — assets/palette.json(ui.json の paletteFile)と src/Palette.flix の
// 16 色が同じ値であることを固定する(ずれたらここで気づく)。
mod TestPalette {
    use Util.Json.Json
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    /// 16 色の名前と Palette.flix の値の対応表(palette.json 側の期待値)。
    def expected(): List[(String, Color)] =
        ("black", Palette.black()) :: ("navy", Palette.navy()) :: ("blue", Palette.blue())
            :: ("cyan", Palette.cyan()) :: ("aqua", Palette.aqua()) :: ("green", Palette.green())
            :: ("lime", Palette.lime()) :: ("red", Palette.red()) :: ("orange", Palette.orange())
            :: ("yellow", Palette.yellow()) :: ("magenta", Palette.magenta()) :: ("pink", Palette.pink())
            :: ("purple", Palette.purple()) :: ("gray", Palette.gray()) :: ("silver", Palette.silver())
            :: ("white", Palette.white()) :: Nil

    /// palette.json の name の rgb 配列([r, g, b])を取り出す。
    def rgbAt(name: String, top: Map[String, Json]): Result[JsonError, List[Float64]] =
        forM (
            o   <- (JsonCompat.getAtKey(Root, name, top): Result[JsonError, Map[String, Json]]);
            rgb <- (JsonCompat.getAtKey(Root, "rgb", o): Result[JsonError, List[Float64]])
        ) yield rgb

    /// Float32(コード側)と Float64(JSON 側)を誤差 0.001 以内で比べる。
    def near(a: Float32, b: Float64): Bool =
        Float64.abs(Float32.toFloat64(a) - b) < 0.001

    /// 1 色ぶんの照合。ずれや読み損ねは説明の 1 行、一致は None。
    def mismatch(top: Map[String, Json], entry: (String, Color)): Option[String] =
        let (name, c) = entry;
        match rgbAt(name, top) {
            case Err(e) => Some("${name}: ${JsonCompat.describe(e)}")
            case Ok(r :: g :: b :: Nil) =>
                if (near(c#r, r) and near(c#g, g) and near(c#b, b)) None
                else Some("${name}: palette.json [${r}, ${g}, ${b}] != Palette.flix")
            case Ok(_) => Some("${name}: rgb must be [r, g, b]")
        }

    @Test
    def testPaletteJsonMatchesPaletteFlix(): Unit \ {Assert, IO} =
        let report = run {
            match JsonCompat.readJson("assets/palette.json")
                      |> Result.flatMap(json -> JsonCompat.asObject("palette", json)) {
                case Err(e)  => JsonCompat.describe(e) :: Nil
                case Ok(top) => expected() |> List.filterMap(entry -> mismatch(top, entry))
            }
        } with Fs.FileRead.runWithIO;
        Assert.assertEq(expected = (Nil: List[String]), report)

    @Test
    def testPaletteJsonHasExactly16Colors(): Unit \ {Assert, IO} =
        let count = run {
            JsonCompat.readJson("assets/palette.json")
                |> Result.flatMap(json -> JsonCompat.asObject("palette", json))
                |> Result.map(Map.size)
                |> Result.getWithDefault(-1)
        } with Fs.FileRead.runWithIO;
        Assert.assertEq(expected = 16, count)
}
