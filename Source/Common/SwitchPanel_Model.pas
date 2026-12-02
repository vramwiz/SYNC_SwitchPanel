unit SwitchPanel_Model;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 種類別のパネル、固定部、可動部、表示灯をポリゴンで生成する。

interface

uses
  SwitchPanel_Settings, SwitchPanel_Mesh;

type
  TControlPose = record
    Pitch, Yaw, PivotY, PivotZ, ShiftY, ShiftZ, Shade: Single;
  end;

  TPanelPlate = record
    Mesh: TPanelMesh;  // 前面は Z=0。後方にだけ厚みを持つ。
    FrontDetails: TPanelMesh;  // ねじと継ぎ目は土台の厚み変更から独立する。
    Width, Height: Integer;
    Centers: array[TPanelSlot] of TPanelVector;
  end;

  TSwitchModule = record
    Fixed, Control, Lamp: TPanelMesh;
    Pose: array[Boolean] of TControlPose;
    LampMoves, LampCoversFace: Boolean;
    ZeroDisplayColor: Cardinal;  // 非ゼロの場合、表示が 0 のときにこの色で点灯する。
  end;

  TPanelModel = record
    Plates: array[TPanelLayout] of TPanelPlate;
    Switch, VerticalSwitch: TSwitchModule;
    PanelColor: Cardinal;
    ButtonColors: array[TPanelSlot] of TPanelButtonColors;
  end;

// 種類別の土台、可動部、レンズを生成する。Model が配列を所有し、描画時は共有して読み取る。
procedure BuildPanelModel(Kind: TSwitchKind; out Model: TPanelModel);

implementation

uses
  System.Math;

const
  FullColor = $FFFFFF;
  DarkSeam = $353433;
  Steel = $AAA9A3;
  ChromeEdge = $CDCDC7;

type
  TPanelStyle = record
    HalfWidth, HalfHeight, Radius, Depth, Bevel: Integer;
    Finish: TPanelFinish;
    Screws: Boolean;
    Palette: TPanelPalette;
  end;

const
  Styles: array[TSwitchKind] of TPanelStyle = (
    (HalfWidth:48; HalfHeight:66; Radius:5; Depth:6; Bevel:2;
     Finish:pfPlastic; Screws:True; Palette:($EAD9A8,$2C2220,$D2AA54)),
    (HalfWidth:48; HalfHeight:82; Radius:9; Depth:8; Bevel:3;
     Finish:pfPlastic; Screws:False; Palette:($DBDCD8,$EEEEEA,$FF4139)),
    (HalfWidth:48; HalfHeight:83; Radius:13; Depth:9; Bevel:4;
     Finish:pfPlastic; Screws:False; Palette:($DEE5E9,$EDF2F4,$85ED92)),

    (HalfWidth:56; HalfHeight:56; Radius:10; Depth:12; Bevel:3;
     Finish:pfPlastic; Screws:False; Palette:($697278,$C62B24,$FF4233)),
    (HalfWidth:48; HalfHeight:59; Radius:6; Depth:7; Bevel:3;
     Finish:pfPlastic; Screws:True; Palette:($BAB19E,$151516,$54F186)),
    (HalfWidth:54; HalfHeight:87; Radius:8; Depth:8; Bevel:3;
     Finish:pfPlastic; Screws:False; Palette:($E6B62C,$805669,$FF453C)),
    (HalfWidth:52; HalfHeight:67; Radius:8; Depth:13; Bevel:4;
     Finish:pfPlastic; Screws:False; Palette:($666D73,$292E32,$BAC7CC)),
    (HalfWidth:53; HalfHeight:59; Radius:8; Depth:13; Bevel:3;
     Finish:pfMetal; Screws:True; Palette:($9CA3A8,$2F343B,$A5E39E)),
    (HalfWidth:46; HalfHeight:70; Radius:8; Depth:12; Bevel:3;
     Finish:pfPlastic; Screws:True; Palette:($B8B6AA,$333735,$9BDAA6)));

