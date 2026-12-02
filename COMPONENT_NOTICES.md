# ライセンスと共通基盤の由来

スイッチパネル（SYNC_SwitchPanel） Copyright (c) 2026 VRAMの魔術師

本体と自作のDelphi用SDKのソースコードは GNU General Public License v3.0（GPL-3.0-only）です。全文は [LICENSE](LICENSE) を参照してください。

- **SYNC_WeatherFX**。Delphi の Win64 設定、ビルドイベント、DLL 公開関数の構成、フィルターテーブル登録処理を継承しています。登録処理の元は Syncroh2 / SYNC_Lyrics です。
- **SYNC_StandFan**。VRAMの魔術師による Delphi 用 AviUtl2 SDK の型定義、法線付きポリゴンの作成、ホストへの描画とカメラ判定を継承しています。

本体は Delphi RTL を使用します。各スイッチはコードで生成するポリゴンで構成します。
