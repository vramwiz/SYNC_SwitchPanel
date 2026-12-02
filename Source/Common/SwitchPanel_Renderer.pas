unit SwitchPanel_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 部品の姿勢・法線・材質色を頂点に展開し、StandFan と同じ DrawPoly 経路で送出する。

interface

uses
  AviUtl2FilterTypes, SwitchPanel_Settings, SwitchPanel_Mesh, SwitchPanel_Model;

type
  TPanelDepthItem = record
    Index: Integer;
    Depth: Single;
  end;

  TPanelRenderer = class
  private
    // インスタンス固有の送出用頂点。カメラ深度を使えない場合にだけ整列済み配列を作る。
    FVertices, FSorted: TArray<TVertexColorNorm>;
    FDepthItems: TArray<TPanelDepthItem>;
    FVertexCount: Integer;
    FLastSettings: TPanelSettings;
    FSortedAxis: TPanelVector;
    FPrepared, FSortedValid: Boolean;
    procedure AddMesh(const Mesh: TPanelMesh; const Center: TPanelVector;
      const Pose: TControlPose; const Palette: TPanelPalette; Lit: Boolean;
      DepthScale: Single = 1);
    procedure Assemble(const Settings: TPanelSettings);
    procedure SortForOutput(const Axis: TPanelVector);
  public
    // エフェクトが頂点バッファを所有する。Video はこの呼び出し中だけ借用する。
    procedure Draw(Video: PFILTER_PROC_VIDEO; const Settings: TPanelSettings;
      CameraAPIAvailable: Boolean);
  end;

// DLL 初期化・終了時に読み取り専用メッシュを生成・解放する。
procedure PreparePanelRenderer;
procedure ReleasePanelRenderer;

implementation

uses
  System.Math, System.Generics.Collections, System.Generics.Defaults;

const
  WhitePixel: TPIXEL_RGBA = (R:255; G:255; B:255; A:255);
  KeyLight: TPanelVector = (X:-0.39; Y:-0.51; Z:-0.766);
  Highlight: TPanelVector = (X:-0.21; Y:-0.27; Z:-0.94);
  ObjectFlagCameraTarget = 4;
  MaxDrawVertices = 12288;
  BasePose: TControlPose = (Pitch:0; Yaw:0; PivotY:0; PivotZ:0; ShiftY:0; ShiftZ:0; Shade:1);
  Ambient: array[TPanelFinish] of Single = (0.59,0.54,0.36,0.54,0.11,0.45);
  Diffuse: array[TPanelFinish] of Single = (0.39,0.40,0.45,0.32,0.21,0.38);
  Specular: array[TPanelFinish] of Single = (0.11,0.23,0.53,0.02,0.075,0.20);

var
  Models: array[TSwitchKind] of TPanelModel;
  DepthComparer: IComparer<TPanelDepthItem>;

function CompareDepth(const A, B: TPanelDepthItem): Integer;
begin
  if A.Depth > B.Depth then Exit(-1);
  if A.Depth < B.Depth then Exit(1);
  Result := A.Index-B.Index;
end;

procedure PreparePanelRenderer;
var
  Kind: TSwitchKind;
begin
  if Assigned(DepthComparer) then Exit;
  for Kind := Low(TSwitchKind) to High(TSwitchKind) do
    BuildPanelModel(Kind,Models[Kind]);
  DepthComparer := TComparer<TPanelDepthItem>.Construct(CompareDepth);
end;

procedure ReleasePanelRenderer;
var
  Kind: TSwitchKind;
begin
  for Kind := Low(TSwitchKind) to High(TSwitchKind) do
    Models[Kind] := Default(TPanelModel);
  DepthComparer := nil;
end;

function SameSettings(const A, B: TPanelSettings): Boolean;
begin
  Result := (A.Kind = B.Kind) and (A.Layout = B.Layout) and
    (A.Operated[psA] = B.Operated[psA]) and (A.Operated[psB] = B.Operated[psB]) and
    (A.Lit[psA] = B.Lit[psA]) and (A.Lit[psB] = B.Lit[psB]) and
    (A.ThicknessScale = B.ThicknessScale) and (A.PanelColor = B.PanelColor) and
    (A.ButtonColors[psA][pcSwitch] = B.ButtonColors[psA][pcSwitch]) and
    (A.ButtonColors[psA][pcLamp] = B.ButtonColors[psA][pcLamp]) and
    (A.ButtonColors[psB][pcSwitch] = B.ButtonColors[psB][pcSwitch]) and
    (A.ButtonColors[psB][pcLamp] = B.ButtonColors[psB][pcLamp]);
