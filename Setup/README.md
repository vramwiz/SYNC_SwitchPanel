# スイッチパネルの配布 ZIP

`Setup\make_release_zip.bat` は `SYNC_SwitchPanel.auf2` を専用フォルダー付きの ZIP にまとめ、カタログの対象バージョンに AUF2 の XXH3-128 を書き込みます。

~~~bat
Setup\make_release_zip.bat
~~~

既定の AUF2 の参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_SwitchPanel` です。[公式の xxHash v0.8.4](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4) の `xxhsum.exe` を `Win64\Dependencies\xxHash-0.8.4` または PATH 上に置きます。参照先を指定して実行することもできます。

~~~bat
Setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_SwitchPanel" -XxhsumPath "D:\Tools\xxhsum.exe"
~~~

ZIP には AUF2、README、ライセンス全文、共通基盤の案内、README の画像を含めます。GitHub Releases には `SYNC_SwitchPanel.zip` と `SYNC_SwitchPanel.catalog.json` を添付します。
