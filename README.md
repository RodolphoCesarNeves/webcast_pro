# WebCast Pro

Navegador Android Flutter para detectar mídias web e preparar transmissão a dispositivos locais.

## Estado atual
MVP em evolução. Inclui WebView com tratamento de falha de carregamento, ponte JavaScript para elementos HTML `video`/`source`, classificação de URLs MP4/WebM/HLS/DASH, player Android via `video_player`, persistência SQLite de favoritos/histórico/mídia recente/lista, importação de playlists M3U por URL, descoberta SSDP/DIAL, base Roku ECP e proxy HTTP básico. O menu lateral abre telas para todas as seções; downloads e navegador de arquivos ainda aguardam implementação completa.

A camada de drivers agora inclui integração do Google Cast Sender SDK, DLNA UPnP AVTransport, LG webOS SSAP (pareamento/controle) e Roku ECP legado. Isso não significa compatibilidade universal: cada modelo/firmware precisa anunciar o serviço correspondente e ser validado em hardware.

## Arquitetura

```mermaid
flowchart TD
 UI[Flutter UI] --> Browser[WebView]
 Browser --> Sniffer[Media Sniffer / JS Bridge]
 Sniffer --> DB[(SQLite Repository)]
 UI --> Cast[CastManager]
 Cast --> SSDP[SSDP / DIAL Discovery]
 Cast --> Drivers[Protocol Drivers]
 Drivers --> GCast[Google Cast SDK]
 Drivers --> DLNA[UPnP AVTransport]
 Drivers --> Roku[Roku ECP]
 UI --> Proxy[HTTP Proxy Local]
 Proxy --> Origin[Servidor de mídia remoto]
```

## Fluxo
1. Navegue para uma página.
2. O sniffer examina URLs navegadas e elementos `video`/`source`.
3. Abra a lista de mídia detectada.
4. Tente reproduzir um formato compatível no player interno.
5. Busque dispositivos SSDP na mesma rede.
6. A transmissão só estará disponível quando houver um driver implementado para o protocolo do dispositivo.

## Matriz de compatibilidade e limitações
- Chromecast/Google TV: requer SDK sender oficial e receiver compatível; DIAL não substitui Cast.
- LG webOS: SSDP/DIAL e DLNA conforme modelo; WebSocket webOS requer pairing/autorização.
- Samsung: DLNA/UPnP é a opção mais interoperável; SmartView não é API universal.
- Philips: varia entre Android TV, Titan OS e Saphi.
- Roku: ECP é protocolo local e depende do firmware.
- Proxy atual encaminha HTTP, cabeçalhos e Range; não reescreve manifests HLS/DASH nem contorna DRM, autenticação proprietária ou tokens expirados.
- WebView não expõe universalmente tráfego MSE/blob/DRM. Cobertura extra requer interceptação nativa e testes.

## Android
O Manifest declara INTERNET, estado de rede/Wi-Fi, CHANGE_WIFI_MULTICAST_STATE e a configuração do Google Cast Sender SDK; o ícone da aplicação usa um desenho vetorial de televisão. A descoberta multicast pode exigir aquisição de MulticastLock em alguns aparelhos/roteadores; isso precisa ser validado em hardware real. Permissões sensíveis precisam também de solicitação em runtime. `usesCleartextTraffic=true` permite HTTP local/remoto, com risco adicional; prefira HTTPS.

## Build local
Requisitos: Flutter stable (3.50.2 ou superior), JDK 21 e Android SDK. O repositório ainda não contém o wrapper Gradle Android completo; o workflow CI gera o scaffold Android temporariamente antes do build. Para preparar o ambiente local, execute `flutter create --platforms=android --org com.rodolpho.webcastpro --project-name webcast_pro .` uma vez e preserve o Manifest customizado em `android/app/src/main/AndroidManifest.xml`.

```bash
flutter pub get
flutter analyze
flutter test --reporter expanded
flutter build apk --release
```

APK: `build/app/outputs/flutter-apk/app-release.apk`.

## CI
`.github/workflows/android.yml` gera o scaffold Gradle Android quando ausente, executa análise, testes e build release em pushes/PRs para `main` e pushes para `develop`. O build usa JDK 21 para evitar a incompatibilidade do Android Lint identificada na execução anterior. O APK, após build bem-sucedido, fica em Actions → workflow run → Artifacts → `webcast-pro-apk`.

## Git
```bash
git clone https://github.com/RodolphoCesarNeves/webcast_pro.git
cd webcast_pro
git checkout -b develop
git add .
git commit -m "feat: evolve WebCast Pro"
git push -u origin develop
```
Abra PR `develop` → `main`; faça merge após CI verde e revisão.

## Testes físicos necessários
Verificar permissões multicast, isolamento Wi-Fi, páginas com MSE, MP4/HLS/DASH, Range/redirects do proxy, Roku ECP e DLNA/Chromecast em dispositivos reais. Compatibilidade nunca deve ser inferida apenas pelo fabricante.
