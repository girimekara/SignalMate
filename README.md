# SignalMate: Bluetooth Finder

近くのBluetooth機器を信号強度で探すアプリ。放置された Bluetooth Finder
（Deucks Pty Ltd、最終更新2020-02-19、$4.99）の実測された不満を直した改善版。
仕様書: `~/workspace/research_notes/app-clone-candidates/signalmate-spec.md`
名称・UI・文言はオリジナル（Apple Guideline 4.3 回避）。

## 直した不満（元アプリのUS/JPレビュー実測、2026-12-11）

1. **Apple Pencilが隣に置いても検出できない／広告と違う**（低評価の過半数）
   → 見つけられる機器・見つけられない機器（スリープ中・充電中は無信号）を
   Help画面で正直に明示し、Pencil Pro / AirPods は「探す」併用を案内。
   名前のない機器も含め近くのBLE機器を全て表示。接続中の保存機器は
   接続状態を実確認して信号を直接読む（「設定では接続中なのに切断表示」の修正）。
2. **信号ゲージが地図を塞ぐ／弧形で読みにくい**
   → ゲージは横棒メーターとしてリスト・詳細に分離。偽の地図は出さない。
3. **最後に見た場所が分からない**
   → 保存機器ごとに最終検出時刻を記録（無料）。Proは最終検出場所も記録し地図表示。
4. **フリーズ／クラッシュ**（JPレビューでAirPods検索時に落ちる）
   → 現行CoreBluetoothで作り直し。Bluetooth状態・権限状態を画面に明示。
5. **機器名が間違う／他人の機器が並ぶ**
   → 保存時に自分で名前付け、検索フィルタ、名前なし機器の表示切替、ID短縮表示。
6. **パニック状態で$4.99先払い→返金要求**
   → 探す機能の核は無料。Pro（$4.99買い切り）は保存無制限・場所記録・音フィードバックのみ。
7. **探している間に音がしない**
   → Pro: 近づくほど速くなるビープ音＋振動（ガイガーカウンター式）。
8. **検索画面から出られない** → 通常ナビゲーション。
9. **方向・距離が当てにならない** → 距離を断定せず、平滑化信号＋傾向表示。目安と明記。
10. **英語のみ** → 英語／日本語ローカライズ。

- iOS 17+ / iPhone + iPad / SwiftUI / サーバ不要・完全ローカル
  （保存機器は UserDefaults にJSON保存、位置情報は端末内のみ）
- 無料ダウンロード + 買い切り（非消耗型）Proアンロック $4.99（StoreKit 2）。サブスクなし

## プロジェクト構成

```
SignalMate/
├── SignalMate.xcodeproj/          # Xcode 16形式（フォルダ同期グループ使用）
├── SignalMate.storekit            # StoreKitローカルテスト用商品定義（Pro $4.99）
├── SignalMate/                    # アプリ本体（同期グループ配下は自動でターゲットに入る）
│   ├── SignalMateApp.swift        # @main、Store/Scanner/Saved/Location を環境に注入
│   ├── ContentView.swift          # タブ（近く／保存済み／ヘルプ）、最終検出の記録
│   ├── DeviceListView.swift       # 近くの機器一覧、状態バナー、検索
│   ├── DeviceDetailView.swift     # メーター・傾向・履歴グラフ・保存・音・最終検出場所
│   ├── SavedDevicesView.swift     # 保存機器一覧（範囲内/最終検出）
│   ├── HelpView.swift             # 見つけられる/られない機器の正直な説明
│   ├── Components.swift           # 横棒メーター、時刻表示、名前解決
│   ├── Models.swift               # 機器モデル、近さバンド、傾向計算
│   ├── BluetoothScanner.swift     # CoreBluetoothスキャン、接続中機器のRSSI直読み
│   ├── SavedStore.swift           # 保存機器の永続化、最終検出の記録
│   ├── LocationProvider.swift     # Pro最終検出場所用の位置情報（明示操作時のみ要求）
│   ├── FeedbackPlayer.swift       # ビープ音生成＋振動
│   ├── StoreManager.swift         # StoreKit 2 購入/復元/権利確認、無料/Pro制限
│   ├── PaywallView.swift          # Pro案内・購入画面
│   ├── Localizable.xcstrings      # en/ja 文字列カタログ（100キー）
│   └── Assets.xcassets            # AppIcon（仮：青地に信号波）、AccentColor
├── ci/AppIcon-1024.png.b64        # 仮アイコンのbase64（push方式でPNGが送れないため）
└── codemagic.yaml                 # Codemagic ビルドチェック（アイコン復元ステップ入り）
```

## 無料 / Pro の線引き（実装済み）

| 項目 | 無料 | Pro（$4.99買い切り） |
|---|---|---|
| スキャン・一覧・メーター・詳細・傾向・履歴 | 可 | 可 |
| 機器の保存・名前付け | 3台まで | 無制限 |
| 最終検出時刻 | 可 | 可 |
| 最終検出場所の記録・地図 | 不可（ペイウォール） | 可 |
| ビープ音＋振動フィードバック | 不可（ペイウォール） | 可 |

## 仕様の解釈メモ

- 距離（メートル）表示はしない。RSSIは環境で大きく振れるため、
  「とても近い／近い／それほど遠くない／遠い／とても遠い・弱い」の
  バンドと傾向のみ表示する（過大な期待を持たせない設計）。
- 位置情報の権限は、Proユーザーが「最終検出場所の記録」を明示的に
  オンにしたときだけ要求する。無料ユーザーには要求しない。
- バックグラウンドスキャンはMVP対象外（アプリを開いている間のみ）。
  保存機器が範囲に戻ったときの通知は将来課題。

## Macで開いてビルドする手順

1. このフォルダをMacにコピーし、`SignalMate.xcodeproj` を Xcode 16 以降で開く。
2. ターゲット SignalMate の Signing & Capabilities で自分の開発チームを選択する
   （Bundle ID `com.signalmate.app` は必要に応じて変更）。
3. StoreKitテスト: スキーム編集 > Run > Options > StoreKit Configuration で
   `SignalMate.storekit` を選択すると、実課金なしで購入フローを確認できる。
4. iPhone / iPad（iOS 17+）実機で実行する（シミュレータではBluetoothスキャン不可）。

## 未検証事項（重要）

- **この開発環境はLinuxで Xcode / Swift が無いため、コンパイル確認は一切できていません。**
  ファイル構成・pbxprojの参照整合性・JSON妥当性・括弧バランスの静的チェックのみ実施済み。
  初回ビルド（Codemagic）で型エラー等が出る可能性があります。
- Bluetoothの実挙動（Pencil / AirPods / 他社イヤホンの検出）は実機確認が必須です。

## 未完成 / 残タスク

- [ ] GitHub 空リポジトリ作成（本人）と push、Codemagic 登録
- [ ] Codemagic での初回ビルドとエラー修正、実機確認
- [ ] App Store Connect に Pro 商品（`com.signalmate.pro.unlock`、非消耗型、$4.99）を登録
- [ ] AppIcon の正式デザイン（現在は仮の信号波マーク）
- [ ] アプリ名 SignalMate の正式決定（仮名）
- [ ] App Store 用のプライバシーポリシー、スクリーンショット、説明文
      （「見つけられない機器」を説明文にも明記して返金レビューを防ぐ）
