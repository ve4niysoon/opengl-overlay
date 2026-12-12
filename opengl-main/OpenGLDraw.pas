unit OpenGLDraw;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  OpenGLApi;

type
  TD3DColor = Cardinal;

  TDrawInfo = record
    Width: Integer;
    Height: Integer;
    Left: Integer;
    Top: Integer;
  end;

  TTextCacheEntry = record
    TexId: OpenGLApi.GLuint;
    Width: Integer;
    Height: Integer;
  end;

  TOpenGLDraw = class
  private
    FTargetHwnd: HWND;
    FWidth: Integer;
    FHeight: Integer;
    FLeft: Integer;
    FTop: Integer;

    FHDC: Winapi.Windows.HDC;
    FHRC: HGLRC;

    // DIB-секция для UpdateLayeredWindow (попиксельная прозрачность)
    FMemDC: Winapi.Windows.HDC;
    FDIB: HBITMAP;
    FOldDIB: HGDIOBJ;
    FDIBBits: Pointer;
    FDIBWidth: Integer;
    FDIBHeight: Integer;

    // Кэш текстур текста: ключ "FontName|FontSize|Msg"
    FTextCache: TDictionary<string, TTextCacheEntry>;

    FFontName: string;
    FFontSize: Single;
    FInitialized: Boolean;
    FInFrame: Boolean;
    FLastError: string;

    procedure EnsureDIB(W, H: Integer);
    procedure ReleaseDIB;
    procedure ClearTextCache;
    function GetOrCreateTextTexture(const Msg: string; FontSize: Single;
      const FontName: string; out TexWidth, TexHeight: Integer): OpenGLApi.GLuint;
  public
    constructor Create;
    destructor Destroy; override;

    function Initialize(TargetHwnd: HWND; Width, Height: Integer;
      Left: Integer = 0; Top: Integer = 0): Boolean;
    procedure Resize(Width, Height: Integer; Left: Integer = 0; Top: Integer = 0);

    function BeginScene: Boolean;
    procedure EndScene(SyncInterval: UINT = 1);

    procedure Line(X1, Y1, X2, Y2: Single; Color: TD3DColor; Thickness: Single = 1.0);
    procedure Box(X, Y, W, H, Thickness: Single; Color: TD3DColor);
    procedure FillRGB(X, Y, W, H: Single; Color: TD3DColor);
    procedure Circle(CX, CY, Radius: Single; Color: TD3DColor;
      Thickness: Single = 1.0; Filled: Boolean = False);
    procedure Text(X, Y: Single; const Msg: string; Color: TD3DColor); overload;
    procedure Text(X, Y: Single; const Msg: string; Color: TD3DColor;
      FontSize: Single; const FontName: string = 'Consolas'); overload;
    procedure DrawBitmapFromBuffer(X, Y: Single; W, H: Integer;
      Format: Cardinal; const Buffer: Pointer; Pitch: Integer = 0;
      Opacity: Single = 1.0);

    procedure SetDefaultFont(const FontName: string; FontSize: Single);

    property Initialized: Boolean read FInitialized;
    property LastError: string read FLastError;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property HDC: Winapi.Windows.HDC read FHDC;
    property HRC: HGLRC read FHRC;
  end;

function D3DCOLOR_RGBA(R, G, B, A: Byte): TD3DColor; inline;
function D3DCOLOR_ARGB(A, R, G, B: Byte): TD3DColor; inline;

const
  DXGI_FORMAT_B8G8R8A8_UNORM = 87; // Алиас для совместимости с DXGI-версией

implementation

function D3DCOLOR_RGBA(R, G, B, A: Byte): TD3DColor;
begin
  Result := (Cardinal(A) shl 24) or (Cardinal(R) shl 16) or (Cardinal(G) shl 8) or Cardinal(B);
end;

function D3DCOLOR_ARGB(A, R, G, B: Byte): TD3DColor;
begin
  Result := (Cardinal(A) shl 24) or (Cardinal(R) shl 16) or (Cardinal(G) shl 8) or Cardinal(B);
end;

