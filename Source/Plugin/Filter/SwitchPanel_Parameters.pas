unit SwitchPanel_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の標準設定項目と、各フレームの二値状態の読み取り。

interface

uses
  SwitchPanel_Settings;

// DLL 所有の設定項目を AviUtl2 の表示順で登録する。
procedure RegisterPanelParameters;
// 現在フレームのホスト設定を値としてコピーする。設定ポインターは保持しない。
procedure ReadPanelSettings(out Settings: TPanelSettings);

implementation

uses
  AviUtl2FilterTypes, PluginFilterTable, System.Math;

const
  // 1 は旧版の「昭和後期」。既存プロジェクト用に予約し、読み取り時は平成へ割り当てる。
  KindOptions: array[Ord(Low(TSwitchKind))..Ord(High(TSwitchKind))+1] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'照明スイッチ（昭和）'; Value:0),
    (Name:'照明スイッチ（平成）'; Value:2),
    (Name:'照明スイッチ（令和）'; Value:3),
    (Name:'丸型押しボタン'; Value:4),
    (Name:'角型押しボタン'; Value:5),
    (Name:'非常停止ボタン'; Value:6),
    (Name:'シーソー式スイッチ'; Value:7),
    (Name:'レバー式スイッチ'; Value:8),
    (Name:'スライド式スイッチ'; Value:9),
    (Name:nil; Value:0));

  LayoutOptions: array[0..3] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'単独'; Value:Ord(plSingle)),
    (Name:'2連縦'; Value:Ord(plVertical)),
    (Name:'2連横'; Value:Ord(plHorizontal)),
    (Name:nil; Value:0));
  ColorNames: array[TPanelSlot,pcSwitch..pcLamp] of PWideChar = (
    ('スイッチ本体の色A','表示灯の色A'),
    ('スイッチ本体の色B','表示灯の色B'));
  LegacyColorNames: array[pcSwitch..pcLamp] of PWideChar = ('スイッチ本体の色','表示灯の色');

var
  BasicGroup, LayoutGroup, OperationGroup, ColorGroup: TFILTER_ITEM_GROUP;
  KindItem, LayoutItem: TFILTER_ITEM_SELECT;
  ThicknessTrack: TFILTER_ITEM_TRACK;
  OperationItems, LampItems: array[TPanelSlot] of TFILTER_ITEM_TRACK;
  PanelColorItem: TFILTER_ITEM_COLOR;
  ColorItems: array[TPanelSlot,pcSwitch..pcLamp] of TFILTER_ITEM_COLOR;
  LegacyColorItems: array[pcSwitch..pcLamp] of TFILTER_ITEM_COLOR;
  LegacyColorRules: array[pcSwitch..pcLamp] of TFILTER_ITEM_HIDE_RULE;

procedure AddPanelColor(var Item: TFILTER_ITEM_COLOR; Name: PWideChar; Color: Cardinal);
begin
  AddColor(Item,Name,Byte(Color and 255),Byte((Color shr 8) and 255),Byte(Color shr 16));
end;

function ReadColor(const Item: TFILTER_ITEM_COLOR): Cardinal;
begin
  Result := Cardinal(Item.R) shl 16 or Cardinal(Item.G) shl 8 or Item.B;
end;

procedure RegisterPanelParameters;
var
  Slot: TPanelSlot;
  Key: TPanelColor;
begin
  AddGroup(BasicGroup,'基本設定',1);
  AddSelect(KindItem,'スイッチの種類',KindOptions[Ord(DefaultSwitchKind)].Value,@KindOptions[0]);
  AddGroup(LayoutGroup,'配置設定',1);
  AddSelect(LayoutItem,'スイッチ配置',Ord(plSingle),@LayoutOptions[0]);
  AddTrack(ThicknessTrack,'厚み',DefaultThicknessPercent,MinThicknessPercent,MaxThicknessPercent,1);
  AddGroup(OperationGroup,'操作設定',1);
  // 標準の中間点・移動方法でタイミングを指定できる。描画は常に二値で評価する。
  AddTrack(OperationItems[psA],'操作A',0,0,1,1);
  AddTrack(OperationItems[psB],'操作B',0,0,1,1);
  AddTrack(LampItems[psA],'表示A',0,0,1,1);
  AddTrack(LampItems[psB],'表示B',0,0,1,1);
  AddGroup(ColorGroup,'色設定',0);
  AddPanelColor(PanelColorItem,'土台の色',DefaultPanelColors[pcPanel]);
  for Slot := Low(TPanelSlot) to High(TPanelSlot) do
    for Key := pcSwitch to pcLamp do
      AddPanelColor(ColorItems[Slot,Key],ColorNames[Slot,Key],DefaultPanelColors[Key]);

  // 旧版で共通だった色の保存名を保持する。
  for Key := pcSwitch to pcLamp do
  begin
    AddPanelColor(LegacyColorItems[Key],LegacyColorNames[Key],DefaultPanelColors[Key]);
    AddAlwaysHideRule(LegacyColorRules[Key],LegacyColorNames[Key]);
  end;
end;

function IsOn(Value: Double): Boolean;
begin
  Result := not IsNan(Value) and not IsInfinite(Value) and (Value >= 0.5);
end;

procedure ReadPanelSettings(out Settings: TPanelSettings);
var
  Kind: TSwitchKind;
  Slot: TPanelSlot;
  Key: TPanelColor;
  Color: Cardinal;
begin
  Settings := Default(TPanelSettings);
  Settings.Kind := DefaultSwitchKind;
  // 未指定の初期値や不正な補間値でも正の倍率を渡す。
  Settings.ThicknessScale := 1;
  if not IsNan(ThicknessTrack.Value) and not IsInfinite(ThicknessTrack.Value) then
    Settings.ThicknessScale := EnsureRange(ThicknessTrack.Value,
      MinThicknessPercent,MaxThicknessPercent)/DefaultThicknessPercent;
  for Kind := Low(TSwitchKind) to High(TSwitchKind) do
    if KindOptions[Ord(Kind)].Value = KindItem.Value then
    begin
      Settings.Kind := Kind;
      Break;
    end;
  if InRange(LayoutItem.Value,Ord(Low(TPanelLayout)),Ord(High(TPanelLayout))) then
    Settings.Layout := TPanelLayout(LayoutItem.Value);
  for Slot := Low(TPanelSlot) to High(TPanelSlot) do
  begin
    Settings.Operated[Slot] := IsOn(OperationItems[Slot].Value);
    Settings.Lit[Slot] := IsOn(LampItems[Slot].Value);
    for Key := pcSwitch to pcLamp do
    begin
      Color := ReadColor(ColorItems[Slot,Key]);
      if Color = DefaultPanelColors[Key] then Color := ReadColor(LegacyColorItems[Key]);
      Settings.ButtonColors[Slot][Key] := Color;
    end;
  end;
  Settings.PanelColor := ReadColor(PanelColorItem);
end;

end.