procedure Box(var Mesh: TPanelMeshBuilder; X,Y, HalfWidth,HalfHeight, Radius,
  Front,Back,Bevel: Single; Color: Cardinal);
begin
  Mesh.Rounded(Vec(X,Y,0),HalfWidth,HalfHeight,Radius,[
    Section(Bevel,Front,Color), Section(0,Front+Bevel,Color),
    Section(0,Back-Bevel,Color), Section(Bevel,Back,Color)]);
end;

procedure Disc(var Mesh: TPanelMeshBuilder; X,Y,Radius, Front,Back,Bevel: Single;
  Segments: Integer; Color: Cardinal);
begin
  Mesh.Lathe(Vec(X,Y,0),Segments,[
    Section(0,Front,Color), Section(Radius-Bevel,Front,Color),
    Section(Radius,Front+Bevel,Color), Section(Radius,Back-Bevel,Color),
    Section(Radius-Bevel,Back,Color), Section(0,Back,Color)]);
end;

procedure Screw(var Mesh: TPanelMeshBuilder; X,Y: Single);
begin
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfMetal;
  Disc(Mesh,X,Y,4.9,-1.25,0.5,0.45,12,Steel);
  Mesh.Finish := pfRubber;
  Box(Mesh,X,Y,3.15,0.65,0.55,-1.4,-1.18,0.08,$4A4843);
end;

procedure ShowaScrew(var Mesh: TPanelMeshBuilder; Y, Angle: Single);
var
  S, C: Single;

  function SlotPoint(X, DY: Single): TPanelVector;
  begin
    Result := Vec(X*C-DY*S,Y+X*S+DY*C,-1.28);
  end;

begin
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfMetal;
  Disc(Mesh,0,Y,4.6,-1.25,0.4,0.45,16,$A99D7D);
  Mesh.Finish := pfRubber;
  SinCos(Angle,S,C);
  Mesh.FlatQuad($484238,SlotPoint(-3.4,-0.48),SlotPoint(-3.4,0.48),
    SlotPoint(3.4,0.48),SlotPoint(3.4,-0.48));
end;

procedure BuildPlate(Kind: TSwitchKind; const Style: TPanelStyle; Layout: TPanelLayout;
  out Plate: TPanelPlate);
var
  Mesh: TPanelMeshBuilder;
  W, H, OffsetX, OffsetY, CenterY, Radius: Integer;
