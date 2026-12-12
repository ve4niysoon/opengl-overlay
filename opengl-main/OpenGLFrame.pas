unit OpenGLFrame;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Math,
  OpenGLDraw;

type
  TFrameBuffer = TBytes;

  TOpenGLFrame = class
  private
    FDraw: TOpenGLDraw;
    FLastError: string;

    function CaptureViaGDI(X, Y, W, H: Integer; Format: Cardinal; out Buffer: TBytes): Boolean;
  public
    constructor Create(ADraw: TOpenGLDraw = nil);
    destructor Destroy; override;

    procedure AttachDraw(ADraw: TOpenGLDraw);

    // Захват области экрана (X, Y, W, H) в указанный формат
    function Get(X, Y, W, H: Integer; Format: Cardinal; out Buffer: TBytes): Boolean; overload;
    function Get(X, Y, W, H: Integer; Format: Cardinal = DXGI_FORMAT_B8G8R8A8_UNORM): TBytes; overload;

    // Вывод буфера в указанную область оверлея
    procedure Put(X, Y, W, H: Single; Format: Cardinal; const Buffer: TBytes; Opacity: Single = 1.0); overload;
    procedure Put(X, Y, W, H: Single; Format: Cardinal; const Buffer: Pointer; Pitch: Integer = 0; Opacity: Single = 1.0); overload;

    property LastError: string read FLastError;
  end;

implementation

const
  CAPTUREBLT = $40000000;

{ TOpenGLFrame }

constructor TOpenGLFrame.Create(ADraw: TOpenGLDraw);
begin
  inherited Create;
  FDraw := ADraw;
end;

destructor TOpenGLFrame.Destroy;
begin
  inherited Destroy;
end;

procedure TOpenGLFrame.AttachDraw(ADraw: TOpenGLDraw);
begin
  FDraw := ADraw;
end;

function TOpenGLFrame.CaptureViaGDI(X, Y, W, H: Integer; Format: Cardinal; out Buffer: TBytes): Boolean;
var
  ScreenDC, MemDC: HDC;
  Bmp, OldBmp: HBITMAP;
  BI: TBitmapInfo;
  RowBytes, I: Integer;
  Bits: Pointer;
  P: PByte;
begin
  Result := False;
  if (W <= 0) or (H <= 0) then
    Exit;

  RowBytes := W * 4;
  SetLength(Buffer, RowBytes * H);

  ScreenDC := GetDC(0);
  if ScreenDC = 0 then
    Exit;
  try
    MemDC := CreateCompatibleDC(ScreenDC);
    if MemDC = 0 then
      Exit;
    try
      FillChar(BI, SizeOf(BI), 0);
      BI.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
      BI.bmiHeader.biWidth := W;
      BI.bmiHeader.biHeight := -H;
      BI.bmiHeader.biPlanes := 1;
      BI.bmiHeader.biBitCount := 32;
      BI.bmiHeader.biCompression := BI_RGB;

      Bits := nil;
      Bmp := CreateDIBSection(ScreenDC, BI, DIB_RGB_COLORS, Bits, 0, 0);
      if (Bmp = 0) or (Bits = nil) then
        Exit;
      try
        OldBmp := SelectObject(MemDC, Bmp);
        BitBlt(MemDC, 0, 0, W, H, ScreenDC, X, Y, SRCCOPY or CAPTUREBLT);
        SelectObject(MemDC, OldBmp);

        Move(Bits^, Buffer[0], RowBytes * H);

        P := @Buffer[0];
        for I := 0 to (W * H) - 1 do
        begin
          P[3] := 255; // Alpha channel
          Inc(P, 4);
        end;

        Result := True;
      finally
        DeleteObject(Bmp);
      end;
    finally
      DeleteDC(MemDC);
    end;
  finally
    ReleaseDC(0, ScreenDC);
  end;
end;

function TOpenGLFrame.Get(X, Y, W, H: Integer; Format: Cardinal; out Buffer: TBytes): Boolean;
begin
  Result := CaptureViaGDI(X, Y, W, H, Format, Buffer);
  if not Result then
    FLastError := 'CaptureViaGDI failed';
end;

function TOpenGLFrame.Get(X, Y, W, H: Integer; Format: Cardinal): TBytes;
begin
  if not Get(X, Y, W, H, Format, Result) then
    SetLength(Result, 0);
end;

procedure TOpenGLFrame.Put(X, Y, W, H: Single; Format: Cardinal; const Buffer: TBytes; Opacity: Single);
begin
  if Length(Buffer) = 0 then Exit;
  Put(X, Y, W, H, Format, @Buffer[0], 0, Opacity);
end;

procedure TOpenGLFrame.Put(X, Y, W, H: Single; Format: Cardinal; const Buffer: Pointer; Pitch: Integer; Opacity: Single);
begin
  if (FDraw = nil) or (Buffer = nil) then Exit;
  FDraw.DrawBitmapFromBuffer(X, Y, Round(W), Round(H), Format, Buffer, Pitch, Opacity);
end;

end.