procedure UnpackPremultiplied(Color: TD3DColor; out R, G, B, A: Single); inline;
begin
  A := ((Color shr 24) and $FF) / 255.0;
  R := (((Color shr 16) and $FF) / 255.0) * A;
  G := (((Color shr 8) and $FF) / 255.0) * A;
  B := ((Color and $FF) / 255.0) * A;
end;

{ TOpenGLDraw }

constructor TOpenGLDraw.Create;
begin
  inherited Create;
  FFontName := 'Consolas';
  FFontSize := 13.0;
  FTextCache := TDictionary<string, TTextCacheEntry>.Create;
end;

destructor TOpenGLDraw.Destroy;
begin
  if (FHDC <> 0) and (FHRC <> 0) then
    wglMakeCurrent(FHDC, FHRC);

  ClearTextCache;
  FreeAndNil(FTextCache);

  ReleaseDIB;

  if FHRC <> 0 then
  begin
    wglMakeCurrent(0, 0);
    wglDeleteContext(FHRC);
    FHRC := 0;
  end;
  if (FHDC <> 0) and (FTargetHwnd <> 0) then
  begin
    ReleaseDC(FTargetHwnd, FHDC);
    FHDC := 0;
  end;
  inherited Destroy;
end;

procedure TOpenGLDraw.EnsureDIB(W, H: Integer);
var
  BI: TBitmapInfo;
begin
  if (FDIB <> 0) and (FDIBWidth = W) and (FDIBHeight = H) then
    Exit;

  ReleaseDIB;

  FMemDC := CreateCompatibleDC(0);
  if FMemDC = 0 then
    Exit;

  FillChar(BI, SizeOf(BI), 0);
  BI.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
  BI.bmiHeader.biWidth := W;
  // Положительная высота: bottom-up DIB, совпадает с порядком строк glReadPixels
  BI.bmiHeader.biHeight := H;
  BI.bmiHeader.biPlanes := 1;
  BI.bmiHeader.biBitCount := 32;
  BI.bmiHeader.biCompression := BI_RGB;

  FDIBBits := nil;
  FDIB := CreateDIBSection(FMemDC, BI, DIB_RGB_COLORS, FDIBBits, 0, 0);
  if (FDIB <> 0) and (FDIBBits <> nil) then
  begin
    FOldDIB := SelectObject(FMemDC, FDIB);
    FDIBWidth := W;
    FDIBHeight := H;
  end
  else
    ReleaseDIB;
end;

procedure TOpenGLDraw.ReleaseDIB;
begin
  if FMemDC <> 0 then
  begin
    if FOldDIB <> 0 then
    begin
      SelectObject(FMemDC, FOldDIB);
      FOldDIB := 0;
    end;
    if FDIB <> 0 then
    begin
      DeleteObject(FDIB);
      FDIB := 0;
    end;
    DeleteDC(FMemDC);
    FMemDC := 0;
  end
  else if FDIB <> 0 then
  begin
    DeleteObject(FDIB);
    FDIB := 0;
  end;
  FDIBBits := nil;
  FDIBWidth := 0;
  FDIBHeight := 0;
end;

procedure TOpenGLDraw.ClearTextCache;
var
  Entry: TTextCacheEntry;
begin
  if FTextCache = nil then
    Exit;
  for Entry in FTextCache.Values do
  begin
    if Entry.TexId <> 0 then
      glDeleteTextures(1, @Entry.TexId);
  end;
  FTextCache.Clear;
end;

function TOpenGLDraw.Initialize(TargetHwnd: HWND; Width, Height: Integer;
  Left, Top: Integer): Boolean;
var
  Pfd: TPixelFormatDescriptor;
  PixelFormat: Integer;
  Attribs: array[0..15] of Integer;
  HRTemp: HGLRC;
