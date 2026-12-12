# OpenGL Screen Overlay (Delphi x86 / x64)

Набор модулей для создания аппаратно-ускоренного прозрачного оверлея поверх игр и любых других окон с использованием **OpenGL (WGL) + GDI / Win32 API**.

---
В дополнение к https://github.com/ve4niysoon/dxdi-overlay/
---

## Модули для подключения в свои проекты

Достаточно скопировать в проект 4 файла из `opengl-main/`:
1. **`OpenGLApi.pas`** — биндинги WGL и OpenGL функций/расширений.
2. **`OpenGLDraw.pas`** — движок рисования (`TOpenGLDraw`), цвет `D3DCOLOR_RGBA(R, G, B, A)` и графические примитивы.
3. **`OpenGLFrame.pas`** — захват области экрана (`Frame.Get`) через GDI BitBlt и вывод буфера на экран (`Frame.Put` через GL-текстуры).
4. **`OpenGLScreenOverlay.pas`** — прозрачное окно-оверлей `TOpenGLScreenOverlay` и глобальные объекты `Overlay`, `Draw`, `Frame`, `Info`.

---

## Быстрый старт

Полностью совместим с примером из DXGI-проекта:

```pascal
uses
  Winapi.Windows,
  OpenGLApi,
  OpenGLDraw,
  OpenGLScreenOverlay;

procedure Render_Debug;
const
  FontSpacing = 10;
begin
  Draw.Text(Info.Width - 110, 20 + (FontSpacing * 1), '===============', D3DCOLOR_RGBA($7F, $7F, $7F, $FF));
  Draw.Text(Info.Width - 110, 20 + (FontSpacing * 2), 'Debug (OpenGL):', D3DCOLOR_RGBA($FF, $FF, $FF, $FF));
  Draw.Text(Info.Width - 110, 20 + (FontSpacing * 3), '===============', D3DCOLOR_RGBA($7F, $7F, $7F, $FF));

  Draw.FillRGB(Info.Width - 110, 20 + (FontSpacing * 5), 50, 10, D3DCOLOR_RGBA($7F, $00, $00, $FF));
  Draw.Box(Info.Width - 60, 20 + (FontSpacing * 5), 50, 10, 1, D3DCOLOR_RGBA($00, $00, $FF, $FF));

  Draw.Line(Info.Width - 110, 20 + (FontSpacing * 7), Info.Width - 10, 20 + (FontSpacing * 7), D3DCOLOR_RGBA($00, $00, $FF, $FF));
  Draw.Circle(Info.Width - 60, 20 + (FontSpacing * 7) + 50, 40, D3DCOLOR_RGBA($00, $00, $FF, $FF), 1.0, False);
end;
```

Инициализация:
```pascal
SetProcessDPIAware;

// '' — поверх всего экрана; можно передать точный заголовок окна игры
if not Overlay.Start('') then
  raise Exception.Create('Failed to start overlay');

Overlay.Draw.SetDefaultFont('Consolas', 12);
Overlay.OnRenderProc := Render_Debug;

// В цикле рендеринга:
Overlay.RenderFrame;
```

---

## Справочник API

### Глобальные объекты (`OpenGLScreenOverlay.pas`)
- `Overlay: TOpenGLScreenOverlay`
  - `Overlay.Start(TargetWindowTitle: string = ''): Boolean`
  - `Overlay.Stop`
  - `Overlay.RenderFrame`
  - Свойства: `OnRenderProc`, `OnRenderMethod`, `Draw`, `Info`, `Hwnd`, `TargetTitle`.
- `Draw: TOpenGLDraw`
- `Frame: TOpenGLFrame`
- `Info: TDrawInfo` (`Width`, `Height`, `Left`, `Top`)

### Методы `Draw` (`OpenGLDraw.pas`)
- `D3DCOLOR_RGBA(R, G, B, A: Byte): TD3DColor`
- `SetDefaultFont(FontName: string; FontSize: Single)`
- `Text(X, Y: Single; const Msg: string; Color: TD3DColor)`
- `Text(X, Y: Single; const Msg: string; Color: TD3DColor; FontSize: Single; const FontName: string)`
- `Line(X1, Y1, X2, Y2: Single; Color: TD3DColor; Thickness: Single = 1.0)`
- `Box(X, Y, W, H, Thickness: Single; Color: TD3DColor)`
- `FillRGB(X, Y, W, H: Single; Color: TD3DColor)`
- `Circle(CX, CY, Radius: Single; Color: TD3DColor; Thickness: Single = 1.0; Filled: Boolean = False)`

### Захват и вывод (`OpenGLFrame.pas`)
- `Frame.Get(X, Y, W, H, DXGI_FORMAT_B8G8R8A8_UNORM, Buffer): Boolean`
- `Buffer := Frame.Get(X, Y, W, H, DXGI_FORMAT_B8G8R8A8_UNORM)`
- `Frame.Put(X, Y, W, H, DXGI_FORMAT_B8G8R8A8_UNORM, Buffer, Opacity = 1.0)`

---

## Архитектурные решения и особенности

1. **Прозрачность и окно**: Окно создаётся с флагами `WS_EX_TOPMOST`, `WS_EX_LAYERED`, `WS_EX_TRANSPARENT`, `WS_EX_TOOLWINDOW`, `WS_EX_NOACTIVATE` и обработчиком `WM_NCHITTEST` возвращающим `HTTRANSPARENT`.
2. **Рендеринг текста**: Используется аппаратный рендеринг GDI через `CreateDIBSection` с последующей загрузкой в динамические OpenGL текстуры (`glTexImage2D`). Это гарантирует высокую скорость, отсутствие внешних тяжелых зависимостей (FreeType и т.п.) и идеальное сглаживание шрифтов Windows.
3. **Совместимость с API DXGI**: Сохранены те же имена типов (`TD3DColor`, `TDrawInfo`), функций упаковки цветов (`D3DCOLOR_RGBA`) и констант (`DXGI_FORMAT_B8G8R8A8_UNORM`), что позволяет переносить код между DXGI и OpenGL версиями без изменений в логике.