begin
  W := Style.HalfWidth;
  H := Style.HalfHeight;
  Radius := Style.Radius;
  OffsetX := 0;
  OffsetY := 0;
  CenterY := 0;
  case Layout of
    plVertical:
      case Kind of
        skShowa: begin H := 84; OffsetY := 34; end;
        skHeisei: begin H := 83; OffsetY := 32; end;
        skReiwa: OffsetY := 32;
        skSquare: begin H := 86; OffsetY := 25; end;
        skEmergency: begin H := 107; OffsetY := 42; end;
      else
        OffsetY := H-14;
        Inc(H,OffsetY);
      end;
    plHorizontal:
      begin
        case Kind of
          skShowa: OffsetX := 34;
          skHeisei, skReiwa: OffsetX := 32;
          skSquare: OffsetX := 28;
          skEmergency: OffsetX := 35;
        else
          OffsetX := W-8;
        end;
        Inc(W,OffsetX);
      end;
  end;
  if (Kind = skEmergency) and (Layout <> plVertical) then CenterY := -24;
  // 正面の原点を基準に、A を上または左へ、B を反対側へ配置する。
  Plate.Centers[psA] := Vec(-OffsetX,CenterY-OffsetY,0);
  Plate.Centers[psB] := Vec(OffsetX,CenterY+OffsetY,0);
  Plate.Width := 2*W;
  Plate.Height := 2*H;

  // 平成の単独資料では、外枠と中板の境目が見える。
  if (Kind = skHeisei) and (Layout = plSingle) then Radius := 5;
  Mesh.Tint := pcPanel;
  Mesh.Finish := Style.Finish;
  Mesh.Rounded(Vec(0,0,0),W,H,Radius,[
    Section(Style.Bevel,0,FullColor), Section(0,Style.Bevel,$EBEBEB),
    Section(0,Style.Depth-2,$CECECE), Section(1.5,Style.Depth,$BCBCBC)]);
  case Kind of
    skSquare:
      begin
        Mesh.Tint := pcFixed;
        Box(Mesh,0,0,W-0.75,H-0.75,Radius-0.5,Style.Depth-1,30,1.8,$262526);
      end;
    skEmergency:
      Box(Mesh,0,0,W-0.65,H-0.65,Radius-0.5,Style.Depth-0.7,34,2.1,$DFDFDF);
  end;
  Plate.Mesh := Mesh.TakeMesh;

  if (Kind = skHeisei) and (Layout = plSingle) then
  begin
    Mesh.Tint := pcFixed;
    Mesh.Finish := pfRubber;
    Box(Mesh,0,0,W-6,H-6,1.4,-0.32,0.15,0.08,$77766E);
    Mesh.Tint := pcPanel;
    Mesh.Finish := pfPlastic;
    Box(Mesh,0,0,W-6.4,H-6.4,1.2,-0.44,0.14,0.15,$F0F0EE);
  end;
  if Kind = skShowa then
  begin
    ShowaScrew(Mesh,-H+15,DegToRad(12));
    ShowaScrew(Mesh,H-16,Pi/2);
  end else if Style.Screws then
  begin
    Screw(Mesh,0,-H+Style.Bevel+8);
    Screw(Mesh,0,H-Style.Bevel-8);
  end;
  Plate.FrontDetails := Mesh.TakeMesh;
end;

procedure Mount(var Mesh: TPanelMeshBuilder; X,Y, HalfWidth,HalfHeight,Radius,
  Height: Single; Color: Cardinal);
begin
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfPlastic;
  Box(Mesh,X,Y,HalfWidth,HalfHeight,Radius,-Height,0.7,Min(1.5,Height*0.25),Color);
end;



procedure RockerPose(var Module: TSwitchModule; CenterY, PivotZ, Degrees: Single);
begin
  Module.Pose[False].PivotY := CenterY;
  Module.Pose[False].PivotZ := PivotZ;
  Module.Pose[False].Pitch := -DegToRad(Degrees);
  Module.Pose[True] := Module.Pose[False];
  Module.Pose[True].Pitch := -Module.Pose[False].Pitch;
end;

procedure PressPose(var Module: TSwitchModule; Travel, Shade: Single);
begin
  Module.Pose[True].ShiftZ := Travel;
  Module.Pose[True].Shade := Shade;
end;

procedure SetSideRockerPose(var Module: TSwitchModule; PivotZ, Degrees: Single);
begin
  Module.Pose[False].PivotZ := PivotZ;
  Module.Pose[False].Yaw := DegToRad(Degrees);
  Module.Pose[True] := Module.Pose[False];
  Module.Pose[True].Yaw := -Module.Pose[False].Yaw;
end;

procedure AddShowaBezel(var Mesh: TPanelMeshBuilder);
type
  TBezelRing = (brBack, brOuter, brFace, brOpening, brFloor);
const
  Steps = 4;
  OutlineCount = 4*(Steps+1);
  SignX: array[0..3] of Integer = (1,-1,-1,1);
  SignY: array[0..3] of Integer = (1,1,-1,-1);
  HalfWidths: array[TBezelRing] of Single = (17.8,18.7,18,13.1,12.8);
  HalfHeights: array[TBezelRing] of Single = (13.3,14.3,13.7,9.35,9.1);
  RadiiX: array[TBezelRing] of Single = (6.2,6.6,6,1.05,0.8);
  RadiiY: array[TBezelRing] of Single = (10.25,10.8,10.3,1.05,0.8);
  Depths: array[TBezelRing] of Single = (0.65,-1.25,-2.65,-2.65,-0.22);
