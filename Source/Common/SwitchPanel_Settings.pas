unit SwitchPanel_Settings;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// プラグインの保存値と描画側で共有する設定。

interface

type
  // 保存値との対応は SwitchPanel_Parameters のセレクタに定義する。
  TSwitchKind = (skShowa, skHeisei, skReiwa, skRound, skSquare,
    skEmergency, skRocker, skLever, skSlide);
  TPanelLayout = (plSingle, plVertical, plHorizontal);
  TPanelSlot = (psA, psB);
  TPanelColor = (pcFixed, pcPanel, pcSwitch, pcLamp);
  TPanelPalette = array[pcPanel..pcLamp] of Cardinal;  // $RRGGBB
  TPanelButtonColors = array[pcSwitch..pcLamp] of Cardinal;

  TPanelSettings = record
    Kind: TSwitchKind;
    Layout: TPanelLayout;
    ThicknessScale: Single;  // 種類別の土台厚に対する倍率。
    Operated, Lit: array[TPanelSlot] of Boolean;
    PanelColor: Cardinal;
    ButtonColors: array[TPanelSlot] of TPanelButtonColors;
  end;

const
  DefaultSwitchKind = skHeisei;
  DefaultThicknessPercent = 100;
  MinThicknessPercent = 10;
  MaxThicknessPercent = 300;
  // この値の色欄は、選択中の種類に定めた標準色を使う。
  DefaultPanelColors: TPanelPalette = ($E6DFCD, $F2ECDC, $85ED89);

implementation

end.
