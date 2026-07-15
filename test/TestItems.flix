// TestItems — items.json を実ロードして、台本の Get で増えるアイテム全部にアイコンがあることを固定する。
mod TestItems {

    @Test
    def testItemIconsCoverScript(): Unit \ {Assert, IO} =
        // アイコンが欠けていれば iconGaps に名前が並ぶ(空なら全部そろっている)。
        let sheet = run { CharaSprite.loadOrBug(Game.itemsPath()) } with Fs.FileRead.runWithIO;
        Assert.assertEq(expected = (Nil: List[String]), World.iconGaps(sheet))

    @Test
    def testItemNamesFromScript(): Unit \ {Assert} =
        // 台本の Get は 3 アイテム(煮干し・ふるい鍵・古いコイン)。
        let names = Script.itemNames();
        Assert.assertEq(
            expected = (3, true, true, true),
            (List.length(names),
             List.memberOf("煮干し", names),
             List.memberOf("ふるい鍵", names),
             List.memberOf("古いコイン", names)))
}