var
  Rim: array[TBezelRing,0..OutlineCount-1] of TPanelVector;
  I, Next, Corner: Integer;
  Angle, S, C: Single;
  Ring: TBezelRing;
begin
  for I := 0 to OutlineCount-1 do
  begin
    Corner := I div (Steps+1);
    Angle := (Corner+(I mod (Steps+1))/Steps)*Pi/2;
    SinCos(Angle,S,C);
    for Ring := Low(TBezelRing) to High(TBezelRing) do
      Rim[Ring,I] := Vec(SignX[Corner]*(HalfWidths[Ring]-RadiiX[Ring])+C*RadiiX[Ring],
        SignY[Corner]*(HalfHeights[Ring]-RadiiY[Ring])+S*RadiiY[Ring],Depths[Ring]);
  end;

  // 上下を平らにした黒い枠と、押し板の左右が沈む開口部。
  Mesh.Finish := pfRubber;
  for I := 0 to OutlineCount-1 do
  begin
    Next := (I+1) mod OutlineCount;
    Mesh.Tint := pcSwitch;
    Mesh.FlatQuad($D6D6D6,Rim[brOuter,I],Rim[brOuter,Next],Rim[brBack,Next],Rim[brBack,I]);
    Mesh.FlatQuad($F7F7F7,Rim[brFace,I],Rim[brFace,Next],Rim[brOuter,Next],Rim[brOuter,I]);
    Mesh.FlatQuad($CECECE,Rim[brFace,I],Rim[brOpening,I],Rim[brOpening,Next],Rim[brFace,Next]);
    Mesh.FlatTriangle($969696,Vec(0,0,Depths[brBack]),Rim[brBack,I],Rim[brBack,Next]);
    Mesh.Tint := pcFixed;
    Mesh.FlatQuad($171412,Rim[brOpening,Next],Rim[brOpening,I],Rim[brFloor,I],Rim[brFloor,Next]);
    Mesh.FlatTriangle($120F0E,Vec(0,0,Depths[brFloor]),Rim[brFloor,Next],Rim[brFloor,I]);
  end;
end;

procedure AddShowaPaddle(var Mesh: TPanelMeshBuilder);
const
  XCoords: array[0..6] of Single = (-11.7,-10.35,-6.5,0,6.5,10.35,11.7);
  FaceDepth: array[0..6] of Single = (-4.7,-6.1,-7.25,-7.5,-7.25,-6.1,-4.7);
  InnerY = 7.05;
  EdgeY = 8.2;
  RearZ = -0.55;
var
  I, J, K: Integer;
  FrontTop, FrontBottom, EdgeTop, EdgeBottom, RearTop, RearBottom:
    array[Low(XCoords)..High(XCoords)] of TPanelVector;
begin
  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfBakelite;
  for I := Low(XCoords) to High(XCoords) do
  begin
    FrontTop[I] := Vec(XCoords[I],-InnerY,FaceDepth[I]);
    FrontBottom[I] := Vec(XCoords[I],InnerY,FaceDepth[I]);
    EdgeTop[I] := Vec(XCoords[I],-EdgeY,FaceDepth[I]+0.8);
    EdgeBottom[I] := Vec(XCoords[I],EdgeY,FaceDepth[I]+0.8);
    RearTop[I] := Vec(XCoords[I],-EdgeY,RearZ);
    RearBottom[I] := Vec(XCoords[I],EdgeY,RearZ);
  end;
  for I := Low(XCoords) to High(XCoords)-1 do
  begin
    J := I+1;
    Mesh.FlatQuad(FullColor,FrontTop[I],FrontBottom[I],FrontBottom[J],FrontTop[J]);
    Mesh.FlatQuad($ECECEC,FrontTop[I],FrontTop[J],EdgeTop[J],EdgeTop[I]);
    Mesh.FlatQuad($D4D4D4,FrontBottom[J],FrontBottom[I],EdgeBottom[I],EdgeBottom[J]);
    Mesh.FlatQuad($D0D0D0,EdgeTop[I],EdgeTop[J],RearTop[J],RearTop[I]);
    Mesh.FlatQuad($BBBBBB,EdgeBottom[J],EdgeBottom[I],RearBottom[I],RearBottom[J]);
  end;
  I := Low(XCoords);
  K := High(XCoords);
  Mesh.FlatQuad($BBBBBB,RearTop[I],RearTop[K],RearBottom[K],RearBottom[I]);
  Mesh.FlatQuad($D0D0D0,RearTop[I],RearBottom[I],EdgeBottom[I],EdgeTop[I]);
  Mesh.FlatQuad($D0D0D0,EdgeTop[I],EdgeBottom[I],FrontBottom[I],FrontTop[I]);
  Mesh.FlatQuad($D0D0D0,RearBottom[K],RearTop[K],EdgeTop[K],EdgeBottom[K]);
  Mesh.FlatQuad($D0D0D0,EdgeBottom[K],EdgeTop[K],FrontTop[K],FrontBottom[K]);
