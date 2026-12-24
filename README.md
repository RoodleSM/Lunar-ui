# Lunar

App Android em Flutter para jogar na nuvem pelo **GeForce NOW**, em tela cheia na horizontal, com navegação
por controle, teclado, mouse e toque.

- **Tela principal**: abas Jogos e Mídia, fileira de jogos, destaque com "Jogar agora", Lunar Store e painéis.
- **Biblioteca e Lunar Store**: jogos da conta, favoritos, gratuitos, catálogo completo e busca.
- **Durante o jogo**: menu lateral, controle na tela, editor de HUD e estatísticas.
- **Dados de exemplo**: amigos, notificações e mídia, isolados em `lib/data/sample_data.dart`.

## Como funciona

O streaming é nativo em Kotlin (`android_overlay/kotlin/.../gfn/`), usando WebRTC e os protocolos do OpenNOW:

| Arquivo | Função |
| --- | --- |
| `GfnAuth` | Login NVIDIA por código de dispositivo e renovação dos tokens |
| `GfnLibrary` | Biblioteca de jogos da conta |
| `GfnCloudMatch` | Cria, consulta e encerra a sessão |
| `GfnSignaling`, `SdpUtil` | Sinalização WSS e ajustes de SDP |
| `GfnEngine` | WebRTC, decodificação por hardware e canais de entrada |
| `GfnInput` | Pacotes de teclado, mouse e controle |
| `GfnVideoView`, `SharpenDrawer` | Vídeo nativo com nitidez adaptativa (CAS) |

O catálogo vem da lista pública de jogos suportados do GeForce NOW.

## Estrutura

```
lib/
  main.dart, theme.dart   início do app e cores
  state.dart, models.dart estado e modelos
  data/                   catálogo do GeForce NOW e dados de exemplo
  gfn/                    ponte Flutter <-> motor Kotlin
  screens/                telas
  ui/                     componentes visuais do Lunar
  widgets/                controle virtual, carregamento, navegação por foco
android_overlay/          parte Android aplicada sobre o projeto gerado
tool/apply_android.py     aplica o overlay depois do `flutter create`
assets/img/               wallpaper.png e logo.png
```

## Gerar o APK

1. Aba **Actions → Build APK → Run workflow**.
2. Baixe o APK na **Release** criada pelo build.

O workflow roda `flutter create` (gera a pasta `android/`) e `tool/apply_android.py` (aplica o Kotlin, o manifest,
os ícones e as dependências). Por isso a pasta `android/` não é versionada.

## Aviso

O GeForce NOW é um serviço da NVIDIA. Este app usa endpoints não documentados, como o
[OpenNOW](https://github.com/OpenCloudGaming/OpenNOW), e não é afiliado nem aprovado pela NVIDIA.