end;

function ResolveColor(const Face: TPanelTriangle; const Palette: TPanelPalette): TPanelVector;
var
  Color: Cardinal;
begin
  Color := Face.Color;
  Result := Vec(((Color shr 16) and 255)/255,((Color shr 8) and 255)/255,(Color and 255)/255);
  if Face.Tint <> pcFixed then
  begin
    Color := Palette[Face.Tint];
    Result.X := Result.X * ((Color shr 16) and 255)/255;
    Result.Y := Result.Y * ((Color shr 8) and 255)/255;
    Result.Z := Result.Z * (Color and 255)/255;
  end;
end;

procedure TPanelRenderer.AddMesh(const Mesh: TPanelMesh; const Center: TPanelVector;
  const Pose: TControlPose; const Palette: TPanelPalette; Lit: Boolean; DepthScale: Single);
const
  // AviUtl2 は画面上で時計回りを表面として扱う。
  HostOrder: array[0..2] of Integer = (0,2,1);
var
  I, J: Integer;
  Face: ^TPanelTriangle;
  Corner: ^TPanelVertex;
  V: ^TVertexColorNorm;
  N, Color: TPanelVector;
  X, Y, Z, PitchSin, PitchCos, YawSin, YawCos, Light, Glint: Single;
  InverseDepth, InverseNormalLength: Single;
begin
  SinCos(Pose.Pitch,PitchSin,PitchCos);
  SinCos(Pose.Yaw,YawSin,YawCos);
  InverseDepth := 1/DepthScale;
  for I := 0 to High(Mesh) do
  begin
    Face := @Mesh[I];
    Color := ResolveColor(Face^,Palette);
    for J := 0 to 2 do
    begin
      Corner := @Face^.Vertices[HostOrder[J]];
      V := @FVertices[FVertexCount];
      Inc(FVertexCount);
      Y := Corner^.Position.Y-Pose.PivotY;
      Z := Corner^.Position.Z*DepthScale-Pose.PivotZ;
      V^.X := Corner^.Position.X+Center.X;
      V^.Y := Y*PitchCos-Z*PitchSin+Pose.PivotY+Center.Y+Pose.ShiftY;
      V^.Z := Y*PitchSin+Z*PitchCos+Pose.PivotZ+Center.Z+Pose.ShiftZ;
      N := Corner^.Normal;
      if (DepthScale <> 1) and (N.Z <> 0) and ((N.X <> 0) or (N.Y <> 0)) then
      begin
        // 座標を奥行き方向に伸縮した分、法線を逆の倍率で補正する。
        N.Z := N.Z*InverseDepth;
        InverseNormalLength := 1/Sqrt(Dot(N,N));
        N := Vec(N.X*InverseNormalLength,N.Y*InverseNormalLength,N.Z*InverseNormalLength);
      end;
      N := Vec(N.X,N.Y*PitchCos-N.Z*PitchSin,N.Y*PitchSin+N.Z*PitchCos);
      if Pose.Yaw <> 0 then
      begin
        // Y 軸の支点を中心に、前後と左右の位置・法線を回す。
        X := Corner^.Position.X;
        Z := Y*PitchSin+Z*PitchCos;
        V^.X := X*YawCos+Z*YawSin+Center.X;
        V^.Z := -X*YawSin+Z*YawCos+Pose.PivotZ+Center.Z+Pose.ShiftZ;
        N := Vec(N.X*YawCos+N.Z*YawSin,N.Y,-N.X*YawSin+N.Z*YawCos);
      end;
      Light := Ambient[Face^.Finish]+Diffuse[Face^.Finish]*Max(0,Dot(N,KeyLight));
      Glint := Specular[Face^.Finish]*Sqr(Sqr(Max(0,Dot(N,Highlight))));
      if Lit then
      begin
        // 表示灯は操作から独立した発光色を持つ。
        Light := 0.82+0.22*Light;
        Glint := 0.16+Glint;
      end;
      V^.R := Min(1,(Color.X*Light+Glint)*Pose.Shade);
      V^.G := Min(1,(Color.Y*Light+Glint)*Pose.Shade);
      V^.B := Min(1,(Color.Z*Light+Glint)*Pose.Shade);
      V^.A := 1;
      V^.NX := N.X;
      V^.NY := N.Y;
      V^.NZ := N.Z;
    end;
  end;