end;

procedure BuildShowa(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  AddShowaBezel(Mesh);
  Module.Fixed := Mesh.TakeMesh;
  AddShowaPaddle(Mesh);
  Module.Control := Mesh.TakeMesh;
  SetSideRockerPose(Module,-2.55,-23);
end;

procedure BuildHeisei(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  Mesh.Tint := pcPanel;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,19.7,16.25,2,-2.1,0.65,0.65,$F7F7F7);
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfRubber;
  Box(Mesh,0,0,16.35,11.7,1.6,-2.43,-1.8,0.2,$383833);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,15.55,11,1.6,-5.15,-0.55,0.88,FullColor);
  // 右側の細いレンズは押し板と一緒に傾く。
  Box(Mesh,10.25,0,1.32,3.18,1.28,-5.42,-5.07,0.15,$D7D7D7);
  Module.Control := Mesh.TakeMesh;
  SetSideRockerPose(Module,-1.6,8.5);

  Mesh.Tint := pcLamp;
  Mesh.Finish := pfLens;
  Box(Mesh,10.25,0,0.62,2.47,0.58,-5.61,-5.37,0.08,FullColor);
  Module.Lamp := Mesh.TakeMesh;
  Module.LampMoves := True;
end;

procedure BuildReiwa(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule;
  HalfHeight: Single);
const
  Face = -5.9;
  LeftGrip = -9.1;
  RightGrip = 24.3;
  RidgeSpacing = 1.55;
var
  I, RidgeCount: Integer;
  Y: Single;
begin
  Mount(Mesh,0,0,30.85,HalfHeight+0.65,2.9,2.55,$303637);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,30.1,HalfHeight,2.55,Face,-1.0,0.8,FullColor);

  // 右側の成形溝。中央は無地の窓として確保する。
  RidgeCount := Floor((HalfHeight-2)/RidgeSpacing);
  for I := -RidgeCount to RidgeCount do
  begin
    Y := I*RidgeSpacing;
    if Abs(Y) < 7.6 then Continue;
    Mesh.FlatQuad($EEEEEE,Vec(LeftGrip,Y-0.48,Face+0.03),Vec(LeftGrip,Y,Face-0.21),
      Vec(RightGrip,Y,Face-0.21),Vec(RightGrip,Y-0.48,Face+0.03));
    Mesh.FlatQuad($E0E0E0,Vec(LeftGrip,Y,Face-0.21),Vec(LeftGrip,Y+0.48,Face+0.03),
      Vec(RightGrip,Y+0.48,Face+0.03),Vec(RightGrip,Y,Face-0.21));
  end;

  Box(Mesh,7.6,0,16.7,6.25,0.85,Face-0.26,Face+0.06,0.08,$A9B2B6);
  Box(Mesh,7.6,0.45,16.18,5.62,0.75,Face-0.34,Face-0.21,0.04,$EEF1F2);
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfRubber;
  Box(Mesh,-18.4,0,5,1.55,1.1,Face-0.28,Face+0.08,0.12,$354042);
  Module.Control := Mesh.TakeMesh;
  PressPose(Module,2.65,0.86);

  Mesh.Tint := pcLamp;
  Mesh.Finish := pfLens;
  Box(Mesh,-20.65,0,2.4,1.24,0.65,Face-0.52,Face-0.25,0.08,FullColor);
  Module.Lamp := Mesh.TakeMesh;
  Module.LampMoves := True;
  Module.ZeroDisplayColor := $F32D27;
