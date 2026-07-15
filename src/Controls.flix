// Controls — 入力の解釈。キーは InputMap の表で「操作の意図」に写してから解釈する。
// クリックの意味は UI の meta(novel/advance・novel/choice/N)をここで解釈する。

mod Controls {
    use GameEngine.Key

    /// このゲームの操作の意図。キーとの対応は tapTable / walkTable が持つ。
    enum Act with Eq {
        case Confirm   // 決定・話す(Z / Enter)
        case Cancel    // 閉じる・戻る(Escape)
        case Menu      // セーブメニュー(X)
        case Inv       // もちもの(C)
        case NavPrev   // カーソル前へ(← ↑ / A W)
        case NavNext   // カーソル後ろへ(→ ↓ / D S)
    }

    /// 歩く向きの意図。逆方向の同時押しは dirOf の加算で打ち消える。
    enum Walk with Eq { case WLeft case WRight case WUp case WDown }

    /// 単発操作の表。同時押しは firstTap がこの順で先勝ちにする。
    def tapTable(): InputMap.Table[Act] =
            (Key.Z,      Act.Confirm)
        :: (Key.Enter,  Act.Confirm)
        :: (Key.Escape, Act.Cancel)
        :: (Key.X,      Act.Menu)
        :: (Key.C,      Act.Inv)
        :: (Key.Left,   Act.NavPrev) :: (Key.Up,   Act.NavPrev)
        :: (Key.A,      Act.NavPrev) :: (Key.W,    Act.NavPrev)
        :: (Key.Right,  Act.NavNext) :: (Key.Down, Act.NavNext)
        :: (Key.D,      Act.NavNext) :: (Key.S,    Act.NavNext)
        :: Nil

    /// 歩きの表。WASD と矢印は同じ意味。
    def walkTable(): InputMap.Table[Walk] =
            (Key.Left,  Walk.WLeft)  :: (Key.A, Walk.WLeft)
        :: (Key.Right, Walk.WRight) :: (Key.D, Walk.WRight)
        :: (Key.Up,    Walk.WUp)    :: (Key.W, Walk.WUp)
        :: (Key.Down,  Walk.WDown)  :: (Key.S, Walk.WDown)
        :: Nil

    /// 歩く向きの単位ベクトル(画面座標: 下が +y)。
    def dirOf(w: Walk): Vec2.Vec2 = match w {
        case Walk.WLeft  => { x = -1.0, y =  0.0 }
        case Walk.WRight => { x =  1.0, y =  0.0 }
        case Walk.WUp    => { x =  0.0, y = -1.0 }
        case Walk.WDown  => { x =  0.0, y =  1.0 }
    }

    /// マウス由来の入力(動いたか + いま乗っている entity)。UiMenu.syncCursor と同じ形。
    type alias MouseInput = { mouseMoved = Bool, hit = Option[EntityId] }