begin
  Result := False;
  FInitialized := False;
  FLastError := '';

  FTargetHwnd := TargetHwnd;
  FWidth := Max(1, Width);
  FHeight := Max(1, Height);
  FLeft := Left;
  FTop := Top;

  FHDC := GetDC(FTargetHwnd);
  if FHDC = 0 then
  begin
    FLastError := 'GetDC failed';
    Exit;
  end;

  FillChar(Pfd, SizeOf(Pfd), 0);
  Pfd.nSize := SizeOf(Pfd);
  Pfd.nVersion := 1;
  Pfd.dwFlags := PFD_DRAW_TO_WINDOW or PFD_SUPPORT_OPENGL or PFD_DOUBLEBUFFER;
  Pfd.iPixelType := PFD_TYPE_RGBA;
  Pfd.cColorBits := 32;
  Pfd.cAlphaBits := 8;
  Pfd.cDepthBits := 24;

  PixelFormat := ChoosePixelFormat(FHDC, @Pfd);
  if PixelFormat = 0 then
  begin
    FLastError := 'ChoosePixelFormat failed';
    Exit;
  end;

  if not SetPixelFormat(FHDC, PixelFormat, @Pfd) then
  begin
    FLastError := 'SetPixelFormat failed';
    Exit;
  end;

  FHRC := wglCreateContext(FHDC);
  if FHRC = 0 then
  begin
    FLastError := 'wglCreateContext failed';
    Exit;
  end;

  if not wglMakeCurrent(FHDC, FHRC) then
  begin
    wglDeleteContext(FHRC);
    FHRC := 0;
    FLastError := 'wglMakeCurrent failed';
    Exit;
  end;

  InitOpenGLWglExtensions(FHDC);

  if Assigned(wglCreateContextAttribsARB) then
  begin
    Attribs[0] := WGL_CONTEXT_MAJOR_VERSION_ARB;
    Attribs[1] := 3;
    Attribs[2] := WGL_CONTEXT_MINOR_VERSION_ARB;
    Attribs[3] := 3;
    Attribs[4] := WGL_CONTEXT_PROFILE_MASK_ARB;
    Attribs[5] := WGL_CONTEXT_COMPATIBILITY_PROFILE_BIT_ARB;
    Attribs[6] := 0;

    HRTemp := wglCreateContextAttribsARB(FHDC, 0, @Attribs[0]);
    if HRTemp <> 0 then
    begin
      wglMakeCurrent(0, 0);
      wglDeleteContext(FHRC);
      FHRC := HRTemp;
      wglMakeCurrent(FHDC, FHRC);
    end;
  end;

  if Assigned(wglSwapIntervalEXT) then
    wglSwapIntervalEXT(1);

  glViewport(0, 0, FWidth, FHeight);
  glEnable(GL_BLEND);
  // Premultiplied alpha blending для корректной композиции UpdateLayeredWindow
  glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);

  EnsureDIB(FWidth, FHeight);

  FInitialized := True;
  Result := True;
end;

procedure TOpenGLDraw.Resize(Width, Height: Integer; Left, Top: Integer);
begin
  FWidth := Max(1, Width);
  FHeight := Max(1, Height);
  FLeft := Left;
  FTop := Top;
  if FInitialized and (FHDC <> 0) then
  begin
    wglMakeCurrent(FHDC, FHRC);
    glViewport(0, 0, FWidth, FHeight);
    EnsureDIB(FWidth, FHeight);
  end;
end;

function TOpenGLDraw.BeginScene: Boolean;
begin
  Result := False;
  if not FInitialized or (FHDC = 0) or (FHRC = 0) then
    Exit;

  wglMakeCurrent(FHDC, FHRC);
  glViewport(0, 0, FWidth, FHeight);

  glClearColor(0.0, 0.0, 0.0, 0.0);
  glClear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);

  FInFrame := True;
  Result := True;
end;

procedure TOpenGLDraw.EndScene(SyncInterval: UINT);
var
  PtDst, PtSrc: TPoint;
  Sz: TSize;
  Blend: TBlendFunction;
