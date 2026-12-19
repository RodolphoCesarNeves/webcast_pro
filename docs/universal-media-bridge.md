# Universal Media Bridge — estado da implementação

Este documento descreve o estado real da ponte de mídia do WebCast Pro. Detecção, captura e reprodução são etapas diferentes.

## Captura e diagnóstico MSE

- O navegador observa `MediaSource.addSourceBuffer` e `SourceBuffer.appendBuffer`.
- O app recebe MIME/codec, contagem de append operations e tamanho dos dados.
- Os bytes são copiados em blocos de até 24 KiB e enviados ao Flutter sem manter o fragmento completo em uma segunda estrutura JavaScript.
- O armazenamento temporário grava os blocos incrementalmente e rejeita sequências fora de ordem.
- O limite agregado atual do armazenamento de captura é 128 MiB por instância.
- O armazenamento por trilha ainda é um intermediário: não significa que a saída já seja um MP4 válido.

## Servidor local

`MediaBridgeHttpServer` fornece uma camada HTTP local para um arquivo que já tenha sido validado como reproduzível:
- endpoint com token aleatório por sessão;
- métodos GET e HEAD;
- suporte a Range, respostas 206 e 416;
- streaming do arquivo sem carregá-lo inteiro na memória.

O servidor ainda não está conectado ao botão de transmissão, pois os buffers MSE podem conter trilhas fragmentadas separadas e não podem ser anunciados como MP4 sem reconstrução e validação.

## Próximas etapas obrigatórias

1. Identificar e validar segmentos de inicialização e mídia por trilha.
2. Reconstruir trilhas fragmentadas e preservar timestamps/sincronização.
3. Remuxar para um contêiner suportado quando possível; transcodificar apenas quando necessário e permitido.
4. Validar o arquivo resultante com parser/decoder antes de servi-lo.
5. Conectar o servidor local ao fluxo Cast/DLNA, incluindo encerramento da sessão e limpeza dos arquivos temporários.
6. Testar com amostras não protegidas e receptores reais.

## Limites

- Não tenta contornar DRM/Widevine nem descriptografar conteúdo protegido.
- A instrumentação não captura operações que ocorreram antes da instalação do script nem contextos de iframe inacessíveis.
- Captura de buffers é sujeita a limites de armazenamento; streams muito grandes ou de longa duração precisam de política de rotação/limpeza.
- A TV precisa alcançar o endereço IP local do telefone na mesma rede.
