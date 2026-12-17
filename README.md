# WebCast Pro

Aplicativo Android em Flutter para navegação web, identificação de endereços de mídia e preparação para transmissão a dispositivos da rede local.

## Estado da versão

Esta é uma versão inicial em evolução. O navegador WebView, ponte JavaScript para elementos de mídia, catálogo detectado, persistência SQLite, descoberta SSDP básica, adaptador inicial Roku ECP e proxy HTTP simples estão presentes. Google Cast oficial, DLNA SOAP completo, compatibilidade por modelo de TV, IPTV, downloads de longa duração e integração avançada de player ainda precisam ser concluídos e testados em hardware real.

## Funcionalidades

- Navegação WebView e barra de endereço.
- Inspeção de elementos HTML `video` e `source` por JavaScript.
- Classificação de URLs `.mp4`, `.webm`, `.m3u8` e `.mpd`.
- Tela de mídias detectadas e player baseado em `video_player`.
- SQLite para favoritos, histórico e fila de reprodução (schema inicial).
- Descoberta UPnP/DIAL por SSDP multicast.
- Base de integração Roku ECP.
- Proxy HTTP local com `User-Agent`, `Referer`, `Cookie` e encaminhamento de `Range`.
- Workflow GitHub Actions para análise, testes, geração de APK e publicação como artifact.

## Fluxo de uso

1. Abra uma página no WebView.
2. O sniffer observa navegações e elementos `video`/`source` inseridos no DOM.
3. Abra a lista de mídias pelo ícone amarelo.
4. Selecione a mídia para tentar reproduzir no player interno.
5. Abra Dispositivos para procurar serviços SSDP na rede Wi-Fi.
6. Integre um driver compatível com o protocolo anunciado pelo dispositivo antes de habilitar transmissão real.

## Arquitetura

```mermaid
flowchart TD
  UI[Flutter UI / MVVM] --> Browser[WebView Browser]
  Browser --> Sniffer[Media Sniffer / JS Bridge]
  Sniffer --> MediaRepo[Media Repository]
  MediaRepo --> DB[(SQLite)]
  UI --> Cast[CastManager]
  Cast --> Discovery[SSDP / DIAL Discovery]
  Cast --> Drivers[Protocol Drivers]
  Drivers --> Google[Google Cast SDK]
  Drivers --> DLNA[DLNA UPnP AVTransport]
  Drivers --> Roku[Roku ECP]
  UI --> Proxy[Local HTTP Proxy]
  Proxy --> Origin[HTTP Media Origin]
```

## Estrutura

```text
lib/
  core/                 tema e componentes compartilhados
  data/                 SQLite
  domain/               entidades de mídia e dispositivos
  services/             sniffer, proxy, discovery e adaptadores
  features/browser/     navegador
  features/media/       lista de mídia
  features/player/      player
  features/devices/     dispositivos locais
android/app/src/main/   manifesto e recursos Android
.github/workflows/      CI, testes e APK release
```

## Protocolos e limitações conhecidas

- **Google Cast:** deve ser integrado com o SDK oficial de sender e receiver/App ID apropriado. SSDP/DIAL não equivale ao Google Cast.
- **LG webOS:** descoberta pode usar SSDP/DIAL ou DLNA quando o modelo fornece renderer; APIs WebSocket exigem pareamento e autorização.
- **Samsung Tizen:** DLNA/UPnP é o caminho mais interoperável; SmartView não é uma API universal garantida.
- **Philips:** protocolo varia conforme Android TV, Titan OS, Saphi e modelo.
- **Roku:** ECP opera na rede local e possui limitações de conteúdo/formato.
- **Proxy:** o proxy simples não reescreve manifests HLS/DASH nem resolve DRM, tokens expirados ou autenticação proprietária. Nunca contorna DRM.
- A detecção no WebView não intercepta universalmente todas as requisições internas. Algumas páginas usam MSE/blob URLs, DRM ou streams assinados; para ampliar cobertura será necessário código nativo Android de interceptação e testes direcionados.

## Android e permissões

O Manifest solicita rede, Wi-Fi/multicast, notificações e leitura de mídia. `usesCleartextTraffic="true"` permite HTTP, inclusive em endpoints locais, mas aumenta exposição; prefira HTTPS quando o dispositivo suportar.

As permissões de mídia e notificações precisam de solicitação em tempo de execução conforme a versão do Android. A permissão declarada no Manifest, isoladamente, não concede autorização.

## Desenvolvimento e build local

Requisitos: Flutter stable, Android SDK, JDK 17 e Android SDK Platform/Build Tools compatíveis.

```bash
flutter pub get
flutter analyze
flutter test --reporter expanded
flutter build apk --release
```

APK local: `build/app/outputs/flutter-apk/app-release.apk`.

## CI e download do APK

O workflow `.github/workflows/android.yml` executa `flutter analyze`, `flutter test` e `flutter build apk --release` em pushes/PRs para `main` e em `develop`. Se todos os passos concluírem, o APK fica disponível em **Actions → execução do workflow → Artifacts → webcast-pro-apk**.

## Publicação Git

```bash
git clone https://github.com/RodolphoCesarNeves/webcast_pro.git
cd webcast_pro
git checkout -b develop
# alterações
 git add .
 git commit -m "feat: evolve WebCast Pro browser and casting foundation"
 git push -u origin develop
```

Abra um Pull Request de `develop` para `main`. Faça o merge somente após CI verde e revisão das alterações.

## Testes de dispositivo recomendados

Validar em Android real: permissão multicast, isolamento de clientes Wi-Fi, detecção em páginas com MSE, reprodução MP4/HLS/DASH, proxy com Range/redirects, dispositivos Roku, TVs com DLNA e Chromecast. Nenhuma compatibilidade deve ser considerada garantida sem teste no modelo e firmware exatos.