end;

procedure TPanelRenderer.Assemble(const Settings: TPanelSettings);
var
  Model: ^TPanelModel;
  Module: ^TSwitchModule;
  Plate: ^TPanelPlate;
  Effective: TPanelSettings;
  Palette: TPanelPalette;
  Color: TPanelColor;
  Slot: TPanelSlot;
  Count, SlotCount: Integer;
  Pose, LampPose: TControlPose;
  LampLit: Boolean;
begin
  Model := @Models[Settings.Kind];
  Module := @Model^.Switch;
  if (Settings.Layout = plVertical) and (Length(Model^.VerticalSwitch.Control) > 0) then
    Module := @Model^.VerticalSwitch;
  Effective := Settings;
  if Settings.Layout = plSingle then
  begin
    Effective.Operated[psB] := False;
    Effective.Lit[psB] := False;
    Effective.ButtonColors[psB] := Default(TPanelButtonColors);
  end;
  if Length(Module^.Lamp) = 0 then
  begin
    Effective.Lit[psA] := False;
    Effective.Lit[psB] := False;
    for Slot := Low(TPanelSlot) to High(TPanelSlot) do
      Effective.ButtonColors[Slot][pcLamp] := DefaultPanelColors[pcLamp];
  end;
  // 描画に使わない B と表示灯の値を除き、同じ頂点列を再利用する。
  if FPrepared and SameSettings(FLastSettings,Effective) then Exit;

  Plate := @Model^.Plates[Effective.Layout];
  SlotCount := 1+Ord(Effective.Layout <> plSingle);
  Count := 3*(Length(Plate^.Mesh)+Length(Plate^.FrontDetails)+SlotCount*
    (Length(Module^.Fixed)+Length(Module^.Control)+Length(Module^.Lamp)));
  if Length(FVertices) < Count then SetLength(FVertices,Count);
  Palette := DefaultPanelColors;
  Palette[pcPanel] := Effective.PanelColor;
  if Palette[pcPanel] = DefaultPanelColors[pcPanel] then
    Palette[pcPanel] := Model^.PanelColor;

  FVertexCount := 0;
  AddMesh(Plate^.Mesh,Vec(0,0,0),BasePose,Palette,False,Effective.ThicknessScale);
  AddMesh(Plate^.FrontDetails,Vec(0,0,0),BasePose,Palette,False);
  for Slot := psA to TPanelSlot(SlotCount-1) do
  begin
    for Color := pcSwitch to pcLamp do
    begin
      Palette[Color] := Effective.ButtonColors[Slot][Color];
      if Palette[Color] = DefaultPanelColors[Color] then
        Palette[Color] := Model^.ButtonColors[Slot][Color];
    end;
    Pose := Module^.Pose[Effective.Operated[Slot]];
    AddMesh(Module^.Fixed,Plate^.Centers[Slot],BasePose,Palette,False);
    AddMesh(Module^.Control,Plate^.Centers[Slot],Pose,Palette,False);
    LampPose := BasePose;
    LampLit := Effective.Lit[Slot];
    if Module^.LampMoves then
    begin
      LampPose := Pose;
      if LampLit or not Module^.LampCoversFace then LampPose.Shade := 1;
    end;
    if Module^.LampCoversFace then
    begin
      if not LampLit then
        Palette[pcLamp] := Palette[pcSwitch]
      else if (Effective.ButtonColors[Slot][pcLamp] = DefaultPanelColors[pcLamp]) and
        (Effective.ButtonColors[Slot][pcSwitch] <> DefaultPanelColors[pcSwitch]) and
        ((Palette[pcSwitch] and $C0C0C0) <> 0) then
        Palette[pcLamp] := Palette[pcSwitch];
    end
    else if not LampLit and (Module^.ZeroDisplayColor <> 0) then
    begin
      Palette[pcLamp] := Module^.ZeroDisplayColor;
      LampLit := True;
    end;
    AddMesh(Module^.Lamp,Plate^.Centers[Slot],LampPose,Palette,LampLit);
  end;
  FLastSettings := Effective;
  FPrepared := True;
  FSortedValid := False;
