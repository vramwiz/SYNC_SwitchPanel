unit SwitchPanel_Mesh;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// StandFan のメッシュ生成を基に角丸断面と回転断面を構築する。X は右、Y は下、Z は奥。

interface

uses
  SwitchPanel_Settings;

type
  TPanelVector = record
    X, Y, Z: Single;
  end;

  TPanelFinish = (pfPlastic, pfBakelite, pfMetal, pfRubber, pfLens, pfButtonLens);

  TPanelVertex = record
    Position, Normal: TPanelVector;
  end;

  TPanelTriangle = record
    Vertices: array[0..2] of TPanelVertex;
    Color: Cardinal;  // $RRGGBB。色欄に対応する面では基準色への乗数。
    Tint: TPanelColor;
    Finish: TPanelFinish;
  end;

  TPanelMesh = TArray<TPanelTriangle>;

  TPanelSection = record
    Radius, Depth: Single;
    Color: Cardinal;  // 次の断面までの色。
  end;

  TPanelMeshBuilder = record
  private
    FTriangles: TPanelMesh;
    FCount: Integer;
    procedure Triangle(Color: Cardinal; const A, B, C: TPanelVertex);
    procedure Quad(Color: Cardinal; const A, B, C, D: TPanelVertex);
  public
    Tint: TPanelColor;
    Finish: TPanelFinish;
    // 頂点順から面法線を求め、平らな三角形または四角形を追加する。
    procedure FlatTriangle(Color: Cardinal; const A, B, C: TPanelVector);
    procedure FlatQuad(Color: Cardinal; const A, B, C, D: TPanelVector);
    // Radius を輪郭からの内側オフセットとした断面列から角丸の立体を追加する。
    procedure Rounded(const Center: TPanelVector; HalfWidth, HalfHeight,
      CornerRadius: Single; const Sections: array of TPanelSection);
    // Radius と Z の断面列を回転させて立体を追加する。断面は外周を前から奥へたどる。
    procedure Lathe(const Center: TPanelVector; Segments: Integer;
      const Sections: array of TPanelSection; Smooth: Boolean = False);
    // 完成した三角形配列を返し、作業バッファを解放する。
    function TakeMesh: TPanelMesh;
  end;

function Vec(X, Y, Z: Single): TPanelVector;
function Dot(const A, B: TPanelVector): Single;
function Section(Radius, Depth: Single; Color: Cardinal): TPanelSection;

implementation

uses
  System.Math;

function Vec(X, Y, Z: Single): TPanelVector;
begin
  Result := Default(TPanelVector);
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
end;

function Add(const A, B: TPanelVector): TPanelVector;
begin
  Result := Vec(A.X+B.X,A.Y+B.Y,A.Z+B.Z);
end;

function Subtract(const A, B: TPanelVector): TPanelVector;
begin
  Result := Vec(A.X-B.X,A.Y-B.Y,A.Z-B.Z);
end;

function Dot(const A, B: TPanelVector): Single;
begin
  Result := A.X*B.X + A.Y*B.Y + A.Z*B.Z;
end;

function Cross(const A, B: TPanelVector): TPanelVector;
begin
  Result := Vec(A.Y*B.Z-A.Z*B.Y, A.Z*B.X-A.X*B.Z, A.X*B.Y-A.Y*B.X);
end;

function UnitVector(X, Y, Z: Single): TPanelVector;
var
  InverseLength: Single;
begin
  InverseLength := 1/Sqrt(Sqr(X)+Sqr(Y)+Sqr(Z));
  Result := Vec(X*InverseLength,Y*InverseLength,Z*InverseLength);
end;

function Vertex(const Position, Normal: TPanelVector): TPanelVertex;
begin
  Result.Position := Position;
  Result.Normal := Normal;
end;

function Section(Radius, Depth: Single; Color: Cardinal): TPanelSection;
begin
  Result.Radius := Radius;
  Result.Depth := Depth;
  Result.Color := Color;
end;

procedure TPanelMeshBuilder.Triangle(Color: Cardinal; const A, B, C: TPanelVertex);
var
  FaceNormal: TPanelVector;
  Face: ^TPanelTriangle;
begin
  FaceNormal := Cross(Subtract(B.Position,A.Position),Subtract(C.Position,A.Position));
  if Dot(FaceNormal,FaceNormal) < 1E-10 then Exit;  // 回転断面の中心にできる縮退面。
  if FCount = Length(FTriangles) then
    SetLength(FTriangles,Max(128,FCount*2));
  Face := @FTriangles[FCount];
  Face^.Color := Color;
  Face^.Tint := Tint;
  Face^.Finish := Finish;
  Face^.Vertices[0] := A;
  if Dot(FaceNormal,Add(Add(A.Normal,B.Normal),C.Normal)) > 0 then
  begin
    Face^.Vertices[1] := B;
    Face^.Vertices[2] := C;
  end else
  begin
    Face^.Vertices[1] := C;
    Face^.Vertices[2] := B;
  end;
  Inc(FCount);
end;

procedure TPanelMeshBuilder.Quad(Color: Cardinal; const A, B, C, D: TPanelVertex);
begin
  Triangle(Color,A,B,C);
  Triangle(Color,A,C,D);
end;

procedure TPanelMeshBuilder.FlatTriangle(Color: Cardinal; const A, B, C: TPanelVector);
var
  N: TPanelVector;
begin
  N := Cross(Subtract(B,A),Subtract(C,A));
  if Dot(N,N) < 1E-10 then Exit;
  N := UnitVector(N.X,N.Y,N.Z);
  Triangle(Color,Vertex(A,N),Vertex(B,N),Vertex(C,N));
