# N64 Emulator — Windows x64

Esta é a versão desktop do mesmo núcleo Mupen64Plus-Next usado pelo app iOS, com uma interface própria para Windows 10/11 x64.

## Controles padrão

| Tecla | Nintendo 64 |
|---|---|
| W A S D | Analógico esquerdo / movimento 360° |
| Espaço | A |
| Ctrl esquerdo | B |
| Z | Z Trigger |
| I J K L | C-Up, C-Left, C-Down, C-Right |
| Q / E | L / R |
| Enter | START |
| Setas | D-Pad |
| F1 | Mostrar/ocultar painel de desempenho |
| F2 | Mostrar controles |

## Recursos

- Abrir ROM .z64, .n64, .v64 ou .zip por botão ou arrastando para a janela.
- Áudio em tempo real.
- Controles de teclado com analógico virtual por WASD.
- Cinco slots de save state por jogo, com miniaturas.
- Medição de FPS, tempo por quadro, CPU e RAM atual/pico.
- Configurações para ligar/desligar os indicadores e escolher o perfil de renderização.
- Executável Windows x64 autocontido; o núcleo Mupen é incluído como recurso e extraído para a pasta local do app na primeira execução.

## Arquivos do usuário

- ROMs: %LOCALAPPDATA%\N64 Emulator\ROMs
- Save states: %LOCALAPPDATA%\N64 Emulator\Save States
- Saves internos do núcleo: %LOCALAPPDATA%\N64 Emulator\Saves
- Configurações: %LOCALAPPDATA%\N64 Emulator\settings.json

## Build

O workflow build-windows-exe.yml baixa a DLL oficial x64 do Mupen64Plus-Next e publica um executável self-contained para Windows 10/11 x64.

A DLL do núcleo é do projeto Libretro Mupen64Plus-Next, licenciado sob GPL-2.0-or-later. Código-fonte: https://github.com/libretro/mupen64plus-libretro-nx

Não inclua ROMs comerciais no executável. Importe apenas ROMs que você tenha autorização para usar.
