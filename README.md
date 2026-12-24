# Roodle Gaming

App Android em Flutter para jogar na nuvem pelo **GeForce NOW**, em tela cheia na horizontal, com interface
pensada para controle, toque e teclado.

## Recursos

- **Início**: papel de parede animado (o cabelo do personagem balança em loop), atalho "Jogar agora", favoritos e
  o destaque da semana.
- **Biblioteca**: jogos da sua conta (Steam/Epic), favoritos e os que você jogou por último.
- **Loja**: todos os jogos gratuitos do GeForce NOW. Em **Todos**, o catálogo completo; nos jogos que você não tem,
  o botão **Adquirir** abre a sessão para comprar pela Steam da nuvem.
- **Durante o jogo**: menu lateral (controle na tela, editar HUD, toque como mouse, sensibilidade, esticar tela,
  nitidez, estatísticas), teclado, mouse e controle físicos.
- **Estatísticas do aparelho** no topo (temperatura da GPU e da CPU, frequência da CPU e velocidade da rede) em
  tempo real. O que o celular não deixar ler aparece como `--`.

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
  main.dart            início do app e barra do topo
  state.dart           estado global (catálogo, favoritos, ajustes)
  models.dart          modelos de dados
  data/                catálogo do GeForce NOW e mapa de movimento do cabelo
  gfn/                 ponte Flutter <-> motor Kotlin
  screens/             telas (início, biblioteca, loja, detalhes, ajustes, player...)
  widgets/             componentes (tema, estatísticas, wallpaper, controle virtual...)
android_overlay/       parte Android aplicada sobre o projeto gerado (Kotlin, manifest, ícones)
tool/apply_android.py  aplica o overlay depois do `flutter create`
assets/img/            imagens do app
```

## Gerar o APK

1. Aba **Actions → Build APK → Run workflow**.
2. Baixe o APK na **Release** criada pelo build.

O workflow roda `flutter create` (gera a pasta `android/`) e `tool/apply_android.py` (aplica o Kotlin, o manifest,
os ícones e as dependências). Por isso a pasta `android/` não é versionada.

## Aviso

O GeForce NOW é um serviço da NVIDIA. Este app usa endpoints não documentados, como o
[OpenNOW](https://github.com/OpenCloudGaming/OpenNOW), e não é afiliado nem aprovado pela NVIDIA.
