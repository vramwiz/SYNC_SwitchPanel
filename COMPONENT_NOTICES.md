# ライセンスと共通基盤

**スイッチパネル（SYNC_SwitchPanel）**

Copyright (c) 2026 VRAMの魔術師

本体、同梱の自作 Delphi 用 SDK、フィルターテーブルの登録処理、配布用スクリプト、描画例は GNU General Public License v3.0（GPL-3.0-only）で提供します。[ライセンス全文](LICENSE)

- Delphi 用 AviUtl2 SDK は VRAMの魔術師が作成したものです。
- プロジェクト設定、フィルターテーブルの登録処理、配布用スクリプトは SYNC_WeatherFX の共通基盤を継承しています。登録処理の元は Syncroh2 / SYNC_Lyrics です。[SYNC_WeatherFX](https://github.com/vramwiz/SYNC_WeatherFX)
- メッシュ生成と AviUtl2 へのポリゴン送出は SYNC_StandFan の実装を継承しています。[SYNC_StandFan](https://github.com/vramwiz/SYNC_StandFan)

本体は Delphi RTL を使用します。配布物に AviUtl2 本体、Delphi 開発環境、配布作業用の xxhsum は含まれません。描画例はプラグインが生成したポリゴンから作成しています。

[対応する v1.0.0 のソースコード](https://github.com/vramwiz/SYNC_SwitchPanel/tree/v1.0.0)
