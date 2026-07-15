# 喫茶マゼンタ — PC-98 風ミニ探索アドベンチャー

flix_game_engine の **scene.json(部屋のエンティティ配置を JSON で宣言し、意味はゲームが解釈する)**
を実証する実験プロジェクトです。見た目は PC-98 年代の雰囲気(640×400・16 色固定パレット・
走査線ディザ・罫線ウィンドウ・ビットマップ風フォント)で、すべて図形描画(テクスチャなし)。
キャラの見た目も `assets/chara.json` の宣言です。

![会話シーン](golden/scene.png)

![うら路地](golden/alley.png)

## 遊び方

```sh
devbox run make run
```

- **矢印キー / WASD** … 歩く(壁ずり移動)。ドアの光る場所で隣の部屋へ
- **Z / Enter / クリック** … 近くの NPC・調べられる場所に話しかける・会話を進める。
  選択肢は**矢印(または WASD)カーソル + Z / Enter** でもクリックでも選べる
- **C** … 「もちもの」パネルの開閉。**矢印 + Z / Enter** かクリックで持ち物を選ぶ
  (アイコンは `assets/items.json` の宣言。C / X / Esc で閉じる)
- **X** … メニュー(セーブ / ロードを選んでから 3 枠)。どこでもセーブでき、`saves/slotN.json` に残る
- **F1** … `assets/scenes/*.scene.json`・`assets/chara.json`・`assets/items.json`・
  `assets/**/*.ui.json` を読み直す
  (書き損じたら旧画面のまま、位置付きのエラーが画面に出ます)

ちいさな謎解きがひとつ: うら路地のねこは おなかをすかせている。

| コマンド | 何をするか |
|---|---|
| `devbox run make check` | 型検査(一番速い確認) |
| `devbox run make test`  | テスト(scene のパース・壁ずり・ドア遷移・会話分岐・フラグ連鎖) |
| `devbox run make bench` | 代表 2 場面を焼いて golden とバイト比較(回帰検証) |

## 部屋は JSON で作る

`assets/scenes/*.scene.json` から抜粋(VSCode でスキーマ補完が効きます):

```json
{ "kind": "npc",  "x": 170, "y": 90, "name": "店主", "dialog": "start", "sprite": "master" },
{ "kind": "spot", "x": 295, "y": 150, "w": 50, "h": 26, "dialog": "backdoor" },
{ "kind": "door", "x": 300, "y": 136, "w": 40, "h": 14, "flag": "door_open",
  "goto": "storeroom", "at": { "x": 320, "y": 340 } }
```

- `kind` ごとのフィールドの意味は **ゲーム側(src/Scene.flix)が決める** — エンジンは JSON の
  読み方しか知りません。これが Phase 4(エンティティ scene)の実証です
- `spot` は調べられる場所、`door` の `flag` は「このフラグが立つまで閉まっている(壁扱い)」
- 間違いはロード時に位置付きで断られます(例: `at cafe.entities[3]: unknown entity kind 'ghost'`)。
  ドアの行き先や npc の sprite 名が実在しないときもロード時に気づけます
- 色は 16 色パレット(`"@cyan"` — src/Palette.flix)に固定。部屋の床色も `"floor": "@purple"`、
  `"shade": 0.35` で部屋全体を薄暗くできます

## キャラも JSON で作る

`assets/chara.json` — box/circle/line のパーツを足元中心からのオフセットで重ねます:

```json
"cat": [
  { "//": "しっぽ", "part": "line", "dx": 8, "dy": 1, "tx": 15, "ty": -7, "width": 2, "color": "@gray" },
  { "//": "体(すわり)", "part": "box", "dx": 0, "dy": -3, "w": 15, "h": 11, "color": "@gray", "rounded": 5 },
  { "//": "目", "part": "box", "dx": -2.5, "dy": -12, "w": 2, "h": 2, "color": "@yellow", "dz": 2 }
]
```

- `dz` は「そのキャラの中での重なり順」。物同士の前後は足元 y の疑似深度(src/Chara.flix)が決める
- `facing` 倍率を持つパーツ(プレイヤーの目)だけが視線の向きに動く
- 当たり判定はプログラム側(Step.propSolid / Chara.bodySize)— 見た目は美術、当たりはルール

## 触る場所

- `assets/scenes/*.scene.json` … 部屋(壁・小物・NPC・spot・ドア)。新しい部屋は src/Main.flix の
  scenePaths に 1 行足す
- `assets/chara.json` / `assets/items.json` … キャラとアイテムアイコンの見た目(同じパーツ語彙)
- `assets/novel_kit/` … 会話窓と選択肢(flix_ge_novel のキットを 640×400 用に調整して同梱)
- `src/Script.flix` … 台本(節ごとの Beat 列: Say/Ask/Get/Lose/Flag)と、フラグ・持ち物・
  選択中アイテムによる節の引き当て(resolve)。物語を足すのはこのファイル
- `src/World.flix` … 進行状態(部屋・フラグ・持ち物・会話位置)と拍の解釈・セーブ復元
- `src/Scene.flix` … scene.json の解釈(パーサ)。エンティティの種類を増やすならここ
- `src/CharaSprite.flix` … chara.json の解釈と描画
- `src/View.flix` … 見た目(走査線・小物・shade)/ `src/Step.flix` … 移動・壁・ドア・近傍の幾何

## 注記

- エンジンはローカルの `flix_game_engine`(未リリース 0.3.2)に symlink 依存しています
- ディザ(走査線・rug の帯)は **Render.striped 修飾**で描いています — striped / checker は
  GL とヘッドレス bake(SoftRaster)の両対応になったので、床は box 1 個 + 横縞で済みます
- ゲーム側の `mod Sprite` はエンジンの同名モジュールと衝突するため `CharaSprite` にしています
