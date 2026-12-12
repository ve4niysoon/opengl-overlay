unit OpenGLApi;

interface

uses
  Winapi.Windows;

const
  // WGL Constants
  WGL_WINDOW_ARB                 = $2001;
  WGL_PBUFFER_ARB                = $2002;
  WGL_DRAW_TO_WINDOW_ARB         = $2001;
  WGL_DRAW_TO_PBUFFER_ARB        = $2002;
  WGL_ACCELERATION_ARB           = $2003;
  WGL_SWAP_METHOD_ARB            = $2006;
  WGL_NUMBER_PIXEL_FORMATS_ARB   = $2000;
  WGL_FULL_ACCELERATION_ARB      = $2003;
  WGL_SWAP_EXCHANGE_ARB          = $2008;
  WGL_SWAP_COPY_ARB              = $2009;
  WGL_SWAP_UNDEFINED_ARB         = $200A;
  WGL_PIXEL_TYPE_ARB             = $2013;
  WGL_COLOR_BITS_ARB             = $2014;
  WGL_RED_BITS_ARB               = $2015;
  WGL_GREEN_BITS_ARB             = $2017;
  WGL_BLUE_BITS_ARB              = $2019;
  WGL_ALPHA_BITS_ARB             = $201B;
  WGL_DEPTH_BITS_ARB             = $2022;
  WGL_STENCIL_BITS_ARB           = $2023;
  WGL_TYPE_RGBA_ARB              = $202B;

  WGL_CONTEXT_MAJOR_VERSION_ARB  = $2091;
  WGL_CONTEXT_MINOR_VERSION_ARB  = $2092;
  WGL_CONTEXT_LAYER_VERSION_ARB  = $2093;
  WGL_CONTEXT_FLAGS_ARB          = $2094;
  WGL_CONTEXT_PROFILE_MASK_ARB   = $9126;
  WGL_CONTEXT_CORE_PROFILE_BIT_ARB          = $00000001;
  WGL_CONTEXT_COMPATIBILITY_PROFILE_BIT_ARB = $00000002;
  WGL_CONTEXT_DEBUG_BIT_ARB                 = $00000001;
  WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB    = $00000002;

  // OpenGL Constants
  GL_COLOR_BUFFER_BIT            = $00004000;
  GL_DEPTH_BUFFER_BIT            = $00000100;
  GL_BLEND                       = $0BE2;
  GL_ONE                         = 1;
  GL_SRC_ALPHA                   = $0302;
  GL_ONE_MINUS_SRC_ALPHA         = $0303;
  GL_TEXTURE_2D                  = $0DE1;
  GL_UNSIGNED_BYTE               = $1401;
  GL_RGBA                        = $1908;
  GL_BGRA                        = $80E1;
  GL_LINEAR                      = $2601;
  GL_NEAREST                     = $2600;
  GL_TEXTURE_MIN_FILTER          = $2801;
  GL_TEXTURE_MAG_FILTER          = $2800;
  GL_TEXTURE_WRAP_S              = $2802;
  GL_TEXTURE_WRAP_T              = $2803;
  GL_CLAMP_TO_EDGE               = $812F;
  GL_UNPACK_ROW_LENGTH           = $0CF2;
  GL_UNPACK_ALIGNMENT            = $0CF5;
  GL_PACK_ALIGNMENT              = $0D05;
  GL_TRIANGLES                   = $0004;
  GL_LINES                       = $0001;
  GL_LINE_LOOP                   = $0002;
  GL_QUADS                       = $0007;
  GL_BACK                        = $0405;

type
  HGLRC = THandle;
  GLuint = Cardinal;
  GLint = Integer;
  GLenum = Cardinal;
  GLfloat = Single;

  // WGL Function pointers
  TWglCreateContextAttribsARB = function(hDC: HDC; hShareContext: HGLRC; const attribList: PInteger): HGLRC; stdcall;
  TWglChoosePixelFormatARB = function(hDC: HDC; const piAttribIList: PInteger; const pfAttribFList: PSingle; nMaxFormats: UINT; piFormats: PInteger; nNumFormats: UINT): BOOL; stdcall;
  TWglSwapIntervalEXT = function(interval: Integer): BOOL; stdcall;
  TWglGetSwapIntervalEXT = function(): Integer; stdcall;

