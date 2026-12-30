<div align="center">

<img src="../icon.png" width="112" alt="">

# Graved

**Gravador de voz automático para Mac. Ele grava suas ligações, reuniões e ditados sem você apertar nada, e guarda tudo no seu Mac.**

macOS 15 ou mais novo · sem internet · sem conta · grátis · [licença MIT](../../LICENSE)

[English](../../README.md) · **Português (Brasil)**

</div>

> [!WARNING]
> **Enquanto está aberto, o Graved grava sempre.** Toda conversa que você tiver usando o microfone do Mac, em qualquer app, é gravada do começo ao fim. Ele não pergunta a cada vez, e continua com a janela fechada e a tela bloqueada.
>
> Ele continua assim até **você** desativar, com **Pausar gravação** ou **Sair do Graved**. A pausa acaba quando você abre o Graved de novo.
>
> Se você marcar **Gravar também conversas por perto**, ele grava também qualquer voz perto do Mac, sem nenhum app em uso. Leia antes de instalar: [o que o Graved faz com o microfone](PRIVACY.md).

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="window-dark.png">
  <img src="window-light.png" width="780" alt="Janela do Graved: pastas à esquerda, gravações por dia à direita e o tocador embaixo.">
</picture>

</div>

## Para que serve

Para descobrir depois o que foi dito, quando ninguém lembrou de apertar o botão de gravar.

- **Você não precisa lembrar de gravar.** Ele começa quando um app abre o microfone e termina quando o app solta.
- **Funciona com qualquer app que use o microfone**, sem configurar nada: Zoom, Microsoft Teams, Google Meet, WhatsApp, FaceTime.
- **É fácil de achar depois.** Cada gravação leva o dia, a hora e o nome do app. As pastas podem se encher sozinhas, pela duração.
- **É tudo seu.** Arquivos de áudio comuns, no seu Mac, sem internet, sem conta e sem assinatura.

Ele grava o microfone, e não o som da ligação: **com fone de ouvido, fica só a sua voz**. Também não transcreve nem resume.

## O que ele grava

| Situação | Do jeito que vem | Com **Gravar também conversas por perto** marcado |
|---|---|---|
| Ligação, reunião ou ditado em um app | Grava do começo ao fim | Grava do começo ao fim |
| Conversa perto do Mac, sem app | Não grava | Grava, até dar 30 s de silêncio |
| Silêncio, sem app | Microfone fechado | Ouve, mas não guarda |
| Você no mudo dentro da ligação | **Grava**, enquanto o app mantiver o microfone aberto | **Grava mesmo assim** |
| Janela fechada ou tela bloqueada | Nada muda | Nada muda |
| Pausado, ou depois de **Sair do Graved** | Microfone fechado | Microfone fechado |
| Você trocou para outra conta do Mac | Microfone fechado | Microfone fechado |

A gravação leva o nome do app que usava o microfone. Sem app, aparece como **Ambiente**. Depois de 1 hora ele continua em outro arquivo, sem perder nada.

O Graved usa o mesmo microfone que o app, inclusive o do fone Bluetooth. Em algumas ligações o macOS não diz qual é. Aí ele usa o microfone escolhido em **Som**, nos Ajustes do Mac.

## Privacidade e segurança

- **Tudo fica no seu Mac.** Ele não usa internet, não tem conta, não transcreve e não manda estatísticas.
- **As gravações não são criptografadas pelo app.** Os programas abertos na sua conta do Mac conseguem ler a pasta delas. Deixe o FileVault ligado.
- **Avise quem está perto.** A lei muda de um lugar para outro, e gravar uma conversa da qual você não participa pode ser crime.
- **Instale só no seu próprio Mac.** Ele não tem modo escondido e não foi feito para vigiar ninguém.

Os detalhes, com os comandos para conferir por conta própria, estão na [política do microfone](PRIVACY.md) e em [segurança](SECURITY.md).

## Instalar

1. Instale o **Xcode** pela App Store e abra uma vez. As Ferramentas de Linha de Comando sozinhas não bastam.
2. No Terminal:

   ```sh
   git clone https://github.com/Wenderson-Oscar/graved.git
   cd graved
   ./install.sh
   ```

3. O macOS pergunta se o Graved pode usar o microfone: clique em **Permitir**. A partir daí, ele grava sozinho.

O `install.sh` compila no seu Mac, coloca em `~/Applications/Graved.app` e abre. Para atualizar, rode `git pull` e `./install.sh`; o macOS pergunta de novo sobre o microfone.

Não há versão pronta para baixar: sem a assinatura paga da Apple, o macOS bloqueia apps que vêm da internet.

Feito e testado em um MacBook com chip Apple e macOS 26. Também compila para Intel, mas ainda não foi testado em um.

## Idioma

