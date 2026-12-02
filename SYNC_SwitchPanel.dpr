library SYNC_SwitchPanel;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の初期化、終了、最低対応バージョン、登録テーブルの入口。

{$ALIGN 8}

uses
  AviUtl2FilterTypes in 'Source\Lib\AviUtl2FilterTypes.pas',
  PluginFilterTable in 'Source\Lib\FilterTable\PluginFilterTable.pas',
  SwitchPanel_Settings in 'Source\Common\SwitchPanel_Settings.pas',
  SwitchPanel_Mesh in 'Source\Common\SwitchPanel_Mesh.pas',
  SwitchPanel_Model in 'Source\Common\SwitchPanel_Model.pas',
  SwitchPanel_Renderer in 'Source\Common\SwitchPanel_Renderer.pas',
  SwitchPanel_Parameters in 'Source\Plugin\Filter\SwitchPanel_Parameters.pas',
  SYNC_SwitchPanel_FilterPlugin in 'Source\Plugin\Filter\SYNC_SwitchPanel_FilterPlugin.pas';

{$R *.res}

// 対応するホストで共有メッシュと登録テーブルを準備する。成功時は1。
function InitializePlugin(Version: Cardinal): Byte; cdecl;
begin
  Result := 0;
  if Version < SWITCH_PANEL_REQUIRED_VERSION then Exit;
  try
    SetPanelHostVersion(Version);
    GetPanelFilterTable;
    PreparePanelRenderer;
    Result := 1;
  except
    ReleasePanelRenderer;
  end;
end;

// 各エフェクトが破棄された後に DLL 所有の共有メッシュを解放する。
procedure UninitializePlugin; cdecl;
begin
  ReleasePanelRenderer;
end;

// ホストへ SDK 形式の最低対応バージョンを返す。
function RequiredVersion: Cardinal; cdecl;
begin
  Result := SWITCH_PANEL_REQUIRED_VERSION;
end;

// DLL 所有の登録テーブルを返す。取得失敗時は nil。
function GetFilterPluginTable: PFILTER_PLUGIN_TABLE; cdecl;
begin
  Result := nil;
  try
    Result := GetPanelFilterTable;
  except
    // DLL 境界の外へ Delphi 例外を伝播させない。
  end;
end;

exports
  RequiredVersion name 'RequiredVersion',
  InitializePlugin name 'InitializePlugin',
  UninitializePlugin name 'UninitializePlugin',
  GetFilterPluginTable name 'GetFilterPluginTable';

begin
end.