end;

procedure TPanelRenderer.SortForOutput(const Axis: TPanelVector);
var
  I, Index: Integer;
  A, B, C: ^TVertexColorNorm;
begin
  if FSortedValid and (FSortedAxis.X = Axis.X) and (FSortedAxis.Y = Axis.Y) and
    (FSortedAxis.Z = Axis.Z) then Exit;
  SetLength(FDepthItems,FVertexCount div 3);
  SetLength(FSorted,FVertexCount);
  for I := 0 to High(FDepthItems) do
  begin
    Index := I*3;
    A := @FVertices[Index];
    B := @FVertices[Index+1];
    C := @FVertices[Index+2];
    FDepthItems[I].Index := Index;
    FDepthItems[I].Depth := (A^.X+B^.X+C^.X)*Axis.X +
      (A^.Y+B^.Y+C^.Y)*Axis.Y + (A^.Z+B^.Z+C^.Z)*Axis.Z;
  end;
  TArray.Sort<TPanelDepthItem>(FDepthItems,DepthComparer);
  for I := 0 to High(FDepthItems) do
    Move(FVertices[FDepthItems[I].Index],FSorted[I*3],3*SizeOf(TVertexColorNorm));
  FSortedAxis := Axis;
  FSortedValid := True;
end;

// ホストの回転・拡大率から、オブジェクト座標での奥行き方向を求める。
function DepthAxis(const Output: TOBJECT_IMAGE_PARAM): TPanelVector;
var
  SX, CX, SY, CY: Double;
begin
  SinCos(DegToRad(Output.RX),SX,CX);
  SinCos(DegToRad(Output.RY),SY,CY);
  Result := Vec(-SY*Output.SX,SX*CY*Output.SY,CX*CY*Output.SZ);
end;

procedure Submit(Video: PFILTER_PROC_VIDEO; const Vertices: TArray<TVertexColorNorm>;
  VertexCount: Integer);
var
  Offset, Count: Integer;
begin
  Offset := 0;
  while Offset < VertexCount do
  begin
    Count := Min(MaxDrawVertices,VertexCount-Offset);
    if not Video^.DrawPoly(VERTEX_TRIANGLE_COLOR_NORM,@Vertices[Offset],Count,nil) then Exit;
    Inc(Offset,Count);
  end;
end;

procedure TPanelRenderer.Draw(Video: PFILTER_PROC_VIDEO; const Settings: TPanelSettings;
  CameraAPIAvailable: Boolean);
var
  Output: TOBJECT_IMAGE_PARAM;
  Axis: TPanelVector;
  HasOutput, UseDepthBuffer: Boolean;
  Plate: ^TPanelPlate;
begin
  if not Assigned(Video^.DrawPoly) or not Assigned(Video^.SetImageData) then Exit;
  Video^.SetImageData(@WhitePixel,1,1);
  Plate := @Models[Settings.Kind].Plates[Settings.Layout];
  if Assigned(Video^.SetDefaultAnchor) then
    Video^.SetDefaultAnchor(Plate^.Width,Plate^.Height);
  Output := Default(TOBJECT_IMAGE_PARAM);
  HasOutput := Assigned(Video^.GetOutputImageParam) and
    Video^.GetOutputImageParam(nil,0,@Output,SizeOf(Output));
  if HasOutput and (Output.Alpha <= 0) then Exit;

  UseDepthBuffer := (Video^.Object_^.Flag and ObjectFlagCameraTarget) <> 0;
  if CameraAPIAvailable and Assigned(Video^.GetCameraMode) then
    UseDepthBuffer := Video^.GetCameraMode() <> 0;
  UseDepthBuffer := UseDepthBuffer and (not HasOutput or (Output.Alpha >= 1));
  Assemble(Settings);
  try
    if Assigned(Video^.SetCullingState) then Video^.SetCullingState(True);
    if UseDepthBuffer then
      Submit(Video,FVertices,FVertexCount)
    else
    begin
      Axis := Vec(0,0,1);
      if HasOutput then Axis := DepthAxis(Output);
      SortForOutput(Axis);
      Submit(Video,FSorted,FVertexCount);
    end;
  finally
    if Assigned(Video^.SetCullingState) then Video^.SetCullingState(False);
  end;
end;

end.
