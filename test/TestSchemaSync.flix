// TestSchemaSync — docs/*.schema.json の enum がコード側の語彙(Scene / CharaSprite)と
// ずれていないことを固定する(スキーマ補完と実装のドリフト検知)。
mod TestSchemaSync {
    use Util.Json.Json
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    /// key のオブジェクトを取り出す(forM を平らに保つための別名)。
    def objAt(key: String, m: Map[String, Json]): Result[JsonError, Map[String, Json]] =
        (JsonCompat.getAtKey(Root, key, m): Result[JsonError, Map[String, Json]])

    /// schema ファイルの $defs.defName.properties.propName.enum を文字列の列で取り出す。
    def enumAt(path: String, defName: String, propName: String): Result[JsonError, List[String]] \ Fs.FileRead =
        forM (
            json  <- JsonCompat.readJson(path);
            top   <- JsonCompat.asObject("schema", json);
            defs  <- objAt("$defs", top);
            node  <- objAt(defName, defs);
            props <- objAt("properties", node);
            prop  <- objAt(propName, props);
            vals  <- (JsonCompat.getAtKey(Root, "enum", prop): Result[JsonError, List[String]])
        ) yield vals

    /// enum を読む。読めないときは理由の 1 行に落とす(比較を平らにするため)。
    def enumOrErr(path: String, defName: String, propName: String): List[String] \ IO =
        run {
            match enumAt(path, defName, propName) {
                case Ok(vals) => vals
                case Err(e)   => "error: ${JsonCompat.describe(e)}" :: Nil
            }
        } with Fs.FileRead.runWithIO

    @Test
    def testSceneKindEnumMatchesCode(): Unit \ {Assert, IO} =
        Assert.assertEq(
            expected = Scene.entityKinds(),
            enumOrErr("docs/scene.schema.json", "entity", "kind"))

    @Test
    def testSceneShapeEnumMatchesPropShapes(): Unit \ {Assert, IO} =
        Assert.assertEq(
            expected = Scene.propShapes(),
            enumOrErr("docs/scene.schema.json", "entity", "shape"))

    @Test
    def testCharaPartEnumMatchesCode(): Unit \ {Assert, IO} =
        Assert.assertEq(
            expected = CharaSprite.partKinds(),
            enumOrErr("docs/chara.schema.json", "part", "part"))
}