end;

procedure TPanelMeshBuilder.FlatQuad(Color: Cardinal; const A, B, C, D: TPanelVector);
begin
  FlatTriangle(Color,A,B,C);
  FlatTriangle(Color,A,C,D);
end;

procedure TPanelMeshBuilder.Rounded(const Center: TPanelVector; HalfWidth, HalfHeight,
  CornerRadius: Single; const Sections: array of TPanelSection);
const
  Steps = 3;
  OutlineCount = 4*(Steps+1);
  SignX: array[0..3] of Integer = (1,-1,-1,1);
  SignY: array[0..3] of Integer = (1,1,-1,-1);
var
  Directions: array[0..OutlineCount-1] of TPanelVector;
  I, J, Next, Corner, Back: Integer;
  Angle, Axial, Radial: Single;
  FrontNormal, BackNormal: TPanelVector;

  function Position(Ring, Index: Integer): TPanelVector;
  var
    Quadrant: Integer;
    Radius: Single;
  begin
    Quadrant := Index div (Steps+1);
    Radius := CornerRadius-Sections[Ring].Radius;
    Result := Vec(Center.X+SignX[Quadrant]*(HalfWidth-CornerRadius)+Radius*Directions[Index].X,
      Center.Y+SignY[Quadrant]*(HalfHeight-CornerRadius)+Radius*Directions[Index].Y,
      Center.Z+Sections[Ring].Depth);
  end;

  function Side(Ring, Index: Integer): TPanelVertex;
  begin
    Result := Vertex(Position(Ring,Index),
      UnitVector(Axial*Directions[Index].X,Axial*Directions[Index].Y,Radial));
  end;

begin
  Back := High(Sections);
  for I := 0 to High(Directions) do
  begin
    Corner := I div (Steps+1);
    Angle := (Corner+(I mod (Steps+1))/Steps)*Pi/2;
    Directions[I] := Vec(Cos(Angle),Sin(Angle),0);
  end;
  FrontNormal := Vec(0,0,-1);
  BackNormal := Vec(0,0,1);
  for I := 0 to High(Directions) do
  begin
    Next := (I+1) mod OutlineCount;
    Triangle(Sections[0].Color,
      Vertex(Vec(Center.X,Center.Y,Center.Z+Sections[0].Depth),FrontNormal),
      Vertex(Position(0,I),FrontNormal),Vertex(Position(0,Next),FrontNormal));
    Triangle(Sections[Back].Color,
      Vertex(Vec(Center.X,Center.Y,Center.Z+Sections[Back].Depth),BackNormal),
      Vertex(Position(Back,I),BackNormal),Vertex(Position(Back,Next),BackNormal));
    for J := 0 to Back-1 do
    begin
      Axial := Sections[J+1].Depth-Sections[J].Depth;
      Radial := Sections[J+1].Radius-Sections[J].Radius;
      Quad(Sections[J].Color,Side(J,I),Side(J,Next),Side(J+1,Next),Side(J+1,I));
    end;
  end;
end;

procedure TPanelMeshBuilder.Lathe(const Center: TPanelVector; Segments: Integer;
  const Sections: array of TPanelSection; Smooth: Boolean);
var
  Circle, ProfileNormals: TArray<TPanelVector>;
  I, J, Next: Integer;
  Axial, Radial: Single;

  function ProfileNormal(First, Last: Integer): TPanelVector;
  begin
    Result := UnitVector(Sections[Last].Depth-Sections[First].Depth,0,
      Sections[First].Radius-Sections[Last].Radius);
  end;

  function RingVertex(Ring, Index: Integer): TPanelVertex;
  var
    Dir, N: TPanelVector;
  begin
    Dir := Circle[Index];
    if Smooth then
    begin
      N := ProfileNormals[Ring];
      if Sections[Ring].Radius = 0 then N.X := 0;
      N := UnitVector(Dir.X*N.X,Dir.Y*N.X,N.Z);
    end else
      N := UnitVector(Dir.X*Axial,Dir.Y*Axial,Radial);
    Result := Vertex(Vec(Center.X+Dir.X*Sections[Ring].Radius,
      Center.Y+Dir.Y*Sections[Ring].Radius,Center.Z+Sections[Ring].Depth),N);
  end;

begin
  SetLength(Circle,Segments);
  for J := 0 to Segments-1 do
    Circle[J] := Vec(Cos(2*Pi*J/Segments),Sin(2*Pi*J/Segments),0);
  if Smooth then
  begin
    // 断面の前後の単位法線を平均して曲面の帯を目立たなくする。
    SetLength(ProfileNormals,Length(Sections));
    ProfileNormals[0] := ProfileNormal(0,1);
    for I := 1 to High(Sections)-1 do
      ProfileNormals[I] := Add(ProfileNormal(I-1,I),ProfileNormal(I,I+1));
    ProfileNormals[High(Sections)] := ProfileNormal(High(Sections)-1,High(Sections));
  end;
  for I := 0 to High(Sections)-1 do
  begin
    Axial := Sections[I+1].Depth-Sections[I].Depth;
    Radial := Sections[I].Radius-Sections[I+1].Radius;
    for J := 0 to Segments-1 do
    begin
      Next := (J+1) mod Segments;
      Quad(Sections[I].Color,RingVertex(I,J),RingVertex(I,Next),
        RingVertex(I+1,Next),RingVertex(I+1,J));
    end;
  end;
end;

function TPanelMeshBuilder.TakeMesh: TPanelMesh;
begin
  SetLength(FTriangles,FCount);
  Result := FTriangles;
  FTriangles := nil;
  FCount := 0;
end;

end.
