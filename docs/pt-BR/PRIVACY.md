# O que o Graved faz com o microfone

[English](../../PRIVACY.md) · **Português (Brasil)**

**Enquanto está aberto, o Graved grava sempre.** Toda conversa que você tiver usando o microfone do Mac, em qualquer app, é gravada sem perguntar a cada vez. Ele continua assim até você desativar.

Tudo fica **só no seu computador**. Nada é enviado para lugar nenhum, nem para quem faz o Graved.

Esta página vale para a versão 1.0, de dezembro de 2026.

## Quando ele ouve e quando ele grava

O Graved tem acesso ao **microfone inteiro**: a tudo que o microfone captar, e não só às suas ligações. Você escolhe entre dois jeitos.

### Do jeito que vem: só quando um app usa o microfone

O microfone fica fechado até algum app abrir o dele. Aí o Graved grava **tudo o que o microfone captar**, do começo ao fim, com ou sem voz.

Quando o app solta o microfone, o Graved ouve por mais uns 5 segundos, para o caso de o app voltar. Se ele voltar, a gravação continua, com esses segundos dentro. Se não voltar, no máximo os 2 primeiros ficam na gravação, e o Graved fecha o microfone.

Isso vale para qualquer app que use o microfone: ligação, reunião, ditado, mensagem de voz. Ele não pergunta nem avisa a cada vez. A exceção é a Siri, que o macOS deixa ouvindo o tempo todo. O Ditado que já vem no macOS usa o mesmo serviço da Siri e também pode ficar de fora.

### Com “Gravar também conversas por perto”

Esta opção fica no menu do ícone, na barra do alto da tela, e vem desmarcada. Com ela, o microfone fica aberto o tempo todo, **com ou sem algum app em uso**.

- **Alguém fala perto do Mac:** ele grava, a partir de 2 segundos antes da voz, e encerra depois de 30 segundos de silêncio. Entram também as outras pessoas da sala e a voz de um vídeo no alto-falante. A exceção é enquanto você ouve uma gravação no Graved pelo alto-falante do Mac: aí as vozes não contam. Nenhuma gravação nova começa, e a que estiver em andamento termina depois de 30 segundos.
- **Um app usa o microfone:** ele grava do começo ao fim, como acima, e mais até 2 segundos de antes de o app abrir o microfone.
- **Ninguém fala e nenhum app usa:** o som fica até 6 segundos na memória e some. Não vai para o disco.

Quem diz se há voz é um recurso do próprio macOS, que roda no seu Mac. Ele não entende as palavras nem reconhece quem fala. Também pode errar: um barulho parecido com voz pode virar gravação.

### O que **não** faz ele parar

- **Fechar a janela.** Ele continua na barra de menu.
- **Bloquear a tela.**
- **Ficar no mudo na ligação.** O mudo é do app da ligação. O Graved ouve o microfone direto e grava o que você disser enquanto esse app mantiver o microfone aberto.

### O que faz ele parar

- **Pausar gravação**, no menu ou na janela: fecha o microfone e salva o que estava gravando. A pausa vale até você retomar **ou abrir o app de novo**.
- **Sair do Graved.**
- **Tirar a permissão** em Ajustes do Sistema, Privacidade e Segurança, Microfone, e sair do Graved. Sem ela, ele não ouve nada quando abrir de novo.
- **O Mac em repouso.** Mas, durante uma gravação, o Graved não deixa o Mac entrar em repouso sozinho.
- **Menos de 2 GB livres no disco.** Ele salva o que tem e recomeça sozinho quando houver espaço.
- **Trocar para outra conta do mesmo Mac** (*troca rápida de usuário*). Ele salva o que tem, fecha o microfone e recomeça sozinho quando você volta para a sua.

Se **Abrir ao ligar o Mac** estiver marcado (vem desmarcado), ele começa de novo toda vez que você entra na sua conta, só com o ícone, sem abrir a janela.