    /// 毎フレーム: 文字送り・UI 投影。
    pub def step(frame: App.Frame, world: World.World): World.World =
        World.step(frame#dt, world)

    /// 毎フレーム: 移動(会話中は World 側で止まる)。押している向きを全部足す。
    pub def walk(frame: App.Frame, world: World.World): World.World =
        let input = InputMap.held(walkTable(), frame)
            |> List.foldLeft((acc, w) -> Vec2.add(acc, dirOf(w)), Vec2.zero());
        World.walk(input, frame#dt, world)

    /// 毎フレーム: ホバーと決定。開いている画面(メニュー / もちもの / 会話)で入口を分ける。
    pub def interact(frame: App.Frame, world: World.World): World.World \ {Fs.FileRead, Fs.FileWrite} =
        let hit = UiFocus.hitTestUi(world#ui, frame#viewport, frame#cursor);
        let clicked = hit |> Option.flatMap(id -> Map.get(id, world#ui#metas));
        // マウスが「動いた」フレームだけチップにカーソルを合わせる。乗せたままでは
        // 引き戻さない — キーのカーソル移動が勝てるように。
        let mouse = { mouseMoved = frame#mouseMoved, hit = hit };
        if (Option.nonEmpty(world#menu))
            menuInteract(frame, clicked, mouse, world)
        else if (world#invOpen)
            invInteract(frame, clicked, mouse, world)
        else talkInteract(frame, clicked, mouse, world)

    /// メニューももちものも閉じているときの入力(会話・選択肢まわり)。
    /// Menu は会話中でも開ける(どこでもセーブ)。Inv は選択肢待ちでは選択操作を優先。
    def talkInteract(frame: App.Frame, clicked: Option[String], mouse: MouseInput,
                     world: World.World): World.World =
        let synced = UiMenu.syncCursor("novel_choices/panel", mouse, world#cursor, world#ui);
        let moved = { cursor = synced#cursor | world };
        // 選択肢待ちの強調はキーボードのカーソルを基準にする(マウスはカーソルを動かすだけ)。
        let hoverPath =
            if (NovelKit.isAsking(moved#kit)) synced#hoverPath
            else mouse#hit |> Option.flatMap(id -> UiStore.pathOf(id, moved#ui));
        let hovered = { ui = UiStore.setHovered(hoverPath, moved#ui) | moved };
        if (frame#mouseClicked)
            match clicked {
                case Some("novel/advance") => World.advance(hovered)
                case Some(meta)            => clickByMeta(meta, hovered)
                case None                  => hovered
            }
        else
            match InputMap.firstTap(tapTable(), frame) {
                case Some(Act.Menu)    => World.openMenu(hovered)
                case Some(Act.Inv)     =>
                    if (NovelKit.isAsking(hovered#kit)) hovered else World.toggleInv(hovered)
                case Some(Act.NavPrev) =>
                    if (NovelKit.isAsking(hovered#kit)) World.moveCursor(-1, hovered) else hovered
                case Some(Act.NavNext) =>
                    if (NovelKit.isAsking(hovered#kit)) World.moveCursor(1, hovered) else hovered
                case Some(Act.Confirm) => confirmTalk(hovered)
                case _                 => hovered
            }

    /// 決定の解釈。選択肢待ちはカーソルの項目を選び、会話中は進め、会話の外では話しかける。
    def confirmTalk(world: World.World): World.World =
        if (NovelKit.isAsking(world#kit)) World.pick(world#cursor, world)
        else if (NovelKit.isOpen(world#kit)) World.advance(world)
        else World.talk(world)

    /// クリックされた meta の解釈(選択肢 → 決定 / もちもの枠 → 選択の付け外し)。
    def clickByMeta(meta: String, world: World.World): World.World =
        match (UiMeta.indexOf("novel/choice/", meta), UiMeta.indexOf("inv/slot/", meta)) {
            case (Some(i), _) => World.pick(i, world)
            case (_, Some(i)) => World.toggleSelect(i, world)
            case _            => world
        }

    /// もちものパネル中の入力。Nav でカーソル、Confirm / クリックで選択の付け外し、
    /// Inv / Menu / Cancel で閉じる(メニューは開かない)。
    def invInteract(frame: App.Frame, clicked: Option[String], mouse: MouseInput,
                    world: World.World): World.World =
        let synced = UiMenu.syncCursor("inventory/panel/row", mouse, world#cursor, world#ui);
        let hovered = { cursor = synced#cursor,
                        ui = UiStore.setHovered(synced#hoverPath, world#ui) | world };
        if (frame#mouseClicked)
            match clicked |> Option.flatMap(m -> UiMeta.indexOf("inv/slot/", m)) {
                case Some(i) => World.toggleSelect(i, hovered)
                case None    => hovered
            }
        else
            match InputMap.firstTap(tapTable(), frame) {
                case Some(Act.Inv)     => World.toggleInv(hovered)
                case Some(Act.Menu)    => World.toggleInv(hovered)
                case Some(Act.Cancel)  => World.toggleInv(hovered)
                case Some(Act.NavPrev) => World.invCursor(-1, hovered)
                case Some(Act.NavNext) => World.invCursor(1, hovered)
                case Some(Act.Confirm) => World.toggleSelect(hovered#cursor, hovered)
                case _                 => hovered
            }

    /// メニュー中の入力。Nav でカーソル、Confirm / クリックで実行、
    /// Menu / Cancel は 1 つ前の画面へ(2 択なら閉じる)。
    def menuInteract(frame: App.Frame, clicked: Option[String], mouse: MouseInput,
                     world: World.World): World.World \ {Fs.FileRead, Fs.FileWrite} =
        let synced = UiMenu.syncCursor("menu/panel", mouse, world#cursor, world#ui);
        let hovered = { cursor = synced#cursor,
                        ui = UiStore.setHovered(synced#hoverPath, world#ui) | world };
        if (frame#mouseClicked)
            match clicked |> Option.flatMap(m -> UiMeta.indexOf("menu/item/", m)) {
                case Some(i) => World.menuPick(i, hovered)
                case None    => hovered
            }
        else
            match InputMap.firstTap(tapTable(), frame) {
                case Some(Act.Menu)    => World.menuBack(hovered)
                case Some(Act.Cancel)  => World.menuBack(hovered)
                case Some(Act.NavPrev) => World.menuCursor(-1, hovered)
                case Some(Act.NavNext) => World.menuCursor(1, hovered)
                case Some(Act.Confirm) => World.menuPick(hovered#cursor, hovered)
                case _                 => hovered
            }
}
