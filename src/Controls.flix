// Controls — 入力の解釈。矢印で歩き、Z / クリックで「会話を進める or 近くの NPC に話す」。
// クリックの意味は UI の meta(novel/advance・novel/choice/N)をここで解釈する。

mod Controls {
    use GameEngine.Key

    /// 毎フレーム: 文字送り・UI 投影。
    pub def step(frame: App.Frame, world: World.World): World.World =
        World.step(frame#dt, world)

    /// 毎フレーム: 移動(会話中は World 側で止まる)。
    pub def walk(frame: App.Frame, world: World.World): World.World =
        let input = { x = App.axis(negative = Key.Left, positive = Key.Right, frame),
                      y = App.axis(negative = Key.Up,   positive = Key.Down,  frame) };
        World.walk(input, frame#dt, world)

    /// 毎フレーム: ホバーと決定。Z は「会話中 → 進める / 会話外 → 近くの NPC や spot に話す」。
    /// 選択肢待ちは矢印でカーソルを動かし、Z で決定する。X はメニュー、C はもちものパネルの開閉。
    pub def interact(frame: App.Frame, world: World.World): World.World \ {Fs.FileRead, Fs.FileWrite} =
        let hit = UiFocus.hitTestUi(world#ui, frame#viewport, frame#cursor);
        let clicked = hit |> Option.flatMap(id -> Map.get(id, world#ui#metas));
        // マウスが「動いた」フレームだけチップにカーソルを合わせる。乗せたままでは
        // 引き戻さない — 矢印キーの移動が勝てるように。
        let moved = frame#cursor#x != world#mouse#x or frame#cursor#y != world#mouse#y;
        let tracked = { mouse = frame#cursor | world };
        if (Option.nonEmpty(tracked#menu))
            menuInteract(frame, clicked, moved, tracked)
        else if (tracked#invOpen)
            invInteract(frame, clicked, moved, tracked)
        else if (Set.memberOf(Key.X, frame#justPressed))
            World.openMenu(tracked)     // 会話中でも開ける(どこでもセーブ)
        else if (Set.memberOf(Key.C, frame#justPressed) and not NovelKit.isAsking(tracked#kit))
            World.toggleInv(tracked)    // 選択肢待ちは選択操作を優先
        else talkInteract(frame, hit, clicked, moved, tracked)

    /// メニューが閉じているときの入力(従来の会話・持ち物まわり)。
    def talkInteract(frame: App.Frame, hit: Option[EntityId], clicked: Option[String],
                     moved: Bool, tracked: World.World): World.World =
        let synced = match (if (moved) clicked |> Option.flatMap(choiceIndex) else None) {
            case Some(i) => { cursor = i | tracked }
            case None    => tracked
        };
        // 選択肢待ちの強調はカーソルが正(マウスはカーソルを動かすだけ)。
        let hoverPath =
            if (NovelKit.isAsking(synced#kit)) Some(NovelKit.slotPath(synced#cursor))
            else hit |> Option.flatMap(id -> UiStore.pathOf(id, synced#ui));
        let hovered = { ui = UiStore.setHovered(hoverPath, synced#ui) | synced };
        if (frame#mouseClicked)
            match clicked {
                case Some("novel/advance") => World.advance(hovered)
                case Some(meta)            => match choiceIndex(meta) {
                    case Some(i) => World.pick(i, hovered)
                    case None    => match invIndex(meta) {
                        case Some(i) => World.toggleSelect(i, hovered)
                        case None    => hovered
                    }
                }
                case None                  => hovered
            }
        else if (NovelKit.isAsking(hovered#kit))
            (if (justPressedAny(Key.Left :: Key.Up :: Nil, frame)) World.moveCursor(-1, hovered)
             else if (justPressedAny(Key.Right :: Key.Down :: Nil, frame)) World.moveCursor(1, hovered)
             else if (Set.memberOf(Key.Z, frame#justPressed)) World.pick(hovered#cursor, hovered)
             else hovered)
        else if (Set.memberOf(Key.Z, frame#justPressed))
            (if (NovelKit.isOpen(hovered#kit)) World.advance(hovered) else World.talk(hovered))
        else hovered

    /// もちものパネル中の入力。左右でカーソル、Z / クリックで選択の付け外し、
    /// C / X / Esc で閉じる(メニューは開かない)。Z の talk はしない(選択操作を優先)。
    def invInteract(frame: App.Frame, clicked: Option[String], moved: Bool,
                    world: World.World): World.World =
        let synced = match (if (moved) clicked |> Option.flatMap(invIndex) else None) {
            case Some(i) => { cursor = i | world }
            case None    => world
        };
        let hovered = { ui = UiStore.setHovered(Some("inventory/panel/row/slot${synced#cursor}"), synced#ui)
                        | synced };
        if (frame#mouseClicked)
            match clicked |> Option.flatMap(invIndex) {
                case Some(i) => World.toggleSelect(i, hovered)
                case None    => hovered
            }
        else if (justPressedAny(Key.C :: Key.X :: Key.Escape :: Nil, frame)) World.toggleInv(hovered)
        else if (Set.memberOf(Key.Left, frame#justPressed)) World.invCursor(-1, hovered)
        else if (Set.memberOf(Key.Right, frame#justPressed)) World.invCursor(1, hovered)
        else if (Set.memberOf(Key.Z, frame#justPressed)) World.toggleSelect(hovered#cursor, hovered)
        else hovered

    /// メニュー中の入力。上下でカーソル、Z / クリックで実行、
    /// X / Esc は 1 つ前の画面へ(2 択なら閉じる)。
    def menuInteract(frame: App.Frame, clicked: Option[String], moved: Bool,
                     world: World.World): World.World \ {Fs.FileRead, Fs.FileWrite} =
        let synced = match (if (moved) clicked |> Option.flatMap(menuIndex) else None) {
            case Some(i) => { cursor = i | world }
            case None    => world
        };
        let hovered = { ui = UiStore.setHovered(Some("menu/panel/slot${synced#cursor}"), synced#ui)
                        | synced };
        if (frame#mouseClicked)
            match clicked |> Option.flatMap(menuIndex) {
                case Some(i) => World.menuPick(i, hovered)
                case None    => hovered
            }
        else if (justPressedAny(Key.X :: Key.Escape :: Nil, frame)) World.menuBack(hovered)
        else if (Set.memberOf(Key.Up, frame#justPressed)) World.menuCursor(-1, hovered)
        else if (Set.memberOf(Key.Down, frame#justPressed)) World.menuCursor(1, hovered)
        else if (Set.memberOf(Key.Z, frame#justPressed)) World.menuPick(hovered#cursor, hovered)
        else hovered

    /// meta "menu/item/N" から N を取り出す(それ以外は None)。
    def menuIndex(meta: String): Option[Int32] =
        let prefix = "menu/item/";
        if (String.startsWith(prefix = prefix, meta))
            Int32.fromString(String.dropLeft(String.length(prefix), meta))
        else None

    /// meta "novel/choice/N" から N を取り出す(それ以外は None)。
    def choiceIndex(meta: String): Option[Int32] =
        let prefix = "novel/choice/";
        if (String.startsWith(prefix = prefix, meta))
            Int32.fromString(String.dropLeft(String.length(prefix), meta))
        else None

    /// meta "inv/slot/N" から N を取り出す(それ以外は None)。
    def invIndex(meta: String): Option[Int32] =
        let prefix = "inv/slot/";
        if (String.startsWith(prefix = prefix, meta))
            Int32.fromString(String.dropLeft(String.length(prefix), meta))
        else None

    def justPressedAny(keys: List[Key], frame: App.Frame): Bool =
        keys |> List.exists(k -> Set.memberOf(k, frame#justPressed))
}
