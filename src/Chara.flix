// Chara — キャラの共通寸法(当たり箱)と奥行きの規約。
// 見た目そのものは assets/chara.json の宣言を Sprite が描く。

mod Chara {

    /// 体の当たり箱(幅, 高さ)。移動判定と描画が同じ値を見る。
    pub def bodySize(): Vec2.Vec2 = { x = 16.0, y = 14.0 }

    /// y 座標から重なり順を出す(下にいるほど手前)。
    pub def zAt(y: Float64): Int32 =
        let step = Float64.round(y / 5.0) |> Float64.tryToInt32 |> Option.getWithDefault(0);
        10 + Int32.max(0, Int32.min(80, step))
}