O Graved abre em inglês. Para usar em português, clique em **Português**, no pé da coluna das pastas, ou use **Language** no menu do ícone, na barra do alto da tela.

A troca é na hora. O que é do próprio macOS, como a janela de escolher uma pasta, muda quando você abrir o Graved de novo.

## Ouvir

Escolha uma gravação e aperte a barra de espaço para tocar ou pausar. As teclas ← e → pulam 15 segundos.

O menu ao lado dos botões de tocar muda a velocidade, de 0,5× a 3×. Ela vale também para as próximas gravações, até você mudar.

## Pastas

- **Criar**: **Nova pasta**, no pé da coluna da esquerda. Para uma subpasta, botão direito na pasta e **Nova subpasta**.
- **Guardar**: arraste a gravação até a pasta, ou escolha a gravação e use **Mover para**. Com ⌘ ou ⇧ você escolhe várias.
- **Encher sozinha**: ao criar a pasta, ou com **Receber gravações automaticamente** dentro dela, escolha um tamanho de 1 a 60 minutos. As novas gravações desse tamanho ou maiores vão direto para lá. Se servirem em mais de uma pasta, vão para a que pede mais minutos.
- **Tirar do Graved**: **Mover para**, **Outro lugar do Mac**. Ela sai da lista e fica na pasta que você escolher.
- **Renomear, colocar dentro de outra, apagar**: botão direito na pasta. Se ela tiver gravações, ele pergunta se elas voltam para **Sem pasta** ou vão para a Lixeira.

Mover e apagar têm **Desfazer** (⌘Z) por 10 segundos.

## Onde ficam as gravações

- Gravação nova: `~/Music/Graved/2026-12-29/14h32m05 WhatsApp.m4a`
- Em uma pasta sua: `~/Music/Graved/Trabalho/Clientes/2026-12-29 14h32m05 WhatsApp.m4a`

São arquivos e pastas comuns: abrem em qualquer lugar, e o que você mudar pelo Finder aparece no Graved. Nada é apagado sozinho.

Cada hora ocupa cerca de 29 MB. Enquanto está sendo gravada, ocupa cerca de 700 MB, até terminar e ser compactada.

## O ícone na barra de menu

- **Anel verde**: aberto, esperando para gravar.
- **Disco vermelho**: gravando.
- **Pausa, sem cor**: pausado.
- **Triângulo laranja**: não está gravando. Clique para ver o motivo.

O microfone laranja ao lado e o ponto laranja perto do relógio são do próprio macOS: avisam que algum app está com o microfone aberto. Com **Gravar também conversas por perto** marcado, eles ficam ali o tempo todo.

Ao fechar a janela, a gravação que você estiver ouvindo para de tocar, mas o Graved continua gravando.

## O que ele não faz

- Não grava o que sai no fone de ouvido: numa ligação com fone, fica só a sua voz.
- Não transcreve nem resume. Os arquivos são `.m4a` comuns: abrem em qualquer programa que faça isso.
- Não grava com o Mac em repouso. Com a tampa fechada, o MacBook desliga o próprio microfone.
- Não separa quem falou: voz de outra pessoa ou de um vídeo no alto-falante também entra.
- Não grava a Siri. O Ditado que já vem no macOS também pode ficar de fora, porque usa o mesmo serviço.

## Desinstalar

1. No menu do Graved, desmarque **Abrir ao ligar o Mac** e clique em **Sair do Graved**.
2. No Terminal, antes de apagar o app, tire a permissão do microfone e as preferências:

   ```sh
   tccutil reset Microphone local.graved
   defaults delete local.graved
   ```

3. Apague `~/Applications/Graved.app`.

As gravações continuam em `~/Music/Graved`. Se não quiser mais, apague essa pasta também.

## Contribuir

Toda ajuda é bem-vinda, em português ou inglês, e não precisa saber programar. O que mais ajuda agora:

- **Testar em outro Mac.** Ainda não foi testado em Intel nem no macOS 15.
- **Testar com os apps que você usa** e contar se faltou uma gravação, se ela começou tarde ou terminou cedo.
- **Corrigir ou melhorar algo.** O [CONTRIBUTING.md](CONTRIBUTING.md) mostra como compilar, testar e enviar a mudança.

Se o Graved for útil para você, uma ⭐ ajuda outras pessoas a encontrar.

Achou um defeito? Abra uma issue **sem anexar gravações suas nem de outras pessoas**. Se for uma falha de segurança, siga o [SECURITY.md](SECURITY.md).

## Licença

[MIT](../../LICENSE): você pode usar, mudar e distribuir, até para fins comerciais, desde que mantenha o aviso de autoria. Não há garantia. Se for distribuir uma versão modificada, use outro nome e outro ícone, por favor, para ninguém confundir com esta.

Os nomes e ícones de outros apps são dos seus donos. O Graved não tem ligação com eles.
