// NovelKit — 会話窓と選択肢の「キット」。見た目は assets/novel_kit/*.ui.json が持ち、
// ここは状態(いま何を話していて、何を選ばせているか)とその進め方だけを持つ(純粋)。
// クリックの意味は meta 文字列(novel/advance・novel/choice/N)で、解釈は使う側の update が行う。

mod NovelKit {

    /// キットの状態。choices が Some のときは「文字送りが終わったら選択肢を出す」。
    pub type alias Kit = {
        dialog = UiDialog.Dialog,
        choices = Option[List[UiSlots.Entry]]
    }

    /// 文字送りの速さ(1 秒あたり文字数)。
    pub def cps(): Float64 = 30.0

    pub def closed(): Kit =
        { dialog = UiDialog.closed(), choices = None }

    /// 1 行しゃべる。
    pub def say(speaker: String, text: String): Kit =
        { dialog = UiDialog.openWith({ speaker = speaker, body = RichText.plain(text) :: Nil } :: Nil),
          choices = None }

    /// 1 行しゃべって、読み終えたら選択肢を出す。
    pub def ask(speaker: String, text: String, entries: List[UiSlots.Entry]): Kit =
        // スロットは 6 枠しか無い。あふれた選択肢は黙って隠れて選べなくなるので、書いた時点で断る。
        if (List.length(entries) > 6) bug!("novel choices overflow: max 6, got ${List.length(entries)}")
        else { dialog = UiDialog.openWith({ speaker = speaker, body = RichText.plain(text) :: Nil } :: Nil),
               choices = Some(entries) }

    /// 毎フレームの文字送り。
    pub def step(dt: Float64, kit: Kit): Kit =
        { dialog = UiDialog.step(cps = cps(), dt, kit#dialog) | kit }

    /// 決定 1 回分。選択肢待ちでは窓を閉じない(文字送りの飛ばしだけ効く)。
    pub def advance(kit: Kit): Kit =
        if (isAsking(kit)) kit
        else { dialog = UiDialog.advance(kit#dialog) | kit }

    /// 選択肢を出して入力を待っている状態か(本文を読み終えてから出す)。
    /// 空の選択肢は「待ち」にしない — advance も選択もできない詰みを作らないため。
    pub def isAsking(kit: Kit): Bool =
        match kit#choices {
            case Some(entries) =>
                not List.isEmpty(entries) and UiDialog.lineDone(kit#dialog) and UiDialog.isOpen(kit#dialog)
            case None => false
        }

    pub def isOpen(kit: Kit): Bool =
        UiDialog.isOpen(kit#dialog)

    // ── UiStore への投影(名前パスは novel_kit/*.ui.json の宣言と対) ──

    def dialogPaths(): UiDialog.Paths =
        { root = "novel_dialog", speaker = "novel_dialog/panel/speaker" }

    /// 選択肢チップ i の UI パス(カーソルの強調表示などで使う)。
    pub def slotPath(i: Int32): String = "novel_choices/panel/slot${i}"

    def choiceSlots(): UiSlots.SlotSpec =
        { slotPath = i -> slotPath(i), maxSlots = 6 }

    /// 毎フレーム、キットの状態を UI へ刻む。本文(スパン)は body が別に描く。
    pub def apply(kit: Kit, ui: UiStore.UiWorld): UiStore.UiWorld =
        let ui1 = UiDialog.apply(dialogPaths(), kit#dialog, ui);
        if (isAsking(kit))
            match kit#choices {
                case Some(entries) =>
                    ui1 |> UiStore.setVisible("novel_choices", true)
                        |> UiSlots.fill(choiceSlots(), entries)
                case None => UiStore.setVisible("novel_choices", false, ui1)
            }
        else UiStore.setVisible("novel_choices", false, ui1)

    /// 本文(文字送りの途中まで)。会話窓パネルの内側に折り返して描く。
    pub def body(atlas: FontAtlas, kit: Kit): List[Render.PlacedItem] =
        RichText.place(
            { atlas = atlas, size = 10.0,
              baseTint = { r = 0.921569f32, g = 0.941176f32, b = 1.0f32 },
              z = 103, pos = { x = 30.0, y = 334.0 }, maxWidth = 580.0, lineGap = 4.0 },
            UiDialog.visibleBody(kit#dialog))

    /// キットの ui.json 一式を 1 つの UiStore へ spawn する(起動と bake が同じ台帳を見る)。
    pub def spawnAssets(): UiStore.UiWorld \ Fs.FileRead =
        let ui1 = match UiSpec.spawnAsset("assets/novel_kit/dialog.ui.json", UiStore.empty()) {
            case Ok((_, ui)) => ui
            case Err(e)      => bug!("dialog.ui.json: ${JsonCompat.describe(e)}")
        };
        match UiSpec.spawnAsset("assets/novel_kit/choices.ui.json", ui1) {
            case Ok((_, ui)) => ui
            case Err(e)      => bug!("choices.ui.json: ${JsonCompat.describe(e)}")
        }
}
