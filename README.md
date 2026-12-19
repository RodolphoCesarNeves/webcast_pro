# WebCast Pro

Navegador Android Flutter para detectar mídias web e preparar transmissão a dispositivos locais.

## Estado atual
MVP em evolução. Inclui WebView com tratamento de falha de carregamento, ponte JavaScript para elementos HTML `video`/`source`, classificação de URLs MP4/WebM/HLS/DASH, player Android via `video_player`, persistência SQLite de favoritos/histórico/mídia recente/lista, importação de playlists M3U por URL, descoberta SSDP/DIAL, base Roku ECP e proxy HTTP básico. O menu lateral abre telas para todas as seções; downloads e navegador de arquivos ainda aguardam implementação completa.

A camada de drivers agora inclui integração do Google Cast Sender SDK, DLNA UPnP AVTransport, LG webOS SSAP (pareamento/controle), Sony BRAVIA IP Control/IRCC e Roku ECP legado. Isso não significa compatibilidade universal: cada modelo/firmware precisa anunciar o serviço correspondente e ser validado em hardware.

## Arquitetura

```mermaid
flowchart TD
 UI[Flutter UI] --> Browser[WebView]
 Browser --> Sniffer[Media Sniffer / JS Bridge]
 Sniffer --> DB[(SQLite Repository)]
 UI --> Cast[CastManager]
 Cast --> SSDP[SSDP / DIAL Discovery]
 Cast --> Drivers[Protocol Drivers]
 Drivers --> GCast[Google Cast Sender SDK]
 Drivers --> DLNA[UPnP AVTransport SOAP]
 Drivers --> LG[LG webOS SSAP]
 Drivers --> Roku[Roku ECP legacy]
 UI --> Proxy[HTTP Proxy / HLS Relay Local]
 Proxy --> Origin[Servidor de mídia remoto]
```

## Fluxo
1. Navegue para uma página.
2. O sniffer examina URLs navegadas e elementos `video`/`source`.
3. Abra a lista de mídia detectada.
4. Tente reproduzir um formato compatível no player interno.
5. Busque dispositivos SSDP na mesma rede.
6. Ao transmitir HLS para Google Cast ou DLNA, o app inicia o relay local e entrega à TV a URL HTTP do celular; MP4/WebM/DASH continuam no fluxo direto.
7. A transmissão só estará disponível quando houver um driver implementado para o protocolo do dispositivo.

## Matriz de compatibilidade e limitações

| Marca / plataforma | Driver previsto | Recursos e limites |
|---|---|---|
| TCL / Chromecast / Android TV | Google Cast Sender SDK | Descoberta, sessão e envio de URL de mídia direta; depende do receptor Cast integrado. |
| LG webOS | SSAP (webos_remote) + DLNA | Pareamento com confirmação na TV, controle remoto e volume via SSAP; mídia via DLNA quando AVTransport estiver disponível. |
| LG NetCast legado | DLNA / DIAL | Sem SSAP; depende dos serviços anunciados pelo firmware. |
| Samsung Tizen / Orsay | DLNA / DIAL | Reprodução DLNA quando MediaRenderer/AVTransport for anunciado; controle proprietário SmartThings não é universal. |
| Philips Android / Google TV | Google Cast + DLNA | Cast apenas nos modelos com receptor integrado. |
| Philips Saphi / Titan OS / Linux | DLNA / DIAL | Depende dos serviços de mídia publicados pelo modelo. |
| Philco Android / Google TV | Google Cast + DLNA | Requer receptor Cast integrado. |
| Philco Roku TV | Roku ECP legado / DIAL | Sujeito às configurações e restrições da versão Roku OS. |
| Philco Linux proprietário | DLNA | Só se o aparelho anunciar UPnP AVTransport/MediaRenderer. |
| Sony BRAVIA Android TV / Google TV | Google Cast + DLNA + Sony IP Control/IRCC | Cast quando integrado; controle IP exige habilitação e PSK quando configurada. |
| Sony BRAVIA legado | DLNA / DIAL + Sony IP Control/IRCC | Depende do firmware e da disponibilidade de AVTransport/IRCC. |

A identificação de fabricante/modelo é feita pelos cabeçalhos SSDP e, quando necessário, pelo XML de descrição UPnP. A matriz representa protocolos candidatos, não uma garantia de que todos os modelos de uma marca aceitem transmissão.

- Google Cast Sender usa o SDK do Google para descoberta, sessão, envio de mídia e controle. O receptor precisa acessar a URL de mídia diretamente; URLs com cookies, tokens privados ou DRM podem falhar. Consulte a documentação do pacote Flutter Google Cast: https://pub.dev/packages/flutter_chrome_cast
- LG webOS usa SSAP e exige que o usuário aceite o pareamento na TV na primeira conexão. A chave de pareamento é persistida no aparelho. Modelos NetCast antigos não usam SSAP e dependem de DLNA/DIAL. Consulte webos_remote: https://pub.dev/packages/webos_remote
- Samsung Tizen/Orsay e Philips Saphi/Titan usam DLNA quando o firmware expõe AVTransport. Não existe um comando universal de controle remoto Samsung/Philips para todas as gerações.
- Sony BRAVIA: o driver IP Control consulta estado/identificação via JSON-RPC em `/sony/system` e envia teclas via SOAP IRCC em `/sony/IRCC`. Ative IP Control nas configurações de rede da TV e informe a PSK configurada no aplicativo. O controle remoto IRCC não substitui Google Cast/DLNA para reprodução de mídia. Consulte a documentação oficial Sony: https://pro-bravia.sony.net/remote-display-control/ircc-ip/ e https://pro-bravia.sony.net/remote-display-control/rest-api/guide/.
- Roku ECP é mantido como driver legado, mas a documentação Roku atual informa restrições a comandos ECP enviados por plataformas de terceiros. Não prometer controle remoto universal nem ignorar as regras da plataforma; validar por modelo e versão do sistema.
- DLNA implementa descoberta da descrição UPnP, localização do serviço AVTransport, SOAP SetAVTransportURI, Play, Pause e Stop, com metadados DIDL-Lite. O receptor precisa aceitar o codec, MIME e URL remota.
- O proxy HTTP básico encaminha HTTP, cabeçalhos e Range. O `HlsRelayProxy` adicional reescreve playlists HLS, variantes, segmentos e URIs de chave para endpoints locais protegidos por token; encaminha Range e cabeçalhos configurados, e limita o acesso upstream a hosts explicitamente autorizados.
- A lista de mídia prepara automaticamente URLs HLS detectadas pelo relay local ao enviar para Google Cast ou DLNA. O relay anuncia o IPv4 do celular na rede local e permanece ativo enquanto a tela da lista de mídia estiver aberta. Nesta primeira integração, somente o host da playlist inicial é autorizado; URIs de outros hosts não são encaminhadas pelo relay e podem continuar inacessíveis ao receptor. Cabeçalhos/cookies do WebView ainda não são capturados nem transferidos automaticamente para o relay.
- O relay não segue redirecionamentos upstream, não descriptografa mídia e não contorna DRM. HLS criptografado ou autenticado só funcionará quando o receptor puder obter os recursos necessários por meios autorizados e o servidor não exigir redirecionamentos/cabeçalhos não configurados. DASH ainda usa envio direto, sem relay equivalente.
- WebView não expõe universalmente tráfego MSE/blob/DRM. YouTube e outros serviços protegidos precisam de integração oficial do serviço/receptor.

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