begin
  if not FInFrame then
    Exit;
  FInFrame := False;

  EnsureDIB(FWidth, FHeight);
  if (FDIBBits <> nil) and (FMemDC <> 0) then
  begin
    glFinish;
    glReadBuffer(GL_BACK);
    glPixelStorei(GL_PACK_ALIGNMENT, 4);
    glReadPixels(0, 0, FWidth, FHeight, GL_BGRA, GL_UNSIGNED_BYTE, FDIBBits);

    PtDst.X := FLeft;
    PtDst.Y := FTop;
    PtSrc.X := 0;
    PtSrc.Y := 0;
    Sz.cx := FWidth;
    Sz.cy := FHeight;

    Blend.BlendOp := AC_SRC_OVER;
    Blend.BlendFlags := 0;
    Blend.SourceConstantAlpha := 255;
    Blend.AlphaFormat := AC_SRC_ALPHA;

    UpdateLayeredWindow(FTargetHwnd, 0, @PtDst, @Sz, FMemDC, @PtSrc, 0, @Blend, ULW_ALPHA);
  end
  else
  begin
    if Assigned(wglSwapIntervalEXT) then
      wglSwapIntervalEXT(SyncInterval);
    SwapBuffers(FHDC);
  end;
end;

procedure TOpenGLDraw.Line(X1, Y1, X2, Y2: Single; Color: TD3DColor; Thickness: Single);
var
  A, R, G, B: Single;
begin
  if not FInFrame then Exit;

  UnpackPremultiplied(Color, R, G, B, A);

  glLineWidth(Max(0.5, Thickness));
  glColor4f(R, G, B, A);

  glBegin(GL_LINES);
  glVertex2f((X1 / (FWidth * 0.5)) - 1.0, 1.0 - (Y1 / (FHeight * 0.5)));
  glVertex2f((X2 / (FWidth * 0.5)) - 1.0, 1.0 - (Y2 / (FHeight * 0.5)));
  glEnd();
end;

procedure TOpenGLDraw.Box(X, Y, W, H, Thickness: Single; Color: TD3DColor);
begin
  Line(X, Y, X + W, Y, Color, Thickness);
  Line(X + W, Y, X + W, Y + H, Color, Thickness);
  Line(X + W, Y + H, X, Y + H, Color, Thickness);
  Line(X, Y + H, X, Y, Color, Thickness);
end;

procedure TOpenGLDraw.FillRGB(X, Y, W, H: Single; Color: TD3DColor);
var
  A, R, G, B: Single;
  X1, Y1, X2, Y2: Single;
begin
  if not FInFrame then Exit;

  UnpackPremultiplied(Color, R, G, B, A);

  X1 := (X / (FWidth * 0.5)) - 1.0;
  Y1 := 1.0 - (Y / (FHeight * 0.5));
  X2 := ((X + W) / (FWidth * 0.5)) - 1.0;
  Y2 := 1.0 - ((Y + H) / (FHeight * 0.5));

  glColor4f(R, G, B, A);
  glBegin(GL_QUADS);
  glVertex2f(X1, Y1);
  glVertex2f(X1, Y2);
  glVertex2f(X2, Y2);
  glVertex2f(X2, Y1);
  glEnd();
end;

procedure TOpenGLDraw.Circle(CX, CY, Radius: Single; Color: TD3DColor;
  Thickness: Single; Filled: Boolean);
var
  I, Segments: Integer;
  Angle, Theta: Single;
  A, R, G, B: Single;
begin
  if not FInFrame or (Radius <= 0.1) then Exit;

  UnpackPremultiplied(Color, R, G, B, A);

  Segments := Max(12, Round(Radius * 1.5));
  Theta := (2.0 * Pi) / Segments;

  glColor4f(R, G, B, A);
  if Filled then
  begin
    glBegin(GL_TRIANGLES);
    for I := 0 to Segments - 1 do
    begin
      Angle := I * Theta;
      glVertex2f((CX / (FWidth * 0.5)) - 1.0, 1.0 - (CY / (FHeight * 0.5)));
      glVertex2f(((CX + Radius * Cos(Angle)) / (FWidth * 0.5)) - 1.0, 1.0 - ((CY + Radius * Sin(Angle)) / (FHeight * 0.5)));
      glVertex2f(((CX + Radius * Cos(Angle + Theta)) / (FWidth * 0.5)) - 1.0, 1.0 - ((CY + Radius * Sin(Angle + Theta)) / (FHeight * 0.5)));
    end;
    glEnd();
  end
  else
  begin
    glLineWidth(Max(0.5, Thickness));
    glBegin(GL_LINE_LOOP);
    for I := 0 to Segments - 1 do
    begin
      Angle := I * Theta;
      glVertex2f(((CX + Radius * Cos(Angle)) / (FWidth * 0.5)) - 1.0, 1.0 - ((CY + Radius * Sin(Angle)) / (FHeight * 0.5)));
    end;
    glEnd();
  end;
