<p align="center"><img src="assets/icon.png" alt="Ícone do Nexora" width="112"></p>

# Nexora

O Nexora é um aplicativo Flutter multiplataforma de comunicação ponto a ponto (P2P) criptografada entre dispositivos. Ele oferece conversas individuais, grupos em malha e comunidades com canais, chamadas de áudio e vídeo em até 4K@60fps, compartilhamento de tela, transferência direta de arquivos, **agendamento multimídia (texto, imagem, vídeo e áudio)**, **checklists colaborativos em tempo real**, **quadro de rascunho vetorial P2P** e **escudo de bloqueio por PIN criptográfico com modo camuflagem anti-coação**.

A identidade Ed25519 é gerada localmente no aparelho e as sessões são estabelecidas diretamente via WebRTC. A troca inicial de convites é manual (código assinado ou QR Code). O aplicativo usa STUN por padrão para auxiliar conexões diretas através de NAT e suporta TURN para retransmissão quando configurado. Identidade, preferências, mídias agendadas e histórico são gerenciados localmente, sem cadastro por telefone, e-mail ou servidores centrais.

## Índice

- [Capturas de tela](#capturas-de-tela)
- [Primeiros passos](#primeiros-passos)
- [Mensagens, ferramentas colaborativas e comunidades](#mensagens-ferramentas-colaborativas-e-comunidades)
- [Agendamento multimídia (texto, imagem, vídeo e áudio)](#agendamento-multimídia-texto-imagem-vídeo-e-áudio)
- [Chamadas e arquivos](#chamadas-e-arquivos)
- [Configurações, aparência e dados locais](#configurações-aparência-e-dados-locais)
- [Segurança, bloqueio por PIN e privacidade](#segurança-bloqueio-por-pin-e-privacidade)
- [Configuração de rede](#configuração-de-rede)
- [Instalação e desenvolvimento](#instalação-e-desenvolvimento)
- [Compilação e distribuição](#compilação-e-distribuição)
- [Estrutura do código](#estrutura-do-código)
- [Solução de problemas](#solução-de-problemas)

## Capturas de tela

Telas renderizadas a partir da interface do Nexora, em português e com o tema escuro. As capturas mostram uma instalação de exemplo.

| Tela | Prévia |
| --- | --- |
| Criação de identidade | [![Tela de criação de identidade](docs/screenshots/01-identidade.png)](docs/screenshots/01-identidade.png) |
| Permissões | [![Tela de permissões](docs/screenshots/02-permissoes.png)](docs/screenshots/02-permissoes.png) |
| Conversas | [![Tela de conversas](docs/screenshots/03-conversas.png)](docs/screenshots/03-conversas.png) |
| Comunidades | [![Tela de comunidades](docs/screenshots/04-comunidades.png)](docs/screenshots/04-comunidades.png) |
| Configurações | [![Tela de configurações](docs/screenshots/05-configuracoes.png)](docs/screenshots/05-configuracoes.png) |
| Seleção de idioma | [![Seletor de idioma](docs/screenshots/06-idioma.png)](docs/screenshots/06-idioma.png) |
| Espelhamento de conta | [![Tela de espelhamento de conta](docs/screenshots/07-espelhamento.png)](docs/screenshots/07-espelhamento.png) |

## Primeiros passos

1. Abra o Nexora e crie sua identidade local informando um apelido. Conceda as permissões necessárias aos recursos que pretende usar, como microfone, câmera e notificações.
2. No card de identidade da tela inicial (**Conversas**) ou em **Configurações**, copie sua chave pública Ed25519 ou abra seu **QR Code de Contato** para compartilhá-la com quem vai conversar com você.
3. Em **Nova conversa**, informe a chave pública do contato. Ela identifica criptograficamente o par remoto, enquanto o convite de sessão negocia o canal WebRTC.
4. No **Assistente de conexão P2P**, um dos participantes cria um convite assinado e o envia ao outro por qualquer canal externo.
5. O destinatário cola o convite no assistente, gera a resposta assinada e devolve o código. Quem iniciou a sessão cola e aplica essa resposta.
6. Aguarde o indicador **Túnel E2EE Ativo** antes de iniciar chamadas ou transferências em tempo real (mensagens e mídias agendadas já podem ser programadas antes mesmo da conexão). Se o convite expirar (~10 minutos), gere um novo código.

Mantenha os relógios dos aparelhos sincronizados durante o pareamento. Para autenticar o contato contra interceptação, compare as 4 palavras SAS no HUD criptográfico ou os 60 dígitos de **Verificação de segurança** por um canal independente.

## Mensagens, ferramentas colaborativas e comunidades

| Recurso | Como usar |
| --- | --- |
| Conversas, abas e paleta rápida | Alterne entre a tela inicial e conversas abertas na barra superior integrada. Use `Ctrl+K` (ou `Cmd+K`) para abrir a busca rápida e comandos globais. |
| Organização e filtros | Filtre por **Todas**, **Contatos**, **Grupos**, **Fixadas & Novas** ou por categorias personalizadas. O menu da conversa permite fixar, silenciar e categorizar. |
| Markdown e blocos de código | Formate mensagens com `**negrito**`, `*itálico*`, `` `código inline` `` e blocos ```` ```linguagem ... ``` ```` com botão de cópia rápida em 1 clique. |
| Checklists colaborativos P2P | Crie listas de tarefas interativas pelo botão de checklist no compositor ou menu da conversa. Qualquer participante conectado marca/desmarca itens com sincronização em tempo real (`NEXORA_CHECKLIST_SYNC_V1:`), barra de progresso animada e autoria. |
| Quadro de rascunho vetorial P2P | Desenhe diagramas, fluxos ou anotações manuscritas com paleta neon, ajuste de traço e grade opcional. A bolha vetorial permite **Replay animado traço a traço** e ampliação com zoom em tela cheia. |
| Ações em mensagens | Toque e segure (ou abra o menu do balão) para responder com citação, reagir com emoji, copiar, favoritar com estrela, fixar no topo ou apagar para todos (sincronizado por histórico assinado). |
| Mensagens de voz e mídia inline | Grave notas de voz com visualizador de ondas sonoras ou visualize imagens (com zoom), vídeos e arquivos de áudio diretamente em players `MediaKit` integrados no chat. |
| Visualização única e conteúdo protegido | Ative **Visualização única** (autodestruição 15s após abertura) em conversas 1-a-1 ou marque textos e anexos como **Spoiler** / **NSFW** com consentimento prévio de revelação. |
| Mensagens efêmeras | Configure o timer de retenção pelo menu da conversa individual para expiração automática do histórico local. |
| Mensagens salvas (Cofre) | Use o cofre pessoal criptografado para guardar notas, códigos, checklists, rascunhos vetoriais e mídias agendadas localmente. |
| Notas privadas do contato | Registre anotações visíveis apenas neste aparelho através do menu da conversa individual. |

### Grupos e comunidades

- Para criar um grupo, selecione **Criar grupo**, escolha o nome e os contatos conhecidos e compartilhe o convite assinado Ed25519. Os convidados usam **Entrar em grupo** para importar o código.
- Nos chats de grupo, consulte **Participantes do grupo** para acompanhar quem está online na malha P2P e escolher destinatários ao iniciar chamadas.
- Em **Comunidades**, crie comunidades temáticas organizadas em múltiplos canais de texto (`#geral`, `#anúncios`, etc.) e **Salas de voz** permanentes, ou importe convites via código/QR Code.
- Em **Salas de voz**, visualize quem está conectado em cada canal de áudio, entre com o microfone silenciado por padrão e continue navegando livremente pelos canais de texto.
- Publique **Enquetes** e **Checklists colaborativos** em grupos e canais de comunidade para decisões e acompanhamento de tarefas entre os pares conectados.

## Agendamento multimídia (texto, imagem, vídeo e áudio)

O Nexora conta com um sistema completo de agendamento local capaz de programar o envio de **Texto**, **Imagem**, **Vídeo** e **Áudio** em qualquer conversa individual, grupo, canal de comunidade ou no Cofre Pessoal:

1. Toque no ícone de **Agendar envio** (`🕒`) na barra de composição do chat (disponível mesmo com o campo vazio ou antes de o par estar conectado).
2. Escolha uma das **4 abas de formato**:
   - **Texto** — mensagem completa com suporte a Markdown/código, citação de resposta, visualização única e timer efêmero.
   - **Imagem** — seleção de foto/imagem com miniatura ao vivo, geração automática de prévia inline compacta para o túnel P2P e legenda opcional.
   - **Vídeo** — seleção de vídeo com reprodutor integrado para conferência prévia e legenda opcional.
   - **Áudio** — escolha entre **Gravar Nota de Voz** (gravador com cronômetro e ondas sonoras em tempo real) ou **Arquivo de Áudio** (`MP3`, `WAV`, `M4A`, `OGG`, `OPUS`, `FLAC`) com player de prévia e legenda opcional.
3. Selecione um atalho rápido (`Em 1 min`, `5 min`, `15 min`, `30 min`, `1 hora`, `Hoje 20:00`, `Amanhã 09:00`) ou defina **Data e hora personalizadas**. Você também pode clicar em **Enviar Agora**.

### Staging local e fila inteligente offline

- **Persistência de mídia (`nexora_scheduled_media`)**: arquivos de imagem, vídeo e áudio agendados são copiados via stream para um diretório privado de staging do aplicativo, garantindo que o arquivo esteja íntegro no momento do disparo mesmo após reiniciar o Nexora.
- **Fila aguardando conexão P2P**: caso o horário programado chegue enquanto o destinatário estiver desconectado, o item muda automaticamente para o estado **Aguardando conexão P2P** e é disparado assim que o túnel WebRTC ficar ativo.
- **Gerenciamento completo**: acompanhe a barra superior de agendamentos da conversa ou acesse **Configurações → Mensagens, Envio & Agendamento → Central de Mensagens & Mídias Agendadas** para pré-visualizar miniaturas, **reagendar data/hora**, disparar imediatamente ou cancelar (com limpeza automática do arquivo temporário).

## Chamadas e arquivos

### Voz, vídeo (até 4K@60fps) e compartilhamento de tela

1. Abra uma conversa com pelo menos um par conectado e selecione o botão de telefone, câmera ou compartilhamento de tela no cabeçalho.
2. No desktop, escolha a tela ou janela desejada no seletor de captura e defina a predefinição de qualidade (de `480p@24fps` até `4K Ultra HD @ 60fps` com aceleração de hardware).
3. Use o painel de chamada para alternar microfone, câmera, tela compartilhada ou minimizar a chamada enquanto continua usando o chat.

### Transferência direta de arquivos

Use **Anexar arquivo** no compositor (ou o disparo automático de mídias agendadas) para transmitir arquivos diretamente entre os pares sem limite artificial imposto pelo aplicativo. A transferência opera em blocos controlados por janela deslizante e confirmação por pacote sobre o `RTCDataChannel` criptografado.

## Configurações, aparência e dados locais

- **Aparência, tema e layout** — alterne entre tema claro, escuro profundo e **Modo AMOLED (preto absoluto)**; escolha entre **8 cores de destaque** (*Verde Mint*, *Neon Cyan*, *Esmeralda*, *Cyber Blue*, *Electric Purple*, *Amber Glow*, *Crimson Red* e *Titanium*), **6 papéis de parede procedurais** (*Aurora & Constelação*, *Malha P2P*, *Colmeia Hexagonal*, *Grade Ciberpunk*, *Pontos Minimalistas* e *Liso Puro*), estilo dos balões, raio dos cartões, densidade do layout e escala tipográfica com prévia ao vivo.
- **Segurança e bloqueio por PIN** — configure o **Escudo de Bloqueio por PIN Criptográfico** (4 a 6 dígitos), bloqueio automático ao minimizar, atalho rápido `Ctrl+L` (`Cmd+L`), **PIN de Camuflagem Anti-Coação**, **Modo Furtivo Anti-Ombro (Stealth Blur)**, HUD de inspeção criptográfica, retenção local automática e lista de bloqueio.
- **Conversas e agendamentos** — configure envio com `Enter`, confirmação de mídia, recibos de leitura, feedback tátil e gerencie a fila global de mensagens e mídias agendadas.
- **Notificações e armazenamento** — controle alertas multiplataforma, ocultação de prévias sensíveis, exportação de backups de conversa/semente privada e destruição completa de dados locais.

### Espelhar identidade em outro aparelho

1. No aparelho novo, toque em **Receber Conta por QR Code** na tela inicial ou nas configurações.
2. No aparelho principal, abra **Espelhar Conta em Outro Dispositivo**, leia ou importe o código exibido pelo receptor e confirme o dispositivo.
3. Conclua a transferência protegida por acordo efêmero X25519 + HKDF-SHA256 + AES-256-GCM para utilizar a mesma identidade Ed25519 em ambos os dispositivos.

## Segurança, bloqueio por PIN e privacidade

| Camada | Implementação |
| --- | --- |
| Identidade | Par de chaves Ed25519 gerado localmente. A chave pública em Base64 identifica o usuário sem servidor central. |
| Sinalização e histórico | Convites, respostas de sessão e registros de histórico compartilhado/exclusão assinados com Ed25519 e validados temporalmente. |
| Chaves de sessão | Acordo efêmero X25519 e derivação direcional HKDF-SHA256 por sessão. |
| Dados da conversa | Cifragem autenticada AES-256-GCM com nonces monotônicos de 96 bits e dados associados autenticados (AAD). |
| Mídia ao vivo | Voz, vídeo 4K e compartilhamento de tela protegidos via DTLS-SRTP nativo do WebRTC. |
| Escudo de PIN & Modo Camuflagem | Derivação local `PBKDF2-HMAC-SHA256` (60.000 iterações + sal aleatório de 16 bytes) no `FlutterSecureStorage` com comparação em tempo constante. O **PIN de Camuflagem (Decoy Mode)** abre a interface ocultando conversas e comunidades reais em memória sem apagar os dados criptografados. |
| Persistência e espelhamento | Identidade e histórico local armazenados via `FlutterSecureStorage`; espelhamento entre aparelhos cifrado ponta a ponta com X25519 + AES-256-GCM. |

## Configuração de rede

A configuração de servidores ICE pode ser definida em tempo de compilação via `--dart-define` em `flutter run` ou `flutter build`:

| Definição | Valor e efeito |
| --- | --- |
| `NEXORA_STUN_URLS` | Lista separada por vírgulas com endereços `stun:host:porta`. Por padrão usa serviços públicos (Cloudflare, Twilio, Nextcloud, Sipgate). Valor vazio desativa STUN. |
| `NEXORA_TURN_URLS` | Lista separada por vírgulas com endereços `turn:` ou `turns:` (`?transport=udp` ou `?transport=tcp`). Vazia por padrão. |
| `NEXORA_TURN_USERNAME` | Usuário da infraestrutura TURN. |
| `NEXORA_TURN_CREDENTIAL` | Credencial da infraestrutura TURN. |
| `NEXORA_RELAY_ONLY` | `false` por padrão. Com `true`, exige TURN autenticado e restringe a negociação exclusivamente a candidatos de retransmissão (ocultando o IP direto entre pares). |

```powershell
flutter run -d windows '--dart-define=NEXORA_STUN_URLS=stun:stun.example.org:3478'
flutter run -d windows '--dart-define=NEXORA_RELAY_ONLY=true' '--dart-define=NEXORA_TURN_URLS=turns:turn.example.org:5349?transport=tcp' '--dart-define=NEXORA_TURN_USERNAME=usuario' '--dart-define=NEXORA_TURN_CREDENTIAL=credencial-temporaria'
```

Substitua os exemplos pelos valores da sua infraestrutura e evite distribuir binários públicos com credenciais TURN permanentes embutidas.

## Instalação e desenvolvimento

### Instalação por pacote

| Plataforma | Artefato previsto no workflow | Como usar |
| --- | --- | --- |
| Android | `nexora.apk` | Abra o APK no aparelho e autorize a instalação pela origem usada, se solicitado. |
| Windows | `nexora-Setup.exe` | Execute o instalador e abra o Nexora pelo menu Iniciar. |
| macOS | `nexora.dmg` | Monte a imagem e mova o aplicativo para Aplicativos. |
| Linux | `nexora.deb` | Em distribuições compatíveis (`amd64`), execute `sudo apt install ./nexora.deb`. |
| iOS | `nexora.ipa` | O workflow gera um pacote sem assinatura; configure assinatura e provisionamento no Xcode para instalar em dispositivos físicos. |

### Ambiente de desenvolvimento

Consulte as restrições de SDK em [pubspec.yaml](pubspec.yaml) e a configuração de CI em [.github/workflows/flutter_build.yml](.github/workflows/flutter_build.yml):

- **Android** — Android SDK, JDK 17 e dispositivo físico ou emulador configurado.
- **Windows** — Visual Studio com carga de trabalho *Desenvolvimento para desktop com C++* e Windows SDK.
- **macOS e iOS** — macOS com Xcode e Command Line Tools.
- **Linux** — Clang, CMake, Ninja, `pkg-config` e bibliotecas de desenvolvimento GTK 3, `liblzma`, `libsecret`, `jsoncpp`, ALSA, PulseAudio e `mpv`/`libmpv` (para reprodução multimídia via `media_kit`).

Na raiz do repositório, execute:

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

Troque `windows` por `macos`, `linux` ou pelo ID do dispositivo listado em `flutter devices`.

## Compilação e distribuição

Execute o comando correspondente na plataforma alvo após `flutter pub get`:

```sh
flutter build apk --release
flutter build windows --release
flutter build macos --release
flutter build linux --release
flutter build ios --release --no-codesign
```

O [workflow de compilação](.github/workflows/flutter_build.yml) gera automaticamente os artefatos de release por plataforma em tags `v*` ou execução manual no GitHub Actions.

## Estrutura do código

| Caminho | Responsabilidade |
| --- | --- |
| [lib/main.dart](lib/main.dart) e [lib/src/app.dart](lib/src/app.dart) | Inicialização, ciclo de vida, escudo de bloqueio por PIN (`Ctrl+L`), busca rápida (`Ctrl+K`) e navegação adaptativa. |
| [lib/src/models](lib/src/models) | Modelos de identidade, conversas, mensagens ricas (enquetes, checklists, rascunhos vetoriais, mídias), agendamentos multimídia e configurações. |
| [app_lock_service.dart](lib/src/services/app_lock_service.dart) e [app_lock_overlay.dart](lib/src/views/widgets/app_lock_overlay.dart) | Bloqueio criptográfico `PBKDF2-HMAC-SHA256`, teclado em vidro fosco e Modo Camuflagem Anti-Coação (Decoy Mode). |
| [scheduled_message_service.dart](lib/src/services/scheduled_message_service.dart) e [schedule_composer_sheet.dart](lib/src/views/widgets/schedule_composer_sheet.dart) | Agendamento multimídia (Texto, Imagem, Vídeo e Áudio/Voz), staging local seguro, miniaturas e gerenciador de fila. |
| [checklist_widget.dart](lib/src/views/widgets/checklist_widget.dart) e [sketch_canvas_widget.dart](lib/src/views/widgets/sketch_canvas_widget.dart) | Checklists colaborativos P2P em tempo real e quadro de rascunho vetorial com replay animado. |
| [media_message_bubble.dart](lib/src/views/widgets/media_message_bubble.dart) e [rich_message_text.dart](lib/src/views/widgets/rich_message_text.dart) | Renderização de imagens com zoom, players `MediaKit` de vídeo/áudio, Markdown e blocos de código copiáveis. |
| [p2p_connection_service.dart](lib/src/services/p2p_connection_service.dart), [conversation_connection_service.dart](lib/src/services/conversation_connection_service.dart) e [p2p_media_session.dart](lib/src/services/p2p_media_session.dart) | Negociação WebRTC/ICE, malha P2P de grupos/comunidades, sincronização de histórico/checklists e sessões de áudio/vídeo 4K. |
| [identity_protocol.dart](lib/src/services/identity_protocol.dart), [message_service.dart](lib/src/services/message_service.dart) e [file_transfer_io.dart](lib/src/services/file_transfer_io.dart) | Assinaturas Ed25519, transporte autenticado AES-256-GCM e transferência direta de arquivos em blocos. |
| [local_data_service.dart](lib/src/services/local_data_service.dart), [settings_services.dart](lib/src/services/settings_services.dart) e [device_mirror_service.dart](lib/src/services/device_mirror_service.dart) | Armazenamento seguro local, preferências visuais e protocolo de espelhamento de conta via QR Code. |
| [lib/src/views](lib/src/views) e [lib/src/views/widgets](lib/src/views/widgets) | Telas principais (entrada, conversas, chat P2P, comunidades, configurações) e sistema visual (`AppTheme`, `ChatWallpaperBackground`, `CryptoAvatar`). |
| [test/new_features_test.dart](test/new_features_test.dart) | Testes automatizados de serialização, temas, checklists, rascunhos vetoriais e agendamento multimídia com staging local. |

## Solução de problemas

| Sintoma | O que verificar |
| --- | --- |
| Convite inválido ou expirado | Confira a chave pública do contato, a integridade do código copiado e o relógio dos dois aparelhos. Gere um novo convite e resposta correspondente. |
| Negociação sem conexão | Confirme que ambos os pares estão abertos e que a resposta corresponde ao convite atual. Verifique acesso STUN e restrições de firewall/NAT ou configure TURN. |
| Conversas desapareceram após desbloqueio | Verifique se o aplicativo foi desbloqueado com o **PIN de Camuflagem (Decoy Mode)**. Bloqueie novamente (`Ctrl+L` ou botão de cadeado) e insira o **PIN principal** para restaurar a visualização normal. |
| Mídia ou mensagem agendada em espera | Quando o horário chega sem conexão ativa com o contato, o item permanece como **Aguardando conexão P2P** e é enviado automaticamente assim que a sessão WebRTC conectar. |
| Sem áudio, câmera ou captura de tela | Confira as permissões do sistema operacional, o dispositivo de entrada/saída ativo e o suporte de captura na plataforma atual. |
| Transferência de arquivo interrompida | Verifique o espaço livre em disco, permissão na pasta de destino e estabilidade da sessão P2P entre os participantes. |
| Falha de compilação | Execute `flutter doctor -v`, `flutter pub get` e `flutter analyze`, conferindo as dependências nativas exigidas pelo sistema operacional alvo. |