end;

procedure FinishLuminousButton(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule;
  Travel, PressedShade: Single);
begin
  Module.Lamp := Mesh.TakeMesh;
  Module.LampMoves := True;
  // ボタン全面を同じ形状で描き、表示値で材質の色と発光だけを切り替える。
  Module.LampCoversFace := True;
  PressPose(Module,Travel,PressedShade);
end;

procedure BuildRound(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  // 厚い黒い固定枠。内周はレンズが押し込まれるための開口部。
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfBakelite;
  Mesh.Lathe(Vec(0,0,0),40,[
    Section(0,-6.9,$111112), Section(30.8,-6.9,$171718),
    Section(31.9,-12.5,$242326), Section(34.7,-12.5,$29292D),
    Section(36.9,-11.05,$1D1D20), Section(38.25,-8.55,$222225),
    Section(38.25,-1.65,$18181A), Section(36.1,0.6,$131316),
    Section(0,0.6,$131316)]);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcLamp;
  Mesh.Finish := pfButtonLens;
  Mesh.Lathe(Vec(0,0,0),48,[
    Section(0,-24,FullColor), Section(10.8,-23.76,FullColor),
    Section(20.1,-22.58,FullColor), Section(26.1,-19.9,FullColor),
    Section(29.9,-16.65,FullColor), Section(31.2,-13.8,FullColor),
    Section(31.3,-11.7,$DFDFDF), Section(31.1,-8.2,$BBBBBB),
    Section(0,-8.2,$B4B4B4)],True);
  FinishLuminousButton(Mesh,Module,5.2,0.79);
end;

procedure BuildSquare(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  Mount(Mesh,0,0,22.15,18.8,4.6,4.45,$1B1B1E);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcLamp;
  Mesh.Finish := pfButtonLens;
  Mesh.Rounded(Vec(0,0,0),20.2,16.7,4,[
    Section(2.1,-12.4,FullColor), Section(0.65,-11.85,$F5F5F5),
    Section(0,-10.55,$DFDFDF), Section(0,-5,$B5B5B5),
    Section(0.55,-4.2,$A0A0A0)]);
  FinishLuminousButton(Mesh,Module,5.5,0.82);
end;

procedure BuildEmergency(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  // 黄色い筐体に沿う赤い警戒リングと暗い内枠。
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfPlastic;
  Disc(Mesh,0,0,27.6,-2.1,0.5,1.05,40,$A82D2B);
  Mesh.Finish := pfRubber;
  Disc(Mesh,0,0,19.15,-3.55,-1.85,0.65,36,$372629);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcLamp;
  Mesh.Finish := pfButtonLens;
  Mesh.Lathe(Vec(0,0,0),40,[
    Section(0,-9.7,FullColor), Section(9.7,-9.48,FullColor),
    Section(14.8,-8.25,FullColor), Section(16.75,-6.9,FullColor),
    Section(17.9,-4.6,$E6E6E6), Section(17.9,-3.4,$BBBBBB),
    Section(0,-3.4,$B3B3B3)],True);
  FinishLuminousButton(Mesh,Module,3.8,0.76);
end;

procedure BuildRocker(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
var
  I: Integer;
begin
  Mount(Mesh,0,0,36,49,8,6,$282C2F);
  Mount(Mesh,0,0,30,43,7,8,$111315);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,27,40,6,-21.5,-6.5,3.7,FullColor);
  for I := -1 to 1 do
    Box(Mesh,0,I*24,18,1.4,1.1,-22.65,-21.25,0.42,$9E9E9E);
  Module.Control := Mesh.TakeMesh;
  RockerPose(Module,0,-10,16);
end;

procedure BuildLever(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
begin
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfMetal;
  Disc(Mesh,0,0,29,-5,0.6,1.8,28,Steel);
  Disc(Mesh,0,0,20,-11,-4.2,1.65,6,ChromeEdge);
  Mesh.Finish := pfRubber;
  Disc(Mesh,0,0,12,-13.5,-10.5,0.75,16,$232426);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Finish := pfMetal;
  Mesh.Lathe(Vec(0,0,0),18,[
    Section(0,-43,Steel), Section(4.7,-43,Steel), Section(7,-28,ChromeEdge),
    Section(7.2,-15,Steel), Section(5.5,-11,Steel), Section(0,-11,Steel)]);
  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,11,8,4.5,-52,-35,3.5,FullColor);
  Module.Control := Mesh.TakeMesh;
  RockerPose(Module,0,-12,32);
end;

procedure BuildSlide(var Mesh: TPanelMeshBuilder; var Module: TSwitchModule);
var
  I: Integer;
begin
  Mesh.Tint := pcFixed;
  Mesh.Finish := pfMetal;
  Box(Mesh,0,0,28,47,8,-4,0.8,1.6,Steel);
  Mount(Mesh,0,0,17.5,34.5,5.5,5.5,$2F3331);
  Module.Fixed := Mesh.TakeMesh;

  Mesh.Tint := pcSwitch;
  Mesh.Finish := pfPlastic;
  Box(Mesh,0,0,14,14,4.8,-16,-5,2.6,FullColor);
  for I := -1 to 1 do
    Box(Mesh,0,I*5,10,1.25,0.95,-17.2,-15.8,0.35,$B0B0B0);
  Module.Control := Mesh.TakeMesh;
  Module.Pose[False].ShiftY := 16;
  Module.Pose[True].ShiftY := -16;
end;

procedure BuildPanelModel(Kind: TSwitchKind; out Model: TPanelModel);
var
  Mesh: TPanelMeshBuilder;
  Style: TPanelStyle;
  Layout: TPanelLayout;
  Slot: TPanelSlot;
  Color: TPanelColor;
begin
  Model := Default(TPanelModel);
  Model.Switch.Pose[False].Shade := 1;
  Model.Switch.Pose[True].Shade := 1;
  Model.VerticalSwitch.Pose[False].Shade := 1;
  Model.VerticalSwitch.Pose[True].Shade := 1;
  Style := Styles[Kind];
  Model.PanelColor := Style.Palette[pcPanel];
  for Slot := Low(TPanelSlot) to High(TPanelSlot) do
    for Color := pcSwitch to pcLamp do
      Model.ButtonColors[Slot][Color] := Style.Palette[Color];
  if Kind = skSquare then
  begin
    Model.ButtonColors[psB][pcSwitch] := $B82224;
    Model.ButtonColors[psB][pcLamp] := $FF4237;
  end;
  for Layout := Low(TPanelLayout) to High(TPanelLayout) do
    BuildPlate(Kind,Style,Layout,Model.Plates[Layout]);

  case Kind of
    skShowa: BuildShowa(Mesh,Model.Switch);
    skHeisei: BuildHeisei(Mesh,Model.Switch);
    skReiwa:
      begin
        BuildReiwa(Mesh,Model.Switch,64.1);
        BuildReiwa(Mesh,Model.VerticalSwitch,31.25);
      end;
    skRound: BuildRound(Mesh,Model.Switch);
    skSquare: BuildSquare(Mesh,Model.Switch);
    skEmergency: BuildEmergency(Mesh,Model.Switch);
    skRocker: BuildRocker(Mesh,Model.Switch);
    skLever: BuildLever(Mesh,Model.Switch);
    skSlide: BuildSlide(Mesh,Model.Switch);
  end;
end;

end.