end;

function TOpenGLDraw.GetOrCreateTextTexture(const Msg: string; FontSize: Single;
  const FontName: string; out TexWidth, TexHeight: Integer): OpenGLApi.GLuint;
var
  Key: string;
  Entry: TTextCacheEntry;
  DC: Winapi.Windows.HDC;
  Bmp: HBITMAP;
  OldBmp, OldFont: HGDIOBJ;
  Font: HFONT;
  Size: TSize;
  BI: TBitmapInfo;
  Bits: Pointer;
  TextureId: OpenGLApi.GLuint;
  I, TotalPixels: Integer;
  P: PByte;
  Alpha: Byte;
begin
  Result := 0;
  TexWidth := 0;
  TexHeight := 0;
  if Msg = '' then Exit;

  Key := FontName + '|' + IntToStr(Round(FontSize * 10)) + '|' + Msg;
  if FTextCache.TryGetValue(Key, Entry) then
  begin
    TexWidth := Entry.Width;
    TexHeight := Entry.Height;
    Exit(Entry.TexId);
  end;

  if FTextCache.Count > 512 then
    ClearTextCache;

  DC := CreateCompatibleDC(0);
  if DC = 0 then Exit;
  try
    Font := CreateFontW(
      -Round(FontSize * 1.33), 0, 0, 0, FW_BOLD, 0, 0, 0,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      ANTIALIASED_QUALITY, DEFAULT_PITCH or FF_DONTCARE, PWideChar(FontName)
    );
    OldFont := SelectObject(DC, Font);
    try
      GetTextExtentPoint32W(DC, PWideChar(Msg), Length(Msg), Size);
      TexWidth := Max(8, (Size.cx + 3) and not 3);
      TexHeight := Max(8, (Size.cy + 3) and not 3);

      FillChar(BI, SizeOf(BI), 0);
      BI.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
      BI.bmiHeader.biWidth := TexWidth;
      BI.bmiHeader.biHeight := -TexHeight;
      BI.bmiHeader.biPlanes := 1;
      BI.bmiHeader.biBitCount := 32;
      BI.bmiHeader.biCompression := BI_RGB;

      Bits := nil;
      Bmp := CreateDIBSection(DC, BI, DIB_RGB_COLORS, Bits, 0, 0);
      if (Bmp <> 0) and (Bits <> nil) then
      try
        OldBmp := SelectObject(DC, Bmp);
        try
          ZeroMemory(Bits, TexWidth * TexHeight * 4);
          SetBkMode(DC, TRANSPARENT);
          SetTextColor(DC, RGB(255, 255, 255));
          TextOutW(DC, 0, 0, PWideChar(Msg), Length(Msg));
        finally
          SelectObject(DC, OldBmp);
        end;

        // GDI TextOut оставляет A=0; превращаем яркость белого текста в alpha-канал (premultiplied)
        TotalPixels := TexWidth * TexHeight;
        P := PByte(Bits);
        for I := 0 to TotalPixels - 1 do
        begin
          Alpha := P[0]; // B=G=R=Alpha для белого текста на чёрном фоне
          P[0] := Alpha;
          P[1] := Alpha;
          P[2] := Alpha;
          P[3] := Alpha;
          Inc(P, 4);
        end;

        glGenTextures(1, @TextureId);
        glBindTexture(GL_TEXTURE_2D, TextureId);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, TexWidth, TexHeight, 0, GL_BGRA, GL_UNSIGNED_BYTE, Bits);
        glBindTexture(GL_TEXTURE_2D, 0);

        Entry.TexId := TextureId;
        Entry.Width := TexWidth;
        Entry.Height := TexHeight;
        FTextCache.Add(Key, Entry);

        Result := TextureId;
      finally
        DeleteObject(Bmp);
      end;
    finally
      SelectObject(DC, OldFont);
      DeleteObject(Font);
    end;
  finally
    DeleteDC(DC);
  end;