## Como saber se ele está ouvindo

Enquanto está aberto, o Graved mostra um ícone na barra de menu: verde quando ouve ou espera um app, vermelho quando grava, sinal de pausa quando você pausa. O Graved não tem opção de esconder esse ícone, mas o macOS pode esconder: quando a barra de menu está cheia, ou nos Ajustes do Sistema.

O macOS também mostra um ponto laranja sempre que algum app está com o microfone aberto.

## O que fica guardado

| O quê | Onde | Até quando |
|---|---|---|
| As gravações | `~/Music/Graved` | Até você apagar. Nada é apagado sozinho |
| A gravação em andamento | `~/Music/Graved/.em-andamento` | Até terminar. Se o app cair no meio, ela é salva quando ele abrir de novo |
| O tamanho que cada pasta recebe sozinha | Na própria pasta | Até você desligar ou apagar a pasta |
| O idioma, a velocidade de ouvir, o tamanho da janela, a opção do menu e a última pasta que você escolheu em **Outro lugar do Mac** | `~/Library/Preferences/local.graved.plist` | Até você apagar |

O som baixo é aumentado antes de salvar, então uma conversa distante pode ficar clara.

Cada arquivo leva junto a data, a hora, a duração, o desenho do som, e o nome e o identificador do app que usava o microfone. **Quando você manda uma gravação para alguém, esses dados podem ir junto**, e o próprio nome do arquivo mostra o dia, a hora e o app.

Apagar no Graved manda para a Lixeira. A gravação só some de vez quando você esvazia a Lixeira.

## O que ele não faz

- Não usa a internet. Não existe código de rede no app: ele não envia som, nome de arquivo nem estatística.
- Não conta nada para quem o faz: nem o que você grava, nem que você usa o Graved.
- Não transcreve, não reconhece quem fala, não tem conta nem anúncio.
- Não grava a tela, o teclado nem o som de dentro dos outros apps.
- Não se atualiza sozinho.

## Quem consegue ouvir as gravações

- **Programas abertos na sua conta do Mac:** sim. O Graved **não criptografa** as gravações: para o macOS, elas são arquivos seus como outros quaisquer.
- **Outras contas do mesmo Mac:** não, a pasta é fechada para elas. As exceções são quem é administrador e uma pasta que você dividir com elas.
- **Quem pegar o seu Mac desligado:** não, se o FileVault estiver ligado em Ajustes do Sistema, Privacidade e Segurança.
- **Cópias de segurança:** o Time Machine e outros serviços que copiam a pasta Música levam as gravações junto.

## As outras pessoas

O Graved grava quem estiver perto do microfone, e nada avisa essas pessoas de que ele está aberto.

- **Avise antes de gravar.** A lei muda de um lugar para outro. Em alguns, todos precisam concordar, e gravar uma conversa da qual você não participa pode ser crime. Na dúvida, não grave.
- **Instale só no seu próprio Mac.** Ele não foi feito para vigiar ninguém.
- O que for gravado é responsabilidade de quem usa o app.

## Confira por conta própria

Com o Graved instalado e aberto, no Terminal:

```sh
# A única permissão que ele pede: com.apple.security.device.audio-input, o microfone
codesign -d --entitlements - ~/Applications/Graved.app

# As conexões de internet abertas por ele: não aparece nenhuma
lsof -nP -i -a -c Graved

# Código de rede, na pasta do projeto: não aparece nada
grep -rnE "URLSession|NWConnection|CFSocket|socket\(" Sources
```

## Como parar, apagar e remover

Para apagar uma gravação, use a tecla ⌫ no Graved ou apague o arquivo pelo Finder. Para remover o app, a permissão e as preferências, siga [Desinstalar](README.md#desinstalar).

## Se isto mudar

Quando o que o app faz com o microfone mudar, esta página muda junto, e o que havia antes continua no histórico do repositório.
