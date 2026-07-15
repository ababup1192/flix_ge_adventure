# エンジン昇格候補(flix_ge_adventure での実測から)

**2026-07-16 更新**: ✅ = 昇格バッチで消化済み。

## ✅ 発見性 → docs/module-index.md(逆引き 19 行 + 全 56 モジュール索引)を新設、CLAUDE.md からリンク
## ✅ JsonDoc → JsonCompat 昇格(checkVersion/readJson/asObject/numAt/numOr。UiDoc も委譲、ゲーム側 JsonDoc.flix 削除)
## ✅ meta decode → UiMeta.indexOf 新設、adventure/novel の連続 match を移行(shapes は該当なし)
## ✅ パレット外部ファイル化 → ui.json の "paletteFile"(inline 優先マージ・instance 先にも適用)。
   adventure は assets/palette.json + TestPalette でコード側とのドリフト検査
## ✅ カーソル+ホバー統合 → UiMenu.moveCursor / hitIndexIn / cursorPath / syncCursor(listPath 駆動)。
   novel の選択肢キーボード操作で実証。残課題: cursor 系と selection 系の語彙統一(次バッチ候補)
## ✅ striped の SoftRaster 未実装 → 実装(方向 dir 付き・軸縞はハードエッジ)+ checker(市松)を
   GL/SoftRaster 同時新設。BoxStyle の既定値は DrawCmd.defaultStyle / scalePx に集約
## ✅ 入力の意図化 → InputMap(Table[a] + taps/firstTap/held。写像専任・軸の合成は呼び側)と
   Frame.mouseMoved。adventure/novel は意図 enum + 表になり、WASD+矢印・Z+Enter が表 1 行の差。
   生キー参照は判定ロジックから消えて表の中だけに

## 見送った案(導入の合図つき)

- **InputMap の戻り値の Nel 化**(`Option[Nel[a]]` で非空を型保証): 一度実装したが巻き戻した。
  現在の消費者(メニュー = firstTap / 移動 = fold with zero)には恩恵が無い。
  導入の合図 = 「非空前提の下流関数(同時押しの優先度解決など)が実在したとき」— shooting で再評価。

## 次バッチの筆頭候補

- **CRT ポストプロセス(画面効果パス)**: RGB サブピクセルマスク + 走査線を各ドットへ乗算で。
  GL は FBO + 全画面シェーダ、SoftRaster は最終画像へ同式のピクセルループ(ユーザー要望・仕様合意済み)
- **App.Frame に mouseMoved**: 「前フレームの mouse を World に持って比較」の定型 3 行が全ゲーム共通
- **UiMenu の cursor / selection 語彙統一**(所有モデルの一本化)
- **hitIndexIn とクリック経路の一本化**: カーソル(並び index)と meta N の二重定義を、クリックも
  hitIndexIn に寄せて解消(meta=None の選べない行が混ざるメニューでずれる前に)

全体レビュー用の材料。◎ = 3 例目に到達(昇格の合図)、○ = 2 例目(次の 1 例で判断)、△ = 所見のみ。

## ◎ パーツ宣言スプライト(CharaSprite)

box/circle/line + dx/dy/dz + "@色" の宣言語彙が **chara.json と items.json の 2 用途**で同じパーサのまま
通用し、`drawAtZ`(基準 z 指定)で UI アイコンにも使えた。S6(hit 配列)と flix_ge_shooting で
弾・敵に通用すれば昇格。エンジンの `mod Sprite`(テクスチャ)と名前が衝突する点は要整理。

## ○ パレットの外部ファイル化

同じ 16 色が **Palette.flix + ui.json 5 枚(dialog/choices/hud/menu/inventory)の計 6 箇所**に重複。
palette.json を ui.json / scene.json / chara.json / ゲームコードが共有参照する形が本命。

## ○ scene の骨組み(SceneLoader)

昇格すべきは kind の集合ではなく**骨組み**: entities 配列 + kind ディスパッチ +
`at 部屋.entities[i]` の位置タグ + loadAll での参照整合(goto / sprite 名)。
kind(wall/prop/npc/door/spot)は ADV 特化なので、shooting で語彙がどれだけ共通化するか見てから。

## ○ キーボードカーソルとマウスホバーの統合

「カーソルが正・マウスは動いたフレームだけカーソルを動かす・強調は slotPath(cursor)」のパターンを
**選択肢・メニュー・もちもの の 3 箇所**で手書きした(Controls.flix)。UiFocus に
カーソル状態を持つヘルパがあれば 3 回書かずに済んだ。

## △ App の効果多相の使い勝手

セーブで interact に `{Fs.FileRead, Fs.FileWrite}` を付けた途端、純粋な step / view / initial と
unify できず、Main 側で `checked_ecast` の儀式が必要だった(src/Main.flix)。
「効果付きシステムを 1 個足すと全 hook に波及する」— addSystem 側で自動アップキャストできると良い。

## △ z バンドの規約

shade 演出で「固定 z の演出レイヤー」と「y 由来の可変 z(zAt ≤ 90)」が衝突するバグを踏んだ。
今は View のコメントで「キャラ ≤90 < 暗がり 92 < 吹き出し 93 < UI 95 < アイコン 130 < バナー 200」を
明文化しているだけ。エンジンが名前付き z バンドを提供する価値は shooting で再評価。

## △ Saveable / SaveManager 所見(良好)

SaveManager + Persistence にはそのまま乗れた(saves/slotN.json・3 枠・会話位置まで復元)。
摩擦は 2 点だけ: trait instance のために enum で包む必要がある(型エイリアスでは不可)、
codec が手書きでやや長い(src/Save.flix の SaveCodec)。レコード用の codec ビルダがあると楽。

## △ 既知のエンジン課題(再掲)

- ~~striped 修飾が SoftRaster 未実装(GL 専用)~~ → 解決: striped(dir 付き)/ checker が
  SoftRaster 対応になり、床の走査線と rug の帯は striped へ移行済み(View.flix)
- NovelKit のコピー配布(fpkg アセット同梱 + 座標のアンカー相対化が根本解)
- 子ノードの `abs` は flex 親の中で効かない(inventory.ui.json で踏んだ。入れ子 flex で回避)—
  仕様ならスキーマ/エラーで断ってほしい