var
  wglCreateContextAttribsARB: TWglCreateContextAttribsARB = nil;
  wglChoosePixelFormatARB: TWglChoosePixelFormatARB = nil;
  wglSwapIntervalEXT: TWglSwapIntervalEXT = nil;
  wglGetSwapIntervalEXT: TWglGetSwapIntervalEXT = nil;

function wglGetProcAddress(lpszProc: PAnsiChar): Pointer; stdcall; external 'opengl32.dll';

// Standard OpenGL 1.1 / 2.1 / 3.3 functions from opengl32.dll
procedure glClearColor(red, green, blue, alpha: Single); stdcall; external 'opengl32.dll';
procedure glClear(mask: Cardinal); stdcall; external 'opengl32.dll';
procedure glEnable(cap: Cardinal); stdcall; external 'opengl32.dll';
procedure glDisable(cap: Cardinal); stdcall; external 'opengl32.dll';
procedure glBlendFunc(sfactor, dfactor: Cardinal); stdcall; external 'opengl32.dll';
procedure glViewport(x, y: Integer; width, height: Integer); stdcall; external 'opengl32.dll';
procedure glLineWidth(width: Single); stdcall; external 'opengl32.dll';
procedure glBegin(mode: Cardinal); stdcall; external 'opengl32.dll';
procedure glEnd; stdcall; external 'opengl32.dll';
procedure glVertex2f(x, y: Single); stdcall; external 'opengl32.dll';
procedure glColor4f(red, green, blue, alpha: Single); stdcall; external 'opengl32.dll';
procedure glTexCoord2f(s, t: Single); stdcall; external 'opengl32.dll';
procedure glBindTexture(target: Cardinal; texture: Cardinal); stdcall; external 'opengl32.dll';
procedure glGenTextures(n: Integer; textures: PCardinal); stdcall; external 'opengl32.dll';
procedure glDeleteTextures(n: Integer; const textures: PCardinal); stdcall; external 'opengl32.dll';
procedure glTexParameteri(target: Cardinal; pname: Cardinal; param: Integer); stdcall; external 'opengl32.dll';
procedure glTexImage2D(target: Cardinal; level, internalformat: Integer; width, height: Integer; border: Integer; format, type_: Cardinal; pixels: Pointer); stdcall; external 'opengl32.dll';
procedure glTexSubImage2D(target: Cardinal; level, xoffset, yoffset, width, height: Integer; format, type_: Cardinal; pixels: Pointer); stdcall; external 'opengl32.dll';
procedure glPixelStorei(pname: Cardinal; param: Integer); stdcall; external 'opengl32.dll';
procedure glReadBuffer(mode: Cardinal); stdcall; external 'opengl32.dll';
procedure glReadPixels(x, y: Integer; width, height: Integer; format, type_: Cardinal; pixels: Pointer); stdcall; external 'opengl32.dll';
procedure glFlush; stdcall; external 'opengl32.dll';
procedure glFinish; stdcall; external 'opengl32.dll';

function InitOpenGLWglExtensions(hDC: HDC): Boolean;

implementation

function InitOpenGLWglExtensions(hDC: HDC): Boolean;
var
  TempHRC: HGLRC;
begin
  Result := False;
  TempHRC := wglCreateContext(hDC);
  if TempHRC = 0 then Exit;

  if not wglMakeCurrent(hDC, TempHRC) then
  begin
    wglDeleteContext(TempHRC);
    Exit;
  end;

  @wglCreateContextAttribsARB := wglGetProcAddress('wglCreateContextAttribsARB');
  @wglChoosePixelFormatARB := wglGetProcAddress('wglChoosePixelFormatARB');
  @wglSwapIntervalEXT := wglGetProcAddress('wglSwapIntervalEXT');
  @wglGetSwapIntervalEXT := wglGetProcAddress('wglGetSwapIntervalEXT');

  wglMakeCurrent(0, 0);
  wglDeleteContext(TempHRC);

  Result := Assigned(wglCreateContextAttribsARB) and Assigned(wglChoosePixelFormatARB);
end;

end.