end;

procedure TOpenGLDraw.Text(X, Y: Single; const Msg: string; Color: TD3DColor);
begin
  Text(X, Y, Msg, Color, FFontSize, FFontName);
end;

procedure TOpenGLDraw.Text(X, Y: Single; const Msg: string; Color: TD3DColor;
  FontSize: Single; const FontName: string);
var
  TexId: OpenGLApi.GLuint;
  TW, TH: Integer;
  A, R, G, B: Single;
  X1, Y1, X2, Y2: Single;
begin
  if not FInFrame or (Msg = '') then Exit;

  TexId := GetOrCreateTextTexture(Msg, FontSize, FontName, TW, TH);
  if TexId = 0 then Exit;

  UnpackPremultiplied(Color, R, G, B, A);

  X1 := (X / (FWidth * 0.5)) - 1.0;
  Y1 := 1.0 - (Y / (FHeight * 0.5));
  X2 := ((X + TW) / (FWidth * 0.5)) - 1.0;
  Y2 := 1.0 - ((Y + TH) / (FHeight * 0.5));

  glEnable(GL_TEXTURE_2D);
  glBindTexture(GL_TEXTURE_2D, TexId);
  glColor4f(R, G, B, A);

  glBegin(GL_QUADS);
  glTexCoord2f(0.0, 0.0); glVertex2f(X1, Y1);
  glTexCoord2f(0.0, 1.0); glVertex2f(X1, Y2);
  glTexCoord2f(1.0, 1.0); glVertex2f(X2, Y2);
  glTexCoord2f(1.0, 0.0); glVertex2f(X2, Y1);
  glEnd();

  glBindTexture(GL_TEXTURE_2D, 0);
  glDisable(GL_TEXTURE_2D);
end;

procedure TOpenGLDraw.DrawBitmapFromBuffer(X, Y: Single; W, H: Integer;
  Format: Cardinal; const Buffer: Pointer; Pitch: Integer; Opacity: Single);
var
  TexId: OpenGLApi.GLuint;
  RowLengthPixels: Integer;
  X1, Y1, X2, Y2: Single;
begin
  if not FInFrame or (Buffer = nil) or (W <= 0) or (H <= 0) then Exit;

  if Pitch > 0 then
    RowLengthPixels := Pitch div 4
  else
    RowLengthPixels := 0;

  glGenTextures(1, @TexId);
  glBindTexture(GL_TEXTURE_2D, TexId);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  glPixelStorei(GL_UNPACK_ROW_LENGTH, RowLengthPixels);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, W, H, 0, GL_BGRA, GL_UNSIGNED_BYTE, Buffer);
  glPixelStorei(GL_UNPACK_ROW_LENGTH, 0);

  X1 := (X / (FWidth * 0.5)) - 1.0;
  Y1 := 1.0 - (Y / (FHeight * 0.5));
  X2 := ((X + W) / (FWidth * 0.5)) - 1.0;
  Y2 := 1.0 - ((Y + H) / (FHeight * 0.5));

  glEnable(GL_TEXTURE_2D);
  glBindTexture(GL_TEXTURE_2D, TexId);
  // Premultiplied alpha
  glColor4f(Opacity, Opacity, Opacity, Opacity);

  glBegin(GL_QUADS);
  glTexCoord2f(0.0, 0.0); glVertex2f(X1, Y1);
  glTexCoord2f(0.0, 1.0); glVertex2f(X1, Y2);
  glTexCoord2f(1.0, 1.0); glVertex2f(X2, Y2);
  glTexCoord2f(1.0, 0.0); glVertex2f(X2, Y1);
  glEnd();

  glBindTexture(GL_TEXTURE_2D, 0);
  glDisable(GL_TEXTURE_2D);
  glDeleteTextures(1, @TexId);
end;

procedure TOpenGLDraw.SetDefaultFont(const FontName: string; FontSize: Single);
begin
  FFontName := FontName;
  FFontSize := Max(6.0, FontSize);
end;

end.
