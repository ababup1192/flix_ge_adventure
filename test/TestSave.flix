// TestSave — セーブデータの往復(capture/restore・JSON・ファイル実往復)を固定する。
mod TestSave {
    import java.io.File

    def world(): World.World \ IO =
        let (rooms, sprites, icons) = run {
            let loaded = Scene.loadAllOrBug(Game.scenePaths());
            (loaded, Game.loadSpritesOrBug(loaded), Game.loadIconsOrBug())
        } with Fs.FileRead.runWithIO;
        World.initial({ x = 640.0, y = 400.0 }, rooms, sprites, icons, UiStore.empty())

    /// Data の中身を比較しやすい組にほどく。
    def fieldsOf(data: Save.Data): (String, Float64, Float64, Float64, Float64,
                                    List[String], List[String], Option[String],
                                    Option[(String, Int32)]) =
        let Save.Data.Data(d) = data;
        (d#room, d#x, d#y, d#fx, d#fy, d#flags, d#inv, d#selected, d#talking)

    /// 全フィールド入りの見本データ(selected と talking だけ差し替える)。
    def sample(selected: Option[String], talking: Option[(String, Int32)]): Save.Data =
        Save.Data.Data({ room = "street", x = 12.5, y = 34.0, fx = 1.0, fy = 0.0,
                         flags = "cat_hungry" :: Nil, inv = "煮干し" :: "ふるい鍵" :: Nil,
                         selected = selected, talking = talking })

    @Test
    def testCaptureRestoreRoundTrip(): Unit \ {Assert, IO} =
        // capture → restore で room/player/flags/inv/selected/talking がそのまま戻る。
        let w = { room = "street", player = { x = 123.0, y = 45.0 }, facing = { x = 1.0, y = 0.0 },
                  flags = Set#{"cat_hungry"}, inv = "煮干し" :: Nil,
                  selected = Some("煮干し") | world() };
        let back = Save.restore(Save.capture(w), world());
        Assert.assertEq(
            expected = (w#room, w#player#x, w#player#y, w#facing#x, w#facing#y,
                        Set.toList(w#flags), w#inv, w#selected, w#talking),
            (back#room, back#player#x, back#player#y, back#facing#x, back#facing#y,
             Set.toList(back#flags), back#inv, back#selected, back#talking))

    @Test
    def testJsonRoundTripFull(): Unit \ {Assert} =
        // selected と talking の両方が入ったケースの toJson → fromJson 往復。
        let d = sample(Some("煮干し"), Some(("start", 1)));
        let back: Option[Save.Data] = Saveable.fromJson(Saveable.toJson(d));
        Assert.assertEq(expected = Some(fieldsOf(d)), back |> Option.map(fieldsOf))

    @Test
    def testJsonRoundTripEmpty(): Unit \ {Assert} =
        // selected と talking が null(なし)のケースの往復。
        let d = sample(None, None);
        let back: Option[Save.Data] = Saveable.fromJson(Saveable.toJson(d));
        Assert.assertEq(expected = Some(fieldsOf(d)), back |> Option.map(fieldsOf))

    @Test
    def testRestoreTalkingReopensKit(): Unit \ {Assert, IO} =
        // 会話中のセーブを restore すると窓が開き、保存した節と拍に戻る。
        let d = Save.Data.Data({ room = "cafe", x = 180.0, y = 110.0, fx = 0.0, fy = -1.0,
                                 flags = Nil, inv = Nil, selected = None,
                                 talking = Some(("start", 0)) });
        let restored = Save.restore(d, world());
        Assert.assertEq(
            expected = (true, Some(("start", 0))),
            (NovelKit.isOpen(restored#kit), restored#talking))

    @Test
    def testMenuTwoLevelSave(): Unit \ {Assert, IO} =
        // X で開くとまず 2 択(Pick)。「セーブ」で 3 枠へ移り、枠を選ぶと書いて
        // 見出しが更新され、画面は SaveSlots のまま。
        discard (new File("saves")).mkdirs();
        let opened = World.openMenu(world());
        let isPick = match opened#menu {
            case Some(World.Menu.Pick) => true
            case _                     => false
        };
        let saved = run {
            let slots = World.menuPick(0, opened);   // Pick → SaveSlots
            World.menuPick(2, slots)                 // スロット 3 へ書く
        } with Fs.FileWrite.runWithIO
          with Fs.FileRead.runWithIO;
        let heading = match saved#menu {
            case Some(World.Menu.SaveSlots(lines)) => List.nth(2, lines)
            case _                                 => None
        };
        Assert.assertEq(
            expected = (true, Some("3: cafe・もちもの0")),
            (isPick, heading))

    @Test
    def testMenuLoadRestoresAndCloses(): Unit \ {Assert, IO} =
        // 「ロード」の 3 枠から選ぶと restore され、メニューごと閉じる。
        discard (new File("saves")).mkdirs();
        let loaded = run {
            discard SaveManager.write(3, sample(None, None));
            let slots = World.menuPick(1, World.openMenu(world()));  // Pick → LoadSlots
            World.menuPick(2, slots)                                 // スロット 3 を復元
        } with Fs.FileWrite.runWithIO
          with Fs.FileRead.runWithIO;
        Assert.assertEq(
            expected = ("street", false),
            (loaded#room, Option.nonEmpty(loaded#menu)))

    @Test
    def testSaveManagerRoundTrip(): Unit \ {Assert, IO} =
        // スロット 3 へ実際に書いて読み戻す(saves/ は先に作る)。
        discard (new File("saves")).mkdirs();
        let d = sample(Some("煮干し"), None);
        let got: Option[Save.Data] = run {
            discard SaveManager.write(3, d);
            SaveManager.read(3)
        } with Fs.FileWrite.runWithIO
          with Fs.FileRead.runWithIO;
        Assert.assertEq(expected = Some(fieldsOf(d)), got |> Option.map(fieldsOf))
}
