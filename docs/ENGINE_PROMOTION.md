# エンジン昇格候補(flix_ge_adventure での実測から)

## ◎◎ 発見性(モジュールの逆引き索引)

エンジンには EcsTween・Anim・CameraRig・Fx・Scatter・MapResource・Grid/GridSearch・Worldline・
Collision・UiMenu が**既にある**のに、この開発では UiMenu を知らずにセーブメニューを手書きした。
機能不足より「この用途ならこれ」の逆引きが無いことが最大の損失。1 行サマリの索引を
engine の CLAUDE.md か docs に置く。あわせて: adventure のメニュー(World.menu + Controls)は
UiMenu へ寄せ直せるか要検討。


全体レビュー用の材料。◎ = 3 例目に到達(昇格の合図)、○ = 2 例目(次の 1 例で判断)、△ = 所見のみ。

## ◎ JsonDoc → JsonCompat 昇格

read → JSON parse → loud エラーのドキュメント読み(+ checkVersion / asObject / numAt / numOr)が
**UiDoc(エンジン内 private)・Scene・CharaSprite の 3 例目**に到達。ゲーム側は src/JsonDoc.flix に
共通化済みなので、これをほぼそのまま JsonCompat へ移し、UiDoc も乗り換えるのが筋。

## ◎ meta 文字列の decode ヘルパ

`"prefix/N"` から番号を取り出すだけの関数が、このゲームだけで **3 個**
(novel/choice・inv/slot・menu/save|load — src/Controls.flix)。shapes / novel の連続 match も同根。
`UiMeta.indexOf(prefix, meta): Option[Int32]` 程度の 1 関数で全部消える。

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

- striped 修飾が SoftRaster 未実装(GL 専用)— bake に映らないので実ジオメトリで回避中
- NovelKit のコピー配布(fpkg アセット同梱 + 座標のアンカー相対化が根本解)
- 子ノードの `abs` は flex 親の中で効かない(inventory.ui.json で踏んだ。入れ子 flex で回避)—
  仕様ならスキーマ/エラーで断ってほしい
