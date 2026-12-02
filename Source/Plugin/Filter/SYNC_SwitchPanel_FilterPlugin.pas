unit SYNC_SwitchPanel_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// メディアオブジェクト「スイッチパネル」の登録と、インスタンスごとの描画資源の管理。

interface

uses
  AviUtl2FilterTypes;

const
  SWITCH_PANEL_REQUIRED_VERSION = 2011600;

// 初期化中にホストバージョンを記録し、2.1.17 以降のカメラ API を選ぶ。
procedure SetPanelHostVersion(Version: Cardinal);
// DLL 所有の登録テーブルを返す。ホストでの解放は不要。
function GetPanelFilterTable: PFILTER_PLUGIN_TABLE;

implementation

uses
  System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  SwitchPanel_Renderer, SwitchPanel_Settings, SwitchPanel_Parameters;

const
  PluginInformation = 'スイッチパネル / SYNC_SwitchPanel v1.0.0'#13#10
    + 'Copyright (c) 2026 VRAMの魔術師'#13#10
    + 'GNU General Public License v3.0 (GPL-3.0-only)';

type
  TPanelSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TPanelRenderer;
  public
    // エフェクトの寿命に合わせて描画バッファと排他ロックを所有する。
    constructor Create;
    destructor Destroy; override;
    // ホストの現在値を借用し、インスタンス固有のバッファを排他更新する。
    procedure Draw(Video: PFILTER_PROC_VIDEO);
  end;

var
  TableRegistered, CameraAPIAvailable: Boolean;

procedure SetPanelHostVersion(Version: Cardinal);
begin
  CameraAPIAvailable := Version >= 2011700;
end;

constructor TPanelSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TPanelRenderer.Create;
end;

destructor TPanelSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

procedure TPanelSession.Draw(Video: PFILTER_PROC_VIDEO);
var
  Settings: TPanelSettings;
begin
  FLock.Acquire;
  try
    ReadPanelSettings(Settings);
    FRenderer.Draw(Video,Settings,CameraAPIAvailable);
  finally
    FLock.Release;
  end;
end;

function PanelCreate(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TPanelSession.Create;
  except
    // 初期化失敗時は userdata を設定しない。
  end;
end;

procedure PanelDestroy(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TPanelSession(UserData).Free;
  except
    // DLL 境界の外へ Delphi 例外を伝播させない。
  end;
end;

function PanelProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
begin
  Result := 0; // DrawPoly を使用し、標準画像の出力を抑止する。
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) then Exit;
  try
    TPanelSession(Video^.UserData).Draw(Video);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_SwitchPanel render: '+E.Message));
  end;
end;

function GetPanelFilterTable: PFILTER_PLUGIN_TABLE;
begin
  Result := GetPluginTable;
  if TableRegistered then Exit;
  SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
    'スイッチパネル','SYNC',PluginInformation,PanelProcVideo,nil);
  RegisterPanelParameters;
  Result^.Func_Create := PanelCreate;
  Result^.Func_Destroy := PanelDestroy;
  TableRegistered := True;
end;

end.
