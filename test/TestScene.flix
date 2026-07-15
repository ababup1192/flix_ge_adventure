// TestScene — scene.json のパースとロード時検証を固定する(射影してタプル比較)。
mod TestScene {

    def parseScene(s: String): Option[Scene.Room] =
        JsonCompat.parse(s) |> Option.flatMap(json -> Scene.parse(json) |> Result.toOption)

    def errTextOf(s: String): String =
        JsonCompat.parse(s)
            |> Option.map(json -> match Scene.parse(json) {
                case Ok(_)  => "no error"
                case Err(e) => JsonCompat.describe(e)
            })
            |> Option.getWithDefault("no json")

    @Test
    def testParseRoom(): Unit \ Assert =
        let doc = "{\"name\":\"cafe\",\"label\":\"喫茶\",\"floor\":\"@purple\",\"spawn\":{\"x\":320,\"y\":300},"
                + "\"entities\":["
                + "{\"kind\":\"wall\",\"x\":0,\"y\":40,\"w\":640,\"h\":14},"
                + "{\"kind\":\"npc\",\"x\":170,\"y\":90,\"name\":\"店主\",\"dialog\":\"start\",\"sprite\":\"master\"}]}";
        let got = parseScene(doc) |> Option.map(room ->
            (room#name, room#label, room#entry#x, List.length(room#entities)));
        Assert.assertEq(expected = Some(("cafe", "喫茶", 320.0, 2)), got)

    @Test
    def testEntityErrorCarriesPosition(): Unit \ Assert =
        // 2 個目のエンティティの欠落は「scene名.entities[1]」で指される。
        let doc = "{\"name\":\"cafe\",\"label\":\"x\",\"floor\":\"@navy\",\"spawn\":{\"x\":0,\"y\":0},"
                + "\"entities\":[{\"kind\":\"wall\",\"x\":0,\"y\":0,\"w\":1,\"h\":1},"
                + "{\"kind\":\"npc\",\"x\":0,\"y\":0,\"name\":\"a\",\"dialog\":\"d\"}]}";
        Assert.assertEq(expected = true,
            String.contains(substr = "cafe.entities[1]", errTextOf(doc)))

    @Test
    def testErrorCases(): Unit \ Assert =
        let base = s -> "{\"name\":\"r\",\"label\":\"x\",\"floor\":\"@navy\",\"spawn\":{\"x\":0,\"y\":0},\"entities\":[${s}]}";
        let withFloor = c -> "{\"name\":\"r\",\"label\":\"x\",\"floor\":\"${c}\",\"spawn\":{\"x\":0,\"y\":0},\"entities\":[]}";
        let unknownKind  = base("{\"kind\":\"ghost\",\"x\":0,\"y\":0}");
        let unknownShape = base("{\"kind\":\"prop\",\"x\":0,\"y\":0,\"shape\":\"piano\"}");
        let hexFloor     = withFloor("#ff0000");
        let badPalette   = withFloor("@neon");
        Assert.assertEq(
            expected = (true, true, true, true),
            (String.contains(substr = "unknown entity kind 'ghost'", errTextOf(unknownKind)),
             String.contains(substr = "unknown prop shape 'piano'", errTextOf(unknownShape)),
             String.contains(substr = "16 色パレットに固定", errTextOf(hexFloor)),
             String.contains(substr = "unknown palette color '@neon'", errTextOf(badPalette))))

    @Test
    def testPropFlagParsed(): Unit \ Assert =
        // prop の flag(省略可)が読める: 指定ありは Some、省略は None。
        let doc = "{\"name\":\"r\",\"label\":\"x\",\"floor\":\"@navy\",\"spawn\":{\"x\":0,\"y\":0},"
                + "\"entities\":[{\"kind\":\"prop\",\"x\":1,\"y\":2,\"shape\":\"coin\",\"flag\":\"ending\"},"
                + "{\"kind\":\"prop\",\"x\":3,\"y\":4,\"shape\":\"crate\"}]}";
        let got = parseScene(doc) |> Option.map(room ->
            room#entities |> List.filterMap(e -> match e {
                case Scene.Entity.Prop(p) => Some((p#shape, p#flag))
                case _                    => None
            }));
        Assert.assertEq(
            expected = Some(("coin", Some("ending")) :: ("crate", None) :: Nil), got)

    @Test
    def testLoadAllChecksDoorTargets(): Unit \ {Assert, IO} =
        // 実アセット全部屋を読み、ドアの行き先整合まで通ることを固定する。
        let rooms = run {
            Scene.loadAll(Game.scenePaths())
        } with Fs.FileRead.runWithIO;
        let got = rooms |> Result.toOption |> Option.map(m ->
            (Map.memberOf("cafe", m), Map.memberOf("street", m), Map.memberOf("storeroom", m)));
        Assert.assertEq(expected = Some((true, true, true)), got)
}
