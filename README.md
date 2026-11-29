# N64 Emulator — iOS 18 starter

This is an XcodeGen-based SwiftUI starter for an iPhone landscape frontend.
It includes:
- SwiftUI import screen
- `.z64`, `.n64`, and `.zip` file selection
- ZIP extraction with basic path/size checks
- Objective-C++ bridge boundary
- multi-touch virtual controller UI
- Metal presentation surface placeholder
- landscape-only Info.plist

## Important: not a working emulator yet

The Mupen64Plus core and compatible plugins are NOT bundled. The Objective-C++
bridge deliberately reports that the core is not linked. A full emulator requires
the core plus compatible Video, Audio, Input, and RSP plugins. The upstream
Mupen64Plus project explicitly states that the core alone is insufficient.

The stock desktop plugins cannot be assumed to work on iOS. In particular:
- the video plugin needs an iOS/Metal rendering implementation;
- input must map touch states to the core's input plugin;
- audio needs an iOS audio output path;
- the RSP plugin must be built and ABI-compatible;
- plugin startup, attachment, ROM lifecycle, stop, and shutdown must be implemented.

Do not add commercial game ROMs to this source package. Import only files you are
authorized to use.

## Generate the Xcode project

On a Mac with Xcode 16 or later and XcodeGen installed:

```sh
brew install xcodegen
cd N64Emulator
xcodegen generate
open N64Emulator.xcodeproj
```

Resolve Swift Package dependencies in Xcode, select an iPhone target, then build.
Set your own unique Bundle Identifier and signing team.

## Bridge integration checklist

1. Build the Mupen64Plus core for iOS arm64.
2. Build or implement iOS-compatible Video, Audio, Input, and RSP plugins.
3. Add headers and static libraries/XCFrameworks to the Xcode target.
4. Implement the documented plugin lifecycle in `MupenBridge.mm`.
5. Run the core execution loop on a dedicated thread/queue.
6. Implement a frame handoff from the video plugin to Metal. `MTKView` alone
   does not convert the upstream OpenGL renderer into Metal.
7. Route multi-touch button down/up transitions to the input plugin.
8. Test lifecycle, memory, frame pacing, audio, and thermal behavior on device.

## IPA and AltStore

An IPA intended for AltStore/SideStore must be signed in a way accepted by the
installer. An unsigned app bundle is not a ready-to-install IPA. Use Xcode's
Archive/export workflow with an appropriate development signing setup, then
install through AltStore/SideStore. This starter package does not contain an IPA
and has not been compiled or device-tested.

## Compilação usando Windows + GitHub Actions

Este repositório inclui `.github/workflows/build-ipa.yml`. Ele usa um runner macOS hospedado pelo GitHub para executar Xcode; não instala Xcode no Windows.

1. Extraia o ZIP no Windows.
2. Crie um repositório no GitHub e envie **o conteúdo** da pasta `N64Emulator-iOS18` para ele, mantendo a pasta `.github` (ela pode estar oculta no Windows).
3. No GitHub, abra **Actions** e habilite workflows, se for solicitado.
4. Selecione **Build iOS IPA (unsigned)** e clique em **Run workflow**.
5. Abra a execução concluída e baixe o artefato **N64Emulator-unsigned-IPA**.

O workflow tenta compilar e empacotar o app sem assinatura. Isso não significa que o build esteja garantido: este projeto continua sendo um starter, e o bridge Mupen é um stub. O núcleo Mupen64Plus e os plugins iOS de vídeo/áudio/input/RSP ainda não estão incluídos. O IPA gerado, se o build passar, não é um emulador funcional.

Para instalar no iPhone, o IPA precisa ser assinado com um perfil/certificado aceito pelo iOS. AltStore/SideStore fazem a assinatura durante o sideload com a conta Apple configurada; um IPA realmente sem assinatura não instala diretamente. Consulte o guia oficial do AltStore para Windows: https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows
